#include <QtQuickTest/quicktest.h>
#include <QGuiApplication>
#include <QQmlEngine>
#include <QQmlContext>
#include <QtQml/QQmlExtensionPlugin>
#include <QSslError>
#include <QSurfaceFormat>
#include <clocale>

#include "../src/PlexConnectionManager.h"

Q_IMPORT_QML_PLUGIN(flex_plexPlugin)
Q_IMPORT_QML_PLUGIN(flex_mpvPlugin)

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
    }
};

QUICK_TEST_MAIN_WITH_SETUP(FlexPlayerTest, Setup)

#include "main_test.moc"
