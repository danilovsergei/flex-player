#include <QtQuickTest/quicktest.h>
#include <QGuiApplication>
#include <QQmlEngine>
#include <QQmlContext>
#include <QSslError>
#include <QSurfaceFormat>
#include <clocale>

#include "../src/PlexModel.h"
#include "../src/PlexAuth.h"
#include "../src/ScreenSaverInhibitor.h"
#include "../src/MpvItem.h"
#include "../src/PlexConnectionManager.h"
#include "../src/PlexNotificationListener.h"

class SslPolicyTestBridge : public QObject
{
    Q_OBJECT

public:
    explicit SslPolicyTestBridge(QObject *parent = nullptr) : QObject(parent) {}

    Q_INVOKABLE bool allowsErrors(const QString &url, const QStringList &errorNames) const
    {
        QList<QSslError> errors;
        errors.reserve(errorNames.size());
        for (const QString &name : errorNames) {
            if (name == QLatin1String("selfSigned")) {
                errors.append(QSslError(QSslError::SelfSignedCertificate));
            } else if (name == QLatin1String("hostMismatch")) {
                errors.append(QSslError(QSslError::HostNameMismatch));
            } else if (name == QLatin1String("untrusted")) {
                errors.append(QSslError(QSslError::CertificateUntrusted));
            } else if (name == QLatin1String("expired")) {
                errors.append(QSslError(QSslError::CertificateExpired));
            } else if (name == QLatin1String("revoked")) {
                errors.append(QSslError(QSslError::CertificateRevoked));
            } else {
                errors.append(QSslError(QSslError::UnspecifiedError));
            }
        }
        if (errors.isEmpty()) return false;
        return PlexConnectionManager::filterIgnorableSslErrors(QUrl(url), errors).size() == errors.size();
    }
};

class Setup : public QObject
{
    Q_OBJECT

public:
    Setup() {}

public slots:
    void applicationAvailable()
    {
        QCoreApplication::setApplicationName("flex-player-test");
        QSurfaceFormat format;
        format.setVersion(4, 6);
        format.setProfile(QSurfaceFormat::CoreProfile);
        QSurfaceFormat::setDefaultFormat(format);
        std::setlocale(LC_NUMERIC, "C");
    }

    void qmlEngineAvailable(QQmlEngine *engine)
    {
        engine->setNetworkAccessManagerFactory(new PlexNetworkAccessManagerFactory());
        engine->rootContext()->setContextProperty(QStringLiteral("sslPolicyTestBridge"), new SslPolicyTestBridge(engine));

        qmlRegisterType<MpvObject>("flex.mpv", 1, 0, "MpvObject");
        qmlRegisterUncreatableType<PlexServerNode>("flex.plex", 1, 0, "PlexServerNode", "Cannot create PlexServerNode in QML");
    qmlRegisterType<PlexConnectionManager>("flex.plex", 1, 0, "PlexConnectionManager");
        qmlRegisterType<PlexNotificationListener>("flex.plex", 1, 0, "PlexNotificationListener");
        qmlRegisterType<PlexModel>("flex.plex", 1, 0, "PlexModel");
        qmlRegisterType<PlexAuth>("flex.plex", 1, 0, "PlexAuth");
        qmlRegisterType<ScreenSaverInhibitor>("flex.plex", 1, 0, "ScreenSaverInhibitor");
    }
};

QUICK_TEST_MAIN_WITH_SETUP(FlexPlayerTest, Setup)

#include "main_test.moc"
