import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme

ColumnLayout {
    id: cwRoot

    ServerOfflineOverlay {
        connectionManager: cwRoot.rootApp ? cwRoot.rootApp.controller.connectionManager : null
        serverName: cwRoot.serverName
    }

    Layout.preferredWidth: 1200
    objectName: "continueWatchingRail_" + serverName
    property var rootApp
    property string serverName: ""
    property string serverUrl: ""
    property string serverToken: ""
    property Component movieDelegate
    property bool hasItems: delegateCwList.count > 0
    property bool _initialized: false

    signal railLoaded(bool isLatest)

    spacing: 10

    PlexModel {
        id: delegateCwModel
        objectName: "delegateCwModel"
        connectionManager: cwRoot.rootApp && cwRoot.rootApp.controller ? cwRoot.rootApp.controller.connectionManager : null
        onModelReset: {
            if (delegateCwList.width > 0 && delegateCwList.count > 0) {
                delegateCwList.forceLayout();
            }
        }
        onEndpointLoaded: function(isLatest) {
            cwRoot.railLoaded(isLatest);
        }
    }

    function refresh() {
        var cm = (rootApp && rootApp.controller) ? rootApp.controller.connectionManager : null;
        var node = (cm && serverName !== "") ? cm.getServer(serverName) : null;
        var activeUrl = (node && node.activeUrl !== "") ? node.activeUrl : (serverUrl !== "" ? serverUrl : (cm ? cm.activeUrl : ""));
        var token = serverToken !== "" ? serverToken : (rootApp && rootApp.appSettings ? rootApp.appSettings.token : "");
        if (activeUrl !== "" && token !== "") {
            delegateCwModel.fetchEndpoint(activeUrl, token, "/library/onDeck");
            return true;
        } else if (activeUrl === "") {
            retryTimer.restart();
        }
        return false;
    }

    onRootAppChanged: if (_initialized) refresh()
    Connections {
        target: rootApp && rootApp.controller && rootApp.controller.connectionManager ? rootApp.controller.connectionManager : null
        function onActiveUrlChanged() { cwRoot.refresh() }
    }
    onServerUrlChanged: if (_initialized) refresh()
    
    Timer {
        id: retryTimer
        interval: 1000
        repeat: false
        onTriggered: cwRoot.refresh()
    }

    Component.onCompleted: {
        _initialized = true;
        refresh();
    }

    Text {
        text: "Continue Watching" + (serverName !== "" ? " (" + serverName + ")" : "")
        color: "white"
        font.pixelSize: 24
        font.bold: true
        Layout.topMargin: 20
        Layout.leftMargin: 20
        visible: delegateCwList.count > 0
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 330
        Layout.leftMargin: 20
        visible: delegateCwList.count > 0

        ListView {
            id: delegateCwList
            objectName: "continueWatchingList"
            anchors.fill: parent
            orientation: ListView.Horizontal
            spacing: 20
            model: delegateCwModel
            delegate: movieDelegate
            clip: true
            interactive: false
            onWidthChanged: {
                if (width > 0 && count > 0) {
                    forceLayout();
                }
            }
            
            Behavior on contentX {
                NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
            }
        }

        HoverHandler { id: delegateCwHover }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 50
            color: delegateCwLeftHover.hovered ? Theme.scrimDark : Theme.scrimMedium
            visible: delegateCwList.contentX > 0
            opacity: delegateCwHover.hovered ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Text {
                anchors.centerIn: parent
                text: "❮"
                color: (rootApp && delegateCwLeftHover.hovered) ? rootApp.plexOrange : "white"
                font.pixelSize: 32
                font.bold: true
            }
            
            HoverHandler { id: delegateCwLeftHover }
            MouseArea {
                anchors.fill: parent
                onClicked: delegateCwList.contentX = Math.max(0, delegateCwList.contentX - 880)
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 50
            color: delegateCwRightHover.hovered ? Theme.scrimDark : Theme.scrimMedium
            visible: delegateCwList.contentWidth > delegateCwList.width && delegateCwList.contentX < (delegateCwList.contentWidth - delegateCwList.width)
            opacity: delegateCwHover.hovered ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Text {
                anchors.centerIn: parent
                text: "❯"
                color: (rootApp && delegateCwRightHover.hovered) ? rootApp.plexOrange : "white"
                font.pixelSize: 32
                font.bold: true
            }
            
            HoverHandler { id: delegateCwRightHover }
            MouseArea {
                anchors.fill: parent
                onClicked: delegateCwList.contentX = Math.min(delegateCwList.contentWidth - delegateCwList.width, delegateCwList.contentX + 880)
            }
        }
    }
}
