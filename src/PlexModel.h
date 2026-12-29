#pragma once

#include <QAbstractListModel>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QtQml/qqml.h>
#include <QList>
#include <QString>
#include <QStringList>
#include <cstdint>
#include <functional>
#include "PlexConnectionManager.h"

struct Movie {
    QString title;
    QString thumbUrl;
    QString mediaUrl;
    QString ratingKey;
    QString type;
    qint64 viewOffset = 0; 
    qint64 duration = 0;   
    bool isWatched = false;
    bool isSmart = false;
    QString parentTitle;
    QString grandparentTitle;
    int parentIndex = 0;
    int index = 0;
    int childCount = 0;
    int leafCount = 0;
    int viewedLeafCount = 0;
    QString serverUrl;
    QString serverToken;
    QString content;
    int year = 0;
    QString filePath;
    QString guid;
};

class PlexModel : public QAbstractListModel {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool isFlatpak READ isFlatpak CONSTANT)
    Q_PROPERTY(bool hasFlatpakSpawnPermission READ hasFlatpakSpawnPermission NOTIFY permissionStatusChanged)
    Q_PROPERTY(PlexConnectionManager* connectionManager READ connectionManager WRITE setConnectionManager NOTIFY connectionManagerChanged)
    Q_PROPERTY(QString currentServerUrl READ currentServerUrl NOTIFY currentServerUrlChanged)
    Q_PROPERTY(QString currentServerToken READ currentServerToken NOTIFY currentServerUrlChanged)
public:
    enum MovieRoles : std::uint16_t {
        TitleRole = Qt::UserRole + 1,
        ThumbRole,
        MediaUrlRole,
        RatingKeyRole,
        TypeRole,
        ViewOffsetRole,
        DurationRole,
        IsWatchedRole,
        ParentTitleRole,
        GrandparentTitleRole,
        ParentIndexRole,
        IndexRole,
        ChildCountRole,
        IsSmartRole,
        LeafCountRole,
        ViewedLeafCountRole,
        ServerUrlRole,
        ServerTokenRole,
        ContentRole,
        YearRole,
        FilePathRole,
        GuidRole
    };

    explicit PlexModel(QObject *parent = nullptr);
    ~PlexModel() override;

    bool isFlatpak() const;
    bool hasFlatpakSpawnPermission() const;
    
    PlexConnectionManager* connectionManager() const { return m_connectionManager; }
    void setConnectionManager(PlexConnectionManager *cm);
    
    QString currentServerUrl() const;
    QString currentServerToken() const { return m_token; }

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    Q_INVOKABLE void fetchEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint);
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
    Q_INVOKABLE void loadMockData(const QStringList &mockPaths, const QString &type = "movie", qint64 mockViewOffset = 0, qint64 mockDuration = 0, bool mockIsWatched = false);
    Q_INVOKABLE void fetchItemDetails(const QString &serverUrl, const QString &token, const QString &ratingKey);
    Q_INVOKABLE void unmatchItem(const QString &serverUrl, const QString &token, const QString &ratingKey);
    Q_INVOKABLE void matchItem(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &guid, const QString &name, const QString &year = QString());
    Q_INVOKABLE void setWatchedState(const QString &serverUrl, const QString &token, const QString &ratingKey, bool watched);
    Q_INVOKABLE void updateTimeline(const QString &serverUrl, const QString &token, const QString &ratingKey, const QString &state, qint64 timeMs, qint64 durationMs);
    Q_INVOKABLE void executeSystemCommand(const QString &command);
    Q_INVOKABLE void checkPermissions();
    Q_INVOKABLE QVariantMap get(int index) const;
    Q_INVOKABLE void clear();
    Q_INVOKABLE void resetSession();

signals:
    void moviesLoaded(const QString &firstMediaUrl, const QString &firstTitle);
    void endpointLoaded(bool isLatest);
    void requestFailed(const QString &operation, int statusCode, const QString &errorMessage);
    void itemDetailsLoaded(const QString &jsonString);
    void itemUnmatched(const QString &serverUrl, const QString &token, const QString &ratingKey, bool success, const QString &errorMessage);
    void itemMatched(const QString &serverUrl, const QString &token, const QString &ratingKey, bool success, const QString &errorMessage);
    void itemWatchedStateChanged(const QString &serverUrl, const QString &token, const QString &ratingKey, bool watched, bool success, const QString &errorMessage);
    void permissionStatusChanged();
    void connectionManagerChanged();
    void currentServerUrlChanged();
    void smartCollectionCreated();
    void smartCollectionUpdated();
    void playlistMutated(quint64 requestId, bool success, const QString &errorMessage);

private slots:
    void onReplyFinished(QNetworkReply *reply);
    void onTrackedReplyFinished();

private:
    static QString normalizeServerUrl(const QString &url);
    QString resolveUrl(const QString &requestedUrl) const;
    QString resolveToken(const QString &effectiveUrl, const QString &requestedToken) const;
    QNetworkRequest buildPlexRequest(const QUrl &url, const QString &token, bool isFormPost = false) const;
    void attachReplyHandlers(QNetworkReply *reply);
    void abortActiveReplies();
    void withMachineIdentifier(const QString &effectiveUrl, const QString &effectiveToken, const char *actionName, std::function<void(const QString &machineId)> onReady, std::function<void(const QString &error)> onError = nullptr);
    void emitQueuedPlaylistError(quint64 requestId, const QString &message);
    void emitPlaylistMutationResult(quint64 requestId, QNetworkReply *reply, const char *actionName, const QString &errorPrefix = QString());
    void sendMetadataPut(const QUrl &url, const QString &effectiveUrl, const QString &effectiveToken, const QString &ratingKey, const char *actionName, bool isMatch);

    QList<Movie> m_movies;
    QNetworkAccessManager *m_networkManager;
    QString m_serverUrl;
    QString m_effectiveServerUrl;
    QString m_token;
    PlexConnectionManager *m_connectionManager = nullptr;
    QList<QPointer<QNetworkReply>> m_activeReplies;
    int m_fetchSeq = 0;
    int m_detailsSeq = 0;
    int m_sessionGen = 0;
    quint64 m_nextPlaylistMutationId = 0;
    bool m_hasFlatpakSpawnPermission = true;
};

