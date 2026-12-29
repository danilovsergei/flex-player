#include <QSslError>
#include "PlexModel.h"
#include "PlexJson.h"
#include <QUrlQuery>
#include <QNetworkRequest>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QUrl>
#include <QDebug>
#include <QProcess>
#include <QFile>
#include <QDir>
#include <QStandardPaths>
#include <QTextStream>
#include <QCoreApplication>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>
#include <QtDBus/QDBusPendingCall>
#include <QtDBus/QDBusPendingCallWatcher>

namespace {
enum class FlatpakPermState { Unknown, Pending, Allowed, Denied };

struct FlatpakPermCache {
    FlatpakPermState state = FlatpakPermState::Unknown;
    QList<QPointer<PlexModel>> waiters;
};

FlatpakPermCache &flatpakPermCache() {
    static FlatpakPermCache cache;
    return cache;
}
}

PlexModel::PlexModel(QObject *parent)
    : QAbstractListModel(parent), m_networkManager(new QNetworkAccessManager(this)) {
    if (isFlatpak()) {
        const FlatpakPermState state = flatpakPermCache().state;
        m_hasFlatpakSpawnPermission = (state == FlatpakPermState::Allowed);
        if (state == FlatpakPermState::Unknown || state == FlatpakPermState::Pending) {
            checkPermissions();
        }
    }
}

PlexModel::~PlexModel() {
    abortActiveReplies();
}

void PlexModel::abortActiveReplies() {
    ++m_fetchSeq;
    ++m_detailsSeq;
    ++m_sessionGen;
    const auto replies = std::move(m_activeReplies);
    m_activeReplies.clear();
    for (const QPointer<QNetworkReply> &reply : replies) {
        if (reply) {
            reply->disconnect(this);
            if (reply->isRunning()) {
                reply->abort();
            }
            reply->deleteLater();
        }
    }
}

bool PlexModel::isFlatpak() const {
    return qEnvironmentVariableIsSet("FLATPAK_ID");
}

QVariantMap PlexModel::get(int index) const {
    QVariantMap map;
    if (index >= 0 && index < m_movies.size()) {
        const Movie &m = m_movies[index];
        map["title"] = m.title;
        map["mediaUrl"] = m.mediaUrl;
        map["thumbUrl"] = m.thumbUrl;
        map["ratingKey"] = m.ratingKey;
        map["type"] = m.type;
        map["viewOffset"] = m.viewOffset;
        map["duration"] = m.duration;
        map["isWatched"] = m.isWatched;
        map["parentTitle"] = m.parentTitle;
        map["grandparentTitle"] = m.grandparentTitle;
        map["parentIndex"] = m.parentIndex;
        map["index"] = m.index;
        map["childCount"] = m.childCount;
        map["leafCount"] = m.leafCount;
        map["viewedLeafCount"] = m.viewedLeafCount;
        map["serverUrl"] = m.serverUrl;
        map["serverToken"] = m.serverToken;
        map["guid"] = m.guid;
        map["year"] = m.year;
    }
    return map;
}

bool PlexModel::hasFlatpakSpawnPermission() const {
    if (!isFlatpak()) return true;
    return m_hasFlatpakSpawnPermission;
}

void PlexModel::checkPermissions() {
    if (!isFlatpak()) {
        if (!m_hasFlatpakSpawnPermission) {
            m_hasFlatpakSpawnPermission = true;
            emit permissionStatusChanged();
        }
        return;
    }

    auto &cache = flatpakPermCache();
    if (cache.state == FlatpakPermState::Allowed || cache.state == FlatpakPermState::Denied) {
        const bool allowed = (cache.state == FlatpakPermState::Allowed);
        if (m_hasFlatpakSpawnPermission != allowed) {
            m_hasFlatpakSpawnPermission = allowed;
            emit permissionStatusChanged();
        }
        return;
    }

    if (!cache.waiters.contains(this)) {
        cache.waiters.append(QPointer<PlexModel>(this));
    }
    if (cache.state == FlatpakPermState::Pending) return;

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;

    // Flatpak talk permissions are process-wide; probe once and notify all waiting models.
    cache.state = FlatpakPermState::Pending;
    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.Flatpak"),
        QStringLiteral("/org/freedesktop/Flatpak"),
        QStringLiteral("org.freedesktop.DBus.Introspectable"),
        QStringLiteral("Introspect"));
    QDBusPendingCall pending = bus.asyncCall(msg);
    auto *watcher = new QDBusPendingCallWatcher(pending, QCoreApplication::instance());
    connect(watcher, &QDBusPendingCallWatcher::finished, watcher, [](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const bool allowed = !w->isError();
        if (allowed) {
            qDebug() << "[PermissionCheck] org.freedesktop.Flatpak allowed: true";
        } else {
            qDebug() << "[PermissionCheck] org.freedesktop.Flatpak allowed: false"
                     << w->error().name() << w->error().message();
        }
        auto &c = flatpakPermCache();
        c.state = allowed ? FlatpakPermState::Allowed : FlatpakPermState::Denied;
        const auto waiters = std::move(c.waiters);
        c.waiters.clear();
        for (const QPointer<PlexModel> &model : waiters) {
            if (model && model->m_hasFlatpakSpawnPermission != allowed) {
                model->m_hasFlatpakSpawnPermission = allowed;
                emit model->permissionStatusChanged();
            }
        }
    });
}

int PlexModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) return 0;
    return static_cast<int>(m_movies.count());
}

