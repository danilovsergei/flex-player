#include "PlexAuth.h"
#include "PlexJson.h"
#include "PlexNetwork.h"
#include <QNetworkRequest>
#include <QUrlQuery>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QSettings>
#include <QCoreApplication>
#include <QDir>
#include <QStandardPaths>
#include <QDebug>
#include <cmath>
#include <utility>

namespace {
QString normalizeApiBaseUrl(const QString &url) {
    QString normalized = normalizeServerUrl(url);
    if (normalized.isEmpty()) return QString();
    const QUrl parsed(normalized);
    const QString scheme = parsed.scheme().toLower();
    if (!parsed.isValid() || parsed.host().isEmpty() || (scheme != QLatin1String("http") && scheme != QLatin1String("https"))) {
        return QString();
    }
    return normalized;
}
} // namespace

PlexAuth::PlexAuth(QObject *parent) : QObject(parent), m_isPolling(false) {
    const QString envVal = qEnvironmentVariable("FLEX_PLAYER_TEST_MODE");
    const bool isTest = (!envVal.isEmpty() && envVal != QStringLiteral("0"))
        || QCoreApplication::applicationName() == QStringLiteral("flex-player-test");
    const QString configDir = QStandardPaths::writableLocation(isTest ? QStandardPaths::TempLocation : QStandardPaths::ConfigLocation)
        + (isTest ? QStringLiteral("/flex-player-test") : QStringLiteral("/flex-player"));
    QDir().mkpath(configDir);
    QSettings settings(configDir + QStringLiteral("/config.ini"), QSettings::IniFormat);
    m_clientId = settings.value(QStringLiteral("Auth/clientId")).toString();
    if (m_clientId.isEmpty()) {
        m_clientId = QUuid::createUuid().toString(QUuid::WithoutBraces);
        settings.setValue(QStringLiteral("Auth/clientId"), m_clientId);
    }
    connect(&m_pollTimer, &QTimer::timeout, this, &PlexAuth::pollPlex);
    const QString envBase = qEnvironmentVariableIsSet("PLEX_API_BASE_URL")
        ? qEnvironmentVariable("PLEX_API_BASE_URL")
        : QStringLiteral("https://plex.tv");
    m_apiBaseUrl = normalizeApiBaseUrl(envBase);
}

void PlexAuth::setApiBaseUrl(const QString &url) {
    const QString normalized = normalizeApiBaseUrl(url);
    if (m_apiBaseUrl != normalized) {
        m_apiBaseUrl = normalized;
        emit apiBaseUrlChanged();
    }
}

QString PlexAuth::pinCode() const { return m_pinCode; }
bool PlexAuth::isPolling() const { return m_isPolling; }

void PlexAuth::setPinCode(const QString &code) {
    if (m_pinCode != code) {
        m_pinCode = code;
        emit pinCodeChanged();
    }
}

void PlexAuth::setIsPolling(bool polling) {
    if (m_isPolling != polling) {
        m_isPolling = polling;
        emit isPollingChanged();
    }
}

void PlexAuth::requestPin() {
    cancelLogin();
    if (m_apiBaseUrl.isEmpty()) return;
    QUrl url(m_apiBaseUrl + QStringLiteral("/api/v2/pins"));
    QUrlQuery query;
    query.addQueryItem("strong", "true");
    query.addQueryItem("X-Plex-Product", "Flex Player");
    query.addQueryItem("X-Plex-Client-Identifier", m_clientId);
    url.setQuery(query);

    QNetworkRequest request(url);
    request.setRawHeader("Accept", "application/json");
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(15000);

    QNetworkReply *reply = sharedPlexNetworkManager()->post(request, QByteArray());
    reply->setProperty("loginGen", m_loginGen);
    connect(reply, &QNetworkReply::finished, this, &PlexAuth::onPinRequested);
}

