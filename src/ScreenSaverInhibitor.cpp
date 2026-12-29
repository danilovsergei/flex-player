#include "ScreenSaverInhibitor.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDebug>
#include <QPointer>

ScreenSaverInhibitor::ScreenSaverInhibitor(QObject *parent) : QObject(parent) {}

ScreenSaverInhibitor::~ScreenSaverInhibitor() {
    m_active = false;
    setInhibitionOff();
}

bool ScreenSaverInhibitor::isActive() const {
    return m_active;
}

void ScreenSaverInhibitor::setActive(bool active) {
    if (m_active == active) return;

    m_active = active;
    if (m_active) {
        setInhibitionOn();
    } else {
        setInhibitionOff();
    }
    emit activeChanged();
}

void ScreenSaverInhibitor::setInhibitionOn() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        qWarning() << "ScreenSaver session D-Bus not connected";
        return;
    }

    const quint64 gen = ++m_requestGen;
    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.ScreenSaver"),
        QStringLiteral("/org/freedesktop/ScreenSaver"),
        QStringLiteral("org.freedesktop.ScreenSaver"),
        QStringLiteral("Inhibit"));
    msg << QStringLiteral("Flex Player") << QStringLiteral("Playing media file");

    QDBusPendingCall pending = bus.asyncCall(msg);
    // Parent watcher to the application (not this) so an in-flight Inhibit cookie
    // is still released cleanly if this object is destroyed before D-Bus replies.
    auto *watcher = new QDBusPendingCallWatcher(pending, QCoreApplication::instance());
    QPointer<ScreenSaverInhibitor> self(this);
    connect(watcher, &QDBusPendingCallWatcher::finished, watcher, [self, gen](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        QDBusPendingReply<uint> reply = *w;
        if (!reply.isValid()) {
            qWarning() << "Failed to inhibit ScreenSaver:" << reply.error().message();
            return;
        }
        const unsigned int cookie = reply.value();
        if (!self || !self->m_active || gen != self->m_requestGen) {
            ScreenSaverInhibitor::sendUnInhibit(cookie);
            return;
        }
        self->m_cookie = cookie;
        qDebug() << "ScreenSaver inhibited, cookie:" << self->m_cookie;
    });
}

void ScreenSaverInhibitor::setInhibitionOff() {
    ++m_requestGen;
    if (m_cookie == 0) return;

    const unsigned int cookie = m_cookie;
    m_cookie = 0;
    sendUnInhibit(cookie);
}

void ScreenSaverInhibitor::sendUnInhibit(unsigned int cookie) {
    if (cookie == 0) return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;

    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.ScreenSaver"),
        QStringLiteral("/org/freedesktop/ScreenSaver"),
        QStringLiteral("org.freedesktop.ScreenSaver"),
        QStringLiteral("UnInhibit"));
    msg << cookie;
    bus.asyncCall(msg);
    qDebug() << "ScreenSaver uninhibit requested, cookie:" << cookie;
}

