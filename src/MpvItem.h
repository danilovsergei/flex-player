#ifndef MPVITEM_H_
#define MPVITEM_H_

#include <MpvAbstractItem>
#include <MpvController>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickFramebufferObject>
#include <QDir>
#include <QMetaObject>
#include <QPointer>
#include <QStandardPaths>
#include <QDebug>
#include <array>
#include <atomic>
#include <memory>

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
    explicit MpvObject(QQuickItem *parent = nullptr)
        : MpvAbstractItem(parent)
        , m_loadGate(std::make_shared<LoadGate>())
    {
        // Gate verbose libmpv terminal logs behind FLEX_PLAYER_MPV_VERBOSE so release
        // builds do not print tokenized X-Plex-Token media URLs to stdout/journal logs.
        const QString verboseVal = qEnvironmentVariable("FLEX_PLAYER_MPV_VERBOSE");
        if (!verboseVal.isEmpty() && verboseVal != QStringLiteral("0")) {
            setProperty("terminal", "yes");
            setProperty("msg-level", "all=v");
        } else {
            setProperty("terminal", "no");
            setProperty("msg-level", "all=error");
        }
        setProperty("ytdl", "no");
        // Headless CI stabilization: Use "null" video output when testing to avoid
        // initialization failures when no physical GPU or display context is present.
        const QString testModeVal = qEnvironmentVariable("FLEX_PLAYER_TEST_MODE");
        if (!testModeVal.isEmpty() && testModeVal != QStringLiteral("0")) {
            setProperty("vo", "null");
            setProperty("ao", "null");
        } else {
            setProperty("vo", "libmpv");
        }
        setProperty("target-colorspace-hint", "yes");
        setProperty("hwdec", "auto-safe");

        QString configDir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + "/flex-player/mpv";
        QDir().mkpath(configDir);
        setProperty("config", "yes");
        setProperty("config-dir", configDir);

        observeProperty("duration", MPV_FORMAT_DOUBLE);
        observeProperty("time-pos", MPV_FORMAT_DOUBLE);
        observeProperty("pause", MPV_FORMAT_FLAG);
        observeProperty("aid", MPV_FORMAT_STRING);
        observeProperty("sid", MPV_FORMAT_STRING);
        observeProperty("volume", MPV_FORMAT_DOUBLE);
        observeProperty("video-out-params", MPV_FORMAT_NODE);
        observeProperty("core-idle", MPV_FORMAT_FLAG);
        observeProperty("idle-active", MPV_FORMAT_FLAG);
        
        connect(mpvController(), &MpvController::propertyChanged, this, [this](const QString &prop, const QVariant &val) {
            if (prop == "duration") {
                m_duration = val.toDouble();
                emit durationChanged();
            } else if (prop == "time-pos") {
                m_position = val.toDouble();
                emit positionChanged();
            } else if (prop == "pause") {
                m_paused = val.toBool();
                emit pausedChanged();
                updateBuffering();
            } else if (prop == "aid") {
                m_aid = val.toString();
                emit aidChanged();
            } else if (prop == "sid") {
                m_sid = val.toString();
                emit sidChanged();
            } else if (prop == "volume") {
                m_volume = val.toDouble();
                emit volumeChanged();
            } else if (prop == "video-out-params") {
                checkHdr(val.toMap());
            } else if (prop == "core-idle") {
                m_coreIdle = val.toBool();
                updateBuffering();
            } else if (prop == "idle-active") {
                bool idle = val.toBool();
                if (m_idleActive != idle) {
                    m_idleActive = idle;
                    emit idleActiveChanged();
                }
            }
        });
        
        const auto gate = m_loadGate;
        QPointer<MpvObject> self(this);
        m_controllerConnections[0] = connect(
            mpvController(), &MpvController::fileStarted, mpvController(),
            [gate]() {
                gate->workerAwaitingStart = false;
            },
            Qt::DirectConnection);
        m_controllerConnections[1] = connect(
            mpvController(), &MpvController::fileLoaded, mpvController(),
            [gate, self]() {
                const quint64 gen = gate->workerGen;
                if (gate->workerAwaitingStart || gen != gate->loadGen.load()) return;
                QMetaObject::invokeMethod(self, [gate, self, gen]() {
                    if (self && gen == gate->loadGen.load()) emit self->fileLoaded();
                }, Qt::QueuedConnection);
            },
            Qt::DirectConnection);
        m_controllerConnections[2] = connect(
            mpvController(), &MpvController::endFile, mpvController(),
            [gate, self](const QString &reason) {
                const quint64 gen = gate->workerGen;
                if (gate->workerAwaitingStart || gen != gate->loadGen.load()) return;
                QMetaObject::invokeMethod(self, [gate, self, gen, reason]() {
                    if (self && gen == gate->loadGen.load()) emit self->endFile(reason);
                }, Qt::QueuedConnection);
            },
            Qt::DirectConnection);
        m_controllerConnections[3] = connect(
            mpvController(), &MpvController::videoReconfig, mpvController(),
            [gate, self]() {
                const quint64 gen = gate->workerGen;
                if (gate->workerAwaitingStart || gen != gate->loadGen.load()) return;
                QMetaObject::invokeMethod(self, [gate, self, gen]() {
                    if (self && gen == gate->loadGen.load()) emit self->videoReconfig();
                }, Qt::QueuedConnection);
            },
            Qt::DirectConnection);
    }

    ~MpvObject() override
    {
        for (const auto &conn : m_controllerConnections) {
            disconnect(conn);
        }
    }

    double duration() const { return m_duration; }
    double position() const { return m_position; }
    void setPosition(double value) { setProperty("time-pos", value); }

    bool paused() const { return m_paused; }
    void setPaused(bool value) { setProperty("pause", value); }

    QString aid() const { return m_aid; }
    void setAid(const QString& value) { setProperty("aid", value); }

    QString sid() const { return m_sid; }
    void setSid(const QString& value) { setProperty("sid", value); }

    bool videoIsHdr() const { return m_videoIsHdr; }
    void setVideoIsHdr(bool value) {
        if (m_videoIsHdr == value) return;
        m_videoIsHdr = value;
        emit videoIsHdrChanged();
    }

    bool buffering() const { return m_buffering; }
    void setBuffering(bool value) {
        if (m_buffering == value) return;
        m_buffering = value;
        emit bufferingChanged();
    }

    bool idleActive() const { return m_idleActive; }


    double volume() const { return m_volume; }
    void setVolume(double value) { if(m_volume == value) return; m_volume = value; emit volumeChanged(); setProperty("volume", value); }

    Q_INVOKABLE void command(const QVariantList &params)
    {
        QStringList strParams;
        for (const auto &p : params) {
            strParams << p.toString();
        }
        // Dispatch queued onto mpv's worker thread (never directly on the Qt GUI thread)
        // so a wedged core/AO thread cannot freeze the UI while preserving strict ordering
        // with queued setProperty() calls and MpvController command error logging.
        const QString cmd = strParams.isEmpty() ? QString() : strParams.first();
        const auto gate = m_loadGate;
        if (cmd == QStringLiteral("loadfile")) {
            const quint64 gen = ++gate->loadGen;
            QMetaObject::invokeMethod(mpvController(), [gate, gen]() {
                gate->workerGen = gen;
                gate->workerAwaitingStart = true;
            }, Qt::QueuedConnection);
            MpvAbstractItem::command(strParams);
        } else if (cmd == QStringLiteral("stop")) {
            const quint64 gen = ++gate->loadGen;
            MpvAbstractItem::command(strParams);
            QMetaObject::invokeMethod(mpvController(), [gate, gen]() {
                gate->workerGen = gen;
                gate->workerAwaitingStart = true;
            }, Qt::QueuedConnection);
        } else {
            MpvAbstractItem::command(strParams);
        }
    }

    Q_INVOKABLE void setProperty(const QString& name, const QVariant& value)
    {
        MpvAbstractItem::setProperty(name, value);
    }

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
    void updateBuffering() {
        bool isBuffering = m_coreIdle && !m_paused;
        setBuffering(isBuffering);
    }

    void checkHdr(const QVariantMap &params) {
        QString primaries = params.value("primaries").toString();
        QString gamma = params.value("gamma").toString();
        bool isHdr = (primaries == "bt.2020" || gamma == "pq" || gamma == "hlg");
        setVideoIsHdr(isHdr);
    }

    double m_duration = 0.0;
    double m_position = 0.0;
    bool m_paused = false;
    QString m_aid = "auto";
    QString m_sid = "no";
    double m_volume = 100.0;
    bool m_videoIsHdr = false;
    bool m_coreIdle = false;
    bool m_buffering = false;
    bool m_idleActive = true;

    struct LoadGate {
        std::atomic<quint64> loadGen{0};
        quint64 workerGen = 0;
        bool workerAwaitingStart = false;
    };
    std::shared_ptr<LoadGate> m_loadGate;
    std::array<QMetaObject::Connection, 4> m_controllerConnections;
};

#endif