void PlexAuth::onPinRequested() {
    QNetworkReply *reply = qobject_cast<QNetworkReply *>(sender());
    if (!reply) return;
    reply->deleteLater();

    if (reply->property("loginGen").toULongLong() != m_loginGen) {
        return;
    }

    if (reply->error() != QNetworkReply::NoError) {
        emit authError("Failed to request PIN: " + reply->errorString());
        return;
    }

    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (httpStatus < 200 || httpStatus >= 300) {
        emit authError(QStringLiteral("Failed to request PIN: HTTP %1").arg(httpStatus));
        return;
    }

    QJsonParseError parseError;
    QJsonDocument doc = parsePlexJson(reply->readAll(), &parseError, QStringLiteral("/api/v2/pins"));
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        emit authError(QStringLiteral("Invalid PIN response from Plex."));
        return;
    }
    QJsonObject obj = doc.object();
    constexpr double kMaxSafeJsonInt = 9007199254740991.0;
    const QJsonValue idVal = obj["id"];
    double idDouble = idVal.isDouble() ? idVal.toDouble() : -1.0;
    const QString code = obj["code"].toString();
    if (!std::isfinite(idDouble) || idDouble <= 0 || idDouble > kMaxSafeJsonInt || idDouble != std::floor(idDouble) || code.isEmpty()) {
        emit authError(QStringLiteral("Invalid PIN response from Plex."));
        return;
    }
    m_pinId = QString::number(static_cast<qlonglong>(idDouble));
    setPinCode(code);
    m_pollAttempts = 0;

    setIsPolling(true);
    m_pollTimer.start(3000);
}

void PlexAuth::pollPlex() {
    if (m_pinId.isEmpty()) return;

    if (++m_pollAttempts > kMaxPollAttempts) {
        cancelLogin();
        emit authError(QStringLiteral("Plex login timed out. Please try again."));
        return;
    }

    if (m_apiBaseUrl.isEmpty()) return;
    QUrl url(m_apiBaseUrl + QStringLiteral("/api/v2/pins/") + m_pinId);
    QUrlQuery query;
    query.addQueryItem("X-Plex-Client-Identifier", m_clientId);
    url.setQuery(query);

    QNetworkRequest request(url);
    request.setRawHeader("Accept", "application/json");
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(15000);

    QNetworkReply *reply = sharedPlexNetworkManager()->get(request);
    reply->setProperty("loginGen", m_loginGen);
    connect(reply, &QNetworkReply::finished, this, &PlexAuth::onPollFinished);
}

void PlexAuth::onPollFinished() {
    QNetworkReply *reply = qobject_cast<QNetworkReply *>(sender());
    if (!reply) return;
    reply->deleteLater();

    if (!m_isPolling || reply->property("loginGen").toULongLong() != m_loginGen) {
        return;
    }

    if (reply->error() != QNetworkReply::NoError) {
        return;
    }

    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (httpStatus < 200 || httpStatus >= 300) {
        return;
    }

    QJsonParseError parseError;
    QJsonDocument doc = parsePlexJson(reply->readAll(), &parseError, QStringLiteral("/api/v2/pins/poll"));
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        qWarning() << "[PlexAuth] Ignoring malformed PIN poll response:" << parseError.errorString();
        return;
    }
    QJsonObject obj = doc.object();

    if (obj.contains("authToken") && !obj["authToken"].isNull() && !obj["authToken"].toString().isEmpty()) {
        ++m_fetchServersGen;
        if (m_activeServersReply) {
            m_activeServersReply->abort();
            m_activeServersReply.clear();
        }
        cancelLogin();
        emit tokenReceived(obj["authToken"].toString());
    }
}

