#pragma once
#include <QByteArray>
#include <QList>
#include <QObject>
#include <QNetworkReply>
#include <QPointer>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqml.h>

class PlexAuth : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString pinCode READ pinCode NOTIFY pinCodeChanged)
    Q_PROPERTY(bool isPolling READ isPolling NOTIFY isPollingChanged)
    Q_PROPERTY(QString clientId READ clientId CONSTANT)
    Q_PROPERTY(QString apiBaseUrl READ apiBaseUrl WRITE setApiBaseUrl NOTIFY apiBaseUrlChanged)

public:
    explicit PlexAuth(QObject *parent = nullptr);
    ~PlexAuth() override;

    QString pinCode() const;
    bool isPolling() const;
    QString clientId() const { return m_clientId; }
    QString apiBaseUrl() const { return m_apiBaseUrl; }
    void setApiBaseUrl(const QString &url);

    Q_INVOKABLE void requestPin();
    Q_INVOKABLE void cancelLogin();
    Q_INVOKABLE void setPinCode(const QString &code);
    Q_INVOKABLE void setIsPolling(bool polling);
    Q_INVOKABLE void fetchServers(const QString &token);

    static bool parseServersResponse(const QByteArray &rawData, QVariantList *outServers, QString *outError = nullptr);

signals:
    void pinCodeChanged();
    void isPollingChanged();
    void apiBaseUrlChanged();
    void tokenReceived(const QString &token);
    void serversReceived(const QVariantList &servers);
    void authTokenExpired(const QString &errorMsg);
    void serversFetchError(const QString &errorMsg);
    void authError(const QString &errorMsg);

private slots:
    void onPinRequested();
    void pollPlex();
    void onPollFinished();
    void onServersFetched();

private:
    static constexpr int kMaxPollAttempts = 100; // ~5 minutes at 3s intervals

    QTimer m_pollTimer;
    QString m_pinId;
    QString m_pinCode;
    QString m_clientId;
    QString m_apiBaseUrl;
    bool m_isPolling;
    int m_pollAttempts = 0;
    quint64 m_loginGen = 0;
    quint64 m_fetchServersGen = 0;
    QPointer<QNetworkReply> m_activeServersReply;
    QList<QPointer<QNetworkReply>> m_activeReplies;
    void trackReply(QNetworkReply *reply);
};