QVariant PlexModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_movies.count())
        return QVariant();

    const Movie &movie = m_movies[index.row()];
    if (role == TitleRole) return movie.title;
    else if (role == ThumbRole) return movie.thumbUrl;
    else if (role == MediaUrlRole) return movie.mediaUrl;
    else if (role == RatingKeyRole) return movie.ratingKey;
    else if (role == TypeRole) return movie.type;
    else if (role == ViewOffsetRole) return QVariant::fromValue(movie.viewOffset);
    else if (role == DurationRole) return QVariant::fromValue(movie.duration);
    else if (role == IsWatchedRole) return QVariant::fromValue(movie.isWatched);
    else if (role == ParentTitleRole) return movie.parentTitle;
    else if (role == GrandparentTitleRole) return movie.grandparentTitle;
    else if (role == ParentIndexRole) return QVariant::fromValue(movie.parentIndex);
    else if (role == IndexRole) return QVariant::fromValue(movie.index);
    else if (role == ChildCountRole) return QVariant::fromValue(movie.childCount);
    else if (role == IsSmartRole) return QVariant::fromValue(movie.isSmart);
    else if (role == LeafCountRole) return QVariant::fromValue(movie.leafCount);
    else if (role == ViewedLeafCountRole) return QVariant::fromValue(movie.viewedLeafCount);
    else if (role == ServerUrlRole) return movie.serverUrl;
    else if (role == ServerTokenRole) return movie.serverToken;
    else if (role == ContentRole) return movie.content;
    else if (role == YearRole) return QVariant::fromValue(movie.year);
    else if (role == FilePathRole) return movie.filePath;
    else if (role == GuidRole) return movie.guid;
    return QVariant();
}

QHash<int, QByteArray> PlexModel::roleNames() const {
    QHash<int, QByteArray> roles;
    roles[TitleRole] = "title";
    roles[ThumbRole] = "thumbUrl";
    roles[MediaUrlRole] = "mediaUrl";
    roles[RatingKeyRole] = "ratingKey";
    roles[TypeRole] = "type";
    roles[ViewOffsetRole] = "viewOffset";
    roles[DurationRole] = "duration";
    roles[IsWatchedRole] = "isWatched";
    roles[ParentTitleRole] = "parentTitle";
    roles[GrandparentTitleRole] = "grandparentTitle";
    roles[ParentIndexRole] = "parentIndex";
    roles[IndexRole] = "index";
    roles[ChildCountRole] = "childCount";
    roles[IsSmartRole] = "smart";
    roles[LeafCountRole] = "leafCount";
    roles[ViewedLeafCountRole] = "viewedLeafCount";
    roles[ServerUrlRole] = "serverUrl";
    roles[ServerTokenRole] = "serverToken";
    roles[ContentRole] = "content";
    roles[YearRole] = "year";
    roles[FilePathRole] = "filePath";
    roles[GuidRole] = "guid";
    return roles;
}

QNetworkRequest PlexModel::buildPlexRequest(const QUrl &url, const QString &token, bool isFormPost) const {
    QNetworkRequest request(url);
    request.setRawHeader("X-Plex-Token", token.toUtf8());
    request.setRawHeader("Accept", "application/json");
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(15000);
    if (isFormPost) {
        request.setRawHeader("Content-Type", "application/x-www-form-urlencoded");
    }
    return request;
}

void PlexModel::onTrackedReplyFinished() {
    auto *reply = qobject_cast<QNetworkReply *>(sender());
    if (reply) {
        m_activeReplies.removeAll(reply);
    }
}

void PlexModel::attachReplyHandlers(QNetworkReply *reply) {
    m_activeReplies.append(QPointer<QNetworkReply>(reply));
    connect(reply, &QNetworkReply::finished, this, &PlexModel::onTrackedReplyFinished);
    connect(reply, &QObject::destroyed, this, [this]() {
        m_activeReplies.removeIf([](const QPointer<QNetworkReply> &p) { return p.isNull(); });
    });
    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &errors) {
        PlexConnectionManager::handleSslErrors(reply, errors);
    });
}

QString PlexModel::normalizeServerUrl(const QString &url) {
    QString trimmed = url.trimmed();
    while (trimmed.endsWith(QLatin1Char('/'))) {
        trimmed.chop(1);
    }
    return trimmed;
}

namespace {
QString formatReplyError(const QNetworkReply *reply) {
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    return (httpStatus > 0)
        ? QStringLiteral("HTTP %1: %2").arg(httpStatus).arg(reply->errorString())
        : reply->errorString();
}
}

void PlexModel::emitQueuedPlaylistError(quint64 requestId, const QString &message) {
    QMetaObject::invokeMethod(this, [this, requestId, message]() {
        emit playlistMutated(requestId, false, message);
    }, Qt::QueuedConnection);
}

void PlexModel::withMachineIdentifier(const QString &effectiveUrl, const QString &effectiveToken, const char *actionName, std::function<void(const QString &machineId)> onReady, std::function<void(const QString &error)> onError) {
    const int sessionGen = m_sessionGen;
    QUrl rootUrl(normalizeServerUrl(effectiveUrl) + "/");
    QNetworkReply *rootReply = m_networkManager->get(buildPlexRequest(rootUrl, effectiveToken));
    attachReplyHandlers(rootReply);
    connect(rootReply, &QNetworkReply::finished, this, [this, sessionGen, rootReply, actionName, onReady = std::move(onReady), onError = std::move(onError)]() {
        if (sessionGen != m_sessionGen) {
            rootReply->deleteLater();
            return;
        }
        QString errMsg;
        const int httpStatus = rootReply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool ok = (rootReply->error() == QNetworkReply::NoError) && (httpStatus >= 200 && httpStatus < 300);
        if (ok) {
            QJsonDocument doc = parsePlexJson(rootReply->readAll(), nullptr, QStringLiteral("/"));
            QJsonObject mc = doc.object()["MediaContainer"].toObject();
            QString machineId = mc["machineIdentifier"].toString();
            if (!machineId.isEmpty()) {
                onReady(machineId);
            } else {
                errMsg = QStringLiteral("Could not find machineIdentifier");
                qDebug() << "[PlexModel]" << actionName << ":" << errMsg;
            }
        } else {
            errMsg = formatReplyError(rootReply);
            qDebug() << "[PlexModel]" << actionName << "Root GET failed:" << errMsg;
        }
        if (!errMsg.isEmpty() && onError) {
            onError(errMsg);
        }
        rootReply->deleteLater();
    });
}

void PlexModel::emitPlaylistMutationResult(quint64 requestId, QNetworkReply *reply, const char *actionName, const QString &errorPrefix) {
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
    const bool ok = (reply->error() == QNetworkReply::NoError) && statusOk;
    QString errMsg;
    if (!ok) {
        const QString baseErr = formatReplyError(reply);
        errMsg = errorPrefix.isEmpty() ? baseErr : (errorPrefix + baseErr);
        qDebug() << "[PlexModel]" << actionName << "failed:" << errMsg;
    }
    emit playlistMutated(requestId, ok, errMsg);
    reply->deleteLater();
}

