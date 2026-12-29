#include <QSslError>
#include "PlexConnectionManager.h"
#include "PlexNetwork.h"
#include <QNetworkRequest>
#include <QUrl>
#include <QDebug>
#include <QHostAddress>
#include <QMutex>
#include <QMutexLocker>
#include <QSet>
#include <QVariantMap>

namespace {
QMutex &allowedSslHostsMutex() {
    static QMutex mutex;
    return mutex;
}

QSet<QString> &allowedSslHosts() {
    static QSet<QString> hosts;
    return hosts;
}

constexpr int kMaxAllowedSslHosts = 64;

QString normalizeSslHost(const QString &host) {
    QString normalized = host.trimmed().toLower();
    if (normalized.startsWith(QLatin1Char('[')) && normalized.endsWith(QLatin1Char(']'))) {
        normalized = normalized.mid(1, normalized.size() - 2);
    }
    while (normalized.endsWith(QLatin1Char('.'))) {
        normalized.chop(1);
    }
    return normalized;
}

bool isBlockedPublicSslHost(const QString &host) {
    return host == QLatin1String("plex.tv")
        || host.endsWith(QLatin1String(".plex.tv"))
        || host == QLatin1String("plex.direct")
        || host.endsWith(QLatin1String(".plex.direct"));
}

bool isLocalLanHostname(const QString &host) {
    if (!host.contains(QLatin1Char('.'))) {
        return true;
    }
    static const QStringList kLanSuffixes = {
        QStringLiteral(".lan"),
        QStringLiteral(".home.arpa"),
        QStringLiteral(".home"),
        QStringLiteral(".internal"),
        QStringLiteral(".localdomain"),
        QStringLiteral(".corp"),
        QStringLiteral(".priv"),
    };
    for (const QString &suffix : kLanSuffixes) {
        if (host.endsWith(suffix)) {
            return true;
        }
    }
    return false;
}

bool isImplicitlyAllowedSslHost(const QString &host) {
    if (host == QLatin1String("localhost")
        || host.endsWith(QLatin1String(".local"))) {
        return true;
    }

    QHostAddress addr(host);
    if (!addr.isNull()) {
        if (addr.isLoopback()) return true;
        if (addr.protocol() == QAbstractSocket::IPv4Protocol) {
            if (addr.isInSubnet(QHostAddress(QStringLiteral("10.0.0.0")), 8)
                || addr.isInSubnet(QHostAddress(QStringLiteral("172.16.0.0")), 12)
                || addr.isInSubnet(QHostAddress(QStringLiteral("192.168.0.0")), 16)
                || addr.isInSubnet(QHostAddress(QStringLiteral("169.254.0.0")), 16)) {
                return true;
            }
        } else if (addr.protocol() == QAbstractSocket::IPv6Protocol) {
            if (addr.isInSubnet(QHostAddress(QStringLiteral("fc00::")), 7)
                || addr.isInSubnet(QHostAddress(QStringLiteral("fe80::")), 10)) {
                return true;
            }
        }
    }
    return false;
}
}

bool PlexConnectionManager::shouldIgnoreSslErrorsForUrl(const QUrl &url) {
    if (!url.isValid()) return false;
    const QString host = normalizeSslHost(url.host());
    if (host.isEmpty() || isBlockedPublicSslHost(host)) return false;
    if (isImplicitlyAllowedSslHost(host)) return true;

    QMutexLocker locker(&allowedSslHostsMutex());
    return allowedSslHosts().contains(host);
}

bool PlexConnectionManager::isAllowedSslUrl(const QString &url) const {
    return shouldIgnoreSslErrorsForUrl(QUrl(url));
}

QList<QSslError> PlexConnectionManager::filterIgnorableSslErrors(const QUrl &url, const QList<QSslError> &errors) {
    if (errors.isEmpty() || !shouldIgnoreSslErrorsForUrl(url)) {
        return {};
    }
    QList<QSslError> expectedErrors;
    expectedErrors.reserve(errors.size());
    for (const QSslError &err : errors) {
        switch (err.error()) {
        case QSslError::SelfSignedCertificate:
        case QSslError::SelfSignedCertificateInChain:
        case QSslError::HostNameMismatch:
        case QSslError::UnableToGetLocalIssuerCertificate:
        case QSslError::UnableToVerifyFirstCertificate:
        case QSslError::CertificateUntrusted:
            expectedErrors.append(err);
            break;
        default:
            return {};
        }
    }
    return expectedErrors;
}

