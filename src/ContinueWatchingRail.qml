import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

Item {
    id: cwRoot
    implicitWidth: contentColumn.implicitWidth
    implicitHeight: contentColumn.implicitHeight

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
    property var serverNode: null
    property bool _initialized: false

    function updateServerNode() {
        var cm = (rootApp && rootApp.controller) ? rootApp.controller.connectionManager : null;
        serverNode = (cm && serverName !== "") ? cm.getServer(serverName) : null;
    }

    signal railLoaded(bool isLatest)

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
        onRequestFailed: function(op, status, err) {
            if (cwRoot.rootApp && cwRoot.rootApp.controller && typeof cwRoot.rootApp.controller.handleModelRequestFailed === "function") {
                cwRoot.rootApp.controller.handleModelRequestFailed(op, status, err);
            }
        }
    }

    function refresh() {
        var cm = (rootApp && rootApp.controller) ? rootApp.controller.connectionManager : null;
        var primaryUrl = cm ? cm.activeUrl : "";
        var primaryToken = PlexUrlHelper.resolvePrimaryToken(cm, rootApp ? rootApp.appSettings : null);
        var overrideUrl = PlexUrlHelper.resolveNodeUrl(cm, serverName, serverUrl);
        var effectiveUrl = overrideUrl !== "" ? overrideUrl : primaryUrl;
        if (effectiveUrl === "") {
            retryTimer.restart();
            return false;
        }
        var ep = PlexUrlHelper.resolveServerEndpoint(overrideUrl, serverToken, primaryUrl, primaryToken);
        if (ep) {
            delegateCwModel.fetchEndpoint(ep.url, ep.token, "/library/onDeck");
            return true;
        }
        return false;
    }

    onRootAppChanged: {
        updateServerNode();
        if (_initialized) refresh();
    }
    onServerNameChanged: {
        updateServerNode();
        if (_initialized) refresh();
    }
    Connections {
        target: rootApp && rootApp.controller && rootApp.controller.connectionManager ? rootApp.controller.connectionManager : null
        function onActiveUrlChanged() {
            if (cwRoot._initialized && target && target.activeUrl !== "") {
                cwRoot.refresh();
            }
        }
        function onServersChanged() {
            var prevNode = cwRoot.serverNode;
            var prevActiveUrl = prevNode ? prevNode.activeUrl : "";
            cwRoot.updateServerNode();
            var nextNode = cwRoot.serverNode;
            var nextActiveUrl = nextNode ? nextNode.activeUrl : "";
            if (cwRoot._initialized && nextNode !== null && nextActiveUrl !== "" && (nextNode !== prevNode || nextActiveUrl !== prevActiveUrl)) {
                cwRoot.refresh();
            }
        }
    }
    Connections {
        target: cwRoot.serverNode
        function onActiveUrlChanged() {
            if (cwRoot._initialized && cwRoot.serverNode && cwRoot.serverNode.activeUrl !== "") {
                cwRoot.refresh();
            }
        }
    }
    onServerUrlChanged: if (_initialized) refresh()
    
    Timer {
        id: retryTimer
        interval: 1000
        repeat: false
        onTriggered: cwRoot.refresh()
    }

    Component.onCompleted: {
        updateServerNode();
        _initialized = true;
        refresh();
    }

    ColumnLayout {
        id: contentColumn
        anchors.fill: parent
        spacing: 10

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
}
