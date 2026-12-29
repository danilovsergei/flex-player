#pragma once

#include <QByteArray>
#include <QHash>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QtQml/qqml.h>

class PlexNotificationListener : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool connected READ isConnected NOTIFY connectedChanged)
    Q_PROPERTY(int debounceMs READ debounceMs WRITE setDebounceMs NOTIFY debounceMsChanged)
    Q_PROPERTY(int reconnectBaseDelayMs READ reconnectBaseDelayMs WRITE setReconnectBaseDelayMs NOTIFY reconnectBaseDelayMsChanged)

public:
    explicit PlexNotificationListener(QObject *parent = nullptr);
    ~PlexNotificationListener() override;

    bool isConnected() const { return m_connected; }
    int debounceMs() const { return m_debounceMs; }
    void setDebounceMs(int ms);
    int reconnectBaseDelayMs() const { return m_reconnectBaseDelayMs; }
    void setReconnectBaseDelayMs(int ms);

    Q_INVOKABLE void connectToServer(const QString &serverUrl, const QString &token);
    Q_INVOKABLE void disconnectFromServer();
    Q_INVOKABLE void clearPendingRefresh();

signals:
    void connectedChanged();
    void debounceMsChanged();
    void reconnectBaseDelayMsChanged();
    void notificationReceived(const QString &eventType, const QString &payload);
    void libraryRefreshNeeded(const QString &reason);

private:
    void openStream();
    void setConnected(bool connected);
    void clearCurrentFrame();
    void resetFrameState();
    void processBuffer();
    void dispatchEvent(const QString &eventType, const QString &data);
    void handlePlayingNotification(const class QJsonObject &root);
    void handleTimelineNotification(const class QJsonObject &root);
    void scheduleRefresh(const QString &reason);
    void scheduleReconnect();
    void pruneTrackedSessions();

    QNetworkAccessManager m_networkManager;
    QNetworkReply *m_reply = nullptr;
    QTimer m_debounceTimer;
    QTimer m_reconnectTimer;

    QString m_serverUrl;
    QString m_token;
    bool m_connected = false;
    bool m_destroying = false;
    int m_debounceMs = 1500;
    int m_reconnectBaseDelayMs = 2000;
    int m_reconnectAttempts = 0;

    QByteArray m_buffer;
    QString m_currentEvent;
    QStringList m_currentDataLines;
    qsizetype m_currentDataBytes = 0;
    bool m_droppingOversizedFrame = false;
    QString m_pendingReason;

    QHash<QString, QString> m_lastPlayingState;
    QHash<QString, qint64> m_lastPlayingRefreshMs;
};