QString PlexModel::resolveToken(const QString &effectiveUrl, const QString &requestedToken) const {
    if (!requestedToken.isEmpty()) return requestedToken;
    const QString normUrl = normalizeServerUrl(effectiveUrl);
    if (!normUrl.isEmpty() && normUrl == normalizeServerUrl(m_effectiveServerUrl)) return m_token;
    return QString();
}

void PlexModel::fetchEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    const QString rawEffective = !serverUrl.isEmpty()
        ? serverUrl
        : (m_connectionManager ? m_connectionManager->activeUrl() : QString());
    const QString effectiveUrl = normalizeServerUrl(rawEffective);
    const QString effectiveToken = effectiveUrl.isEmpty() ? QString() : resolveToken(effectiveUrl, token);
    const bool changed = (m_serverUrl != serverUrl || m_token != effectiveToken);
    m_serverUrl = serverUrl;
    m_effectiveServerUrl = effectiveUrl;
    m_token = effectiveToken;
    if (changed) {
        emit currentServerUrlChanged();
    }
    if (effectiveUrl.isEmpty()) {
        const int fetchSeq = ++m_fetchSeq;
        QMetaObject::invokeMethod(this, [this, fetchSeq]() {
            if (fetchSeq != m_fetchSeq) {
                emit endpointLoaded(false);
                return;
            }
            emit requestFailed(QStringLiteral("fetchEndpoint"), 0, QStringLiteral("Missing server URL"));
            emit endpointLoaded(true);
        }, Qt::QueuedConnection);
        return;
    }
    QUrl url(effectiveUrl + endpoint);
    QNetworkReply *reply = m_networkManager->get(buildPlexRequest(url, effectiveToken));
    const int fetchSeq = ++m_fetchSeq;
    reply->setProperty("fetchSeq", fetchSeq);
    reply->setProperty("serverUrl", effectiveUrl);
    reply->setProperty("token", effectiveToken);
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() { onReplyFinished(reply); });
}


void PlexModel::putEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty()) {
        QMetaObject::invokeMethod(this, [this]() {
            emit requestFailed(QStringLiteral("putEndpoint"), 0, QStringLiteral("Missing server URL"));
        }, Qt::QueuedConnection);
        return;
    }
    const int sessionGen = m_sessionGen;
    QUrl url(effectiveUrl + endpoint);
    QNetworkReply *reply = m_networkManager->put(buildPlexRequest(url, effectiveToken), QByteArray());
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply]() {
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        if (reply->error() != QNetworkReply::NoError || !statusOk) {
            const QString errMsg = reply->error() != QNetworkReply::NoError ? reply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
            qDebug() << "[PlexModel] PUT Request failed:" << httpStatus << errMsg;
            emit requestFailed(QStringLiteral("putEndpoint"), httpStatus, errMsg);
        } else {
            qDebug() << "[PlexModel] PUT Request succeeded.";
        }
        reply->deleteLater();
    });
}

void PlexModel::postEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty()) {
        QMetaObject::invokeMethod(this, [this]() {
            emit requestFailed(QStringLiteral("postEndpoint"), 0, QStringLiteral("Missing server URL"));
        }, Qt::QueuedConnection);
        return;
    }
    const int sessionGen = m_sessionGen;
    QUrl url(effectiveUrl + endpoint);
    QNetworkReply *reply = m_networkManager->post(buildPlexRequest(url, effectiveToken, true), QByteArray());
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply]() {
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        if (reply->error() != QNetworkReply::NoError || !statusOk) {
            const QString errMsg = reply->error() != QNetworkReply::NoError ? reply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
            qDebug() << "[PlexModel] POST Request failed:" << httpStatus << errMsg;
            emit requestFailed(QStringLiteral("postEndpoint"), httpStatus, errMsg);
        } else {
            qDebug() << "[PlexModel] POST Request succeeded.";
        }
        reply->deleteLater();
    });
}

void PlexModel::deleteEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty()) {
        QMetaObject::invokeMethod(this, [this]() {
            emit requestFailed(QStringLiteral("deleteEndpoint"), 0, QStringLiteral("Missing server URL"));
        }, Qt::QueuedConnection);
        return;
    }
    const int sessionGen = m_sessionGen;
    QUrl url(effectiveUrl + endpoint);
    QNetworkReply *reply = m_networkManager->deleteResource(buildPlexRequest(url, effectiveToken));
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply]() {
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        if (reply->error() != QNetworkReply::NoError || !statusOk) {
            const QString errMsg = reply->error() != QNetworkReply::NoError ? reply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
            qDebug() << "[PlexModel] DELETE Request failed:" << httpStatus << errMsg;
            emit requestFailed(QStringLiteral("deleteEndpoint"), httpStatus, errMsg);
        } else {
            qDebug() << "[PlexModel] DELETE Request succeeded.";
        }
        reply->deleteLater();
    });
}

