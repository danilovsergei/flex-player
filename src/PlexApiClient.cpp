#include "PlexApiClient.h"
#include "PlexJson.h"
#include "PlexNetwork.h"

#include <QDebug>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QNetworkAccessManager>
#include <QSslError>
#include <QUrlQuery>
#include <utility>

PlexApiClient::PlexApiClient(QObject *parent) : QObject(parent) {}

PlexApiClient::~PlexApiClient() {
    abortActiveReplies();
}

void PlexApiClient::setConnectionManager(PlexConnectionManager *cm) {
    if (m_connectionManager == cm) return;
    if (m_connectionManager) {
        disconnect(m_connectionManager, &PlexConnectionManager::activeUrlChanged, this, &PlexApiClient::currentServerUrlChanged);
    }
    m_connectionManager = cm;
    if (m_connectionManager) {
        connect(m_connectionManager, &PlexConnectionManager::activeUrlChanged, this, &PlexApiClient::currentServerUrlChanged);
    }
    emit connectionManagerChanged();
    emit currentServerUrlChanged();
}

QString PlexApiClient::currentServerUrl() const {
    if (!m_serverUrl.isEmpty()) {
        return m_serverUrl;
    }
    if (m_connectionManager && !m_connectionManager->activeUrl().isEmpty()) {
        return m_connectionManager->activeUrl();
    }
    return QString();
}

QString PlexApiClient::resolveUrl(const QString &requestedUrl) const {
    if (!requestedUrl.isEmpty()) return normalizeServerUrl(requestedUrl);
    return normalizeServerUrl(currentServerUrl());
}

QString PlexApiClient::resolveToken(const QString &effectiveUrl, const QString &requestedToken) const {
    if (!requestedToken.isEmpty()) return requestedToken;
    const QString normUrl = normalizeServerUrl(effectiveUrl);
    if (!normUrl.isEmpty() && normUrl == normalizeServerUrl(m_effectiveServerUrl)) return m_token;
    return QString();
}

void PlexApiClient::abortActiveReplies() {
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

void PlexApiClient::resetSession() {
    abortActiveReplies();
    const bool hadServer = (!m_serverUrl.isEmpty() || !m_effectiveServerUrl.isEmpty() || !m_token.isEmpty());
    m_serverUrl.clear();
    m_effectiveServerUrl.clear();
    m_token.clear();
    if (hadServer) {
        emit currentServerUrlChanged();
    }
}

void PlexApiClient::onTrackedReplyFinished() {
    auto *reply = qobject_cast<QNetworkReply *>(sender());
    if (reply) {
        m_activeReplies.removeAll(reply);
    }
}

void PlexApiClient::attachReplyHandlers(QNetworkReply *reply) {
    m_activeReplies.append(QPointer<QNetworkReply>(reply));
    connect(reply, &QNetworkReply::finished, this, &PlexApiClient::onTrackedReplyFinished);
    connect(reply, &QObject::destroyed, this, [this]() {
        m_activeReplies.removeIf([](const QPointer<QNetworkReply> &p) { return p.isNull(); });
    });
    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &errors) {
        PlexConnectionManager::handleSslErrors(reply, errors);
    });
}

void PlexApiClient::emitQueuedPlaylistError(quint64 requestId, const QString &message) {
    QMetaObject::invokeMethod(this, [this, requestId, message]() {
        emit playlistMutated(requestId, false, message);
    }, Qt::QueuedConnection);
}

void PlexApiClient::emitQueuedRequestFailed(const QString &operation, const QString &message) {
    QMetaObject::invokeMethod(this, [this, operation, message]() {
        emit requestFailed(operation, 0, message);
    }, Qt::QueuedConnection);
}

