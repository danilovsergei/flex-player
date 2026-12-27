import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects
import flex.mpv 1.0
import flex.plex 1.0
import "Theme.js" as Theme

Item {
    id: playerView
    objectName: "playerView"
    anchors.fill: parent
    visible: false

    property bool fullScreenControlsVisible: true
    property bool isFullScreenMode: false
    
    property string currentRatingKey: ""
    property int currentDuration: 0
    
    property var rootApp: null
    property var mediaStreams: []
    property string currentAudioId: "auto"
    property string currentSubId: "no"
    property alias mpvObject: mpvObject


    property bool hdrWasEnabledByApp: false
    property bool hasPlaybackError: false
    property bool _playbackActive: false
    property bool _isAudioPlayback: false
    readonly property string playbackErrorMessage: (playerView.rootApp && playerView.rootApp.authTokenExpired)
        ? "Cannot play video: Plex login failed (your session token is expired or invalid).\nPlease sign in again in Settings → Login Configuration."
        : "Cannot play video.\nThe Plex server could not stream this item. Check your Plex login or server connection."

    signal playbackStopped(int finalTimeMs)
    signal timelineUpdateRequested(string state, int timeMs)
    signal mediaEnded()
    signal openLoginSettingsRequested()

    function exitPlayer() {
        console.log("PlayerView: Exiting player. hdrWasEnabledByApp=" + playerView.hdrWasEnabledByApp)
        var hadError = playerView.hasPlaybackError
        revealTimer.stop()
        playerView._playbackActive = false
        playerView._isAudioPlayback = false
        playerView.currentMediaUrl = ""
        playerView.hasPlaybackError = false
        if (playerView.hdrWasEnabledByApp && playerView.rootApp) {
            console.log("PlayerView: Disabling system HDR on exit...")
            playerView.rootApp.runHdrCommand(playerView.rootApp.appSettings.hdrDisableCommand)
            playerView.hdrWasEnabledByApp = false
        }
        var finalPosMs = hadError ? -1 : Math.max(0, Math.floor(mpvObject.position * 1000))
        videoBlackout.visible = true
        mpvObject.command(["stop"])
        playerView.visible = false
        playbackStopped(finalPosMs)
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
        var resolvedUrl = (playerView.rootApp && playerView.rootApp.controller && typeof playerView.rootApp.controller.resolveFreshMediaUrl === "function")
            ? playerView.rootApp.controller.resolveFreshMediaUrl(url)
            : url;
        currentMediaUrl = resolvedUrl;
        currentRatingKey = ratingKey !== undefined ? ratingKey : ""
        currentDuration = duration !== undefined ? duration : 0
        playerView.mediaStreams = streams || []
        currentAudioId = audioId !== undefined ? audioId : "auto"
        currentSubId = (subId !== undefined && subId !== "" && subId !== "none") ? subId : "no"

        console.log("==========================================");
        console.log("PlayerView attempting to play video URL: " + sanitizeUrlForLog(resolvedUrl));
        console.log("==========================================");
        console.log("PlayerView playMedia called with " + (playerView.mediaStreams ? playerView.mediaStreams.length : 0) + " streams");

        if (playerView.mediaStreams.length === 0 && currentRatingKey !== "") {
            var req = new XMLHttpRequest();
            var sUrl = playerView.rootApp ? (playerView.rootApp && playerView.rootApp.controller && playerView.rootApp.controller.detailsModel && playerView.rootApp.controller.detailsModel.currentServerUrl !== "" ? playerView.rootApp.controller.detailsModel.currentServerUrl : (playerView.rootApp ? playerView.rootApp.serverUrl : "")) : "";
            var tok = playerView.rootApp ? (playerView.rootApp.controller.detailsModel.currentServerToken !== "" ? playerView.rootApp.controller.detailsModel.currentServerToken : playerView.rootApp.token) : "";
            var metadataUrl = sUrl + "/library/metadata/" + currentRatingKey;
            console.log("PlayerView fetching dynamic streams from: " + metadataUrl);
            req.open("GET", metadataUrl, true);
            req.setRequestHeader("Accept", "application/json");
            req.setRequestHeader("X-Plex-Token", tok);
            req.onreadystatechange = function() {
                if (req.readyState === XMLHttpRequest.DONE) {
                    if (req.status === 200) {
                        try {
                            var data = JSON.parse(req.responseText);
                            if (data && data.MediaContainer && data.MediaContainer.Metadata && data.MediaContainer.Metadata.length > 0) {
                                var meta = data.MediaContainer.Metadata[0];
                                if (meta.Media && meta.Media.length > 0 && meta.Media[0].Part && meta.Media[0].Part.length > 0) {
                                    playerView.mediaStreams = meta.Media[0].Part[0].Stream || [];
                                    console.log("PlayerView fetched " + playerView.mediaStreams.length + " streams dynamically");
                                }
                            }
                        } catch (e) {
                            console.log("Failed to parse metadata for streams:", e);
                        }
                    }
                }
            }
            req.send();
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
        sequence: (rootApp && rootApp.appSettings) ? rootApp.appSettings.playPauseHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            mpvObject.paused = !mpvObject.paused;
        }
    }
    
    Shortcut {
        sequence: (rootApp && rootApp.appSettings) ? rootApp.appSettings.volumeUpHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            mpvObject.volume = Math.min(100, mpvObject.volume + 5);
        }
    }
    
    Shortcut {
        sequence: (rootApp && rootApp.appSettings) ? rootApp.appSettings.volumeDownHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            mpvObject.volume = Math.max(0, mpvObject.volume - 5);
        }
    }

    Shortcut {
        sequence: (rootApp && rootApp.appSettings) ? rootApp.appSettings.seekForwardHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            if (rootApp && rootApp.controller) rootApp.controller.throttleSeek(1);
        }
    }
    
    Shortcut {
        sequence: (rootApp && rootApp.appSettings) ? rootApp.appSettings.seekBackwardHotkey : ""
        enabled: playerView.visible && !playerView.hasPlaybackError
        onActivated: {
            if (rootApp && rootApp.controller) rootApp.controller.throttleSeek(-1);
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
            console.log("DEBUG: hideControlsTimer triggered");
            var timeMs = Math.floor(mpvObject.position * 1000);
            playerView.timelineUpdateRequested("playing", timeMs);
        }
    }

    Timer {
        id: hideControlsTimer
        objectName: "hideControlsTimer"
        interval: (rootApp && (typeof rootApp !== "undefined" && rootApp && rootApp.isTestMode)) ? 2000 : 5000
        running: playerView.isFullScreenMode && playerView.visible && !mpvObject.paused && !playerView.hasPlaybackError
        onRunningChanged: console.log("DEBUG: hideControlsTimer running: " + running + " interval: " + interval + " fs: " + playerView.isFullScreenMode + " vis: " + playerView.visible + " paused: " + mpvObject.paused)
        onTriggered: {
            console.log("DEBUG: hideControlsTimer triggered");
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
            console.log("PlayerView: videoIsHdr changed to " + mpvObject.videoIsHdr + " (enabledByApp=" + playerView.hdrWasEnabledByApp + ")")
            if (mpvObject.videoIsHdr && playerView.rootApp && playerView.rootApp.appSettings.autoToggleHdr && !playerView.hdrWasEnabledByApp) {
                console.log("PlayerView: HDR video detected, triggering enable command")
                playerView.rootApp.runHdrCommand(playerView.rootApp.appSettings.hdrEnableCommand)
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
            console.log(">>> Lifting blackout shield.");
            videoBlackout.visible = false;
        }
    }

    MpvObject {
        id: mpvObject
        objectName: "mpvObject"
        anchors.fill: parent
        
        onFileLoaded: {
            playerView.hasPlaybackError = false;
            console.log(">>> SUCCESS: MPV successfully started fetching and loaded URL: " + playerView.sanitizeUrlForLog(playerView.currentMediaUrl));
        }
        
        onVideoReconfig: {
            if (playerView.hasPlaybackError || !playerView.visible) return;
            console.log(">>> MPV video configured. Starting reveal timer.");
            revealTimer.start();
        }
        
        onEndFile: function(reason) {
            console.log(">>> MPV endFile triggered. Reason: " + reason);
            if (!playerView._playbackActive && !playerView.visible) {
                return;
            }
            if (reason === "error") {
                console.log(">>> ERROR: MPV encountered an error fetching or playing URL: " + playerView.sanitizeUrlForLog(playerView.currentMediaUrl));
                revealTimer.stop();
                videoBlackout.visible = true;
                playerView.hasPlaybackError = true;
                if (playerView.rootApp && !playerView.rootApp.authTokenExpired && !playerView.rootApp.isTestMode && typeof playerView.rootApp.recheckAuthToken === "function") {
                    playerView.rootApp.recheckAuthToken();
                }
                if (playerView._isAudioPlayback && !playerView.visible && playerView.rootApp && !playerView.rootApp.authTokenExpired && typeof playerView.rootApp.showActionErrorToast === "function") {
                    playerView.rootApp.showActionErrorToast("Cannot play audio track. Check your Plex login or server connection.");
                }
            } else if (reason === "eof") {
                console.log(">>> MPV reached EOF, emitting mediaEnded()");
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
        color: "black"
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
                    ctx.strokeStyle = playerView.rootApp ? playerView.rootApp.plexOrange : Theme.accent;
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
        color: "#1A1A1A"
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
                color: "#FFFFFF"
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
                    visible: !!(playerView.rootApp && playerView.rootApp.authTokenExpired)
                    variant: "secondary"
                    text: "Back"
                    minWidth: 110
                    onClicked: playerView.exitPlayer()
                }

                FlexButton {
                    id: playerErrorLoginButton
                    objectName: "playerErrorLoginButton"
                    variant: (playerView.rootApp && playerView.rootApp.authTokenExpired) ? "primary" : "secondary"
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
                    visible: !(playerView.rootApp && playerView.rootApp.authTokenExpired)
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
            if (mainWindow) mainWindow.toggleFullScreen()
        }
    }


    Rectangle {
        id: topControls
        objectName: "topControls"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 60
        color: "#B3000000"
        visible: playerView.hasPlaybackError || mpvObject.paused || (rootApp && (typeof rootApp !== "undefined" && rootApp && rootApp.isTestMode) ? playerView.fullScreenControlsVisible : (playerView.isFullScreenMode ? playerView.fullScreenControlsVisible : playerHover.hovered))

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
                color: backButton.down ? (playerView.rootApp ? playerView.rootApp.plexOrange : "orange") : "white"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: "transparent"
            }
            onClicked: playerView.exitPlayer()
        }
    }


    Rectangle {
        objectName: "bottomControls"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 80
        color: "#B3000000"
        visible: !playerView.hasPlaybackError && (mpvObject.paused || (rootApp && (typeof rootApp !== "undefined" && rootApp && rootApp.isTestMode) ? playerView.fullScreenControlsVisible : (playerView.isFullScreenMode ? playerView.fullScreenControlsVisible : playerHover.hovered)))

        MouseArea {
            objectName: "bottomControlShield"
            anchors.fill: parent
            hoverEnabled: true
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 20


            Button {
                id: playPauseButton
                objectName: "playPauseButton"
                readonly property bool showPlayIcon: mpvObject.paused || mpvObject.idleActive
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                padding: 0
                Accessible.name: playPauseButton.showPlayIcon ? "Play" : "Pause"
                
                ToolTip.visible: hovered
                ToolTip.text: playPauseButton.showPlayIcon ? "Play" : "Pause"
                
                contentItem: Item {
                    Image {
                        id: playerPlayPauseIcon
                        objectName: "playerPlayPauseIcon"
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 2
                        width: 35
                        height: 35
                        sourceSize.width: 35
                        sourceSize.height: 35
                        source: playPauseButton.showPlayIcon ? "../assets/play.svg" : "../assets/pause.svg"
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: true
                        visible: false
                    }
                    MultiEffect {
                        id: playerPlayPauseIconEffect
                        objectName: "playerPlayPauseIconEffect"
                        anchors.fill: playerPlayPauseIcon
                        source: playerPlayPauseIcon
                        colorization: playPauseButton.hovered ? 1.0 : 0.0
                        colorizationColor: playerView.rootApp ? playerView.rootApp.plexOrange : Theme.accent
                    }
                }
                background: Rectangle {
                    color: "transparent"
                }
                onClicked: {
                    mpvObject.paused = !mpvObject.paused
                }
            }


            Button {
                id: playerAudioButton
                objectName: "playerAudioButton"
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                padding: 0
                text: "🔊\uFE0E"
                font.pixelSize: 24
                
                ToolTip.visible: hovered
                ToolTip.text: "Audio Track: " + playerView.getCurrentAudioName()
                
                contentItem: Text {
                    text: playerAudioButton.text
                    font: playerAudioButton.font
                    color: playerAudioButton.hovered || playerAudioMenu.opened ? (playerView.rootApp ? playerView.rootApp.plexOrange : "orange") : "white"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    opacity: 1.0
                }
                background: Rectangle {
                    color: "transparent"
                }
                onClicked: {
                    playerAudioMenu.popup(0, -playerAudioMenu.height)
                }

                Menu {
                    id: playerAudioMenu
                    objectName: "playerAudioMenu"
                    background: Rectangle { color: "#222222"; radius: 4; border.color: "#444444" }
                    
                    Repeater {
                        model: {
                            if (!playerView.mediaStreams) return [];
                            var a = [];
                            for (var i=0; i<playerView.mediaStreams.length; i++) {
                                if (playerView.mediaStreams[i].streamType === 2) a.push(playerView.mediaStreams[i]);
                            }
                            return a;
                        }
                        MenuItem {
                            text: (playerView.currentAudioId === (index + 1).toString() ? "✓ " : "") + (modelData.extendedDisplayTitle || modelData.displayTitle || modelData.title || modelData.language)
                            contentItem: Text {
                                text: parent.text
                                color: (playerView.currentAudioId === (index + 1).toString()) ? Theme.success : "white"
                                font.pixelSize: 16
                                font.bold: playerView.currentAudioId === (index + 1).toString()
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            background: Rectangle {
                                color: parent.highlighted ? "#444444" : "transparent"
                                radius: 4
                            }
                            onClicked: {
                                playerView.currentAudioId = (index + 1).toString()
                                mpvObject.setProperty("aid", playerView.currentAudioId)
                            }
                        }
                    }
                }
            }


            Button {
                id: playerSubtitleButton
                objectName: "playerSubtitleButton"
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                padding: 0
                Accessible.name: "Subtitles"
                
                ToolTip.visible: hovered
                ToolTip.text: "Subtitles: " + playerView.getCurrentSubName()
                
                contentItem: Item {
                    Image {
                        id: playerSubtitleIcon
                        objectName: "playerSubtitleIcon"
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        sourceSize.width: 26
                        sourceSize.height: 26
                        source: "../assets/subtitles.svg"
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: true
                        visible: false
                    }
                    MultiEffect {
                        id: playerSubtitleIconEffect
                        objectName: "playerSubtitleIconEffect"
                        anchors.fill: playerSubtitleIcon
                        source: playerSubtitleIcon
                        colorization: (playerSubtitleButton.hovered || playerSubtitleMenu.opened) ? 1.0 : 0.0
                        colorizationColor: playerView.rootApp ? playerView.rootApp.plexOrange : Theme.accent
                    }
                }
                background: Rectangle {
                    color: "transparent"
                }
                onClicked: {
                    playerSubtitleMenu.popup(0, -playerSubtitleMenu.height)
                }

                Menu {
                    id: playerSubtitleMenu
                    objectName: "playerSubtitleMenu"
                    background: Rectangle { color: "#222222"; radius: 4; border.color: "#444444" }
                    
                    MenuItem {
                        text: (playerView.currentSubId === "no" ? "✓ " : "") + "None"
                        contentItem: Text {
                            text: parent.text
                            color: (playerView.currentSubId === "no") ? Theme.success : "white"
                            font.pixelSize: 16
                            font.bold: playerView.currentSubId === "no"
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            color: parent.highlighted ? "#444444" : "transparent"
                            radius: 4
                        }
                        onClicked: {
                            playerView.currentSubId = "no"
                            mpvObject.setProperty("sid", "no")
                        }
                    }

                    Repeater {
                        model: {
                            if (!playerView.mediaStreams) return [];
                            var s = [];
                            for (var i=0; i<playerView.mediaStreams.length; i++) {
                                if (playerView.mediaStreams[i].streamType === 3) s.push(playerView.mediaStreams[i]);
                            }
                            return s;
                        }
                        MenuItem {
                            text: {
                                var t = modelData.extendedDisplayTitle || modelData.displayTitle || modelData.title || modelData.language;
                                if (modelData.forced && t.indexOf("Forced") === -1 && t.indexOf("forced") === -1) {
                                    t += " Forced";
                                }
                                return (playerView.currentSubId === (index + 1).toString() ? "✓ " : "") + t;
                            }
                            contentItem: Text {
                                text: parent.text
                                color: (playerView.currentSubId === (index + 1).toString()) ? Theme.success : "white"
                                font.pixelSize: 16
                                font.bold: playerView.currentSubId === (index + 1).toString()
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            background: Rectangle {
                                color: parent.highlighted ? "#444444" : "transparent"
                                radius: 4
                            }
                            onClicked: {
                                playerView.currentSubId = (index + 1).toString()
                                mpvObject.setProperty("sid", playerView.currentSubId)
                            }
                        }
                    }
                }
            }


            Text {
                text: playerView.rootApp ? playerView.rootApp.formatTime(mpvObject.position) : "00:00"
                color: "white"
                font.pixelSize: 14
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
            }


            Slider {
                id: progressBar
                objectName: "progressBar"
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                from: 0
                to: mpvObject.duration > 0 ? mpvObject.duration : 1
                value: mpvObject.position


                onMoved: {
                    mpvObject.position = value
                }

                background: Rectangle {
                    x: progressBar.leftPadding
                    y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
                    implicitWidth: 200
                    implicitHeight: 6
                    width: progressBar.availableWidth
                    height: implicitHeight
                    radius: 3
                    color: "#444444"

                    Rectangle {
                        width: progressBar.visualPosition * parent.width
                        height: parent.height
                        color: playerView.rootApp ? playerView.rootApp.plexOrange : "orange"
                        radius: 3
                    }
                }

                handle: Rectangle {
                    x: progressBar.leftPadding + progressBar.visualPosition * (progressBar.availableWidth - width)
                    y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
                    implicitWidth: 16
                    implicitHeight: 16
                    radius: 8
                    color: progressBar.pressed ? "white" : (playerView.rootApp ? playerView.rootApp.plexOrange : "orange")
                }
            }


            Text {
                text: playerView.rootApp ? playerView.rootApp.formatTime(mpvObject.duration) : "00:00"
                color: "white"
                font.pixelSize: 14
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
            }


            Item {
                Layout.preferredWidth: 100
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                
                Slider {
                    id: volumeSlider
                    objectName: "volumeSlider"
                    anchors.fill: parent
                    from: 0
                    to: 100
                    value: mpvObject.volume
                    onValueChanged: {
                        if (mpvObject.volume !== value) {
                            mpvObject.volume = value
                        }
                    }
                    
                    ToolTip.visible: hovered || pressed
                    ToolTip.text: "Volume: " + Math.round(value) + "%"

                    background: Rectangle {
                        x: volumeSlider.leftPadding
                        y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                        width: volumeSlider.availableWidth
                        height: 4
                        radius: 2
                        color: "#444444"
                        Rectangle {
                            width: volumeSlider.visualPosition * parent.width
                            height: parent.height
                            color: playerView.rootApp ? playerView.rootApp.plexOrange : "orange"
                            radius: 2
                        }
                    }
                    handle: Rectangle {
                        x: volumeSlider.leftPadding + volumeSlider.visualPosition * (volumeSlider.availableWidth - width)
                        y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                        width: 12
                        height: 12
                        radius: 6
                        color: volumeSlider.pressed ? "#FFA000" : "white"
                    }
                }

                MouseArea {
                    objectName: "volumeMouseArea"
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: function(mouse) {
                        var pad = volumeSlider.leftPadding || 0;
                        var aw = volumeSlider.availableWidth || volumeSlider.width;
                        var pos = (mouse.x - pad) / aw;
                        pos = Math.max(0, Math.min(1, pos));
                        var newVal = volumeSlider.from + pos * (volumeSlider.to - volumeSlider.from);
                        console.log("VOLUME MOUSEAREA PRESSED! pos=" + pos + " newVal=" + newVal);
                        mpvObject.volume = newVal;
                        volumeSlider.value = newVal;
                        mouse.accepted = false;
                    }
                }
            }


            Button {
                id: fullScreenButton
                objectName: "fullScreenButton"
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                padding: 0
                text: playerView.isFullScreenMode ? "🗗" : "🖵"
                font.pixelSize: 24
                
                ToolTip.visible: hovered
                ToolTip.text: playerView.isFullScreenMode ? "Exit Full Screen" : "Full Screen"
                
                contentItem: Text {
                    text: fullScreenButton.text
                    font: fullScreenButton.font
                    color: fullScreenButton.hovered ? (playerView.rootApp ? playerView.rootApp.plexOrange : "orange") : "white"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    topPadding: 6
                }
                background: Rectangle {
                    color: "transparent"
                }
                onClicked: {
                    if (playerView.rootApp) playerView.rootApp.toggleFullScreen()
                }
            }
        }
    }

    function stopPlayback() {
        var hadError = playerView.hasPlaybackError
        revealTimer.stop()
        playerView._playbackActive = false
        playerView._isAudioPlayback = false
        playerView.currentMediaUrl = ""
        playerView.hasPlaybackError = false
        var finalPosMs = hadError ? -1 : Math.max(0, Math.floor(mpvObject.position * 1000))
        mpvObject.command(["stop"])
        playerView.visible = false
        playbackStopped(finalPosMs)
    }
}

