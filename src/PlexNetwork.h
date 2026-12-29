#pragma once

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QString>
#include <QUrl>

// Returns the process-wide QNetworkAccessManager shared by all Plex clients,
// models, auth, and SSE listeners so TLS/HTTP connection pools are reused.
QNetworkAccessManager *sharedPlexNetworkManager();

QString normalizeServerUrl(const QString &url);

QString plexClientIdentifier();

QNetworkRequest buildPlexRequest(const QUrl &url,
                                 const QString &token = QString(),
                                 bool isFormPost = false);

QString formatReplyError(const QNetworkReply *reply);
