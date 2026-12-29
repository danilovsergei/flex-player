#pragma once

#include <QObject>
#include <QString>
#include <QtQml/qqml.h>

class SystemIntegration : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool isFlatpak READ isFlatpak CONSTANT)
    Q_PROPERTY(bool hasFlatpakSpawnPermission READ hasFlatpakSpawnPermission NOTIFY permissionStatusChanged)

public:
    explicit SystemIntegration(QObject *parent = nullptr);

    bool isFlatpak() const;
    bool hasFlatpakSpawnPermission() const;

    Q_INVOKABLE void checkPermissions();
    Q_INVOKABLE void executeSystemCommand(const QString &command);

signals:
    void permissionStatusChanged();

private:
    bool m_hasFlatpakSpawnPermission = true;
};
