#include "PlexNotificationListener.h"
#include "PlexConnectionManager.h"

#include <QDateTime>
#include <QDebug>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkRequest>
#include <QUrl>
#include <algorithm>

namespace {
constexpr int kMaxFrameBufferBytes = 1024 * 1024;
constexpr int kMaxReconnectDelayMs = 30000;
constexpr int kMaxTrackedSessions = 64;
constexpr qint64 kPlayingRefreshThrottleMs = 30000;

QString normalizeServerUrl(const QString &raw) {
    QString url = raw.trimmed();
    while (url.endsWith(QLatin1Char('/'))) {
        url.chop(1);
    }
    return url;
}

bool isNoisyEventType(const QString &type) {
    return type == QLatin1String("activity") ||
           type == QLatin1String("progress") ||
           type == QLatin1String("status") ||
           type == QLatin1String("backgroundProcessingQueue") ||
           type == QLatin1String("reachability") ||
           type == QLatin1String("transcodeSession.update");
}

QJsonArray extractEntryArray(const QJsonObject &obj, const QString &key) {
    const QJsonValue val = obj.value(key);
    if (val.isArray()) {
        return val.toArray();
    }
    if (val.isObject()) {
        return QJsonArray{val.toObject()};
    }
    return QJsonArray{};
}
} // namespace

PlexNotificationListener::PlexNotificationListener(QObject *parent)
    : QObject(parent) {
    m_debounceTimer.setSingleShot(true);
    m_debounceTimer.setInterval(m_debounceMs);
    connect(&m_debounceTimer, &QTimer::timeout, this, [this]() {
        const QString reason = m_pendingReason;
        m_pendingReason.clear();
        if (!reason.isEmpty()) {
            emit libraryRefreshNeeded(reason);
        }
    });

    m_reconnectTimer.setSingleShot(true);
    connect(&m_reconnectTimer, &QTimer::timeout, this, [this]() {
        if (!m_destroying && !m_serverUrl.isEmpty() && !m_token.isEmpty()) {
            openStream();
        }
    });
}

PlexNotificationListener::~PlexNotificationListener() {
    m_destroying = true;
    disconnectFromServer();
}

void PlexNotificationListener::setDebounceMs(int ms) {
    const int clamped = std::max(0, ms);
    if (m_debounceMs == clamped) {
        return;
    }
    m_debounceMs = clamped;
    m_debounceTimer.setInterval(m_debounceMs);
    emit debounceMsChanged();
}

void PlexNotificationListener::setReconnectBaseDelayMs(int ms) {
    const int clamped = std::max(50, ms);
    if (m_reconnectBaseDelayMs == clamped) {
        return;
    }
    m_reconnectBaseDelayMs = clamped;
    emit reconnectBaseDelayMsChanged();
}

void PlexNotificationListener::connectToServer(const QString &serverUrl, const QString &token) {
    const QString normalizedUrl = normalizeServerUrl(serverUrl);
    if (normalizedUrl.isEmpty() || token.isEmpty()) {
        m_serverUrl.clear();
        m_token.clear();
        m_lastPlayingState.clear();
        m_lastPlayingRefreshMs.clear();
        disconnectFromServer();
        return;
    }

    if (m_serverUrl == normalizedUrl && m_token == token && m_reply != nullptr) {
        return;
    }

    m_serverUrl = normalizedUrl;
    m_token = token;
    m_reconnectAttempts = 0;
    m_lastPlayingState.clear();
    m_lastPlayingRefreshMs.clear();

    disconnectFromServer();
    openStream();
}

void PlexNotificationListener::disconnectFromServer() {
    m_reconnectTimer.stop();
    clearPendingRefresh();
    m_droppingOversizedFrame = false;
    resetFrameState();

    if (m_reply) {
        QNetworkReply *reply = m_reply;
        m_reply = nullptr;
        reply->disconnect(this);
        reply->abort();
        reply->deleteLater();
    }
    setConnected(false);
}

void PlexNotificationListener::clearPendingRefresh() {
    m_debounceTimer.stop();
    m_pendingReason.clear();
}

void PlexNotificationListener::resetFrameState() {
    m_buffer.clear();
    m_currentEvent.clear();
    m_currentDataLines.clear();
    m_currentDataBytes = 0;
}

void PlexNotificationListener::setConnected(bool connected) {
    if (m_connected == connected) {
        return;
    }
    m_connected = connected;
    if (!m_destroying) {
        emit connectedChanged();
    }
}

