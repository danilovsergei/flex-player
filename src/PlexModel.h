#pragma once

#include <QAbstractListModel>
#include <QList>
#include <QNetworkReply>
#include <QPointer>
#include <QString>
#include <QStringList>
#include <QtQml/qqml.h>
#include <cstdint>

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

    PlexConnectionManager *connectionManager() const { return m_connectionManager; }
    void setConnectionManager(PlexConnectionManager *cm);

    QString currentServerUrl() const;
    QString currentServerToken() const { return m_token; }

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    Q_INVOKABLE void fetchEndpoint(const QString &serverUrl, const QString &token, const QString &endpoint);
    Q_INVOKABLE void loadMockData(const QStringList &mockPaths, const QString &type = "movie", qint64 mockViewOffset = 0, qint64 mockDuration = 0, bool mockIsWatched = false);
    Q_INVOKABLE QVariantMap get(int index) const;
    Q_INVOKABLE void clear();
    Q_INVOKABLE void resetSession();

signals:
    void moviesLoaded(const QString &firstMediaUrl, const QString &firstTitle);
    void endpointLoaded(bool isLatest);
    void requestFailed(const QString &operation, int statusCode, const QString &errorMessage);
    void connectionManagerChanged();
    void currentServerUrlChanged();

private slots:
    void onReplyFinished(QNetworkReply *reply);
    void onTrackedReplyFinished();

private:
    QString resolveToken(const QString &effectiveUrl, const QString &requestedToken) const;
    void attachReplyHandlers(QNetworkReply *reply);
    void abortActiveReplies();

    QList<Movie> m_movies;
    QString m_serverUrl;
    QString m_effectiveServerUrl;
    QString m_token;
    PlexConnectionManager *m_connectionManager = nullptr;
    QList<QPointer<QNetworkReply>> m_activeReplies;
    int m_fetchSeq = 0;
};
