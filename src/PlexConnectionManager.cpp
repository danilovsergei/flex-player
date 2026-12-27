#include <QSslError>
#include "PlexConnectionManager.h"
#include <QNetworkRequest>
#include <QUrl>
#include <QDebug>
#include <QSet>
#include <QVariantMap>

// ---------------------------------------------------------
// PlexServerNode Implementation
// ---------------------------------------------------------

PlexServerNode::PlexServerNode(const QString &name, QNetworkAccessManager *manager, QObject *parent)
    : QObject(parent), m_name(name), m_manager(manager) {
    m_heartbeatTimer.setInterval(5000);
    connect(&m_heartbeatTimer, &QTimer::timeout, this, &PlexServerNode::onHeartbeat);

    m_remoteGraceTimer.setInterval(500);
    m_remoteGraceTimer.setSingleShot(true);
    connect(&m_remoteGraceTimer, &QTimer::timeout, this, &PlexServerNode::onRemoteGraceTimeout);
}

void PlexServerNode::setHeartbeatPolicy(int intervalMs, bool pingWhenOnline) {
    m_heartbeatTimer.setInterval(intervalMs);
    m_pingWhenOnline = pingWhenOnline;
    updateHeartbeatTimer();
}

void PlexServerNode::setIsTestMode(bool test) {
    m_isTestMode = test;
    updateHeartbeatTimer();
}

void PlexServerNode::setToken(const QString &token) {
    if (m_token != token) {
        m_token = token;
        emit tokenChanged();
    }
}

void PlexServerNode::setIsOnline(bool online) {
    if (m_isOnline != online) {
        m_isOnline = online;
        emit isOnlineChanged();
        if (!online) {
            qDebug() << "[PlexServerNode]" << m_name << "went OFFLINE.";
        } else {
            qDebug() << "[PlexServerNode]" << m_name << "came ONLINE.";
        }
    }
}

void PlexServerNode::setIsResolving(bool resolving) {
    if (m_isResolving != resolving) {
        m_isResolving = resolving;
        emit isResolvingChanged();
    }
}

void PlexServerNode::setActiveUrl(const QString &url) {
    if (m_activeUrl != url) {
        qDebug() << "[PlexServerNode]" << m_name << "Setting activeUrl to:" << url;
        m_activeUrl = url;
        emit activeUrlChanged();
        updateHeartbeatTimer();
    }
}

void PlexServerNode::forceProbe() {
    startProbe(m_lastConnections);
}

static QString stripTrailingSlashes(const QString &url) {
    QString out = url.trimmed();
    while (out.endsWith(QLatin1Char('/'))) {
        out.chop(1);
    }
    return out;
}

void PlexServerNode::reportFailure(const QString &url) {
    const QString normUrl = stripTrailingSlashes(url);
    const QString normActive = stripTrailingSlashes(m_activeUrl);
    if (!normUrl.isEmpty() && normUrl == normActive) {
        setActiveUrl(QString());
        startProbe(m_lastConnections);
    }
}

void PlexServerNode::stop() {
    ++m_probeGen;
    setIsResolving(false);
    m_pendingReplies = 0;
    m_pendingRemoteWinner.clear();
    m_heartbeatTimer.stop();
    m_remoteGraceTimer.stop();
}

void PlexServerNode::startProbe(const QVariantList &connections) {
    qDebug() << "[PlexServerNode]" << m_name << "startProbe called. m_isResolving:" << m_isResolving;
    if (m_isResolving) return;

    m_lastConnections = connections;
    setIsResolving(true);
    m_pendingReplies = 0;
    ++m_probeGen;
    m_pendingRemoteWinner.clear();
    m_remoteGraceTimer.stop();
    updateHeartbeatTimer();

    if (m_isTestMode) {
        QString localCandidate;
        QString remoteCandidate;
        for (const QVariant &v : connections) {
            QVariantMap conn = v.toMap();
            QString url = QString("https://%1:%2").arg(conn["address"].toString()).arg(conn["port"].toInt());
            bool success = m_mockResponses.contains(url) ? m_mockResponses.value(url) : true;
            if (success) {
                if (conn["local"].toBool()) { localCandidate = url; break; }
                else if (remoteCandidate.isEmpty()) remoteCandidate = url;
            }
        }
        if (!localCandidate.isEmpty()) {
            finalizeResolution(localCandidate);
        } else if (!remoteCandidate.isEmpty()) {
            finalizeResolution(remoteCandidate);
        } else if (m_pingWhenOnline && connections.isEmpty()) {
            setIsOnline(true);
            setIsResolving(false);
            emit resolutionFinished(true);
        } else {
            setIsOnline(false);
            setIsResolving(false);
            emit resolutionFinished(false);
        }
        return;
    }

    struct ProbeCandidate { QString url; bool local; };
    QList<ProbeCandidate> candidates;

    for (const QVariant &v : connections) {
        QVariantMap conn = v.toMap();
        QString addr = conn["address"].toString();
        int port = conn["port"].toInt();
        bool local = conn["local"].toBool();
        if (addr.isEmpty()) continue;
        candidates.append({QString("https://%1:%2").arg(addr).arg(port), local});
    }

    for (const auto &c : candidates) {
        m_pendingReplies++;
        checkUrl(c.url, c.local, false);
    }

    if (m_pendingReplies == 0) {
        setIsOnline(false);
        setIsResolving(false);
        emit resolutionFinished(false);
    }
}