void PlexModel::addToCollection(const QString &serverUrl, const QString &token, const QString &collectionId, const QString &ids) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || collectionId.isEmpty() || collectionId == QLatin1String(".") || collectionId == QLatin1String("..") || ids.isEmpty()) {
        QMetaObject::invokeMethod(this, [this]() {
            emit requestFailed(QStringLiteral("addToCollection"), 0, QStringLiteral("Invalid server URL, collection ID, or item IDs"));
        }, Qt::QueuedConnection);
        return;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "AddToCollection",
        [this, sessionGen, effectiveUrl, effectiveToken, collectionId, ids](const QString &machineId) {
            QString uriStr = "server://" + machineId + "/com.plexapp.plugins.library/library/metadata/" + ids;
            QString encodedUri = QUrl::toPercentEncoding(uriStr, "");
            QString encodedCollectionId = QString::fromUtf8(QUrl::toPercentEncoding(collectionId));
            QUrl putUrl(effectiveUrl + "/library/collections/" + encodedCollectionId + "/items?uri=" + encodedUri);
            QNetworkReply *putReply = m_networkManager->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
            attachReplyHandlers(putReply);
            connect(putReply, &QNetworkReply::finished, this, [this, sessionGen, putReply]() {
                if (sessionGen != m_sessionGen) {
                    putReply->deleteLater();
                    return;
                }
                const int httpStatus = putReply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
                if (putReply->error() != QNetworkReply::NoError || !statusOk) {
                    const QString errMsg = putReply->error() != QNetworkReply::NoError ? putReply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
                    qDebug() << "[PlexModel] AddToCollection PUT failed:" << httpStatus << errMsg;
                    emit requestFailed(QStringLiteral("addToCollection"), httpStatus, errMsg);
                } else {
                    qDebug() << "[PlexModel] AddToCollection PUT succeeded.";
                }
                putReply->deleteLater();
            });
        },
        [this](const QString &err) {
            qWarning() << "[PlexModel] addToCollection failed to resolve machineIdentifier:" << err;
            emit requestFailed(QStringLiteral("addToCollection"), 0, err);
        });
}

void PlexModel::createSmartCollection(const QString &serverUrl, const QString &token, const QString &title, const QString &typeStr, const QString &sectionId, const QString &queryString) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || sectionId.isEmpty() || sectionId == QLatin1String(".") || sectionId == QLatin1String("..")) {
        QMetaObject::invokeMethod(this, [this]() {
            emit requestFailed(QStringLiteral("createSmartCollection"), 0, QStringLiteral("Invalid server URL or section ID"));
        }, Qt::QueuedConnection);
        return;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "createSmartCollection",
        [this, sessionGen, effectiveUrl, effectiveToken, title, typeStr, sectionId, queryString](const QString &machineId) {
            const QString encodedSectionId = QString::fromUtf8(QUrl::toPercentEncoding(sectionId));
            const QString encodedType = QString::fromUtf8(QUrl::toPercentEncoding(typeStr));
            QString contentUri = "server://" + machineId + "/com.plexapp.plugins.library/library/sections/" + encodedSectionId + "/all?" + queryString;
            QString encodedUri = QUrl::toPercentEncoding(contentUri, "");
            QString encodedTitle = QUrl::toPercentEncoding(title, "");
            QUrl postUrl(effectiveUrl + "/library/collections?type=" + encodedType + "&title=" + encodedTitle + "&smart=1&sectionId=" + encodedSectionId + "&uri=" + encodedUri);
            QNetworkReply *postReply = m_networkManager->post(buildPlexRequest(postUrl, effectiveToken, true), QByteArray());
            attachReplyHandlers(postReply);
            connect(postReply, &QNetworkReply::finished, this, [this, sessionGen, postReply]() {
                if (sessionGen != m_sessionGen) {
                    postReply->deleteLater();
                    return;
                }
                const int httpStatus = postReply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
                if (postReply->error() != QNetworkReply::NoError || !statusOk) {
                    const QString errMsg = postReply->error() != QNetworkReply::NoError ? postReply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
                    qDebug() << "[PlexModel] createSmartCollection POST failed:" << httpStatus << errMsg;
                    emit requestFailed(QStringLiteral("createSmartCollection"), httpStatus, errMsg);
                } else {
                    qDebug() << "[PlexModel] createSmartCollection POST succeeded.";
                    emit smartCollectionCreated();
                }
                postReply->deleteLater();
            });
        },
        [this](const QString &err) {
            qWarning() << "[PlexModel] createSmartCollection failed to resolve machineIdentifier:" << err;
            emit requestFailed(QStringLiteral("createSmartCollection"), 0, err);
        });
}


void PlexModel::setConnectionManager(PlexConnectionManager *cm) {
    if (m_connectionManager != cm) {
        if (m_connectionManager) {
            disconnect(m_connectionManager, &PlexConnectionManager::activeUrlChanged, this, &PlexModel::currentServerUrlChanged);
        }
        m_connectionManager = cm;
        if (m_connectionManager) {
            connect(m_connectionManager, &PlexConnectionManager::activeUrlChanged, this, &PlexModel::currentServerUrlChanged);
        }
        emit connectionManagerChanged();
        emit currentServerUrlChanged();
    }
}

QString PlexModel::currentServerUrl() const {
    if (!m_serverUrl.isEmpty()) {
        return m_serverUrl;
    }
    if (m_connectionManager && !m_connectionManager->activeUrl().isEmpty()) {
        return m_connectionManager->activeUrl();
    }
    return "";
}

QString PlexModel::resolveUrl(const QString &requestedUrl) const {
    if (!requestedUrl.isEmpty()) return normalizeServerUrl(requestedUrl);
    return normalizeServerUrl(currentServerUrl());
}

void PlexModel::clear() {
    beginResetModel();
    m_movies.clear();
    endResetModel();
}

void PlexModel::resetSession() {
    abortActiveReplies();
    const bool hadServer = (!m_serverUrl.isEmpty() || !m_effectiveServerUrl.isEmpty() || !m_token.isEmpty());
    m_serverUrl.clear();
    m_effectiveServerUrl.clear();
    m_token.clear();
    clear();
    if (hadServer) {
        emit currentServerUrlChanged();
    }
}

namespace {
bool isSameOrigin(const QUrl &a, const QUrl &b) {
    if (!a.isValid() || !b.isValid()) return false;
    const QString sa = a.scheme().toLower();
    const QString sb = b.scheme().toLower();
    if (sa != sb) return false;
    const int pa = a.port(sa == QLatin1String("https") ? 443 : 80);
    const int pb = b.port(sb == QLatin1String("https") ? 443 : 80);
    return a.host().toLower() == b.host().toLower() && pa == pb;
}

QString appendPlexTokenIfSameOrigin(const QString &rawUrl, const QString &reqServerUrl, const QString &reqToken) {
    if (rawUrl.isEmpty()) return QString();
    const bool isAbsoluteHttp = rawUrl.startsWith(QLatin1String("http://"), Qt::CaseInsensitive)
        || rawUrl.startsWith(QLatin1String("https://"), Qt::CaseInsensitive);
    QString resolved = isAbsoluteHttp ? rawUrl : (reqServerUrl + rawUrl);
    if (reqToken.isEmpty() || resolved.contains(QLatin1String("X-Plex-Token="), Qt::CaseInsensitive)) {
        return resolved;
    }
    const bool sameOrigin = !isAbsoluteHttp || isSameOrigin(QUrl(resolved), QUrl(reqServerUrl));
    if (!sameOrigin) {
        return resolved;
    }
    const QString encodedToken = QString::fromUtf8(QUrl::toPercentEncoding(reqToken));
    return resolved + (resolved.contains(QLatin1Char('?')) ? QLatin1Char('&') : QLatin1Char('?'))
        + QStringLiteral("X-Plex-Token=%1").arg(encodedToken);
}
}

