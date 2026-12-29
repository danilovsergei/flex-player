#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QPointer>
#include <QList>
#include <QSslError>
#include <QTimer>
#include <QtQml/qqml.h>
#include <QMap>
#include <QHash>
#include <QVariantList>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QJSValue>
#include <QQmlNetworkAccessManagerFactory>

class PlexServerNode : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("Cannot create PlexServerNode in QML")

    Q_PROPERTY(QString name READ name NOTIFY nameChanged)
    Q_PROPERTY(QString activeUrl READ activeUrl NOTIFY activeUrlChanged)
    Q_PROPERTY(QString token READ token NOTIFY tokenChanged)
    Q_PROPERTY(bool isOnline READ isOnline NOTIFY isOnlineChanged)
    Q_PROPERTY(bool isResolving READ isResolving NOTIFY isResolvingChanged)

public:
    explicit PlexServerNode(const QString &name, QNetworkAccessManager *manager, QObject *parent = nullptr);

    QString name() const { return m_name; }
    QString activeUrl() const { return m_activeUrl; }
    QString token() const { return m_token; }
    bool isOnline() const { return m_isOnline; }
    bool isResolving() const { return m_isResolving; }

    void setToken(const QString &token);
    void setHeartbeatPolicy(int intervalMs, bool pingWhenOnline);
    void startProbe(const QVariantList &connections);
    void reportFailure(const QString &url);
    void stop();
    void reset();
    Q_INVOKABLE void forceProbe();

    void setIsTestMode(bool test);
    void setMockResponses(const QMap<QString, bool> &mocks) { m_mockResponses = mocks; }

signals:
    void nameChanged();
    void activeUrlChanged();
    void tokenChanged();
    void isOnlineChanged();
    void isResolvingChanged();
    void resolutionFinished(bool success);

private slots:
    void onReplyFinished();
    void onHeartbeat();
    void onRemoteGraceTimeout();

private:
    void checkUrl(const QString &url, bool isLocal, bool isHeartbeat = false);
    void setActiveUrl(const QString &url);
    void setIsResolving(bool resolving);
    void updateHeartbeatTimer();
    void finalizeResolution(const QString &winner);
    void setIsOnline(bool online);

    QString m_name;
    QNetworkAccessManager *m_manager;
    QString m_activeUrl;
    QString m_token;
    bool m_isResolving = false;
    bool m_isOnline = true; // Assume online until probe fails
    bool m_pingWhenOnline = true;

    QTimer m_heartbeatTimer;
    QTimer m_remoteGraceTimer;
    int m_pendingReplies = 0;
    int m_probeGen = 0;

    QString m_pendingRemoteWinner;
    QVariantList m_lastConnections;

    bool m_isTestMode = false;
    QMap<QString, bool> m_mockResponses;
};

class PlexConnectionManager : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString activeUrl READ activeUrl NOTIFY activeUrlChanged)
    Q_PROPERTY(QString token READ token WRITE setToken NOTIFY tokenChanged)
    Q_PROPERTY(bool isResolving READ isResolving NOTIFY isResolvingChanged)
    Q_PROPERTY(bool primaryServerOwned READ primaryServerOwned NOTIFY primaryServerOwnedChanged)

public:
    explicit PlexConnectionManager(QObject *parent = nullptr);
    ~PlexConnectionManager() override;

    QString activeUrl() const;
    QString token() const;
    void setToken(const QString &token);
    bool isResolving() const;
    bool primaryServerOwned() const { return m_primaryServerOwned; }

    Q_INVOKABLE void startExhaustiveProbe(const QVariantList &connections);
    Q_INVOKABLE void reportFailure(const QString &url);

    Q_INVOKABLE void setIsTestMode(bool test);
    Q_INVOKABLE void setMockResponse(const QString &url, bool success);

    Q_INVOKABLE void requestJson(const QString &method, const QString &url, const QString &token, const QJSValue &callback);
    Q_INVOKABLE void fetchJson(const QString &url, const QString &token, const QJSValue &callback);

    Q_INVOKABLE void syncServers(const QString &serverListJson, const QString &globalToken);
    Q_INVOKABLE void clearSession();
    Q_INVOKABLE PlexServerNode* getServer(const QString &name) const;
    Q_INVOKABLE bool isAllowedSslUrl(const QString &url) const;

    static bool shouldIgnoreSslErrorsForUrl(const QUrl &url);
    static QList<QSslError> filterIgnorableSslErrors(const QUrl &url, const QList<QSslError> &errors);
    static void handleSslErrors(QNetworkReply *reply, const QList<QSslError> &errors);

signals:
    void activeUrlChanged();
    void tokenChanged();
    void isResolvingChanged();
    void primaryServerOwnedChanged();
    void resolutionFinished(bool success);
    void serversChanged();

private:
    QNetworkAccessManager m_manager;
    QHash<QString, PlexServerNode*> m_servers;
    PlexServerNode *m_primaryNode = nullptr;

    bool m_isTestMode = false;
    QMap<QString, bool> m_mockResponses;
    quint64 m_sessionGen = 0;
    bool m_primaryServerOwned = true;
    QList<QPointer<QNetworkReply>> m_activeJsonReplies;
};

class PlexNetworkAccessManagerFactory : public QQmlNetworkAccessManagerFactory {
public:
    QNetworkAccessManager *create(QObject *parent) override;
};