void PlexServerNode::finalizeResolution(const QString &winner) {
    ++m_probeGen;
    setActiveUrl(winner);
    updateHeartbeatTimer();
    setIsOnline(true);
    setIsResolving(false);
    m_pendingRemoteWinner.clear();
    m_remoteGraceTimer.stop();
    emit resolutionFinished(true);
}

void PlexServerNode::checkUrl(const QString &url, bool isLocal, bool isHeartbeat) {
    QUrl qurl(url + "/identity");
    QNetworkRequest request(qurl);
    request.setRawHeader("X-Plex-Token", m_token.toUtf8());
    request.setTransferTimeout(3000);

    QNetworkReply *reply = m_manager->get(request);
    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError>&) { reply->ignoreSslErrors(); });
    connect(reply, &QNetworkReply::finished, reply, &QObject::deleteLater);
    connect(this, &QObject::destroyed, reply, &QNetworkReply::abort, Qt::QueuedConnection);
    reply->setProperty("targetUrl", url);
    reply->setProperty("isLocal", isLocal);
    reply->setProperty("isHeartbeat", isHeartbeat);
    reply->setProperty("probeGen", m_probeGen);
    connect(reply, &QNetworkReply::finished, this, &PlexServerNode::onReplyFinished);
}

void PlexServerNode::onReplyFinished() {
    QNetworkReply *reply = qobject_cast<QNetworkReply *>(sender());
    if (!reply) return;

    const bool isHeartbeat = reply->property("isHeartbeat").toBool();
    const int probeGen = reply->property("probeGen").toInt();
    if (probeGen != m_probeGen) {
        return;
    }

    if (!isHeartbeat && m_pendingReplies > 0) {
        m_pendingReplies--;
    }
    QString url = reply->property("targetUrl").toString();
    bool isLocal = reply->property("isLocal").toBool();

    // Any valid HTTP status code means the server is reachable and alive, even if it returns 401 Unauthorized
    int statusCode = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    bool isAlive = (reply->error() == QNetworkReply::NoError || statusCode > 0);

    if (isHeartbeat || (!m_isResolving && !m_activeUrl.isEmpty())) {
        if (url == m_activeUrl) {
            if (isAlive) {
                setIsOnline(true);
            } else {
                qDebug() << "[PlexServerNode] Heartbeat failed for" << m_name << "URL:" << url << "Error:" << reply->errorString();
                setIsOnline(false);
                startProbe(m_lastConnections);
            }
        }
        return;
    }

    if (isAlive) {
        if (isLocal) {
            finalizeResolution(url);
            return;
        } else if (m_pendingRemoteWinner.isEmpty()) {
            m_pendingRemoteWinner = url;
            m_remoteGraceTimer.start();
        }
    }

    if (m_pendingReplies <= 0) {
        if (!m_pendingRemoteWinner.isEmpty()) {
            finalizeResolution(m_pendingRemoteWinner);
        } else if (m_activeUrl.isEmpty() || !m_isOnline) {
            setIsOnline(false);
            setIsResolving(false);
            emit resolutionFinished(false);
        } else {
            setIsOnline(true);
            setIsResolving(false);
            emit resolutionFinished(true);
        }
    }
}

void PlexServerNode::onRemoteGraceTimeout() {
    if (!m_pendingRemoteWinner.isEmpty()) {
        finalizeResolution(m_pendingRemoteWinner);
    }
}

void PlexServerNode::onHeartbeat() {
    if (m_isResolving) {
        return;
    }
    if (!m_pingWhenOnline) {
        if (m_activeUrl.isEmpty()) {
            startProbe(m_lastConnections);
        }
        return;
    }
    if (m_activeUrl.isEmpty() || !m_isOnline) {
        startProbe(m_lastConnections);
    } else {
        checkUrl(m_activeUrl, false, true); // Ping active url
    }
}

void PlexServerNode::updateHeartbeatTimer() {
    bool shouldRun = false;
    if (!m_isTestMode) {
        shouldRun = m_pingWhenOnline ? true : (m_activeUrl.isEmpty() && !m_lastConnections.isEmpty());
    }
    if (shouldRun) {
        if (!m_heartbeatTimer.isActive()) m_heartbeatTimer.start();
    } else {
        m_heartbeatTimer.stop();
    }
}

