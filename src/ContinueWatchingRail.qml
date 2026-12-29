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

    readonly property var _ctrl: rootApp ? rootApp.controller : null
    readonly property var _connMgr: _ctrl ? _ctrl.connectionManager : null

    ServerOfflineOverlay {
        connectionManager: cwRoot._connMgr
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
        var cm = cwRoot._connMgr;
        serverNode = (cm && serverName !== "") ? cm.getServer(serverName) : null;
    }

    signal railLoaded(bool isLatest)

    PlexModel {
        id: delegateCwModel
        objectName: "delegateCwModel"
        connectionManager: cwRoot._connMgr
        onModelReset: {
            if (delegateCwList.width > 0 && delegateCwList.count > 0) {
                delegateCwList.forceLayout();
            }
        }
        onEndpointLoaded: function(isLatest) {
            cwRoot.railLoaded(isLatest);
        }
        onRequestFailed: function(op, status, err) {
            if (cwRoot._ctrl && typeof cwRoot._ctrl.handleModelRequestFailed === "function") {
                cwRoot._ctrl.handleModelRequestFailed(op, status, err);
            }
        }
    }

    function refresh() {
        var cm = cwRoot._connMgr;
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
        target: cwRoot._connMgr
        function onActiveUrlChanged() {
            var cm = cwRoot._connMgr;
            if (cwRoot._initialized && cm && cm.activeUrl !== "") {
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
        color: Theme.textPrimary
        font.pixelSize: 24
        font.bold: true
        Layout.topMargin: 20
        Layout.leftMargin: 20
        visible: delegateCwList.count > 0
    }

    PosterRailList {
        id: delegateCwList
        Layout.fillWidth: true
        Layout.preferredHeight: 330
        Layout.leftMargin: 20
        visible: delegateCwList.count > 0
        listObjectName: "continueWatchingList"
        model: delegateCwModel
        delegate: cwRoot.movieDelegate
        accentColor: Theme.accent
        forceLayoutOnWidthChange: true
    }
    }
}