void PlexConnectionManager::handleSslErrors(QNetworkReply *reply, const QList<QSslError> &errors) {
    if (!reply) return;
    const QList<QSslError> ignorable = filterIgnorableSslErrors(reply->url(), errors);
    if (!ignorable.isEmpty()) {
        reply->ignoreSslErrors(ignorable);
    }
}

QNetworkAccessManager *PlexNetworkAccessManagerFactory::create(QObject *parent) {
    QNetworkAccessManager *nam = new QNetworkAccessManager(parent);
    QObject::connect(nam, &QNetworkAccessManager::sslErrors,
                     nam, [](QNetworkReply *reply, const QList<QSslError> &errors) {
        PlexConnectionManager::handleSslErrors(reply, errors);
    });
    return nam;
}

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
        setIsOnline(false);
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

void PlexServerNode::reset() {
    stop();
    m_lastConnections.clear();
    setActiveUrl(QString());
    setToken(QString());
    setIsOnline(false);
    m_heartbeatTimer.stop();
}

static QString buildProbeUrl(const QVariantMap &conn) {
    QString addr = conn.value(QLatin1String("address")).toString().trimmed();
    const bool isLocal = conn.value(QLatin1String("local")).toBool();
    const QString rawUri = conn.value(QLatin1String("uri")).toString().trimmed();
    if (!rawUri.isEmpty()) {
        const QUrl uriUrl(rawUri);
        const QString scheme = uriUrl.scheme().toLower();
        const QString host = uriUrl.host().toLower();
        const int uriPort = uriUrl.port(-1);
        const bool validScheme = (scheme == QLatin1String("http") || scheme == QLatin1String("https"));
        const bool validPort = (uriPort == -1 || (uriPort > 0 && uriPort <= 65535));
        if (uriUrl.isValid() && !host.isEmpty() && validScheme && validPort) {
            const bool isPlexDirect = (host == QLatin1String("plex.direct") || host.endsWith(QLatin1String(".plex.direct")));
            if (!isLocal || !isPlexDirect || addr.isEmpty()) {
                return stripTrailingSlashes(uriUrl.toString(QUrl::RemovePath | QUrl::RemoveQuery | QUrl::RemoveFragment | QUrl::RemoveUserInfo));
            }
        }
    }
    const int port = conn.value(QLatin1String("port")).toInt();
    if (addr.isEmpty() || port <= 0 || port > 65535) return QString();
    if (addr.contains(QLatin1Char(':')) && !addr.startsWith(QLatin1Char('['))) {
        addr = QStringLiteral("[%1]").arg(addr);
    }
    QString proto = conn.value(QLatin1String("protocol")).toString().trimmed().toLower();
    if (proto != "http" && proto != "https") {
        proto = QStringLiteral("https");
    }
    return QStringLiteral("%1://%2:%3").arg(proto, addr).arg(port);
}

void PlexServerNode::startProbe(const QVariantList &connections) {
    qDebug() << "[PlexServerNode]" << m_name << "startProbe called. m_isResolving:" << m_isResolving;
    m_lastConnections = connections;
    if (m_isResolving) return;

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
            QString url = buildProbeUrl(conn);
            if (url.isEmpty()) continue;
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
        QString url = buildProbeUrl(conn);
        bool local = conn["local"].toBool();
        if (url.isEmpty()) continue;
        candidates.append({url, local});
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
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(3000);

    QNetworkReply *reply = m_manager->get(request);
    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &errors) {
        PlexConnectionManager::handleSslErrors(reply, errors);
    });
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
    m_primaryNode = new PlexServerNode(QStringLiteral("primary"), sharedPlexNetworkManager(), this);
    m_primaryNode->setHeartbeatPolicy(30000, false);
    connect(m_primaryNode, &PlexServerNode::activeUrlChanged, this, &PlexConnectionManager::activeUrlChanged);
    connect(m_primaryNode, &PlexServerNode::tokenChanged, this, &PlexConnectionManager::tokenChanged);
    connect(m_primaryNode, &PlexServerNode::isResolvingChanged, this, &PlexConnectionManager::isResolvingChanged);
    connect(m_primaryNode, &PlexServerNode::resolutionFinished, this, &PlexConnectionManager::resolutionFinished);
}