void PlexModel::onReplyFinished(QNetworkReply *reply) {
    const int fetchSeq = reply->property("fetchSeq").toInt();
    const bool isLatest = (fetchSeq == 0 || fetchSeq == m_fetchSeq);
    if (!isLatest) {
        emit endpointLoaded(false);
        reply->deleteLater();
        return;
    }

    const QVariant serverUrlProp = reply->property("serverUrl");
    const QString reqServerUrl = serverUrlProp.isValid() ? serverUrlProp.toString() : currentServerUrl();
    const QVariant tokenProp = reply->property("token");
    const QString reqToken = tokenProp.isValid() ? tokenProp.toString() : m_token;

    if (reply->error() != QNetworkReply::NoError) {
        QNetworkReply::NetworkError err = reply->error();
        bool isConnectivityError = (err == QNetworkReply::TimeoutError || 
                                   err == QNetworkReply::ConnectionRefusedError ||
                                   err == QNetworkReply::HostNotFoundError ||
                                   err == QNetworkReply::RemoteHostClosedError);
                                   
        if (isConnectivityError && m_connectionManager) {
            qDebug() << "[PlexModel] Connectivity error detected:" << err << "for URL:" << reply->request().url().path() << "Current Server URL:" << reqServerUrl;
            m_connectionManager->reportFailure(reqServerUrl);
        } else {
            qDebug() << "[PlexModel] Request failed (likely 404/401/SSL):" << err << "String:" << reply->errorString();
        }
        
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        emit requestFailed(QStringLiteral("fetchEndpoint"), httpStatus, reply->errorString());
        emit endpointLoaded(true);
        reply->deleteLater();
        return;
    }

    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (httpStatus < 200 || httpStatus >= 300) {
        emit requestFailed(QStringLiteral("fetchEndpoint"), httpStatus, QStringLiteral("HTTP %1").arg(httpStatus));
        emit endpointLoaded(true);
        reply->deleteLater();
        return;
    }

    QByteArray rawData = reply->readAll();
    
    QJsonParseError parseError;
    QJsonDocument jsonDoc = parsePlexJson(rawData, &parseError, reply->request().url().path());
    if (!jsonDoc.isObject()) {
        qDebug() << "[PlexModel] Error: Response is not a JSON object for" << reply->request().url().path()
                 << "Parse Error:" << parseError.errorString() << "at offset:" << parseError.offset;
        const QString errMsg = (parseError.error != QJsonParseError::NoError)
            ? parseError.errorString()
            : QStringLiteral("Response is not a JSON object");
        emit requestFailed(QStringLiteral("fetchEndpoint"), httpStatus, errMsg);
        emit endpointLoaded(true);
        reply->deleteLater();
        return;
    }
    QJsonObject rootObj = jsonDoc.object();
    QJsonObject mediaContainer = rootObj["MediaContainer"].toObject();
    QJsonArray directory = mediaContainer["Metadata"].toArray();
    if (directory.isEmpty()) {
        directory = mediaContainer["Directory"].toArray(); // /library/sections uses Directory
    }

    beginResetModel();
    m_movies.clear();
    for (const auto &value : directory) {
        QJsonObject obj = value.toObject();
        Movie m;
        m.title = obj["title"].toString();
        if (m.title.isEmpty()) m.title = obj["tag"].toString(); // Fallback for filters
        
        m.ratingKey = obj["ratingKey"].toString();
        if (m.ratingKey.isEmpty()) m.ratingKey = obj["key"].toString();
        if (m.ratingKey.isEmpty()) m.ratingKey = obj["fastKey"].toString(); // Fallback for filters
        
        m.type = obj["type"].toString();
        
        m.viewOffset = obj["viewOffset"].toVariant().toLongLong();
        m.duration = obj["duration"].toVariant().toLongLong();
        
        m.leafCount = obj["leafCount"].toInt();
        m.viewedLeafCount = obj["viewedLeafCount"].toInt();
        m.serverUrl = reqServerUrl;
        m.serverToken = reqToken;
        
        if (m.type == "show" || m.type == "season") {
            m.isWatched = (m.leafCount > 0 && m.viewedLeafCount == m.leafCount);
        } else {
            m.isWatched = obj.contains("viewCount") && obj["viewCount"].toInt() > 0;
        }
        
        m.parentTitle = obj["parentTitle"].toString();
        m.grandparentTitle = obj["grandparentTitle"].toString();
        m.parentIndex = obj["parentIndex"].toInt();
        m.index = obj["index"].toInt();
        m.childCount = obj["childCount"].toInt();
        m.isSmart = obj["smart"].toString() == "1" || obj["smart"].toBool() == true;
        m.content = obj["content"].toString();
        m.year = obj["year"].toInt();
        m.guid = obj["guid"].toString();
        
        // Build absolute thumb URL and attach token only for same-origin Plex resources
        QString thumb = obj["thumb"].toString();
        if (thumb.isEmpty() && obj.contains("composite")) {
            thumb = obj["composite"].toString();
        }
        m.thumbUrl = appendPlexTokenIfSameOrigin(thumb, reqServerUrl, reqToken);

        // Parse Media URL
        if (obj.contains("Media")) {
            QJsonArray media = obj["Media"].toArray();
            if (!media.isEmpty()) {
                QJsonObject mediaObj = media.first().toObject();
                if (mediaObj.contains("Part")) {
                    QJsonArray parts = mediaObj["Part"].toArray();
                    if (!parts.isEmpty()) {
                        QJsonObject partObj = parts.first().toObject();
                        if (partObj.contains("file")) {
                            m.filePath = partObj["file"].toString();
                        }
                        if (partObj.contains("key")) {
                            QString keyStr = partObj["key"].toString();
                            m.mediaUrl = appendPlexTokenIfSameOrigin(keyStr, reqServerUrl, reqToken);
                        } else if (partObj.contains("file")) {
                            m.mediaUrl = partObj["file"].toString();
                        }
                    }
                }
            }
        }

        m_movies.append(m);
    }
    endResetModel();
    emit endpointLoaded(true);

    reply->deleteLater();
}

