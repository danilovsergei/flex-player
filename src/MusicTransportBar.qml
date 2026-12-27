import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "Theme.js" as Theme

RowLayout {
    id: barRoot

    property var rootApp: null
    property var appSettings: null
    property var mpvObject: null

    signal playIdleRequested()

    readonly property bool isPaused: barRoot.mpvObject ? barRoot.mpvObject.paused : true
    readonly property bool isIdle: barRoot.mpvObject ? barRoot.mpvObject.idleActive : true
    readonly property color accentColor: barRoot.rootApp ? barRoot.rootApp.plexOrange : Theme.accent

    spacing: 15

    Button {
        id: playPauseButton
        objectName: "musicPlayPauseButton"
        readonly property bool showPlayIcon: barRoot.isPaused || barRoot.isIdle
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        padding: 0
        Accessible.name: playPauseButton.showPlayIcon ? "Play" : "Pause"
        background: Rectangle { color: "transparent" }
        contentItem: Item {
            Image {
                id: musicPlayPauseIcon
                objectName: "musicPlayPauseIcon"
                anchors.centerIn: parent
                width: 32
                height: 32
                sourceSize.width: 32
                sourceSize.height: 32
                source: playPauseButton.showPlayIcon ? "../assets/play.svg" : "../assets/pause.svg"
                fillMode: Image.PreserveAspectFit
                layer.enabled: true
                visible: false
            }
            MultiEffect {
                id: musicPlayPauseIconEffect
                objectName: "musicPlayPauseIconEffect"
                anchors.fill: musicPlayPauseIcon
                source: musicPlayPauseIcon
                colorization: playPauseButton.hovered ? 1.0 : 0.0
                colorizationColor: barRoot.accentColor
            }
        }
        onClicked: {
            if (!barRoot.mpvObject) return;
            if (barRoot.mpvObject.idleActive) {
                barRoot.playIdleRequested();
            } else {
                barRoot.mpvObject.paused = !barRoot.mpvObject.paused;
            }
        }
    }

    Text {
        text: (barRoot.rootApp && barRoot.mpvObject) ? barRoot.rootApp.formatTime(barRoot.mpvObject.position) : "00:00"
        color: "white"
        font.pixelSize: 14
        font.bold: true
    }

    Slider {
        id: progressBar
        objectName: "musicProgressBar"
        Layout.fillWidth: true
        from: 0
        to: (barRoot.mpvObject && barRoot.mpvObject.duration > 0) ? barRoot.mpvObject.duration : 1
        value: barRoot.mpvObject ? barRoot.mpvObject.position : 0
        onMoved: {
            if (barRoot.mpvObject) {
                barRoot.mpvObject.position = value;
            }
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
                color: barRoot.accentColor
                radius: 3
            }
        }
        handle: Rectangle {
            x: progressBar.leftPadding + progressBar.visualPosition * (progressBar.availableWidth - width)
            y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
            implicitWidth: 16
            implicitHeight: 16
            radius: 8
            color: progressBar.pressed ? "white" : barRoot.accentColor
        }
    }

    Text {
        text: (barRoot.rootApp && barRoot.mpvObject) ? barRoot.rootApp.formatTime(barRoot.mpvObject.duration) : "00:00"
        color: "white"
        font.pixelSize: 14
        font.bold: true
    }

    Button {
        id: repeatButton
        objectName: "repeatButton"
        property int repeatMode: barRoot.appSettings ? barRoot.appSettings.musicRepeatMode : 0
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        background: Rectangle { color: "transparent" }

        contentItem: Item {
            anchors.fill: parent
            Image {
                id: repeatIconImg
                objectName: "repeatIconImg"
                anchors.centerIn: parent
                width: 26
                height: 26
                sourceSize.width: 26
                sourceSize.height: 26
                source: {
                    if (repeatButton.repeatMode === 0) return "../assets/repeat.svg";
                    if (repeatButton.repeatMode === 1) return "../assets/repeat_on.svg";
                    return "../assets/repeat_one.svg";
                }
                fillMode: Image.PreserveAspectFit
            }
        }

        onClicked: {
            if (barRoot.appSettings) {
                barRoot.appSettings.musicRepeatMode = (barRoot.appSettings.musicRepeatMode + 1) % 3;
            }
        }
    }

    Slider {
        id: volumeSlider
        objectName: "musicVolumeSlider"
        Layout.preferredWidth: 100
        from: 0
        to: 100
        value: barRoot.mpvObject ? barRoot.mpvObject.volume : 100
        onValueChanged: {
            if (barRoot.mpvObject && barRoot.mpvObject.volume !== value) {
                barRoot.mpvObject.volume = value;
            }
        }

        background: Rectangle {
            x: volumeSlider.leftPadding
            y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
            implicitWidth: 100
            implicitHeight: 4
            width: volumeSlider.availableWidth
            height: implicitHeight
            radius: 2
            color: Theme.bgSelected
            Rectangle {
                width: volumeSlider.visualPosition * parent.width
                height: parent.height
                color: barRoot.accentColor
                radius: 2
            }
        }
        handle: Rectangle {
            x: volumeSlider.leftPadding + volumeSlider.visualPosition * (volumeSlider.availableWidth - width)
            y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
            implicitWidth: 12
            implicitHeight: 12
            radius: 6
            color: volumeSlider.pressed ? "white" : barRoot.accentColor
        }
    }
}
