#ifndef MPVITEM_H_
#define MPVITEM_H_

#include <MpvAbstractItem>
#include <QMetaObject>
#include <QString>
#include <QVariant>
#include <QVariantList>
#include <QtQuick/QQuickItem>
#include <array>
#include <atomic>
#include <memory>
#include <mutex>

class MpvObject : public MpvAbstractItem
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(double position READ position WRITE setPosition NOTIFY positionChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(QString aid READ aid WRITE setAid NOTIFY aidChanged)
    Q_PROPERTY(QString sid READ sid WRITE setSid NOTIFY sidChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool videoIsHdr READ videoIsHdr WRITE setVideoIsHdr NOTIFY videoIsHdrChanged)
    Q_PROPERTY(bool buffering READ buffering WRITE setBuffering NOTIFY bufferingChanged)
    Q_PROPERTY(bool idleActive READ idleActive NOTIFY idleActiveChanged)

public:
    explicit MpvObject(QQuickItem *parent = nullptr);
    ~MpvObject() override;

    double duration() const { return m_duration; }
    double position() const { return m_position; }
    void setPosition(double value);

    bool paused() const { return m_paused; }
    void setPaused(bool value);

    QString aid() const { return m_aid; }
    void setAid(const QString &value);

    QString sid() const { return m_sid; }
    void setSid(const QString &value);

    bool videoIsHdr() const { return m_videoIsHdr; }
    void setVideoIsHdr(bool value);

    bool buffering() const { return m_buffering; }
    void setBuffering(bool value);

    bool idleActive() const { return m_idleActive; }

    double volume() const { return m_volume; }
    void setVolume(double value);

    Q_INVOKABLE void command(const QVariantList &params);

signals:
    void durationChanged();
    void positionChanged();
    void pausedChanged();
    void aidChanged();
    void sidChanged();
    void volumeChanged();
    void videoIsHdrChanged();
    void bufferingChanged();
    void idleActiveChanged();
    void fileLoaded();
    void endFile(const QString &reason);
    void videoReconfig();

private:
    void updateBuffering();
    void checkHdr(const QVariantMap &params);

    double m_duration = 0.0;
    double m_position = 0.0;
    bool m_paused = false;
    QString m_aid = QStringLiteral("auto");
    QString m_sid = QStringLiteral("no");
    double m_volume = 100.0;
    bool m_videoIsHdr = false;
    bool m_coreIdle = false;
    bool m_buffering = false;
    bool m_idleActive = true;

    struct LoadGate {
        std::atomic<quint64> loadGen{0};
        quint64 workerGen = 0;
        bool workerAwaitingStart = false;
        std::mutex ownerMutex;
        MpvObject *owner = nullptr;
    };
    std::shared_ptr<LoadGate> m_loadGate;
    std::array<QMetaObject::Connection, 4> m_controllerConnections;
};

#endif