// ---------------------------------------------------------
// PlexConnectionManager Implementation
// ---------------------------------------------------------

PlexConnectionManager::PlexConnectionManager(QObject *parent) : QObject(parent) {
    m_primaryNode = new PlexServerNode(QStringLiteral("primary"), &m_manager, this);
    m_primaryNode->setHeartbeatPolicy(30000, false);
    connect(m_primaryNode, &PlexServerNode::activeUrlChanged, this, &PlexConnectionManager::activeUrlChanged);
    connect(m_primaryNode, &PlexServerNode::tokenChanged, this, &PlexConnectionManager::tokenChanged);
    connect(m_primaryNode, &PlexServerNode::isResolvingChanged, this, &PlexConnectionManager::isResolvingChanged);
    connect(m_primaryNode, &PlexServerNode::resolutionFinished, this, &PlexConnectionManager::resolutionFinished);
}

PlexConnectionManager::~PlexConnectionManager() {
    if (m_primaryNode) {
        m_primaryNode->stop();
    }
    for (auto it = m_servers.begin(); it != m_servers.end(); ++it) {
        if (it.value()) {
            it.value()->stop();
        }
    }
}

QString PlexConnectionManager::activeUrl() const { return m_primaryNode->activeUrl(); }
QString PlexConnectionManager::token() const { return m_primaryNode->token(); }
bool PlexConnectionManager::isResolving() const { return m_primaryNode->isResolving(); }

void PlexConnectionManager::setToken(const QString &token) {
    m_primaryNode->setToken(token);
}

void PlexConnectionManager::setIsTestMode(bool test) {
    m_isTestMode = test;
    m_primaryNode->setIsTestMode(test);
    for (auto it = m_servers.begin(); it != m_servers.end(); ++it) {
        it.value()->setIsTestMode(test);
    }
}

void PlexConnectionManager::setMockResponse(const QString &url, bool success) {
    m_mockResponses[url] = success;
    m_primaryNode->setMockResponses(m_mockResponses);
    for (auto it = m_servers.begin(); it != m_servers.end(); ++it) {
        it.value()->setMockResponses(m_mockResponses);
    }
}

void PlexConnectionManager::syncServers(const QString &serverListJson, const QString &globalToken) {
    QJsonDocument doc = QJsonDocument::fromJson(serverListJson.toUtf8());
    if (!doc.isArray()) return;

    QSet<QString> enabledNames;
    QJsonArray arr = doc.array();
    for (int i = 0; i < arr.size(); ++i) {
        QJsonObject s = arr[i].toObject();
        QString name = s["name"].toString();
        bool enabled = s["enabled"].toBool();

        if (enabled && !name.isEmpty()) {
            enabledNames.insert(name);
            PlexServerNode *node = m_servers.value(name);
            if (!node) {
                node = new PlexServerNode(name, &m_manager, this);
                node->setIsTestMode(m_isTestMode);
                node->setMockResponses(m_mockResponses);
                m_servers.insert(name, node);
            }

            QString stoken = s.contains("accessToken") ? s["accessToken"].toString() : globalToken;
            node->setToken(stoken);

            QVariantList conns = s["connections"].toArray().toVariantList();
            node->startProbe(conns);
        }
    }

    for (auto it = m_servers.begin(); it != m_servers.end(); ) {
        if (!enabledNames.contains(it.key())) {
            it.value()->stop();
            it.value()->deleteLater();
            it = m_servers.erase(it);
        } else {
            ++it;
        }
    }
}

PlexServerNode* PlexConnectionManager::getServer(const QString &name) const {
    return m_servers.value(name, nullptr);
}

void PlexConnectionManager::fetchJson(const QString &url, const QString &token, QJSValue callback) {
    QUrl qurl(url);
    QNetworkRequest request(qurl);
    request.setRawHeader("X-Plex-Token", token.toUtf8());
    request.setRawHeader("Accept", "application/json");
    request.setTransferTimeout(15000);

    QNetworkReply *reply = m_manager.get(request);
    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError>&) { reply->ignoreSslErrors(); });

    QJSValue cb = callback;
    connect(reply, &QNetworkReply::finished, this, [reply, cb]() mutable {
        if (reply->error() == QNetworkReply::NoError) {
            QString responseText = QString::fromUtf8(reply->readAll());
            if (cb.isCallable()) {
                QJSValueList args;
                args << responseText;
                cb.call(args);
            }
        } else {
            qDebug() << "[PlexConnectionManager] fetchJson error:" << reply->errorString();
            if (cb.isCallable()) {
                QJSValueList args;
                args << "";
                cb.call(args);
            }
        }
        reply->deleteLater();
    });
}

void PlexConnectionManager::startExhaustiveProbe(const QVariantList &connections) {
    m_primaryNode->startProbe(connections);
}

void PlexConnectionManager::reportFailure(const QString &url) {
    m_primaryNode->reportFailure(url);
}