void PlexAuth::fetchServers(const QString &token) {
    const quint64 gen = ++m_fetchServersGen;
    if (m_activeServersReply) {
        m_activeServersReply->abort();
        m_activeServersReply.clear();
    }
    if (token.isEmpty() || m_apiBaseUrl.isEmpty()) return;

    QUrl url(m_apiBaseUrl + QStringLiteral("/api/v2/resources"));
    QUrlQuery query;
    query.addQueryItem("includeHttps", "1");
    url.setQuery(query);

    QNetworkRequest request(url);
    request.setRawHeader("X-Plex-Product", "Flex Player");
    request.setRawHeader("X-Plex-Client-Identifier", m_clientId.toUtf8());
    request.setRawHeader("X-Plex-Token", token.toUtf8());
    request.setRawHeader("Accept", "application/json");
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(15000);

    QNetworkReply *reply = sharedPlexNetworkManager()->get(request);
    reply->setProperty("fetchServersGen", gen);
    m_activeServersReply = reply;
    connect(reply, &QNetworkReply::finished, this, &PlexAuth::onServersFetched);
}

void PlexAuth::onServersFetched() {
    QNetworkReply *reply = qobject_cast<QNetworkReply *>(sender());
    if (!reply) return;
    if (m_activeServersReply == reply) {
        m_activeServersReply.clear();
    }
    reply->deleteLater();

    if (reply->property("fetchServersGen").toULongLong() != m_fetchServersGen) {
        return;
    }

    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (httpStatus == 401 || reply->error() == QNetworkReply::AuthenticationRequiredError) {
        const QString msg = QStringLiteral("Cannot log in to Plex: your session token is expired or invalid. Please sign in again.");
        emit authTokenExpired(msg);
        return;
    }

    if (reply->error() != QNetworkReply::NoError) {
        emit serversFetchError("Failed to fetch servers: " + reply->errorString());
        return;
    }

    if (httpStatus < 200 || httpStatus >= 300) {
        emit serversFetchError(QStringLiteral("Failed to fetch servers: HTTP %1").arg(httpStatus));
        return;
    }

    QVariantList servers;
    QString parseErr;
    if (!parseServersResponse(reply->readAll(), &servers, &parseErr)) {
        emit serversFetchError(parseErr);
        return;
    }

    emit serversReceived(servers);
}

bool PlexAuth::parseServersResponse(const QByteArray &rawData, QVariantList *outServers, QString *outError) {
    QJsonParseError parseError;
    QJsonDocument doc = parsePlexJson(rawData, &parseError, QStringLiteral("/api/v2/resources"));
    if (parseError.error != QJsonParseError::NoError || !doc.isArray()) {
        if (outError) {
            *outError = QStringLiteral("Failed to fetch servers: Invalid response from Plex.");
        }
        return false;
    }
    QJsonArray array = doc.array();
    QVariantList servers;

    for (const auto &value : array) {
        QJsonObject obj = value.toObject();
        if (obj["provides"].toString().contains("server")) {
            QVariantMap server;
            server["name"] = obj["name"].toString();
            server["product"] = obj["product"].toString();
            server["accessToken"] = obj["accessToken"].toString();
            const QJsonValue ownedVal = obj["owned"];
            server["owned"] = ownedVal.isBool() ? ownedVal.toBool()
                : (ownedVal.isDouble() ? ownedVal.toDouble() == 1.0
                   : ownedVal.toString() == QLatin1String("1"));
            server["sourceTitle"] = obj["sourceTitle"].toString();

            QVariantList connections;
            QJsonArray connArray = obj["connections"].toArray();
            for (const auto &connValue : connArray) {
                QJsonObject connObj = connValue.toObject();
                QVariantMap conn;
                conn["address"] = connObj["address"].toString();
                conn["port"] = connObj["port"].toInt();
                conn["local"] = connObj["local"].toBool();
                conn["protocol"] = connObj["protocol"].toString();
                conn["uri"] = connObj["uri"].toString();
                connections.append(conn);
            }
            server["connections"] = connections;
            servers.append(server);
        }
    }

    if (outServers) {
        *outServers = std::move(servers);
    }
    return true;
}

void PlexAuth::cancelLogin() {
    ++m_loginGen;
    m_pollTimer.stop();
    setIsPolling(false);
    setPinCode("");
    m_pinId = "";
    m_pollAttempts = 0;
}
