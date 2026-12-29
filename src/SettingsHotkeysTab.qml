import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ScrollView {
    id: root
    Layout.fillWidth: true
    Layout.fillHeight: true
    contentWidth: availableWidth
    clip: true

    property var appSettings: null
    signal bindActionRequested(string actionId)

    component HotkeySectionHeader : ColumnLayout {
        property string title: ""
        property int headerTopMargin: 10

        Layout.fillWidth: true
        spacing: 20

        Text {
            text: title
            color: Theme.accent
            font.pixelSize: 24
            font.bold: true
            Layout.topMargin: headerTopMargin
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.maximumWidth: 800
            spacing: 20
            Text { text: "Action Name"; color: Theme.textSecondary; font.pixelSize: 16; font.bold: true; Layout.preferredWidth: 200 }
            Text { text: "Description"; color: Theme.textSecondary; font.pixelSize: 16; font.bold: true; Layout.fillWidth: true }
            Text { text: "Assigned Hotkey"; color: Theme.textSecondary; font.pixelSize: 16; font.bold: true; Layout.preferredWidth: 150 }
            Text { text: "Assign"; color: Theme.textSecondary; font.pixelSize: 16; font.bold: true; Layout.preferredWidth: 100 }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.maximumWidth: 800
            Layout.preferredHeight: 1
            color: Theme.border
        }
    }

    component HotkeyRow : RowLayout {
        property string actionTitle: ""
        property string description: ""
        property string hotkeyValue: ""
        property string actionId: ""
        property string valueObjectName: ""
        property string buttonObjectName: ""

        Layout.fillWidth: true
        Layout.maximumWidth: 800
        spacing: 20

        Text { text: actionTitle; color: Theme.textPrimary; font.pixelSize: 16; Layout.preferredWidth: 200 }
        Text { text: description; color: Theme.textSecondary; font.pixelSize: 14; Layout.fillWidth: true }
        Text {
            objectName: valueObjectName
            text: hotkeyValue
            color: Theme.accent
            font.pixelSize: 18
            font.bold: true
            Layout.preferredWidth: 150
        }
        FlexButton {
            objectName: buttonObjectName
            variant: "secondary"
            text: "Set"
            minWidth: 80
            implicitHeight: 32
            font.pixelSize: 14
            buttonRadius: 6
            onClicked: root.bindActionRequested(actionId)
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: 20

        Text {
            text: "Hotkeys"
            color: Theme.textPrimary
            font.pixelSize: 32
            font.bold: true
            Layout.bottomMargin: 10
        }

        HotkeySectionHeader { title: "Global" }
        HotkeyRow {
            actionTitle: "Refresh Page"
            description: "Reload current page data"
            hotkeyValue: root.appSettings ? root.appSettings.refreshHotkey : ""
            actionId: "refresh"
            valueObjectName: "refreshHotkeyText"
            buttonObjectName: "setRefreshHotkeyBtn"
        }

        HotkeySectionHeader { title: "Video Player" }
        HotkeyRow {
            actionTitle: "Toggle Full Screen"
            description: "Enter/Exit full screen video playback"
            hotkeyValue: root.appSettings ? root.appSettings.fullscreenHotkey : ""
            actionId: "fullscreen"
            valueObjectName: "fsHotkeyText"
            buttonObjectName: "setFsHotkeyBtn"
        }
        HotkeyRow {
            actionTitle: "Toggle Play/Pause"
            description: "Play or pause the active video"
            hotkeyValue: root.appSettings ? root.appSettings.playPauseHotkey : ""
            actionId: "playpause"
            valueObjectName: "ppHotkeyText"
            buttonObjectName: "setPpHotkeyBtn"
        }
        HotkeyRow {
            actionTitle: "Increase Volume"
            description: "Increase the video playback volume"
            hotkeyValue: root.appSettings ? root.appSettings.volumeUpHotkey : ""
            actionId: "volup"
            valueObjectName: "volUpHotkeyText"
            buttonObjectName: "setVolUpHotkeyBtn"
        }
        HotkeyRow {
            actionTitle: "Decrease Volume"
            description: "Decrease the video playback volume"
            hotkeyValue: root.appSettings ? root.appSettings.volumeDownHotkey : ""
            actionId: "voldown"
            valueObjectName: "volDownHotkeyText"
            buttonObjectName: "setVolDownHotkeyBtn"
        }

        HotkeySectionHeader { title: "Music Player"; headerTopMargin: 20 }
        HotkeyRow {
            actionTitle: "Up"
            description: "Moves up in the playlist"
            hotkeyValue: root.appSettings ? root.appSettings.musicUpHotkey : ""
            actionId: "mUp"
        }
        HotkeyRow {
            actionTitle: "Down"
            description: "Moves down in the playlist"
            hotkeyValue: root.appSettings ? root.appSettings.musicDownHotkey : ""
            actionId: "mDown"
        }
        HotkeyRow {
            actionTitle: "Select All"
            description: "Selects all items"
            hotkeyValue: root.appSettings ? root.appSettings.musicSelectAllHotkey : ""
            actionId: "mSelAll"
        }
        HotkeyRow {
            actionTitle: "Delete"
            description: "Deletes current selection"
            hotkeyValue: root.appSettings ? root.appSettings.musicDeleteHotkey : ""
            actionId: "mDel"
        }
        HotkeyRow {
            actionTitle: "Select & Move Down"
            description: "Selects and moves down"
            hotkeyValue: root.appSettings ? root.appSettings.musicShiftDownHotkey : ""
            actionId: "mSDown"
        }
        HotkeyRow {
            actionTitle: "Select & Move Up"
            description: "Selects and moves up"
            hotkeyValue: root.appSettings ? root.appSettings.musicShiftUpHotkey : ""
            actionId: "mSUp"
        }
        HotkeyRow {
            actionTitle: "Play/Pause"
            description: "Pauses and plays selected track"
            hotkeyValue: root.appSettings ? root.appSettings.musicPlayPauseHotkey : ""
            actionId: "mPP"
        }

        Item { Layout.fillHeight: true }
    }
}
