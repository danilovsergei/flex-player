import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "Theme.js" as Theme

Rectangle {
    id: barRoot
    objectName: "bottomControls"

    property var hostPlayer: null
    property var mpvObject: null
    property var rootApp: null
    property bool controlsHovered: false

    readonly property bool isPaused: barRoot.mpvObject ? barRoot.mpvObject.paused : true
    readonly property bool isIdle: barRoot.mpvObject ? barRoot.mpvObject.idleActive : true

    height: 80
    color: "#B3000000"
    visible: !!(barRoot.hostPlayer && !barRoot.hostPlayer.hasPlaybackError
        && (barRoot.isPaused
            || (barRoot.rootApp && barRoot.rootApp.isTestMode
                ? barRoot.hostPlayer.fullScreenControlsVisible
                : (barRoot.hostPlayer.isFullScreenMode ? barRoot.hostPlayer.fullScreenControlsVisible : barRoot.controlsHovered))))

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
            readonly property bool showPlayIcon: barRoot.isPaused || barRoot.isIdle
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
                    colorizationColor: barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent
                }
            }
            background: Rectangle {
                color: "transparent"
            }
            onClicked: {
                if (barRoot.mpvObject) barRoot.mpvObject.paused = !barRoot.mpvObject.paused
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
            ToolTip.text: "Audio Track: " + (barRoot.hostPlayer ? barRoot.hostPlayer.getCurrentAudioName() : "Unknown")

            contentItem: Text {
                text: playerAudioButton.text
                font: playerAudioButton.font
                color: playerAudioButton.hovered || playerAudioMenu.opened ? (barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent) : "white"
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

            FlexMenu {
                id: playerAudioMenu
                objectName: "playerAudioMenu"
                menuMinWidth: 0

                Repeater {
                    model: {
                        if (!barRoot.hostPlayer || !barRoot.hostPlayer.mediaStreams) return [];
                        var a = [];
                        for (var i = 0; i < barRoot.hostPlayer.mediaStreams.length; i++) {
                            if (barRoot.hostPlayer.mediaStreams[i].streamType === 2) a.push(barRoot.hostPlayer.mediaStreams[i]);
                        }
                        return a;
                    }
                    FlexMenuItem {
                        text: (barRoot.hostPlayer && barRoot.hostPlayer.currentAudioId === (index + 1).toString() ? "✓ " : "") + (modelData.extendedDisplayTitle || modelData.displayTitle || modelData.title || modelData.language)
                        textColor: (barRoot.hostPlayer && barRoot.hostPlayer.currentAudioId === (index + 1).toString()) ? Theme.success : Theme.textPrimary
                        font.bold: !!(barRoot.hostPlayer && barRoot.hostPlayer.currentAudioId === (index + 1).toString())
                        highlightColor: Theme.bgSelected
                        onClicked: {
                            if (!barRoot.hostPlayer || !barRoot.mpvObject) return;
                            barRoot.hostPlayer.currentAudioId = (index + 1).toString()
                            barRoot.mpvObject.setProperty("aid", barRoot.hostPlayer.currentAudioId)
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
            ToolTip.text: "Subtitles: " + (barRoot.hostPlayer ? barRoot.hostPlayer.getCurrentSubName() : "None")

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
                    colorizationColor: barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent
                }
            }
            background: Rectangle {
                color: "transparent"
            }
            onClicked: {
                playerSubtitleMenu.popup(0, -playerSubtitleMenu.height)
            }

            FlexMenu {
                id: playerSubtitleMenu
                objectName: "playerSubtitleMenu"
                menuMinWidth: 0

                FlexMenuItem {
                    text: (barRoot.hostPlayer && barRoot.hostPlayer.currentSubId === "no" ? "✓ " : "") + "None"
                    textColor: (barRoot.hostPlayer && barRoot.hostPlayer.currentSubId === "no") ? Theme.success : Theme.textPrimary
                    font.bold: !!(barRoot.hostPlayer && barRoot.hostPlayer.currentSubId === "no")
                    highlightColor: Theme.bgSelected
                    onClicked: {
                        if (!barRoot.hostPlayer || !barRoot.mpvObject) return;
                        barRoot.hostPlayer.currentSubId = "no"
                        barRoot.mpvObject.setProperty("sid", "no")
                    }
                }

                Repeater {
                    model: {
                        if (!barRoot.hostPlayer || !barRoot.hostPlayer.mediaStreams) return [];
                        var s = [];
                        for (var i = 0; i < barRoot.hostPlayer.mediaStreams.length; i++) {
                            if (barRoot.hostPlayer.mediaStreams[i].streamType === 3) s.push(barRoot.hostPlayer.mediaStreams[i]);
                        }
                        return s;
                    }
                    FlexMenuItem {
                        text: {
                            var t = modelData.extendedDisplayTitle || modelData.displayTitle || modelData.title || modelData.language;
                            if (modelData.forced && t.indexOf("Forced") === -1 && t.indexOf("forced") === -1) {
                                t += " Forced";
                            }
                            return (barRoot.hostPlayer && barRoot.hostPlayer.currentSubId === (index + 1).toString() ? "✓ " : "") + t;
                        }
                        textColor: (barRoot.hostPlayer && barRoot.hostPlayer.currentSubId === (index + 1).toString()) ? Theme.success : Theme.textPrimary
                        font.bold: !!(barRoot.hostPlayer && barRoot.hostPlayer.currentSubId === (index + 1).toString())
                        highlightColor: Theme.bgSelected
                        onClicked: {
                            if (!barRoot.hostPlayer || !barRoot.mpvObject) return;
                            barRoot.hostPlayer.currentSubId = (index + 1).toString()
                            barRoot.mpvObject.setProperty("sid", barRoot.hostPlayer.currentSubId)
                        }
                    }
                }
            }
        }

        Text {
            text: (barRoot.rootApp && barRoot.mpvObject) ? barRoot.rootApp.formatTime(barRoot.mpvObject.position) : "00:00"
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
            to: (barRoot.mpvObject && barRoot.mpvObject.duration > 0) ? barRoot.mpvObject.duration : 1
            value: barRoot.mpvObject ? barRoot.mpvObject.position : 0

            onMoved: {
                if (barRoot.mpvObject) barRoot.mpvObject.position = value
            }

            background: Rectangle {
                x: progressBar.leftPadding
                y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
                implicitWidth: 200
                implicitHeight: 6
                width: progressBar.availableWidth
                height: implicitHeight
                radius: 3
                color: Theme.bgSelected

                Rectangle {
                    width: progressBar.visualPosition * parent.width
                    height: parent.height
                    color: barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent
                    radius: 3
                }
            }

            handle: Rectangle {
                x: progressBar.leftPadding + progressBar.visualPosition * (progressBar.availableWidth - width)
                y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
                implicitWidth: 16
                implicitHeight: 16
                radius: 8
                color: progressBar.pressed ? "white" : (barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent)
            }
        }

        Text {
            text: (barRoot.rootApp && barRoot.mpvObject) ? barRoot.rootApp.formatTime(barRoot.mpvObject.duration) : "00:00"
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
                value: barRoot.mpvObject ? barRoot.mpvObject.volume : 100
                onValueChanged: {
                    if (barRoot.mpvObject && barRoot.mpvObject.volume !== value) {
                        barRoot.mpvObject.volume = value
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
                    color: Theme.bgSelected
                    Rectangle {
                        width: volumeSlider.visualPosition * parent.width
                        height: parent.height
                        color: barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent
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
                    if (!barRoot.mpvObject) return;
                    var pad = volumeSlider.leftPadding || 0;
                    var aw = volumeSlider.availableWidth || volumeSlider.width;
                    var pos = (mouse.x - pad) / aw;
                    pos = Math.max(0, Math.min(1, pos));
                    var newVal = volumeSlider.from + pos * (volumeSlider.to - volumeSlider.from);
                    barRoot.mpvObject.volume = newVal;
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
            text: (barRoot.hostPlayer && barRoot.hostPlayer.isFullScreenMode) ? "🗗" : "🖵"
            font.pixelSize: 24

            ToolTip.visible: hovered
            ToolTip.text: (barRoot.hostPlayer && barRoot.hostPlayer.isFullScreenMode) ? "Exit Full Screen" : "Full Screen"

            contentItem: Text {
                text: fullScreenButton.text
                font: fullScreenButton.font
                color: fullScreenButton.hovered ? (barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent) : "white"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                topPadding: 6
            }
            background: Rectangle {
                color: "transparent"
            }
            onClicked: {
                if (barRoot.rootApp) barRoot.rootApp.toggleFullScreen()
            }
        }
    }
}