void PlexApiClient::emitPlaylistMutationResult(quint64 requestId, QNetworkReply *reply, const char *actionName, const QString &errorPrefix) {
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
    const bool ok = (reply->error() == QNetworkReply::NoError) && statusOk;
    QString errMsg;
    if (!ok) {
        const QString baseErr = formatReplyError(reply);
        errMsg = errorPrefix.isEmpty() ? baseErr : (errorPrefix + baseErr);
        qDebug() << "[PlexApiClient]" << actionName << "failed:" << errMsg;
    }
    emit playlistMutated(requestId, ok, errMsg);
    reply->deleteLater();
}

void PlexApiClient::withMachineIdentifier(const QString &effectiveUrl,
                                          const QString &effectiveToken,
                                          const char *actionName,
                                          std::function<void(const QString &machineId)> onReady,
                                          std::function<void(const QString &error)> onError) {
    const int sessionGen = m_sessionGen;
    QUrl rootUrl(normalizeServerUrl(effectiveUrl) + QLatin1Char('/'));
    QNetworkReply *rootReply = sharedPlexNetworkManager()->get(buildPlexRequest(rootUrl, effectiveToken));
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
            QJsonObject mc = doc.object()[QStringLiteral("MediaContainer")].toObject();
            QString machineId = mc[QStringLiteral("machineIdentifier")].toString();
            if (!machineId.isEmpty()) {
                onReady(machineId);
            } else {
                errMsg = QStringLiteral("Could not find machineIdentifier");
                qDebug() << "[PlexApiClient]" << actionName << ":" << errMsg;
            }
        } else {
            errMsg = formatReplyError(rootReply);
            qDebug() << "[PlexApiClient]" << actionName << "Root GET failed:" << errMsg;
        }
        if (!errMsg.isEmpty() && onError) {
            onError(errMsg);
        }
        rootReply->deleteLater();
    });
}

void PlexApiClient::sendSimpleMutation(const QByteArray &verb,
                                       const QString &serverUrl,
                                       const QString &token,
                                       const QString &endpoint,
                                       const QString &operationName) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty()) {
        emitQueuedRequestFailed(operationName, QStringLiteral("Missing server URL"));
        return;
    }
    const int sessionGen = m_sessionGen;
    QUrl url(effectiveUrl + endpoint);
    QNetworkAccessManager *nam = sharedPlexNetworkManager();
    QNetworkReply *reply = nullptr;
    if (verb == "PUT") {
        reply = nam->put(buildPlexRequest(url, effectiveToken), QByteArray());
    } else if (verb == "POST") {
        reply = nam->post(buildPlexRequest(url, effectiveToken, true), QByteArray());
    } else {
        reply = nam->deleteResource(buildPlexRequest(url, effectiveToken));
    }
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply, verb, operationName]() {
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool statusOk = (httpStatus >= 200 && httpStatus < 300);
        if (reply->error() != QNetworkReply::NoError || !statusOk) {
            const QString errMsg = reply->error() != QNetworkReply::NoError ? reply->errorString() : QStringLiteral("HTTP %1").arg(httpStatus);
            qDebug() << "[PlexApiClient]" << verb << "Request failed:" << httpStatus << errMsg;
            emit requestFailed(operationName, httpStatus, errMsg);
        } else {
            qDebug() << "[PlexApiClient]" << verb << "Request succeeded.";
        }
        reply->deleteLater();
    });
}

void PlexApiClient::putEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    sendSimpleMutation("PUT", serverUrl, token, endpoint, QStringLiteral("putEndpoint"));
}

void PlexApiClient::postEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    sendSimpleMutation("POST", serverUrl, token, endpoint, QStringLiteral("postEndpoint"));
}

void PlexApiClient::deleteEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint) {
    sendSimpleMutation("DELETE", serverUrl, token, endpoint, QStringLiteral("deleteEndpoint"));
}

