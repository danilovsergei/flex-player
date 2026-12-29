import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: root
    spacing: 25

    property var appSettings: null
    property var connectionManager: null
    property var plexAuth: null
    property var localServersList: []
    property bool isPreviewList: false
    property bool authTokenExpired: false
    property int connectionState: 0
    property string connectionError: ""
    property bool connectionErrorRaw: false

    property alias tokenField: tokenField
    property alias discoverStatusText: discoverStatusText

    signal tokenEdited()
    signal refreshServersRequested(string token, bool isUnsavedPreview)
    signal serverListUpdated(var updatedList)
    signal testServerRequested(var serverData)
    signal closeRequested()
    signal saveRequested(string token)

    Text {
        text: "Login Configuration"
        color: Theme.textPrimary
        font.pixelSize: 32
        font.bold: true
        Layout.bottomMargin: 10
    }

    ColumnLayout {
        spacing: 8
        Text { text: "Plex API Token"; color: Theme.textMuted; font.pixelSize: 14 }
        RowLayout {
            spacing: 15
            TextField {
                id: tokenField
                objectName: "tokenField"
                Layout.preferredWidth: 450
                placeholderText: "Paste your Plex token here"
                placeholderTextColor: Theme.textSecondary
                text: root.appSettings ? root.appSettings.token : ""
                color: Theme.textPrimary
                font.pixelSize: 16
                background: Rectangle {
                    color: Theme.bgElevated
                    radius: 8
                    border.width: 1
                    border.color: tokenField.activeFocus ? Theme.accent : (root.authTokenExpired ? Theme.danger : Theme.borderStrong)
                }
                leftPadding: 15
                rightPadding: 15
                topPadding: 10
                bottomPadding: 10
                onTextEdited: root.tokenEdited()
            }
            FlexButton {
                objectName: "getFromPlexButton"
                variant: "primary"
                text: "Login with Plex"
                minWidth: 160
                implicitHeight: 44
                onClicked: if (root.plexAuth) root.plexAuth.requestPin()
            }
        }
    }

    ColumnLayout {
        spacing: 15
        Layout.topMargin: 10
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Servers"; color: Theme.textPrimary; font.pixelSize: 22; font.bold: true; Layout.fillWidth: true }
            Button {
                id: refreshServersBtn
                text: "🔄 Refresh"
                visible: tokenField.text !== ""
                hoverEnabled: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: root.refreshServersRequested(tokenField.text, root.appSettings && tokenField.text !== root.appSettings.token)
                background: Rectangle { color: "transparent" }
                contentItem: Text {
                    text: refreshServersBtn.text
                    color: refreshServersBtn.hovered ? Theme.accentHover : Theme.accent
                    font.pixelSize: 14
                    font.bold: true
                }
            }
        }

        ListView {
            id: serverCheckList
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(root.localServersList.length * 50 + 10, 300)
            model: root.localServersList
            clip: true
            delegate: RowLayout {
                id: loginServerRow
                width: serverCheckList.width
                height: 45
                spacing: 15
                FlexCheckBox {
                    checked: modelData.enabled
                    enabled: !root.isPreviewList
                    onClicked: {
                        if (root.isPreviewList) {
                            checked = Boolean(modelData.enabled)
                            return
                        }
                        var list = null
                        try {
                            var parsed = JSON.parse((root.appSettings && root.appSettings.serverList) ? root.appSettings.serverList : "[]")
                            if (Array.isArray(parsed)) {
                                list = parsed
                            } else {
                                console.warn("SettingsLoginTab: serverList JSON is not an array; aborting update")
                            }
                        } catch (e) {
                            console.warn("SettingsLoginTab: failed to parse serverList; aborting update:", e)
                        }
                        if (!list) {
                            checked = Boolean(modelData.enabled)
                            return
                        }
                        for (var i = 0; i < list.length; i++) {
                            if (list[i] && list[i].name === modelData.name) {
                                list[i].enabled = checked
                            }
                        }
                        if (root.appSettings) {
                            root.appSettings.serverList = JSON.stringify(list)
                        }
                        root.serverListUpdated(list)
                    }
                }
                property var serverNode: null
                property bool isOffline: serverNode ? !serverNode.isOnline : false

                function updateServerNode() {
                    serverNode = (root.connectionManager && modelData && modelData.name)
                        ? root.connectionManager.getServer(modelData.name)
                        : null;
                }

                Component.onCompleted: updateServerNode()

                Connections {
                    target: root.connectionManager
                    function onServersChanged() {
                        loginServerRow.updateServerNode();
                    }
                }
                Connections {
                    target: root
                    function onConnectionManagerChanged() {
                        loginServerRow.updateServerNode();
                    }
                }
                Text { text: "🖥️ " + modelData.name + (isOffline ? " ❌" : ""); color: isOffline ? Theme.textMuted : Theme.textPrimary; font.pixelSize: 18; Layout.fillWidth: true }
                FlexButton {
                    variant: "secondary"
                    text: "Test"
                    enabled: !root.isPreviewList
                    minWidth: 80
                    implicitHeight: 32
                    font.pixelSize: 13
                    buttonRadius: 6
                    onClicked: root.testServerRequested(modelData)
                }
            }
        }
    }

    Text {
        id: discoverStatusText
        objectName: "discoverStatusText"
        text: ""
        color: Theme.accent
        font.pixelSize: 14
        visible: text !== ""
    }

    RowLayout {
        objectName: "connectionStatusRow"
        Layout.fillWidth: true
        spacing: 10
        visible: root.connectionState !== 0
        Rectangle {
            Layout.preferredWidth: 12
            Layout.preferredHeight: 12
            radius: 6
            color: root.connectionState === 1 ? Theme.accent : (root.connectionState === 2 ? Theme.success : Theme.danger)
        }
        Text {
            objectName: "connectionStatusText"
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: root.connectionState === 1
                ? "Connecting..."
                : (root.connectionState === 2
                    ? "Connection Successful!"
                    : (root.connectionErrorRaw
                        ? root.connectionError
                        : "Connection Failed: " + root.connectionError))
            color: Theme.textPrimary
            font.pixelSize: 14
        }
    }

    TextField {
        id: serverUrlField
        objectName: "serverUrlField"
        visible: false
        text: root.appSettings ? root.appSettings.serverUrl : ""
    }

    RowLayout {
        Layout.topMargin: 20
        spacing: 15
        FlexButton {
            variant: "secondary"
            text: "Cancel"
            minWidth: 120
            onClicked: root.closeRequested()
        }
        FlexButton {
            id: saveSettingsButton
            objectName: "saveSettingsButton"
            variant: "primary"
            text: "Save & Apply"
            minWidth: 160
            onClicked: root.saveRequested(tokenField.text)
        }
    }

    Item { Layout.fillHeight: true }
}
