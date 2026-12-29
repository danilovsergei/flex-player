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

    Text { text: "Playback Configuration"; color: "white"; font.pixelSize: 32; font.bold: true; Layout.bottomMargin: 10 }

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
            color: "#FF5252"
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
                color: "#000000"
                radius: 4
                border.color: "#FF5252"
                border.width: 1
            }
            color: "#00FF00"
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

    Text { text: "HDR Enable Command"; color: "#9A9A9A"; font.pixelSize: 14; Layout.topMargin: 10 }
    RowLayout {
        Layout.fillWidth: true
        Layout.maximumWidth: 780
        spacing: 10
        TextField {
            id: hdrEnableCommand
            objectName: "hdrEnableCommand"
            text: root.appSettings ? (root.appSettings.hdrEnableCommand || "kscreen-doctor output.DP-1.hdr.enable") : "kscreen-doctor output.DP-1.hdr.enable"
            color: "white"
            font.pixelSize: 16
            Layout.fillWidth: true
            leftPadding: 12
            rightPadding: 12
            topPadding: 8
            bottomPadding: 8
            background: Rectangle {
                color: "#2e2e2e"
                radius: 6
                border.width: 1
                border.color: hdrEnableCommand.activeFocus ? Theme.accent : "#666666"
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

    Text { text: "HDR Disable Command"; color: "#9A9A9A"; font.pixelSize: 14; Layout.topMargin: 10 }
    RowLayout {
        Layout.fillWidth: true
        Layout.maximumWidth: 780
        spacing: 10
        TextField {
            id: hdrDisableCommand
            objectName: "hdrDisableCommand"
            text: root.appSettings ? (root.appSettings.hdrDisableCommand || "kscreen-doctor output.DP-1.hdr.disable") : "kscreen-doctor output.DP-1.hdr.disable"
            color: "white"
            font.pixelSize: 16
            Layout.fillWidth: true
            leftPadding: 12
            rightPadding: 12
            topPadding: 8
            bottomPadding: 8
            background: Rectangle {
                color: "#2e2e2e"
                radius: 6
                border.width: 1
                border.color: hdrDisableCommand.activeFocus ? Theme.accent : "#666666"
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