void PlexApiClient::addToCollection(const QString &serverUrl, const QString &token, const QString &collectionId, const QString &ids) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || collectionId.isEmpty() || collectionId == QLatin1String(".") || collectionId == QLatin1String("..") || ids.isEmpty()) {
        emitQueuedRequestFailed(QStringLiteral("addToCollection"), QStringLiteral("Invalid server URL, collection ID, or item IDs"));
        return;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "AddToCollection",
        [this, sessionGen, effectiveUrl, effectiveToken, collectionId, ids](const QString &machineId) {
            QString uriStr = QStringLiteral("server://") + machineId + QStringLiteral("/com.plexapp.plugins.library/library/metadata/") + ids;
            QString encodedUri = QString::fromUtf8(QUrl::toPercentEncoding(uriStr, ""));
            QString encodedCollectionId = QString::fromUtf8(QUrl::toPercentEncoding(collectionId));
            QUrl putUrl(effectiveUrl + QStringLiteral("/library/collections/") + encodedCollectionId + QStringLiteral("/items?uri=") + encodedUri);
            QNetworkReply *putReply = sharedPlexNetworkManager()->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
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
                    qDebug() << "[PlexApiClient] AddToCollection PUT failed:" << httpStatus << errMsg;
                    emit requestFailed(QStringLiteral("addToCollection"), httpStatus, errMsg);
                } else {
                    qDebug() << "[PlexApiClient] AddToCollection PUT succeeded.";
                }
                putReply->deleteLater();
            });
        },
        [this](const QString &err) {
            qWarning() << "[PlexApiClient] addToCollection failed to resolve machineIdentifier:" << err;
            emit requestFailed(QStringLiteral("addToCollection"), 0, err);
        });
}

void PlexApiClient::createSmartCollection(const QString &serverUrl, const QString &token, const QString &title, const QString &typeStr, const QString &sectionId, const QString &queryString) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || sectionId.isEmpty() || sectionId == QLatin1String(".") || sectionId == QLatin1String("..")) {
        emitQueuedRequestFailed(QStringLiteral("createSmartCollection"), QStringLiteral("Invalid server URL or section ID"));
        return;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "createSmartCollection",
        [this, sessionGen, effectiveUrl, effectiveToken, title, typeStr, sectionId, queryString](const QString &machineId) {
            const QString encodedSectionId = QString::fromUtf8(QUrl::toPercentEncoding(sectionId));
            const QString encodedType = QString::fromUtf8(QUrl::toPercentEncoding(typeStr));
            QString contentUri = QStringLiteral("server://") + machineId + QStringLiteral("/com.plexapp.plugins.library/library/sections/") + encodedSectionId + QStringLiteral("/all?") + queryString;
            QString encodedUri = QString::fromUtf8(QUrl::toPercentEncoding(contentUri, ""));
            QString encodedTitle = QString::fromUtf8(QUrl::toPercentEncoding(title, ""));
            QUrl postUrl(effectiveUrl + QStringLiteral("/library/collections?type=") + encodedType + QStringLiteral("&title=") + encodedTitle + QStringLiteral("&smart=1&sectionId=") + encodedSectionId + QStringLiteral("&uri=") + encodedUri);
            QNetworkReply *postReply = sharedPlexNetworkManager()->post(buildPlexRequest(postUrl, effectiveToken, true), QByteArray());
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
                    qDebug() << "[PlexApiClient] createSmartCollection POST failed:" << httpStatus << errMsg;
                    emit requestFailed(QStringLiteral("createSmartCollection"), httpStatus, errMsg);
                } else {
                    qDebug() << "[PlexApiClient] createSmartCollection POST succeeded.";
                    emit smartCollectionCreated();
                }
                postReply->deleteLater();
            });
        },
        [this](const QString &err) {
            qWarning() << "[PlexApiClient] createSmartCollection failed to resolve machineIdentifier:" << err;
            emit requestFailed(QStringLiteral("createSmartCollection"), 0, err);
        });
}

