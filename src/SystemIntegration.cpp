#include "SystemIntegration.h"

#include <QCoreApplication>
#include <QDebug>
#include <QList>
#include <QPointer>
#include <QProcess>
#include <QStringList>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>
#include <QtDBus/QDBusPendingCall>
#include <QtDBus/QDBusPendingCallWatcher>
#include <cstdint>
#include <utility>

namespace {
enum class FlatpakPermState : std::uint8_t { Unknown, Pending, Allowed, Denied };

struct FlatpakPermCache {
    FlatpakPermState state = FlatpakPermState::Unknown;
    QList<QPointer<SystemIntegration>> waiters;
};

FlatpakPermCache &flatpakPermCache() {
    static FlatpakPermCache cache;
    return cache;
}
}

SystemIntegration::SystemIntegration(QObject *parent) : QObject(parent) {
    if (isFlatpak()) {
        const FlatpakPermState state = flatpakPermCache().state;
        m_hasFlatpakSpawnPermission = (state == FlatpakPermState::Allowed);
        if (state == FlatpakPermState::Unknown || state == FlatpakPermState::Pending) {
            checkPermissions();
        }
    }
}

bool SystemIntegration::isFlatpak() const {
    return qEnvironmentVariableIsSet("FLATPAK_ID");
}

bool SystemIntegration::hasFlatpakSpawnPermission() const {
    if (!isFlatpak()) return true;
    return m_hasFlatpakSpawnPermission;
}

void SystemIntegration::checkPermissions() {
    if (!isFlatpak()) {
        if (!m_hasFlatpakSpawnPermission) {
            m_hasFlatpakSpawnPermission = true;
            emit permissionStatusChanged();
        }
        return;
    }

    auto &cache = flatpakPermCache();
    if (cache.state == FlatpakPermState::Allowed || cache.state == FlatpakPermState::Denied) {
        const bool allowed = (cache.state == FlatpakPermState::Allowed);
        if (m_hasFlatpakSpawnPermission != allowed) {
            m_hasFlatpakSpawnPermission = allowed;
            emit permissionStatusChanged();
        }
        return;
    }

    if (!cache.waiters.contains(this)) {
        cache.waiters.append(QPointer<SystemIntegration>(this));
    }
    if (cache.state == FlatpakPermState::Pending) return;

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;

    // Flatpak talk permissions are process-wide; probe once and notify all waiting instances.
    cache.state = FlatpakPermState::Pending;
    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.Flatpak"),
        QStringLiteral("/org/freedesktop/Flatpak"),
        QStringLiteral("org.freedesktop.DBus.Introspectable"),
        QStringLiteral("Introspect"));
    QDBusPendingCall pending = bus.asyncCall(msg);
    auto *watcher = new QDBusPendingCallWatcher(pending, QCoreApplication::instance());
    connect(watcher, &QDBusPendingCallWatcher::finished, watcher, [](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const bool allowed = !w->isError();
        if (allowed) {
            qDebug() << "[PermissionCheck] org.freedesktop.Flatpak allowed: true";
        } else {
            qDebug() << "[PermissionCheck] org.freedesktop.Flatpak allowed: false"
                     << w->error().name() << w->error().message();
        }
        auto &c = flatpakPermCache();
        c.state = allowed ? FlatpakPermState::Allowed : FlatpakPermState::Denied;
        const auto waiters = std::move(c.waiters);
        c.waiters.clear();
        for (const QPointer<SystemIntegration> &target : waiters) {
            if (target && target->m_hasFlatpakSpawnPermission != allowed) {
                target->m_hasFlatpakSpawnPermission = allowed;
                emit target->permissionStatusChanged();
            }
        }
    });
}

void SystemIntegration::executeSystemCommand(const QString &command) {
    if (command.isEmpty()) return;
    QString actualCommand = command;
    if (isFlatpak() && !actualCommand.startsWith(QLatin1String("flatpak-spawn"))) {
        actualCommand = QStringLiteral("flatpak-spawn --host ") + command;
    }
    QStringList args = QProcess::splitCommand(actualCommand);
    if (args.isEmpty()) return;
    QString prog = args.takeFirst();
    if (!QProcess::startDetached(prog, args)) {
        qWarning() << "[SystemIntegration] Failed to execute system command:" << prog;
    }
}
