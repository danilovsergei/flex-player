#include "PlexModel.h"
#include "PlexJson.h"
#include "PlexNetwork.h"

#include <QDebug>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QNetworkAccessManager>
#include <QSslError>
#include <QUrl>
#include <utility>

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

PlexModel::PlexModel(QObject *parent) : QAbstractListModel(parent) {}

PlexModel::~PlexModel() {
    abortActiveReplies();
}

void PlexModel::abortActiveReplies() {
    ++m_fetchSeq;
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

int PlexModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) return 0;
    return static_cast<int>(m_movies.count());
}

QVariant PlexModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_movies.count())
        return QVariant();

    const Movie &movie = m_movies[index.row()];
    switch (role) {
    case TitleRole: return movie.title;
    case ThumbRole: return movie.thumbUrl;
    case MediaUrlRole: return movie.mediaUrl;
    case RatingKeyRole: return movie.ratingKey;
    case TypeRole: return movie.type;
    case ViewOffsetRole: return QVariant::fromValue(movie.viewOffset);
    case DurationRole: return QVariant::fromValue(movie.duration);
    case IsWatchedRole: return QVariant::fromValue(movie.isWatched);
    case ParentTitleRole: return movie.parentTitle;
    case GrandparentTitleRole: return movie.grandparentTitle;
    case ParentIndexRole: return QVariant::fromValue(movie.parentIndex);
    case IndexRole: return QVariant::fromValue(movie.index);
    case ChildCountRole: return QVariant::fromValue(movie.childCount);
    case IsSmartRole: return QVariant::fromValue(movie.isSmart);
    case LeafCountRole: return QVariant::fromValue(movie.leafCount);
    case ViewedLeafCountRole: return QVariant::fromValue(movie.viewedLeafCount);
    case ServerUrlRole: return movie.serverUrl;
    case ServerTokenRole: return movie.serverToken;
    case ContentRole: return movie.content;
    case YearRole: return QVariant::fromValue(movie.year);
    case FilePathRole: return movie.filePath;
    case GuidRole: return movie.guid;
    default: return QVariant();
    }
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
    QNetworkReply *reply = sharedPlexNetworkManager()->get(buildPlexRequest(url, effectiveToken));
    const int fetchSeq = ++m_fetchSeq;
    reply->setProperty("fetchSeq", fetchSeq);
    reply->setProperty("serverUrl", effectiveUrl);
    reply->setProperty("token", effectiveToken);
    attachReplyHandlers(reply);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() { onReplyFinished(reply); });
}

void PlexModel::setConnectionManager(PlexConnectionManager *cm) {
    if (m_connectionManager == cm) return;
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

QString PlexModel::currentServerUrl() const {
    if (!m_serverUrl.isEmpty()) {
        return m_serverUrl;
    }
    if (m_connectionManager && !m_connectionManager->activeUrl().isEmpty()) {
        return m_connectionManager->activeUrl();
    }
    return QString();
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
        const QNetworkReply::NetworkError err = reply->error();
        const bool isConnectivityError = (err == QNetworkReply::TimeoutError
            || err == QNetworkReply::ConnectionRefusedError
            || err == QNetworkReply::HostNotFoundError
            || err == QNetworkReply::RemoteHostClosedError);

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

    QJsonParseError parseError;
    QJsonDocument jsonDoc = parsePlexJson(reply->readAll(), &parseError, reply->request().url().path());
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
        m.isSmart = obj["smart"].toString() == "1" || obj["smart"].toBool();
        m.content = obj["content"].toString();
        m.year = obj["year"].toInt();
        m.guid = obj["guid"].toString();

        QString thumb = obj["thumb"].toString();
        if (thumb.isEmpty() && obj.contains("composite")) {
            thumb = obj["composite"].toString();
        }
        m.thumbUrl = appendPlexTokenIfSameOrigin(thumb, reqServerUrl, reqToken);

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
                            m.mediaUrl = appendPlexTokenIfSameOrigin(partObj["key"].toString(), reqServerUrl, reqToken);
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