void PlexApiClient::updateSmartCollection(const QString &serverUrl, const QString &token, const QString &collectionId, const QString &sectionId, const QString &queryString) {
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || collectionId.isEmpty() || collectionId == QLatin1String(".") || collectionId == QLatin1String("..") || sectionId.isEmpty() || sectionId == QLatin1String(".") || sectionId == QLatin1String("..")) {
        emitQueuedRequestFailed(QStringLiteral("updateSmartCollection"), QStringLiteral("Invalid server URL, collection ID, or section ID"));
        return;
    }
    const int sessionGen = m_sessionGen;
    withMachineIdentifier(effectiveUrl, effectiveToken, "updateSmartCollection",
        [this, sessionGen, effectiveUrl, effectiveToken, collectionId, sectionId, queryString](const QString &machineId) {
            const QString encodedSectionId = QString::fromUtf8(QUrl::toPercentEncoding(sectionId));
            QString contentUri = QStringLiteral("server://") + machineId + QStringLiteral("/com.plexapp.plugins.library/library/sections/") + encodedSectionId + QStringLiteral("/all?") + queryString;
            QString encodedUri = QString::fromUtf8(QUrl::toPercentEncoding(contentUri, ""));
            QString encodedCollectionId = QString::fromUtf8(QUrl::toPercentEncoding(collectionId));
            QUrl putUrl(effectiveUrl + QStringLiteral("/library/collections/") + encodedCollectionId + QStringLiteral("?uri=") + encodedUri);
            QNetworkReply *putReply = sharedPlexNetworkManager()->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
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
                    qDebug() << "[PlexApiClient] updateSmartCollection PUT failed:" << httpStatus << errMsg;
                    emit requestFailed(QStringLiteral("updateSmartCollection"), httpStatus, errMsg);
                } else {
                    qDebug() << "[PlexApiClient] updateSmartCollection PUT succeeded.";
                    emit smartCollectionUpdated();
                }
                putReply->deleteLater();
            });
        },
        [this](const QString &err) {
            qWarning() << "[PlexApiClient] updateSmartCollection failed to resolve machineIdentifier:" << err;
            emit requestFailed(QStringLiteral("updateSmartCollection"), 0, err);
        });
}

quint64 PlexApiClient::createAudioPlaylist(const QString &serverUrl, const QString &token, const QString &title, const QString &keysStr) {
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
            QNetworkReply *postReply = sharedPlexNetworkManager()->post(buildPlexRequest(postUrl, effectiveToken, true), QByteArray());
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

quint64 PlexApiClient::replacePlaylistItems(const QString &serverUrl, const QString &token, const QString &playlistId, const QString &keysStr) {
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
            QNetworkReply *delReply = sharedPlexNetworkManager()->deleteResource(buildPlexRequest(delUrl, effectiveToken));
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
                QNetworkReply *putReply = sharedPlexNetworkManager()->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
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

quint64 PlexApiClient::appendPlaylistItems(const QString &serverUrl, const QString &token, const QString &playlistId, const QString &keysStr) {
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
            QNetworkReply *putReply = sharedPlexNetworkManager()->put(buildPlexRequest(putUrl, effectiveToken), QByteArray());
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

quint64 PlexApiClient::deletePlaylist(const QString &serverUrl, const QString &token, const QString &playlistId) {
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
    QNetworkReply *delReply = sharedPlexNetworkManager()->deleteResource(buildPlexRequest(delUrl, effectiveToken));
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

void PlexApiClient::updateTimeline(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &state, qint64 timeMs, qint64 durationMs) {
    if (serverUrl.isEmpty() || token.isEmpty() || ratingKey.isEmpty()) return;
    QString effectiveUrl = resolveUrl(serverUrl);
    QUrl url(effectiveUrl + QStringLiteral("/:/timeline"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("ratingKey"), ratingKey);
    query.addQueryItem(QStringLiteral("key"), QStringLiteral("/library/metadata/") + ratingKey);
    query.addQueryItem(QStringLiteral("state"), state);
    query.addQueryItem(QStringLiteral("time"), QString::number(timeMs));
    query.addQueryItem(QStringLiteral("duration"), QString::number(durationMs));
    query.addQueryItem(QStringLiteral("X-Plex-Client-Identifier"), QStringLiteral("flex-player-desktop"));
    url.setQuery(query);
    QNetworkReply *reply = sharedPlexNetworkManager()->get(buildPlexRequest(url, token));
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, reply, &QNetworkReply::deleteLater);
}

void PlexApiClient::fetchItemDetails(const QString &serverUrl, const QString &token, const QString &ratingKey) {
    if (serverUrl.isEmpty() || token.isEmpty() || ratingKey.isEmpty()) return;
    const int seq = ++m_detailsSeq;
    const QString effectiveUrl = resolveUrl(serverUrl);
    const QString encodedKey = QString::fromUtf8(QUrl::toPercentEncoding(ratingKey));
    const QUrl url(effectiveUrl + QStringLiteral("/library/metadata/") + encodedKey);
    QNetworkReply *reply = sharedPlexNetworkManager()->get(buildPlexRequest(url, token));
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
            qDebug() << "[PlexApiClient] fetchItemDetails failed for URL:" << url << "Status:" << httpStatus << "Error:" << errMsg;
            emit requestFailed(QStringLiteral("fetchItemDetails"), httpStatus, errMsg);
        }
        reply->deleteLater();
    });
}

void PlexApiClient::sendMetadataPut(const QUrl &url, const QString &effectiveUrl, const QString &effectiveToken, const QString &ratingKey, const char *actionName, bool isMatch) {
    const int sessionGen = m_sessionGen;
    QNetworkReply *reply = sharedPlexNetworkManager()->put(buildPlexRequest(url, effectiveToken), QByteArray());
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
            errMsg = formatReplyError(reply);
            qDebug() << "[PlexApiClient]" << actionName << "failed for URL:" << url << "Error:" << errMsg;
        }
        if (isMatch) {
            emit itemMatched(effectiveUrl, effectiveToken, ratingKey, ok, errMsg);
        } else {
            emit itemUnmatched(effectiveUrl, effectiveToken, ratingKey, ok, errMsg);
        }
        reply->deleteLater();
    });
}

