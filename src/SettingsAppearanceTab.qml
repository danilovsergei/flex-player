import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: root
    spacing: 20

    property var appSettings: null

    Text { text: "Appearance"; color: Theme.textPrimary; font.pixelSize: 32; font.bold: true; Layout.bottomMargin: 10 }

    Text { text: "Music Library:"; color: Theme.accent; font.pixelSize: 20; font.bold: true }

    FlexCheckBox {
        id: minimizeSidebarCheckbox
        objectName: "minimizeSidebarCheckbox"
        text: "Minimize sidebar when switching to \"Music\" library"
        checked: root.appSettings ? root.appSettings.minimizeSidebarOnMusic : false
        onCheckedChanged: {
            if (root.appSettings) root.appSettings.minimizeSidebarOnMusic = checked
        }
    }

    Text { text: "Album Details:"; color: Theme.accent; font.pixelSize: 20; font.bold: true; Layout.topMargin: 20 }

    RowLayout {
        spacing: 15
        Text {
            text: "Keep album playlist always in:"
            color: Theme.textPrimary
            font.pixelSize: 16
        }
        FlexComboBox {
            id: albumLayoutModeDropdown
            objectName: "albumLayoutModeDropdown"
            Layout.fillWidth: false
            Layout.preferredWidth: 200
            Layout.preferredHeight: 40
            model: ["Auto (Responsive)", "Vertical", "Horizontal"]
            currentIndex: root.appSettings ? root.appSettings.albumLayoutMode : 0
            onActivated: function(index) {
                if (root.appSettings) {
                    root.appSettings.albumLayoutMode = index
                }
            }
            font.pixelSize: 16
            implicitWidth: 200
        }
    }

    Text { text: "Scrolling:"; color: Theme.accent; font.pixelSize: 20; font.bold: true; Layout.topMargin: 20 }

    RowLayout {
        spacing: 15
        Text {
            text: "Scroll speed:"
            color: Theme.textPrimary
            font.pixelSize: 16
        }
        Slider {
            id: posterScrollSpeedSlider
            objectName: "posterScrollSpeedSlider"
            from: root.appSettings ? root.appSettings.minPosterScrollSpeed : 300
            to: root.appSettings ? root.appSettings.maxPosterScrollSpeed : 4000
            stepSize: 100
            snapMode: Slider.SnapAlways
            function clampSpeed(raw) {
                var def = root.appSettings ? root.appSettings.defaultPosterScrollSpeed : 1200
                var v = (raw && raw > 0) ? Math.round(raw) : def
                return Math.max(from, Math.min(to, v))
            }
            value: clampSpeed(root.appSettings ? root.appSettings.posterScrollSpeed : 1200)
            Layout.preferredWidth: 260
            implicitHeight: 36
            hoverEnabled: true
            Accessible.name: "Scroll speed"
            Accessible.description: "Controls mouse wheel and keyboard hold scroll speed, " + posterScrollSpeedSlider.from + " to " + posterScrollSpeedSlider.to + " pixels per second"
            HoverHandler {
                cursorShape: posterScrollSpeedSlider.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            Connections {
                target: root.appSettings
                function onPosterScrollSpeedChanged() {
                    var clamped = posterScrollSpeedSlider.clampSpeed(root.appSettings.posterScrollSpeed)
                    if (Math.round(posterScrollSpeedSlider.value) !== clamped) {
                        posterScrollSpeedSlider.value = clamped
                    }
                }
            }
            onMoved: {
                if (root.appSettings) {
                    root.appSettings.posterScrollSpeed = Math.round(value)
                }
            }
            background: Rectangle {
                x: posterScrollSpeedSlider.leftPadding
                y: posterScrollSpeedSlider.topPadding + posterScrollSpeedSlider.availableHeight / 2 - height / 2
                implicitWidth: 260
                implicitHeight: 6
                width: posterScrollSpeedSlider.availableWidth
                height: implicitHeight
                radius: 3
                color: Theme.bgElevated
                border.width: 1
                border.color: posterScrollSpeedSlider.enabled ? Theme.textMuted : Theme.border
                Rectangle {
                    width: posterScrollSpeedSlider.visualPosition * parent.width
                    height: parent.height
                    radius: 3
                    color: Theme.accent
                    opacity: posterScrollSpeedSlider.enabled ? 1.0 : 0.45
                }
            }
            handle: Rectangle {
                x: posterScrollSpeedSlider.leftPadding + posterScrollSpeedSlider.visualPosition * (posterScrollSpeedSlider.availableWidth - width)
                y: posterScrollSpeedSlider.topPadding + posterScrollSpeedSlider.availableHeight / 2 - height / 2
                implicitWidth: 18
                implicitHeight: 18
                radius: 9
                color: posterScrollSpeedSlider.pressed ? Theme.textPrimary : Theme.accent
                opacity: posterScrollSpeedSlider.enabled ? 1.0 : 0.45
                border.width: posterScrollSpeedSlider.visualFocus ? 2 : (posterScrollSpeedSlider.hovered ? 1.5 : 0)
                border.color: posterScrollSpeedSlider.visualFocus ? Theme.textPrimary : Theme.accentHover
            }
        }
        Text {
            id: posterScrollSpeedValueText
            objectName: "posterScrollSpeedValueText"
            text: Math.round(posterScrollSpeedSlider.value) + " px/s"
            color: Theme.accent
            font.pixelSize: 16
            font.bold: true
            Layout.preferredWidth: 95
        }
    }

    Text {
        objectName: "posterScrollSpeedHintText"
        text: "Controls mouse wheel speed (" + Math.round(posterScrollSpeedSlider.value * (root.appSettings ? root.appSettings.wheelNotchSeconds : 0.2)) + " px/notch) and touchpad scroll scaling across library, details, and music views, plus Up/Down key hold speed on poster views (default: " + (root.appSettings ? root.appSettings.defaultPosterScrollSpeed : 1200) + " px/s)."
        color: Theme.textMuted
        font.pixelSize: 13
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.maximumWidth: 780
    }

    Item { Layout.fillHeight: true }
}