void PlexModel::loadMockData(const QStringList &mockPaths, const QString &type, qint64 mockViewOffset, qint64 mockDuration, bool mockIsWatched) {
    beginResetModel();
    m_movies.clear();
    int i = 1;
    for (const QString &path : mockPaths) {
        Movie movie;
        movie.title = QString("Mock %1 %2").arg(type).arg(i);
        movie.thumbUrl = "";
        movie.mediaUrl = path;
        movie.ratingKey = QString::number(i);
        movie.serverUrl = "http://127.0.0.1:32400";
        movie.type = type;
        movie.viewOffset = mockViewOffset;
        movie.duration = mockDuration;
        movie.isWatched = mockIsWatched;
        m_movies.append(movie);
        i++;
    }
    endResetModel();
    if (!m_movies.isEmpty()) emit moviesLoaded(m_movies.first().mediaUrl, m_movies.first().title);
}


void PlexModel::updateSmartCollection(const QString &serverUrl, const QString &token, const QString &collectionId, const QString &sectionId, const QString &queryString) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || collectionId.isEmpty() || collectionId == QLatin1String(".") || collectionId == QLatin1String("..") || sectionId.isEmpty() || sectionId == QLatin1String(".") || sectionId == QLatin1String("..")) {
        QMetaObject::invokeMethod(this, [this]() {
            emit requestFailed(QStringLiteral("updateSmartCollection"), 0, QStringLiteral("Invalid server URL, collection ID, or section ID"));
        }, Qt::QueuedConnection);
        return;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "updateSmartCollection",
        [this, sessionGen, effectiveUrl, effectiveToken, collectionId, sectionId, queryString](const QString &machineId) {
            const QString encodedSectionId = QString::fromUtf8(QUrl::toPercentEncoding(sectionId));
            QString contentUri = "server://" + machineId + "/com.plexapp.plugins.library/library/sections/" + encodedSectionId + "/all?" + queryString;
            QString encodedUri = QUrl::toPercentEncoding(contentUri, "");
            QString encodedCollectionId = QString::fromUtf8(QUrl::toPercentEncoding(collectionId));
            QUrl putUrl(effectiveUrl + "/library/collections/" + encodedCollectionId + "?uri=" + encodedUri);
            QNetworkReply *putReply = m_networkManager->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
            attachReplyHandlers(putReply);
            connect(putReply, &QNetworkReply::finished, this, [this, sessionGen, putReply]() {
                if (sessionGen != m_sessionGen) {
                    putReply->deleteLater();
                    return;
                }
                const int httpStatus = putReply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
                if (putReply->error() != QNetworkReply::NoError || !statusOk) {
                    const QString errMsg = putReply->error() != QNetworkReply::NoError ? putReply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
                    qDebug() << "[PlexModel] updateSmartCollection PUT failed:" << httpStatus << errMsg;
                    emit requestFailed(QStringLiteral("updateSmartCollection"), httpStatus, errMsg);
                } else {
                    qDebug() << "[PlexModel] updateSmartCollection PUT succeeded.";
                    emit smartCollectionUpdated();
                }
                putReply->deleteLater();
            });
        },
        [this](const QString &err) {
            qWarning() << "[PlexModel] updateSmartCollection failed to resolve machineIdentifier:" << err;
            emit requestFailed(QStringLiteral("updateSmartCollection"), 0, err);
        });
}
quint64 PlexModel::createAudioPlaylist(const QString &serverUrl, const QString &token, const QString &title, const QString &keysStr) {
    const quint64 requestId = ++m_nextPlaylistMutationId;
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || title.isEmpty() || keysStr.isEmpty()) {
        emitQueuedPlaylistError(requestId, QStringLiteral("Missing server URL, token, title, or track keys"));
        return requestId;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "createAudioPlaylist",
        [this, sessionGen, requestId, effectiveUrl, effectiveToken, title, keysStr](const QString &machineId) {
            const QString uri = QStringLiteral("server://%1/com.plexapp.plugins.library/library/metadata/%2").arg(machineId, keysStr);
            const QString encodedTitle = QString::fromUtf8(QUrl::toPercentEncoding(title, ""));
            const QString encodedUri = QString::fromUtf8(QUrl::toPercentEncoding(uri, ""));
            QUrl postUrl(effectiveUrl + QStringLiteral("/playlists?type=audio&smart=0&title=") + encodedTitle + QStringLiteral("&uri=") + encodedUri);
            QNetworkReply *postReply = m_networkManager->post(buildPlexRequest(postUrl, effectiveToken, true), QByteArray());
            attachReplyHandlers(postReply);
            connect(postReply, &QNetworkReply::finished, this, [this, sessionGen, requestId, postReply]() {
                if (sessionGen != m_sessionGen) {
                    postReply->deleteLater();
                    return;
                }
                emitPlaylistMutationResult(requestId, postReply, "createAudioPlaylist");
            });
        },
        [this, requestId](const QString &err) {
            emit playlistMutated(requestId, false, err);
        });
    return requestId;
}

