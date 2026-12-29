#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QtQml/QQmlExtensionPlugin>
#include <QSurfaceFormat>
#include "PlexConnectionManager.h"

Q_IMPORT_QML_PLUGIN(flex_plexPlugin)
Q_IMPORT_QML_PLUGIN(flex_mpvPlugin)

int main(int argc, char *argv[])
{
    // The Holy Grail: Set the OpenGL Core Profile so MPV can use zero-copy VAAPI on Wayland!
    QSurfaceFormat format;
    format.setVersion(4, 6);
    format.setProfile(QSurfaceFormat::CoreProfile);
    QSurfaceFormat::setDefaultFormat(format);

    QGuiApplication app(argc, argv);
    app.setDesktopFileName("io.github.danilovsergei.flex-player");
    app.setWindowIcon(QIcon(":/qt/qml/flex_player/assets/flex_icon.svg"));

    // libmpv requires LC_NUMERIC to be "C". 
    // Must be called AFTER QGuiApplication, as Qt resets it.
    std::setlocale(LC_NUMERIC, "C");

    QQmlApplicationEngine engine;
    engine.setNetworkAccessManagerFactory(new PlexNetworkAccessManagerFactory());

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
        
    engine.loadFromModule("flex_player", "Main");

    return app.exec();
}