void PlexNotificationListener::openStream() {
    if (m_serverUrl.isEmpty() || m_token.isEmpty()) {
        return;
    }
    if (m_reply) {
        QNetworkReply *oldReply = m_reply;
        m_reply = nullptr;
        oldReply->disconnect(this);
        oldReply->abort();
        oldReply->deleteLater();
    }

    m_droppingOversizedFrame = false;
    resetFrameState();

    const QUrl url(m_serverUrl + QStringLiteral("/:/eventsource/notifications"));
    QNetworkRequest request(url);
    request.setRawHeader("Accept", "text/event-stream");
    request.setRawHeader("Cache-Control", "no-cache");
    request.setRawHeader("X-Plex-Token", m_token.toUtf8());
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(0);

    QNetworkReply *reply = m_networkManager.get(request);
    m_reply = reply;

    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &errors) {
        PlexConnectionManager::handleSslErrors(reply, errors);
    });

    connect(reply, &QNetworkReply::metaDataChanged, this, [this, reply]() {
        if (reply != m_reply) {
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (httpStatus >= 200 && httpStatus < 300) {
            m_reconnectAttempts = 0;
            setConnected(true);
        }
    });

    connect(reply, &QNetworkReply::readyRead, this, [this, reply]() {
        if (reply != m_reply) {
            return;
        }
        m_buffer.append(reply->readAll());
        if (m_buffer.size() + m_currentDataBytes > kMaxFrameBufferBytes && m_buffer.indexOf('\n') == -1) {
            qWarning() << "[PlexNotificationListener] SSE frame buffer exceeded limit; dropping frame";
            resetFrameState();
            m_droppingOversizedFrame = true;
            return;
        }
        processBuffer();
    });

    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        if (reply != m_reply) {
            reply->deleteLater();
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QNetworkReply::NetworkError err = reply->error();
        const QString errStr = reply->errorString();
        m_reply = nullptr;
        setConnected(false);
        reply->deleteLater();

        if (httpStatus == 401 || httpStatus == 403) {
            qWarning() << "[PlexNotificationListener] Auth rejected with HTTP" << httpStatus << "; stopping reconnects";
            return;
        }

        if (!m_destroying && !m_serverUrl.isEmpty() && !m_token.isEmpty()) {
            qDebug() << "[PlexNotificationListener] Stream closed (" << err << errStr << "); scheduling reconnect";
            scheduleReconnect();
        }
    });
}

void PlexNotificationListener::processBuffer() {
    while (true) {
        const int newlineIdx = m_buffer.indexOf('\n');
        if (newlineIdx == -1) {
            break;
        }

        QByteArray rawLine = m_buffer.left(newlineIdx);
        m_buffer.remove(0, newlineIdx + 1);
        if (rawLine.endsWith('\r')) {
            rawLine.chop(1);
        }

        if (rawLine.isEmpty()) {
            if (m_droppingOversizedFrame) {
                m_droppingOversizedFrame = false;
                continue;
            }
            if (!m_currentDataLines.isEmpty()) {
                const QString eventType = m_currentEvent;
                const QString data = m_currentDataLines.join(QLatin1Char('\n'));
                m_currentEvent.clear();
                m_currentDataLines.clear();
                m_currentDataBytes = 0;
                dispatchEvent(eventType, data);
            } else {
                m_currentEvent.clear();
            }
            continue;
        }

        if (m_droppingOversizedFrame) {
            continue;
        }

        if (rawLine.startsWith(':')) {
            const int httpStatus = m_reply
                ? m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt()
                : 0;
            if (!m_connected && (httpStatus == 0 || (httpStatus >= 200 && httpStatus < 300))) {
                m_reconnectAttempts = 0;
                setConnected(true);
            }
            continue;
        }

        const int colonIdx = rawLine.indexOf(':');
        const QByteArray field = colonIdx == -1 ? rawLine : rawLine.left(colonIdx);
        QByteArray value = colonIdx == -1 ? QByteArray() : rawLine.mid(colonIdx + 1);
        if (value.startsWith(' ')) {
            value.remove(0, 1);
        }

        if (field == "event") {
            if (value.size() > 1024) {
                qWarning() << "[PlexNotificationListener] SSE event name exceeded limit; dropping frame";
                m_currentEvent.clear();
                m_currentDataLines.clear();
                m_currentDataBytes = 0;
                m_droppingOversizedFrame = true;
                continue;
            }
            m_currentEvent = QString::fromUtf8(value).trimmed();
        } else if (field == "data") {
            if (m_currentDataBytes + value.size() > kMaxFrameBufferBytes) {
                qWarning() << "[PlexNotificationListener] SSE frame data exceeded limit; dropping frame";
                m_currentEvent.clear();
                m_currentDataLines.clear();
                m_currentDataBytes = 0;
                m_droppingOversizedFrame = true;
                continue;
            }
            m_currentDataBytes += value.size();
            m_currentDataLines.append(QString::fromUtf8(value));
        }
    }
}