quint64 PlexModel::replacePlaylistItems(const QString &serverUrl, const QString &token, const QString &playlistId, const QString &keysStr) {
    const quint64 requestId = ++m_nextPlaylistMutationId;
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || playlistId.isEmpty() || playlistId == QLatin1String(".") || playlistId == QLatin1String("..") || keysStr.isEmpty()) {
        emitQueuedPlaylistError(requestId, QStringLiteral("Missing server URL, token, playlistId, or track keys"));
        return requestId;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "replacePlaylistItems",
        [this, sessionGen, requestId, effectiveUrl, effectiveToken, playlistId, keysStr](const QString &machineId) {
            const QString encodedPid = QString::fromUtf8(QUrl::toPercentEncoding(playlistId));
            QUrl delUrl(effectiveUrl + QStringLiteral("/playlists/") + encodedPid + QStringLiteral("/items"));
            QNetworkReply *delReply = m_networkManager->deleteResource(buildPlexRequest(delUrl, effectiveToken));
            attachReplyHandlers(delReply);
            connect(delReply, &QNetworkReply::finished, this, [this, sessionGen, requestId, delReply, effectiveUrl, effectiveToken, encodedPid, machineId, keysStr]() {
                if (sessionGen != m_sessionGen) {
                    delReply->deleteLater();
                    return;
                }
                const int delStatus = delReply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                const bool delOk = (delReply->error() == QNetworkReply::NoError) && (delStatus >= 200 && delStatus < 300);
                if (!delOk) {
                    emitPlaylistMutationResult(requestId, delReply, "replacePlaylistItems DELETE");
                    return;
                }
                delReply->deleteLater();
                const QString uri = QStringLiteral("server://%1/com.plexapp.plugins.library/library/metadata/%2").arg(machineId, keysStr);
                const QString encodedUri = QString::fromUtf8(QUrl::toPercentEncoding(uri, ""));
                QUrl putUrl(effectiveUrl + QStringLiteral("/playlists/") + encodedPid + QStringLiteral("/items?uri=") + encodedUri);
                QNetworkReply *putReply = m_networkManager->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
                attachReplyHandlers(putReply);
                connect(putReply, &QNetworkReply::finished, this, [this, sessionGen, requestId, putReply]() {
                    if (sessionGen != m_sessionGen) {
                        putReply->deleteLater();
                        return;
                    }
                    emitPlaylistMutationResult(requestId, putReply, "replacePlaylistItems PUT", QStringLiteral("Playlist was cleared, but re-adding items failed: "));
                });
            });
        },
        [this, requestId](const QString &err) {
            emit playlistMutated(requestId, false, err);
        });
    return requestId;
}

quint64 PlexModel::appendPlaylistItems(const QString &serverUrl, const QString &token, const QString &playlistId, const QString &keysStr) {
    const quint64 requestId = ++m_nextPlaylistMutationId;
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || playlistId.isEmpty() || playlistId == QLatin1String(".") || playlistId == QLatin1String("..") || keysStr.isEmpty()) {
        emitQueuedPlaylistError(requestId, QStringLiteral("Missing server URL, token, playlistId, or track keys"));
        return requestId;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "appendPlaylistItems",
        [this, sessionGen, requestId, effectiveUrl, effectiveToken, playlistId, keysStr](const QString &machineId) {
            const QString encodedPid = QString::fromUtf8(QUrl::toPercentEncoding(playlistId));
            const QString uri = QStringLiteral("server://%1/com.plexapp.plugins.library/library/metadata/%2").arg(machineId, keysStr);
            const QString encodedUri = QString::fromUtf8(QUrl::toPercentEncoding(uri, ""));
            QUrl putUrl(effectiveUrl + QStringLiteral("/playlists/") + encodedPid + QStringLiteral("/items?uri=") + encodedUri);
            QNetworkReply *putReply = m_networkManager->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
            attachReplyHandlers(putReply);
            connect(putReply, &QNetworkReply::finished, this, [this, sessionGen, requestId, putReply]() {
                if (sessionGen != m_sessionGen) {
                    putReply->deleteLater();
                    return;
                }
                emitPlaylistMutationResult(requestId, putReply, "appendPlaylistItems PUT");
            });
        },
        [this, requestId](const QString &err) {
            emit playlistMutated(requestId, false, err);
        });
    return requestId;
}

quint64 PlexModel::deletePlaylist(const QString &serverUrl, const QString &token, const QString &playlistId) {
    const quint64 requestId = ++m_nextPlaylistMutationId;
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || playlistId.isEmpty() || playlistId == QLatin1String(".") || playlistId == QLatin1String("..")) {
        emitQueuedPlaylistError(requestId, QStringLiteral("Missing server URL, token, or playlistId"));
        return requestId;
    }
    const int sessionGen = m_sessionGen;
    const QString encodedPid = QString::fromUtf8(QUrl::toPercentEncoding(playlistId));
    QUrl delUrl(effectiveUrl + QStringLiteral("/playlists/") + encodedPid);
    QNetworkReply *delReply = m_networkManager->deleteResource(buildPlexRequest(delUrl, effectiveToken));
    attachReplyHandlers(delReply);
    connect(delReply, &QNetworkReply::finished, this, [this, sessionGen, requestId, delReply]() {
        if (sessionGen != m_sessionGen) {
            delReply->deleteLater();
            return;
        }
        emitPlaylistMutationResult(requestId, delReply, "deletePlaylist");
    });
    return requestId;
}

void PlexModel::updateTimeline(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &state, qint64 timeMs, qint64 durationMs) {
    if (serverUrl.isEmpty() || token.isEmpty() || ratingKey.isEmpty()) return;
    QString effectiveUrl = resolveUrl(serverUrl);
    QUrl url(effectiveUrl + "/:/timeline");
    QUrlQuery query;
    query.addQueryItem("ratingKey", ratingKey);
    query.addQueryItem("key", "/library/metadata/" + ratingKey);
    query.addQueryItem("state", state);
    query.addQueryItem("time", QString::number(timeMs));
    query.addQueryItem("duration", QString::number(durationMs));
    query.addQueryItem("X-Plex-Client-Identifier", "flex-player-desktop");
    url.setQuery(query);
    QNetworkReply *reply = m_networkManager->get(buildPlexRequest(url, token));
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, reply, &QNetworkReply::deleteLater);
}