void PlexApiClient::unmatchItem(const QString &serverUrl, const QString &token, const QString &ratingKey) {
    QString effectiveUrl = resolveUrl(serverUrl);
    QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || ratingKey.isEmpty()) {
        emit itemUnmatched(effectiveUrl, effectiveToken, ratingKey, false, QStringLiteral("Missing server URL, token, or ratingKey"));
        return;
    }

    QString encodedKey = QString::fromUtf8(QUrl::toPercentEncoding(ratingKey));
    QUrl url(effectiveUrl + QStringLiteral("/library/metadata/") + encodedKey + QStringLiteral("/unmatch"));
    sendMetadataPut(url, effectiveUrl, effectiveToken, ratingKey, "unmatchItem", false);
}

void PlexApiClient::matchItem(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &guid, const QString &name, const QString &year) {
    QString effectiveUrl = resolveUrl(serverUrl);
    QString effectiveToken = resolveToken(effectiveUrl, token);
    if (effectiveUrl.isEmpty() || effectiveToken.isEmpty() || ratingKey.isEmpty() || guid.isEmpty()) {
        emit itemMatched(effectiveUrl, effectiveToken, ratingKey, false, QStringLiteral("Missing server URL, token, ratingKey, or guid"));
        return;
    }

    QString encodedKey = QString::fromUtf8(QUrl::toPercentEncoding(ratingKey));
    QUrl url(effectiveUrl + QStringLiteral("/library/metadata/") + encodedKey + QStringLiteral("/match"));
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

void PlexApiClient::setWatchedState(const QString &serverUrl, const QString &token, const QString &ratingKey, bool watched) {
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
    QNetworkReply *reply = sharedPlexNetworkManager()->get(buildPlexRequest(url, effectiveToken));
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
            qDebug() << "[PlexApiClient] setWatchedState failed for URL:" << url << "Error:" << errMsg;
        }
        emit itemWatchedStateChanged(effectiveUrl, effectiveToken, ratingKey, watched, ok, errMsg);
        reply->deleteLater();
    });
}