void PlexNotificationListener::dispatchEvent(const QString &eventType, const QString &data) {
    emit notificationReceived(eventType, data);

    const QJsonDocument doc = QJsonDocument::fromJson(data.toUtf8());
    if (!doc.isObject()) {
        return;
    }

    QJsonObject root = doc.object();
    if (root.contains(QStringLiteral("NotificationContainer")) &&
        root.value(QStringLiteral("NotificationContainer")).isObject()) {
        root = root.value(QStringLiteral("NotificationContainer")).toObject();
    }

    QString effectiveType = eventType;
    if (effectiveType.isEmpty()) {
        effectiveType = root.value(QStringLiteral("type")).toString();
    }
    if (effectiveType.isEmpty()) {
        if (root.contains(QStringLiteral("PlaySessionStateNotification"))) {
            effectiveType = QStringLiteral("playing");
        } else if (root.contains(QStringLiteral("TimelineEntry"))) {
            effectiveType = QStringLiteral("timeline");
        }
    }

    if (isNoisyEventType(effectiveType)) {
        return;
    }

    if (effectiveType == QLatin1String("playing")) {
        handlePlayingNotification(root);
    } else if (effectiveType == QLatin1String("timeline")) {
        handleTimelineNotification(root);
    }
}

void PlexNotificationListener::handlePlayingNotification(const QJsonObject &root) {
    const QJsonArray entries = extractEntryArray(root, QStringLiteral("PlaySessionStateNotification"));
    if (entries.isEmpty()) {
        return;
    }

    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    for (const QJsonValue &val : entries) {
        if (!val.isObject()) {
            continue;
        }
        const QJsonObject entry = val.toObject();
        const QString state = entry.value(QStringLiteral("state")).toString().trimmed().toLower();
        QString ratingKey = entry.value(QStringLiteral("ratingKey")).toVariant().toString();
        if (ratingKey.isEmpty()) {
            ratingKey = entry.value(QStringLiteral("key")).toVariant().toString();
        }
        if (ratingKey.isEmpty()) {
            ratingKey = entry.value(QStringLiteral("sessionKey")).toVariant().toString();
        }
        if (ratingKey.isEmpty()) {
            ratingKey = QStringLiteral("__default__");
        }

        if (state == QLatin1String("paused") || state == QLatin1String("stopped")) {
            m_lastPlayingState.insert(ratingKey, state);
            m_lastPlayingRefreshMs.insert(ratingKey, nowMs);
            pruneTrackedSessions();
            scheduleRefresh(QStringLiteral("playing"));
            continue;
        }

        if (state == QLatin1String("playing")) {
            const bool hadPrior = m_lastPlayingState.contains(ratingKey);
            const QString prevState = m_lastPlayingState.value(ratingKey);
            const qint64 lastMs = m_lastPlayingRefreshMs.value(ratingKey, 0);
            const bool stateChanged = !hadPrior || prevState != state;
            const bool throttledWindowElapsed = (nowMs - lastMs) >= kPlayingRefreshThrottleMs;

            if (stateChanged || throttledWindowElapsed) {
                m_lastPlayingState.insert(ratingKey, state);
                m_lastPlayingRefreshMs.insert(ratingKey, nowMs);
                pruneTrackedSessions();
                scheduleRefresh(QStringLiteral("playing"));
            }
        }
    }
}

void PlexNotificationListener::handleTimelineNotification(const QJsonObject &root) {
    const QJsonArray entries = extractEntryArray(root, QStringLiteral("TimelineEntry"));
    if (entries.isEmpty()) {
        return;
    }

    for (const QJsonValue &val : entries) {
        if (!val.isObject()) {
            continue;
        }
        const QJsonObject entry = val.toObject();
        const QString identifier = entry.value(QStringLiteral("identifier")).toString();
        if (!identifier.isEmpty() && identifier != QLatin1String("com.plexapp.plugins.library")) {
            continue;
        }

        if (!entry.contains(QStringLiteral("state"))) {
            scheduleRefresh(QStringLiteral("timeline"));
            return;
        }
        const int state = entry.value(QStringLiteral("state")).toInt(-1);
        if (state == 5 || state == 9) {
            scheduleRefresh(QStringLiteral("timeline"));
            return;
        }
    }
}

void PlexNotificationListener::scheduleRefresh(const QString &reason) {
    if (m_pendingReason != QLatin1String("timeline")) {
        m_pendingReason = reason;
    }
    m_debounceTimer.start(m_debounceMs);
}

void PlexNotificationListener::scheduleReconnect() {
    const int exponent = std::min(m_reconnectAttempts, 4);
    const int delayMs = std::min(kMaxReconnectDelayMs, m_reconnectBaseDelayMs * (1 << exponent));
    m_reconnectAttempts++;
    m_reconnectTimer.start(delayMs);
}

void PlexNotificationListener::pruneTrackedSessions() {
    while (m_lastPlayingRefreshMs.size() > kMaxTrackedSessions) {
        auto oldestIt = m_lastPlayingRefreshMs.begin();
        for (auto it = m_lastPlayingRefreshMs.begin(); it != m_lastPlayingRefreshMs.end(); ++it) {
            if (it.value() < oldestIt.value()) {
                oldestIt = it;
            }
        }
        const QString oldestKey = oldestIt.key();
        m_lastPlayingRefreshMs.erase(oldestIt);
        m_lastPlayingState.remove(oldestKey);
    }
}
