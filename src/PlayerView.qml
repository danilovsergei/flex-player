import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects
import flex.mpv 1.0
import flex.plex 1.0
import "Theme.js" as Theme
import "PlexDetailsHelper.js" as PlexDetailsHelper
import "PlexUrlHelper.js" as PlexUrlHelper

Item {
    id: playerView
    objectName: "playerView"
    anchors.fill: parent
    visible: false

    property bool fullScreenControlsVisible: true
    property bool isFullScreenMode: false
    
    property string currentRatingKey: ""
    property int currentDuration: 0
    property string currentServerUrl: ""
    property string currentServerToken: ""
    
    property var rootApp: null
    readonly property var _appSettings: rootApp ? rootApp.appSettings : null
    readonly property var _ctrl: rootApp ? rootApp.controller : null
    readonly property var _connMgr: _ctrl ? _ctrl.connectionManager : null
    readonly property bool _authExpired: !!(rootApp && rootApp.authTokenExpired)
    property var mediaStreams: []
    property string currentAudioId: "auto"
    property string currentSubId: "no"
    property alias mpvObject: mpvObject


    property bool hdrWasEnabledByApp: false
    property bool hasPlaybackError: false
    property bool _playbackActive: false
    property bool _isAudioPlayback: false
    readonly property string playbackErrorMessage: playerView._authExpired
        ? "Cannot play video: Plex login failed (your session token is expired or invalid).\nPlease sign in again in Settings → Login Configuration."
        : "Cannot play video.\nThe Plex server could not stream this item. Check your Plex login or server connection."

    signal playbackStopped(int finalTimeMs)
    signal timelineUpdateRequested(string state, int timeMs)
    signal mediaEnded()
    signal openLoginSettingsRequested()

    function exitPlayer() {
        if (playerView.hdrWasEnabledByApp && playerView.rootApp && playerView._appSettings) {
            playerView.rootApp.runHdrCommand(playerView._appSettings.hdrDisableCommand)
            playerView.hdrWasEnabledByApp = false
        }
        videoBlackout.visible = true
        playerView.stopPlayback()
        if (playerView.isFullScreenMode && playerView.rootApp) {
            playerView.rootApp.showNormal()
        }
    }

    function getCurrentAudioName() {
        if (!playerView.mediaStreams) return "Unknown";
        var aid = parseInt(playerView.currentAudioId);
        if (isNaN(aid)) return "Unknown";
        var aIndex = 1;
        for (var i=0; i<playerView.mediaStreams.length; i++) {
            if (playerView.mediaStreams[i].streamType === 2) {
                if (aIndex === aid) {
                    var s = playerView.mediaStreams[i];
                    return s.extendedDisplayTitle || s.displayTitle || s.title || s.language || "Unknown";
                }
                aIndex++;
            }
        }
        return "Unknown";
    }

    function getCurrentSubName() {
        if (playerView.currentSubId === "no") return "None";
        if (!playerView.mediaStreams) return "Unknown";
        var sid = parseInt(playerView.currentSubId);
        if (isNaN(sid)) return "Unknown";
        var sIndex = 1;
        for (var i=0; i<playerView.mediaStreams.length; i++) {
            if (playerView.mediaStreams[i].streamType === 3) {
                if (sIndex === sid) {
                    var s = playerView.mediaStreams[i];
                    var t = s.extendedDisplayTitle || s.displayTitle || s.title || s.language || "Unknown";
                    if (s.forced && t.indexOf("Forced") === -1 && t.indexOf("forced") === -1) {
                        t += " Forced";
                    }
                    return t;
                }
                sIndex++;
            }
        }
        return "Unknown";
    }


    function sanitizeUrlForLog(u) {
        return u ? u.toString().replace(/([?&]X-Plex-Token=)[^&#]*/ig, "$1<redacted>") : "";
    }

    property string currentMediaUrl: ""

    function playMedia(url, offset, ratingKey, duration, audioId, subId, streams) {
        var resolvedUrl = (playerView._ctrl && typeof playerView._ctrl.resolveFreshMediaUrl === "function")
            ? playerView._ctrl.resolveFreshMediaUrl(url)
            : url;
        currentMediaUrl = resolvedUrl;
        currentRatingKey = ratingKey !== undefined ? ratingKey : ""
        currentDuration = duration !== undefined ? duration : 0
        var isHttpUrl = PlexUrlHelper.extractOrigin(resolvedUrl) !== "";
        var ep = isHttpUrl
            ? PlexUrlHelper.extractEndpointFromMediaUrl(resolvedUrl)
            : PlexDetailsHelper.resolveDetailsEndpoint(playerView.rootApp);
        currentServerUrl = ep ? ep.url : ""
        currentServerToken = ep ? ep.token : ""
        playerView.mediaStreams = streams || []
        currentAudioId = audioId !== undefined ? audioId : "auto"
        currentSubId = (subId !== undefined && subId !== "" && subId !== "none") ? subId : "no"


        if (playerView.mediaStreams.length === 0 && currentRatingKey !== "") {
            var requestedKey = currentRatingKey;
            var sessGen = (playerView.rootApp && playerView.rootApp.controller && playerView.rootApp.controller.sessionGen !== undefined)
                ? playerView.rootApp.controller.sessionGen : -1;
            if (ep && playerView._connMgr) {
                var metadataUrl = ep.url + "/library/metadata/" + encodeURIComponent(requestedKey);
                playerView._connMgr.requestJson("GET", metadataUrl, ep.token, function(responseText, statusCode, errorString) {
                    if (sessGen !== -1 && (!playerView.rootApp || !playerView.rootApp.controller || playerView.rootApp.controller.sessionGen !== sessGen)) return;
                    if (playerView.currentRatingKey !== requestedKey) return;
                    if (statusCode === 200 && errorString === "" && responseText !== "") {
                        try {
                            var data = JSON.parse(responseText);
                            if (data && data.MediaContainer && data.MediaContainer.Metadata && data.MediaContainer.Metadata.length > 0) {
                                var meta = data.MediaContainer.Metadata[0];
                                if (meta.Media && meta.Media.length > 0 && meta.Media[0].Part && meta.Media[0].Part.length > 0) {
                                    playerView.mediaStreams = meta.Media[0].Part[0].Stream || [];
                                }
                            }
                        } catch (e) {
                            console.warn("Failed to parse metadata for streams:", e);
                        }
                    }
                });
            }
        }

        revealTimer.stop();
        playerView.hasPlaybackError = false;
        playerView._playbackActive = true;
        playerView._isAudioPlayback = !playerView.visible;
        videoBlackout.visible = true;
        mpvObject.command(["stop"]);
        
        mpvObject.setProperty("aid", currentAudioId)
        mpvObject.setProperty("sid", currentSubId)

        if (offset > 0) {
            mpvObject.setProperty("start", (offset / 1000).toString())
        } else {
            mpvObject.setProperty("start", "0")
        }
        mpvObject.command(["loadfile", resolvedUrl])
        mpvObject.paused = false
    }


    Shortcut {
        sequence: playerView._appSettings ? playerView._appSettings.playPauseHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            mpvObject.paused = !mpvObject.paused;
        }
    }
    
    Shortcut {
        sequence: playerView._appSettings ? playerView._appSettings.volumeUpHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            mpvObject.volume = Math.min(100, mpvObject.volume + 5);
        }
    }
    
    Shortcut {
        sequence: playerView._appSettings ? playerView._appSettings.volumeDownHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            mpvObject.volume = Math.max(0, mpvObject.volume - 5);
        }
    }

    Shortcut {
        sequence: playerView._appSettings ? playerView._appSettings.seekForwardHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            if (playerView._ctrl) playerView._ctrl.throttleSeek(1);
        }
    }
    
    Shortcut {
        sequence: playerView._appSettings ? playerView._appSettings.seekBackwardHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            if (playerView._ctrl) playerView._ctrl.throttleSeek(-1);
        }
    }

    Shortcut {
        objectName: "playerErrorEscapeShortcut"
        sequence: "Escape"
        enabled: playerView.visible && playerView.hasPlaybackError
        onActivated: playerView.exitPlayer()
    }

    Timer {
        id: timelineTimer
        objectName: "timelineTimer"
        interval: 10000
        running: playerView.visible && playerView.currentRatingKey !== "" && !mpvObject.paused && !playerView.hasPlaybackError
        repeat: true
        onTriggered: {
            var timeMs = Math.floor(mpvObject.position * 1000);
            playerView.timelineUpdateRequested("playing", timeMs);
        }
    }

    Timer {
        id: hideControlsTimer
        objectName: "hideControlsTimer"
        interval: 5000
        running: playerView.isFullScreenMode && playerView.visible && !mpvObject.paused && !playerView.hasPlaybackError
        onTriggered: {
            playerView.fullScreenControlsVisible = false
        }
    }

    HoverHandler {
        id: playerHover
    }

    ScreenSaverInhibitor {
        id: screensaverInhibitor
        objectName: "screensaverInhibitor"
        active: playerView.visible && !mpvObject.paused && !playerView.hasPlaybackError
    }

    Connections {
        target: mpvObject
        function onVideoIsHdrChanged() {
            if (mpvObject.videoIsHdr && playerView._appSettings && playerView._appSettings.autoToggleHdr && !playerView.hdrWasEnabledByApp) {
                if (playerView.rootApp) playerView.rootApp.runHdrCommand(playerView._appSettings.hdrEnableCommand)
                playerView.hdrWasEnabledByApp = true
            }
        }
    }

    Timer {
        id: revealTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (playerView.hasPlaybackError || !playerView.visible) return;
            videoBlackout.visible = false;
        }
    }

    MpvObject {
        id: mpvObject
        objectName: "mpvObject"
        anchors.fill: parent
        
        onFileLoaded: {
            playerView.hasPlaybackError = false;
        }
        
        onVideoReconfig: {
            if (playerView.hasPlaybackError || !playerView.visible) return;
            revealTimer.start();
        }
        
        onEndFile: function(reason) {
            if (!playerView._playbackActive && !playerView.visible) {
                return;
            }
            if (reason === "error") {
                console.warn("MPV playback error for URL:", playerView.sanitizeUrlForLog(playerView.currentMediaUrl));
                revealTimer.stop();
                videoBlackout.visible = true;
                playerView.hasPlaybackError = true;
                if (playerView.rootApp && !playerView._authExpired && typeof playerView.rootApp.recheckAuthToken === "function") {
                    playerView.rootApp.recheckAuthToken();
                }
                if (playerView._isAudioPlayback && !playerView.visible && playerView.rootApp && !playerView._authExpired && typeof playerView.rootApp.showActionErrorToast === "function") {
                    playerView.rootApp.showActionErrorToast("Cannot play audio track. Check your Plex login or server connection.");
                }
            } else if (reason === "eof") {
                playerView.mediaEnded();
            }
        }

        onAidChanged: {
            if (mpvObject.aid !== "") {
                playerView.currentAudioId = mpvObject.aid;
            }
        }
        onSidChanged: {
            if (mpvObject.sid !== "") {
                playerView.currentSubId = mpvObject.sid;
            }
        }
        onPausedChanged: {
            if (playerView.currentRatingKey !== "" && playerView.visible && !playerView.hasPlaybackError) {
                var state = paused ? "paused" : "playing";
                var timeMs = Math.floor(mpvObject.position * 1000);
                playerView.timelineUpdateRequested(state, timeMs);
            }
        }
    }


    Rectangle {
        id: videoBlackout
        objectName: "videoBlackout"
        anchors.fill: parent
        color: Theme.bgVideo
        visible: true
    }

    BusyIndicator {
        id: loadingSpinner
        objectName: "loadingSpinner"
        anchors.centerIn: parent
        width: 80
        height: 80
        running: mpvObject.buffering && playerView.visible && !playerView.hasPlaybackError
        visible: running
        
        contentItem: Item {
            implicitWidth: 80
            implicitHeight: 80

            Canvas {
                id: canvas
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    ctx.strokeStyle = Theme.accent;
                    ctx.lineWidth = 6;
                    ctx.beginPath();
                    ctx.arc(40, 40, 30, 0, Math.PI * 1.5);
                    ctx.stroke();
                }
            }

            RotationAnimation {
                target: canvas
                from: 0
                to: 360
                duration: 1000
                running: loadingSpinner.running
                loops: Animation.Infinite
            }
        }
    }

    Rectangle {
        id: playerErrorOverlay
        objectName: "playerErrorOverlay"
        anchors.centerIn: parent
        z: 50
        visible: playerView.hasPlaybackError
        width: Math.min(Math.max(0, parent.width - 80), 560)
        implicitHeight: errorCol.implicitHeight + 48
        radius: 10
        color: Theme.bgSurface
        border.width: 1
        border.color: Theme.danger
        Accessible.role: Accessible.AlertMessage
        Accessible.name: visible ? playerErrorMessage.text : ""

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }

        ColumnLayout {
            id: errorCol
            anchors.fill: parent
            anchors.margins: 24
            spacing: 16

            Text {
                text: "Playback Failed"
                color: Theme.danger
                font.pixelSize: 22
                font.bold: true
                Layout.fillWidth: true
            }

            Text {
                id: playerErrorMessage
                objectName: "playerErrorMessage"
                text: playerView.playbackErrorMessage
                textFormat: Text.PlainText
                color: Theme.textPrimary
                font.pixelSize: 15
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 8
                spacing: 12

                Item { Layout.fillWidth: true }

                FlexButton {
                    id: playerErrorBackButton
                    objectName: "playerErrorBackButton"
                    visible: playerView._authExpired
                    variant: "secondary"
                    text: "Back"
                    minWidth: 110
                    onClicked: playerView.exitPlayer()
                }

                FlexButton {
                    id: playerErrorLoginButton
                    objectName: "playerErrorLoginButton"
                    variant: playerView._authExpired ? "primary" : "secondary"
                    text: "Open Login Settings"
                    minWidth: 180
                    onClicked: {
                        playerView.exitPlayer()
                        playerView.openLoginSettingsRequested()
                    }
                }

                FlexButton {
                    id: playerErrorPrimaryBackButton
                    objectName: "playerErrorPrimaryBackButton"
                    visible: !playerView._authExpired
                    variant: "primary"
                    text: "Back"
                    minWidth: 110
                    onClicked: playerView.exitPlayer()
                }
            }
        }
    }

    MouseArea {
        id: playerMouseArea
        objectName: "playerMouseArea"
        anchors.fill: parent
        hoverEnabled: true

        cursorShape: (playerView.isFullScreenMode && !playerView.fullScreenControlsVisible && !mpvObject.paused && !playerView.hasPlaybackError) ? Qt.BlankCursor : Qt.ArrowCursor

        onPositionChanged: {
            if (playerView.hasPlaybackError) {
                return
            }
            playerView.fullScreenControlsVisible = true
            if (playerView.isFullScreenMode && !mpvObject.paused) {
                hideControlsTimer.restart()
            }
        }

        Timer {
            id: singleClickTimer
            interval: 250
            onTriggered: {
                if (!playerView.hasPlaybackError) {
                    mpvObject.paused = !mpvObject.paused
                }
            }
        }

        onClicked: {
            if (playerView.hasPlaybackError) return;
            playerView.fullScreenControlsVisible = true
            if (playerView.isFullScreenMode && !mpvObject.paused) {
                hideControlsTimer.restart()
            }
            
            if (!singleClickTimer.running) {
                singleClickTimer.start()
            }
        }
        
        onDoubleClicked: {
            if (playerView.hasPlaybackError) return;
            singleClickTimer.stop()
            if (playerView.rootApp && typeof playerView.rootApp.toggleFullScreen === "function") {
                playerView.rootApp.toggleFullScreen()
            }
        }
    }


    Rectangle {
        id: topControls
        objectName: "topControls"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 60
        color: Theme.scrimDark
        visible: playerView.hasPlaybackError || mpvObject.paused || (playerView.isFullScreenMode ? playerView.fullScreenControlsVisible : playerHover.hovered)

        MouseArea {
            objectName: "topControlShield"
            anchors.fill: parent
            hoverEnabled: true
        }

        Button {
            id: backButton
            objectName: "backButton"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 20
            text: "⬅"
            font.pixelSize: 24
            contentItem: Text {
                text: backButton.text
                font: backButton.font
                color: backButton.down ? Theme.accent : Theme.textPrimary
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: "transparent"
            }
            onClicked: playerView.exitPlayer()
        }
    }


    PlayerControlBar {
        id: bottomControlsBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        hostPlayer: playerView
        mpvObject: playerView.mpvObject
        rootApp: playerView.rootApp
        controlsHovered: playerHover.hovered
    }

    function stopPlayback() {
        var hadError = playerView.hasPlaybackError
        singleClickTimer.stop()
        revealTimer.stop()
        playerView._playbackActive = false
        playerView._isAudioPlayback = false
        playerView.currentMediaUrl = ""
        playerView.hasPlaybackError = false
        var finalPosMs = hadError ? -1 : Math.max(0, Math.floor(mpvObject.position * 1000))
        mpvObject.command(["stop"])
        playerView.visible = false
        playbackStopped(finalPosMs)
        playerView.currentServerUrl = ""
        playerView.currentServerToken = ""
    }

    function resetSession() {
        if (playerView.hdrWasEnabledByApp && playerView.rootApp && playerView._appSettings) {
            playerView.rootApp.runHdrCommand(playerView._appSettings.hdrDisableCommand)
            playerView.hdrWasEnabledByApp = false
        }
        singleClickTimer.stop()
        revealTimer.stop()
        var wasActive = playerView._playbackActive || playerView.visible
        playerView._playbackActive = false
        playerView._isAudioPlayback = false
        playerView.hasPlaybackError = false
        playerView.currentMediaUrl = ""
        playerView.currentRatingKey = ""
        playerView.currentDuration = 0
        playerView.currentServerUrl = ""
        playerView.currentServerToken = ""
        playerView.mediaStreams = []
        videoBlackout.visible = true
        playerView.visible = false
        if (wasActive) {
            mpvObject.command(["stop"])
        }
    }
}