PlexConnectionManager::~PlexConnectionManager() {
    ++m_sessionGen;
    QList<QPointer<QNetworkReply>> repliesToAbort;
    repliesToAbort.swap(m_activeJsonReplies);
    for (QNetworkReply *reply : repliesToAbort) {
        if (reply) {
            reply->disconnect(this);
            if (reply->isRunning()) {
                reply->abort();
            }
            reply->deleteLater();
        }
    }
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

    const QString trimmedGlobalToken = globalToken.trimmed();
    QSet<QString> enabledNames;
    QSet<QString> nextAllowedHosts;
    QList<QPair<QPointer<PlexServerNode>, QVariantList>> nodesToProbe;
    bool sawEnabled = false;
    bool firstEnabledOwned = true;
    QJsonArray arr = doc.array();
    for (int i = 0; i < arr.size(); ++i) {
        QJsonObject s = arr[i].toObject();
        QString name = s["name"].toString().trimmed();
        bool enabled = s["enabled"].toBool();

        if (enabled && !name.isEmpty()) {
            enabledNames.insert(name);
            PlexServerNode *node = m_servers.value(name);
            if (!node) {
                node = new PlexServerNode(name, sharedPlexNetworkManager(), this);
                node->setIsTestMode(m_isTestMode);
                node->setMockResponses(m_mockResponses);
                m_servers.insert(name, node);
            }

            const bool hasOwnedField = s.contains(QLatin1String("owned"));
            const bool hasSourceTitle = !s.value(QLatin1String("sourceTitle")).toString().trimmed().isEmpty();
            const QJsonValue ownedVal = s.value(QLatin1String("owned"));
            const bool isOwned = hasOwnedField
                ? (ownedVal.isBool() ? ownedVal.toBool()
                   : (ownedVal.isDouble() ? ownedVal.toDouble() == 1.0
                      : ownedVal.toString() == QLatin1String("1")))
                : !hasSourceTitle;
            if (!sawEnabled) {
                sawEnabled = true;
                firstEnabledOwned = isOwned;
            }
            const QString candidateToken = s[QLatin1String("accessToken")].toString().trimmed();
            const QString stoken = !candidateToken.isEmpty() ? candidateToken : (isOwned ? trimmedGlobalToken : QString());
            node->setToken(stoken);

            QVariantList conns = s["connections"].toArray().toVariantList();
            auto tryAddLocalHost = [&nextAllowedHosts](const QString &rawHost) {
                const QString h = normalizeSslHost(rawHost);
                if (!h.isEmpty()
                    && QHostAddress(h).isNull()
                    && !isBlockedPublicSslHost(h)
                    && !isImplicitlyAllowedSslHost(h)
                    && isLocalLanHostname(h)
                    && nextAllowedHosts.size() < kMaxAllowedSslHosts) {
                    nextAllowedHosts.insert(h);
                }
            };
            for (const QVariant &cv : conns) {
                const QVariantMap cm = cv.toMap();
                if (!cm.value("local").toBool()) continue;
                tryAddLocalHost(cm.value("address").toString());
                tryAddLocalHost(QUrl(cm.value("uri").toString()).host());
            }
            nodesToProbe.append(qMakePair(QPointer<PlexServerNode>(node), conns));
        }
    }
    {
        QMutexLocker locker(&allowedSslHostsMutex());
        allowedSslHosts() = nextAllowedHosts;
    }
    const bool nextPrimaryOwned = sawEnabled ? firstEnabledOwned : true;
    if (m_primaryServerOwned != nextPrimaryOwned) {
        m_primaryServerOwned = nextPrimaryOwned;
        emit primaryServerOwnedChanged();
    }
    for (const auto &entry : nodesToProbe) {
        if (entry.first) {
            entry.first->startProbe(entry.second);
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
    emit serversChanged();
}

PlexServerNode* PlexConnectionManager::getServer(const QString &name) const {
    return m_servers.value(name, nullptr);
}

void PlexConnectionManager::clearSession() {
    ++m_sessionGen;
    if (!m_primaryServerOwned) {
        m_primaryServerOwned = true;
        emit primaryServerOwnedChanged();
    }
    QList<QPointer<QNetworkReply>> repliesToAbort;
    repliesToAbort.swap(m_activeJsonReplies);
    for (QNetworkReply *reply : repliesToAbort) {
        if (reply) {
            reply->disconnect(this);
            if (reply->isRunning()) {
                reply->abort();
            }
            reply->deleteLater();
        }
    }
    {
        QMutexLocker locker(&allowedSslHostsMutex());
        allowedSslHosts().clear();
    }
    QHash<QString, PlexServerNode*> serversToClear;
    serversToClear.swap(m_servers);
    if (m_primaryNode) {
        m_primaryNode->reset();
    }
    for (auto it = serversToClear.begin(); it != serversToClear.end(); ++it) {
        if (it.value()) {
            it.value()->reset();
            it.value()->deleteLater();
        }
    }
    emit serversChanged();
}

namespace {
void invokeJsonCallback(QJSValue &cb, const QString &body, int statusCode, const QString &errorString) {
    if (!cb.isCallable()) {
        return;
    }
    QJSValueList args;
    args << body << statusCode << errorString;
    const QJSValue res = cb.call(args);
    if (res.isError()) {
        qWarning() << "[PlexConnectionManager] requestJson callback error:" << res.toString();
    }
}
}

void PlexConnectionManager::requestJson(const QString &method, const QString &url, const QString &token, const QJSValue &callback) {
    const QString verb = method.trimmed().toUpper();
    const bool validVerb = (verb == QLatin1String("GET")
        || verb == QLatin1String("PUT")
        || verb == QLatin1String("POST")
        || verb == QLatin1String("DELETE"));
    const QUrl qurl(url);
    const QString scheme = qurl.scheme().toLower();
    const bool validUrl = qurl.isValid() && !qurl.host().isEmpty()
        && (scheme == QLatin1String("http") || scheme == QLatin1String("https"));

    if (!validVerb || !validUrl) {
        const QString err = !validVerb
            ? QStringLiteral("Unsupported HTTP method: %1").arg(method)
            : QStringLiteral("Invalid request URL: %1").arg(qurl.toString(QUrl::RemoveQuery | QUrl::RemoveUserInfo));
        const quint64 sessionGen = m_sessionGen;
        QMetaObject::invokeMethod(this, [this, sessionGen, cb = callback, err]() mutable {
            if (sessionGen != m_sessionGen) {
                return;
            }
            invokeJsonCallback(cb, QString(), 0, err);
        }, Qt::QueuedConnection);
        return;
    }

    QNetworkRequest request = buildPlexRequest(qurl, token, verb == QLatin1String("POST"));

    QNetworkReply *reply = nullptr;
    QNetworkAccessManager *nam = sharedPlexNetworkManager();
    if (verb == QLatin1String("GET")) {
        reply = nam->get(request);
    } else if (verb == QLatin1String("PUT")) {
        reply = nam->put(request, QByteArray());
    } else if (verb == QLatin1String("POST")) {
        reply = nam->post(request, QByteArray());
    } else {
        reply = nam->deleteResource(request);
    }

    connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &errors) {
        PlexConnectionManager::handleSslErrors(reply, errors);
    });

    QPointer<QNetworkReply> guardedReply(reply);
    m_activeJsonReplies.append(guardedReply);
    const quint64 sessionGen = m_sessionGen;
    QJSValue cb = callback;
    connect(reply, &QNetworkReply::finished, this, [this, sessionGen, reply, guardedReply, cb, verb]() mutable {
        m_activeJsonReplies.removeAll(guardedReply);
        if (sessionGen != m_sessionGen) {
            reply->deleteLater();
            return;
        }
        const int statusCode = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool statusOk = (statusCode >= 200 && statusCode < 300);
        const bool ok = (reply->error() == QNetworkReply::NoError) && statusOk;
        const QString responseText = ok ? QString::fromUtf8(reply->readAll()) : QString();
        const QString errorString = ok ? QString() : (reply->error() != QNetworkReply::NoError ? reply->errorString() : QStringLiteral("HTTP %1").arg(statusCode));
        if (!ok) {
            qDebug() << "[PlexConnectionManager] requestJson error:" << verb << statusCode << errorString;
        }
        invokeJsonCallback(cb, responseText, statusCode, errorString);
        reply->deleteLater();
    });
}

void PlexConnectionManager::fetchJson(const QString &url, const QString &token, const QJSValue &callback) {
    requestJson(QStringLiteral("GET"), url, token, callback);
}

void PlexConnectionManager::startExhaustiveProbe(const QVariantList &connections) {
    m_primaryNode->startProbe(connections);
}

void PlexConnectionManager::reportFailure(const QString &url) {
    m_primaryNode->reportFailure(url);
}