void PlexModel::fetchItemDetails(const QString &serverUrl, const QString &token, const QString &ratingKey) {
    if (serverUrl.isEmpty() || token.isEmpty() || ratingKey.isEmpty()) return;
    const int seq = ++m_detailsSeq;
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString encodedKey = QString::fromUtf8(QUrl::toPercentEncoding(ratingKey));
    const QUrl url(effectiveUrl + QStringLiteral("/library/metadata/") + encodedKey);
    QNetworkReply *reply = m_networkManager->get(buildPlexRequest(url, token));
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, reply, url, seq, serverUrl, token, effectiveUrl]() {
        if (seq != m_detailsSeq) {
            reply->deleteLater();
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        if (reply->error() == QNetworkReply::NoError && statusOk) {
            if (m_serverUrl != serverUrl || m_token != token || m_effectiveServerUrl != effectiveUrl) {
                m_serverUrl = serverUrl;
                m_token = token;
                m_effectiveServerUrl = effectiveUrl;
                emit currentServerUrlChanged();
            }
            emit itemDetailsLoaded(QString::fromUtf8(reply->readAll()));
        } else {
            const QString errMsg = (reply->error() != QNetworkReply::NoError)
                ? reply->errorString()
                : QStringLiteral("HTTP %1").arg(httpStatus);
            qDebug() << "[PlexModel] fetchItemDetails failed for URL:" << url << "Status:" << httpStatus << "Error:" << errMsg;
            emit requestFailed(QStringLiteral("fetchItemDetails"), httpStatus, errMsg);
        }
        reply->deleteLater();
    });
}

void PlexModel::sendMetadataPut(const QUrl &url, const QString &effectiveUrl, const QString &effectiveToken, const QString &ratingKey, const char *actionName, bool isMatch) {
    const int sessionGen = m_sessionGen;
    QNetworkReply *reply = m_networkManager->put(buildPlexRequest(url, effectiveToken), QByteArray());
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply, effectiveUrl, effectiveToken, ratingKey, url, actionName, isMatch]() {
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        bool ok = (reply->error() == QNetworkReply::NoError) && statusOk;
        QString errMsg;
        if (!ok) {
            errMsg = (httpStatus > 0)
                ? QStringLiteral("HTTP %1: %2").arg(httpStatus).arg(reply->errorString())
                : reply->errorString();
            qDebug() << "[PlexModel]" << actionName << "failed for URL:" << url << "Error:" << errMsg;
        }
        if (isMatch) {
            emit itemMatched(effectiveUrl, effectiveToken, ratingKey, ok, errMsg);
        } else {
            emit itemUnmatched(effectiveUrl, effectiveToken, ratingKey, ok, errMsg);
        }
        reply->deleteLater();
    });
}

void PlexModel::unmatchItem(const QString &serverUrl, const QString &token, const QString &ratingKey) {
    QString effectiveUrl = resolveUrl(serverUrl);
    QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || ratingKey.isEmpty()) {
        emit itemUnmatched(effectiveUrl, effectiveToken, ratingKey, false, QStringLiteral("Missing server URL, token, or ratingKey"));
        return;
    }

    QString encodedKey = QString::fromUtf8(QUrl::toPercentEncoding(ratingKey));
    QUrl url(effectiveUrl + "/library/metadata/" + encodedKey + "/unmatch");
    sendMetadataPut(url, effectiveUrl, effectiveToken, ratingKey, "unmatchItem", false);
}

void PlexModel::matchItem(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &guid, const QString &name, const QString &year) {
    QString effectiveUrl = resolveUrl(serverUrl);
    QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || ratingKey.isEmpty() || guid.isEmpty()) {
        emit itemMatched(effectiveUrl, effectiveToken, ratingKey, false, QStringLiteral("Missing server URL, token, ratingKey, or guid"));
        return;
    }

    QString encodedKey = QString::fromUtf8(QUrl::toPercentEncoding(ratingKey));
    QUrl url(effectiveUrl + "/library/metadata/" + encodedKey + "/match");
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("guid"), guid);
    if (!name.isEmpty()) {
        query.addQueryItem(QStringLiteral("name"), name);
    }
    if (!year.isEmpty()) {
        query.addQueryItem(QStringLiteral("year"), year);
    }
    url.setQuery(query);
    sendMetadataPut(url, effectiveUrl, effectiveToken, ratingKey, "matchItem", true);
}

void PlexModel::setWatchedState(const QString &serverUrl, const QString &token, const QString &ratingKey, bool watched) {
    QString effectiveUrl = resolveUrl(serverUrl);
    QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || ratingKey.isEmpty()) {
        emit itemWatchedStateChanged(effectiveUrl, effectiveToken, ratingKey, watched, false, QStringLiteral("Missing server URL, token, or ratingKey"));
        return;
    }

    QUrl url(effectiveUrl + (watched ? QStringLiteral("/:/scrobble") : QStringLiteral("/:/unscrobble")));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("identifier"), QStringLiteral("com.plexapp.plugins.library"));
    query.addQueryItem(QStringLiteral("key"), ratingKey);
    url.setQuery(query);

    const int sessionGen = m_sessionGen;
    QNetworkReply *reply = m_networkManager->get(buildPlexRequest(url, effectiveToken));
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply, effectiveUrl, effectiveToken, ratingKey, watched, url]() {
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        bool ok = (reply->error() == QNetworkReply::NoError) && statusOk;
        QString errMsg;
        if (!ok) {
            errMsg = formatReplyError(reply);
            qDebug() << "[PlexModel] setWatchedState failed for URL:" << url << "Error:" << errMsg;
        }
        emit itemWatchedStateChanged(effectiveUrl, effectiveToken, ratingKey, watched, ok, errMsg);
        reply->deleteLater();
    });
}

void PlexModel::executeSystemCommand(const QString &command) {
    if (command.isEmpty()) return;
    QString actualCommand = command;
    if (qEnvironmentVariableIsSet("FLATPAK_ID") && !actualCommand.startsWith("flatpak-spawn")) {
        actualCommand = "flatpak-spawn --host " + command;
    }
    QStringList args = QProcess::splitCommand(actualCommand);
    if (args.isEmpty()) return;
    QString prog = args.takeFirst();
    if (!QProcess::startDetached(prog, args)) {
        qWarning() << "[PlexModel] Failed to execute system command:" << prog;
    }
}


