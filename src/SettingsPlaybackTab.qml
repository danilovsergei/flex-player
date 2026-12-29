import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: root
    spacing: 20

    property var appSettings: null
    property var systemIntegration: null
    signal runHdrCommandRequested(string command)

    Text { text: "Playback Configuration"; color: Theme.textPrimary; font.pixelSize: 32; font.bold: true; Layout.bottomMargin: 10 }

    FlexCheckBox {
        id: hdrEnableCheckbox
        objectName: "hdrEnableCheckbox"
        text: "Automatically Toggle system HDR on HDR movie playback"
        checked: root.appSettings ? root.appSettings.autoToggleHdr : false
        enabled: !!(root.systemIntegration && (!root.systemIntegration.isFlatpak || root.systemIntegration.hasFlatpakSpawnPermission))
        onCheckedChanged: {
            if (root.appSettings) root.appSettings.autoToggleHdr = checked
        }
    }

    ColumnLayout {
        visible: !!(root.systemIntegration && root.systemIntegration.isFlatpak && !root.systemIntegration.hasFlatpakSpawnPermission)
        spacing: 5
        Layout.fillWidth: true
        Text {
            text: "Flatpak permission required to enable automatic HDR. Run this command and restart the application:"
            color: Theme.danger
            font.pixelSize: 13
            font.bold: true
        }
        TextField {
            text: "flatpak override --user --talk-name=org.freedesktop.Flatpak io.github.danilovsergei.flex-player"
            readOnly: true
            selectByMouse: true
            Layout.fillWidth: true
            font.family: "Monospace"
            font.pixelSize: 12
            background: Rectangle {
                color: Theme.bgBase
                radius: 4
                border.color: Theme.danger
                border.width: 1
            }
            color: Theme.success
            topPadding: 8
            bottomPadding: 8
            leftPadding: 10
        }
    }

    FlexCheckBox {
        id: singleClickPlaylistCheckbox
        objectName: "singleClickPlaylistCheckbox"
        text: "Single Click to add tracks to playlist"
        checked: root.appSettings ? root.appSettings.singleClickToPlaylist : false
        onCheckedChanged: {
            if (root.appSettings) root.appSettings.singleClickToPlaylist = checked
        }
    }

    Text { text: "HDR Enable Command"; color: Theme.textMuted; font.pixelSize: 14; Layout.topMargin: 10 }
    RowLayout {
        Layout.fillWidth: true
        Layout.maximumWidth: 780
        spacing: 10
        TextField {
            id: hdrEnableCommand
            objectName: "hdrEnableCommand"
            text: root.appSettings ? (root.appSettings.hdrEnableCommand || "kscreen-doctor output.DP-1.hdr.enable output.DP-1.wcg.enable") : "kscreen-doctor output.DP-1.hdr.enable output.DP-1.wcg.enable"
            color: Theme.textPrimary
            font.pixelSize: 16
            Layout.fillWidth: true
            leftPadding: 12
            rightPadding: 12
            topPadding: 8
            bottomPadding: 8
            background: Rectangle {
                color: Theme.bgElevated
                radius: 6
                border.width: 1
                border.color: hdrEnableCommand.activeFocus ? Theme.accent : Theme.borderStrong
            }
            onTextChanged: {
                if (root.appSettings) root.appSettings.hdrEnableCommand = text
            }
        }
        FlexButton {
            objectName: "testHdrEnableButton"
            variant: "secondary"
            text: "Test"
            minWidth: 80
            implicitHeight: 36
            font.pixelSize: 14
            buttonRadius: 6
            onClicked: root.runHdrCommandRequested(hdrEnableCommand.text)
        }
    }

    Text { text: "HDR Disable Command"; color: Theme.textMuted; font.pixelSize: 14; Layout.topMargin: 10 }
    RowLayout {
        Layout.fillWidth: true
        Layout.maximumWidth: 780
        spacing: 10
        TextField {
            id: hdrDisableCommand
            objectName: "hdrDisableCommand"
            text: root.appSettings ? (root.appSettings.hdrDisableCommand || "kscreen-doctor output.DP-1.hdr.disable output.DP-1.wcg.disable") : "kscreen-doctor output.DP-1.hdr.disable output.DP-1.wcg.disable"
            color: Theme.textPrimary
            font.pixelSize: 16
            Layout.fillWidth: true
            leftPadding: 12
            rightPadding: 12
            topPadding: 8
            bottomPadding: 8
            background: Rectangle {
                color: Theme.bgElevated
                radius: 6
                border.width: 1
                border.color: hdrDisableCommand.activeFocus ? Theme.accent : Theme.borderStrong
            }
            onTextChanged: {
                if (root.appSettings) root.appSettings.hdrDisableCommand = text
            }
        }
        FlexButton {
            objectName: "testHdrDisableButton"
            variant: "secondary"
            text: "Test"
            minWidth: 80
            implicitHeight: 36
            font.pixelSize: 14
            buttonRadius: 6
            onClicked: root.runHdrCommandRequested(hdrDisableCommand.text)
        }
    }

    Item { Layout.fillHeight: true }
}
