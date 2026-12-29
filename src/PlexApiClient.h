#pragma once

#include <QList>
#include <QNetworkReply>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QUrl>
#include <QtQml/qqml.h>
#include <functional>

#include "PlexConnectionManager.h"

class PlexApiClient : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(PlexConnectionManager* connectionManager READ connectionManager WRITE setConnectionManager NOTIFY connectionManagerChanged)
    Q_PROPERTY(QString currentServerUrl READ currentServerUrl NOTIFY currentServerUrlChanged)
    Q_PROPERTY(QString currentServerToken READ currentServerToken NOTIFY currentServerUrlChanged)

public:
    explicit PlexApiClient(QObject *parent = nullptr);
    ~PlexApiClient() override;

    PlexConnectionManager *connectionManager() const { return m_connectionManager; }
    void setConnectionManager(PlexConnectionManager *cm);

    QString currentServerUrl() const;
    QString currentServerToken() const { return m_token; }

    Q_INVOKABLE void putEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint);
    Q_INVOKABLE void postEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint);
    Q_INVOKABLE void deleteEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint);
    Q_INVOKABLE void addToCollection(const QString &serverUrl, const QString &token, const QString &collectionId, const QString &ids);
    Q_INVOKABLE void createSmartCollection(const QString &serverUrl, const QString &token, const QString &title, const QString &typeStr, const QString &sectionId, const QString &queryString);
    Q_INVOKABLE void updateSmartCollection(const QString &serverUrl, const QString &token, const QString &collectionId, const QString &sectionId, const QString &queryString);
    Q_INVOKABLE quint64 createAudioPlaylist(const QString &serverUrl, const QString &token, const QString &title, const QString &keysStr);
    Q_INVOKABLE quint64 replacePlaylistItems(const QString &serverUrl, const QString &token, const QString &playlistId, const QString &keysStr);
    Q_INVOKABLE quint64 appendPlaylistItems(const QString &serverUrl, const QString &token, const QString &playlistId, const QString &keysStr);
    Q_INVOKABLE quint64 deletePlaylist(const QString &serverUrl, const QString &token, const QString &playlistId);
    Q_INVOKABLE void fetchItemDetails(const QString &serverUrl, const QString &token, const QString &ratingKey);
    Q_INVOKABLE void unmatchItem(const QString &serverUrl, const QString &token, const QString &ratingKey);
    Q_INVOKABLE void matchItem(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &guid, const QString &name, const QString &year = QString());
    Q_INVOKABLE void setWatchedState(const QString &serverUrl, const QString &token, const QString &ratingKey, bool watched);
    Q_INVOKABLE void updateTimeline(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &state, qint64 timeMs, qint64 durationMs);
    Q_INVOKABLE void resetSession();

signals:
    void requestFailed(const QString &operation, int statusCode, const QString &errorMessage);
    void itemDetailsLoaded(const QString &jsonString);
    void itemUnmatched(const QString &serverUrl, const QString &token, const QString &ratingKey, bool success, const QString &errorMessage);
    void itemMatched(const QString &serverUrl, const QString &token, const QString &ratingKey, bool success, const QString &errorMessage);
    void itemWatchedStateChanged(const QString &serverUrl, const QString &token, const QString &ratingKey, bool watched, bool success, const QString &errorMessage);
    void connectionManagerChanged();
    void currentServerUrlChanged();
    void smartCollectionCreated();
    void smartCollectionUpdated();
    void playlistMutated(quint64 requestId, bool success, const QString &errorMessage);

private slots:
    void onTrackedReplyFinished();

private:
    QString resolveUrl(const QString &requestedUrl) const;
    QString resolveToken(const QString &effectiveUrl, const QString &requestedToken) const;
    void attachReplyHandlers(QNetworkReply *reply);
    void abortActiveReplies();
    void sendSimpleMutation(const QByteArray &verb, const QString &serverUrl, const QString &token, const QString &endpoint, const QString &operationName);
    void withMachineIdentifier(const QString &effectiveUrl, const QString &effectiveToken, const char *actionName, std::function<void(const QString &machineId)> onReady, std::function<void(const QString &error)> onError = nullptr);
    void emitQueuedPlaylistError(quint64 requestId, const QString &message);
    void emitQueuedRequestFailed(const QString &operation, const QString &message);
    void emitPlaylistMutationResult(quint64 requestId, QNetworkReply *reply, const char *actionName, const QString &errorPrefix = QString());
    void sendMetadataPut(const QUrl &url, const QString &effectiveUrl, const QString &effectiveToken, const QString &ratingKey, const char *actionName, bool isMatch);

    QString m_serverUrl;
    QString m_effectiveServerUrl;
    QString m_token;
    PlexConnectionManager *m_connectionManager = nullptr;
    QList<QPointer<QNetworkReply>> m_activeReplies;
    int m_detailsSeq = 0;
    int m_sessionGen = 0;
    quint64 m_nextPlaylistMutationId = 0;
};
