#include "MpvItem.h"

#include <MpvController>
#include <QDir>
#include <QStandardPaths>

MpvObject::MpvObject(QQuickItem *parent)
    : MpvAbstractItem(parent)
    , m_loadGate(std::make_shared<LoadGate>())
{
    m_loadGate->owner = this;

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
    const bool isTestMode = (!testModeVal.isEmpty() && testModeVal != QStringLiteral("0"));
    if (isTestMode) {
        setProperty("vo", "null");
        setProperty("ao", "null");
    } else {
        setProperty("vo", "libmpv");
    }
    setProperty("target-colorspace-hint", "yes");
    setProperty("hwdec", "auto-safe");

    const QString configBase = isTestMode
        ? QStandardPaths::writableLocation(QStandardPaths::TempLocation) + QStringLiteral("/flex-player-test/mpv")
        : QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/flex-player/mpv");
    QDir().mkpath(configBase);
    setProperty("config", "yes");
    setProperty("config-dir", configBase);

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
        if (prop == QLatin1String("duration")) {
            m_duration = val.toDouble();
            emit durationChanged();
        } else if (prop == QLatin1String("time-pos")) {
            m_position = val.toDouble();
            emit positionChanged();
        } else if (prop == QLatin1String("pause")) {
            m_paused = val.toBool();
            emit pausedChanged();
            updateBuffering();
        } else if (prop == QLatin1String("aid")) {
            m_aid = val.toString();
            emit aidChanged();
        } else if (prop == QLatin1String("sid")) {
            m_sid = val.toString();
            emit sidChanged();
        } else if (prop == QLatin1String("volume")) {
            m_volume = val.toDouble();
            emit volumeChanged();
        } else if (prop == QLatin1String("video-out-params")) {
            checkHdr(val.toMap());
        } else if (prop == QLatin1String("core-idle")) {
            m_coreIdle = val.toBool();
            updateBuffering();
        } else if (prop == QLatin1String("idle-active")) {
            const bool idle = val.toBool();
            if (m_idleActive != idle) {
                m_idleActive = idle;
                emit idleActiveChanged();
            }
        }
    });

    const auto gate = m_loadGate;
    // Hold ownerMutex across QMetaObject::invokeMethod so ~MpvObject() on the GUI thread
    // cannot proceed to destroy this object while mpv's worker thread posts a queued event.
    const auto dispatchIfCurrent = [gate](const auto &emitFn) {
        const quint64 gen = gate->workerGen;
        if (gate->workerAwaitingStart || gen != gate->loadGen.load()) {
            return;
        }
        std::lock_guard<std::mutex> lock(gate->ownerMutex);
        if (!gate->owner) {
            return;
        }
        QMetaObject::invokeMethod(
            gate->owner,
            [gate, gen, emitFn]() {
                if (gen != gate->loadGen.load()) {
                    return;
                }
                MpvObject *target = nullptr;
                {
                    std::lock_guard<std::mutex> inner(gate->ownerMutex);
                    target = gate->owner;
                }
                if (target) {
                    emitFn(target);
                }
            },
            Qt::QueuedConnection);
    };

    m_controllerConnections[0] = connect(
        mpvController(), &MpvController::fileStarted, mpvController(),
        [gate]() {
            gate->workerAwaitingStart = false;
        },
        Qt::DirectConnection);
    m_controllerConnections[1] = connect(
        mpvController(), &MpvController::fileLoaded, mpvController(),
        [dispatchIfCurrent]() {
            dispatchIfCurrent([](MpvObject *target) { emit target->fileLoaded(); });
        },
        Qt::DirectConnection);
    m_controllerConnections[2] = connect(
        mpvController(), &MpvController::endFile, mpvController(),
        [dispatchIfCurrent](const QString &reason) {
            dispatchIfCurrent([reason](MpvObject *target) { emit target->endFile(reason); });
        },
        Qt::DirectConnection);
    m_controllerConnections[3] = connect(
        mpvController(), &MpvController::videoReconfig, mpvController(),
        [dispatchIfCurrent]() {
            dispatchIfCurrent([](MpvObject *target) { emit target->videoReconfig(); });
        },
        Qt::DirectConnection);
}

MpvObject::~MpvObject()
{
    {
        std::lock_guard<std::mutex> lock(m_loadGate->ownerMutex);
        m_loadGate->owner = nullptr;
    }
    for (const auto &conn : m_controllerConnections) {
        disconnect(conn);
    }
}

void MpvObject::setPosition(double value)
{
    setProperty(QStringLiteral("time-pos"), value);
}

void MpvObject::setPaused(bool value)
{
    setProperty(QStringLiteral("pause"), value);
}

void MpvObject::setAid(const QString &value)
{
    setProperty(QStringLiteral("aid"), value);
}

void MpvObject::setSid(const QString &value)
{
    setProperty(QStringLiteral("sid"), value);
}

void MpvObject::setVideoIsHdr(bool value)
{
    if (m_videoIsHdr == value) return;
    m_videoIsHdr = value;
    emit videoIsHdrChanged();
}

void MpvObject::setBuffering(bool value)
{
    if (m_buffering == value) return;
    m_buffering = value;
    emit bufferingChanged();
}

void MpvObject::setVolume(double value)
{
    if (m_volume == value) return;
    m_volume = value;
    emit volumeChanged();
    setProperty(QStringLiteral("volume"), value);
}

void MpvObject::command(const QVariantList &params)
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
    if (cmd == QStringLiteral("loadfile") || cmd == QStringLiteral("stop")) {
        const quint64 gen = ++gate->loadGen;
        QMetaObject::invokeMethod(mpvController(), [gate, gen]() {
            gate->workerGen = gen;
            gate->workerAwaitingStart = true;
        }, Qt::QueuedConnection);
        MpvAbstractItem::command(strParams);
    } else {
        MpvAbstractItem::command(strParams);
    }
}

void MpvObject::updateBuffering()
{
    const bool isBuffering = m_coreIdle && !m_paused;
    setBuffering(isBuffering);
}

void MpvObject::checkHdr(const QVariantMap &params)
{
    const QString primaries = params.value(QStringLiteral("primaries")).toString();
    const QString gamma = params.value(QStringLiteral("gamma")).toString();
    const bool isHdr = (primaries == QLatin1String("bt.2020") || gamma == QLatin1String("pq") || gamma == QLatin1String("hlg"));
    setVideoIsHdr(isHdr);
}
