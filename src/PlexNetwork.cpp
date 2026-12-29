#include "PlexNetwork.h"

#include <QCoreApplication>
#include <QDir>
#include <QHash>
#include <QMutex>
#include <QMutexLocker>
#include <QPointer>
#include <QSettings>
#include <QStandardPaths>
#include <QUuid>

QNetworkAccessManager *sharedPlexNetworkManager() {
    static QPointer<QNetworkAccessManager> instance;
    if (!instance) {
        instance = new QNetworkAccessManager(QCoreApplication::instance());
    }
    return instance;
}

QString normalizeServerUrl(const QString &url) {
    QString trimmed = url.trimmed();
    while (trimmed.endsWith(QLatin1Char('/'))) {
        trimmed.chop(1);
    }
    return trimmed;
}

QString plexClientIdentifier() {
    const QString envVal = qEnvironmentVariable("FLEX_PLAYER_TEST_MODE");
    const bool isTest = (!envVal.isEmpty() && envVal != QStringLiteral("0"))
        || QCoreApplication::applicationName() == QStringLiteral("flex-player-test");
    const QString configDir = QStandardPaths::writableLocation(isTest ? QStandardPaths::TempLocation : QStandardPaths::ConfigLocation)
        + (isTest ? QStringLiteral("/flex-player-test") : QStringLiteral("/flex-player"));
    const QString configPath = configDir + QStringLiteral("/config.ini");

    static QMutex cacheMutex;
    static QHash<QString, QString> cachedIds;
    QMutexLocker locker(&cacheMutex);
    const auto it = cachedIds.constFind(configPath);
    if (it != cachedIds.constEnd()) {
        return it.value();
    }

    QDir().mkpath(configDir);
    QSettings settings(configPath, QSettings::IniFormat);
    QString clientId = settings.value(QStringLiteral("Auth/clientId")).toString();
    if (clientId.isEmpty()) {
        clientId = QUuid::createUuid().toString(QUuid::WithoutBraces);
        settings.setValue(QStringLiteral("Auth/clientId"), clientId);
    }
    cachedIds.insert(configPath, clientId);
    return clientId;
}

QNetworkRequest buildPlexRequest(const QUrl &url,
                                 const QString &token,
                                 bool isFormPost) {
    QNetworkRequest request(url);
    if (!token.isEmpty()) {
        request.setRawHeader("X-Plex-Token", token.toUtf8());
    }
    request.setRawHeader("Accept", "application/json");
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setTransferTimeout(15000);
    if (isFormPost) {
        request.setRawHeader("Content-Type", "application/x-www-form-urlencoded");
    }
    return request;
}

QString formatReplyError(const QNetworkReply *reply) {
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    return (httpStatus > 0)
        ? QStringLiteral("HTTP %1: %2").arg(httpStatus).arg(reply->errorString())
        : reply->errorString();
}
