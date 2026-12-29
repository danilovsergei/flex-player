import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Rectangle {
    id: overlayRect
    objectName: "serverOfflineOverlayRect"
    anchors.fill: parent
    z: 999
    visible: serverNode !== null && !serverNode.isOnline
    color: Theme.scrimHeavy

    property string serverName: ""
    property var serverNode: null
    property var connectionManager: null

    onServerNameChanged: updateNode()
    onConnectionManagerChanged: updateNode()

    Connections {
        target: overlayRect.connectionManager
        function onServersChanged() {
            overlayRect.updateNode();
        }
    }

    function updateNode() {
        if (serverName !== "" && connectionManager) {
            serverNode = connectionManager.getServer(serverName);
        } else {
            serverNode = null;
        }
    }

    Component.onCompleted: updateNode()

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = true }
    }

    Column {
        anchors.centerIn: parent
        spacing: 15

        Text {
            text: "❌"
            color: Theme.textPrimary
            font.pixelSize: 64
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: overlayRect.serverName ? "Server Offline: " + overlayRect.serverName : "Server Offline"
            color: Theme.textPrimary
            font.pixelSize: 28
            font.bold: true
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: "This content is currently unavailable."
            color: Theme.textSecondary
            font.pixelSize: 18
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }
}
