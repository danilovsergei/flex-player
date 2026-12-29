#include "PlexNetwork.h"

#include <QCoreApplication>
#include <QPointer>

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

QNetworkRequest buildPlexRequest(const QUrl &url,
                                 const QString &token,
                                 bool isFormPost) {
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

QString formatReplyError(const QNetworkReply *reply) {
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    return (httpStatus > 0)
        ? QStringLiteral("HTTP %1: %2").arg(httpStatus).arg(reply->errorString())
        : reply->errorString();
}
