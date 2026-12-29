import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

Item {
    id: railRoot
    implicitWidth: contentColumn.implicitWidth
    implicitHeight: contentColumn.implicitHeight

    readonly property var _ctrl: rootApp ? rootApp.controller : null
    readonly property var _connMgr: _ctrl ? _ctrl.connectionManager : null

    ServerOfflineOverlay {
        connectionManager: railRoot._connMgr
        serverName: railRoot.serverName
    }

    Layout.preferredWidth: 1200
    objectName: "libraryRail_" + libraryId
    property var rootApp
    property string libraryTitle: ""
    property string libraryId: ""
    property string libraryType: ""
    property string serverName: ""
    property string serverUrl: ""
    property string serverToken: ""
    
    property string customEndpoint: ""
    property string customTitle: ""
    property string lastFetchedEndpoint: ""
    property Component movieDelegate
    property bool hasItems: delegateRecentList.count > 0
    property var serverNode: null
    property bool _initialized: false

    function updateServerNode() {
        var cm = railRoot._connMgr;
        serverNode = (cm && serverName !== "") ? cm.getServer(serverName) : null;
    }

    signal railLoaded(bool isLatest)

    PlexModel {
        id: delegateRecentModel
        objectName: "delegateRecentModel"
        connectionManager: railRoot._connMgr
        onEndpointLoaded: function(isLatest) {
            railRoot.railLoaded(isLatest);
        }
        onRequestFailed: function(op, status, err) {
            if (railRoot._ctrl && typeof railRoot._ctrl.handleModelRequestFailed === "function") {
                railRoot._ctrl.handleModelRequestFailed(op, status, err);
            }
        }
    }

    function resetSession() {
        retryTimer.stop();
        lastFetchedEndpoint = "";
        delegateRecentModel.resetSession();
    }

    function refresh() {
        if (!rootApp || !libraryId || libraryId === "" || libraryId === "undefined") {
            return false;
        }
        
        var endpoint = "";
        if (customEndpoint !== "") {
            endpoint = customEndpoint;
        } else if (libraryType === "show") {
            endpoint = "/library/sections/" + libraryId + "/all?type=2&sort=addedAt:desc";
        } else if (libraryType === "artist") {
            endpoint = "/library/sections/" + libraryId + "/all?type=9&sort=addedAt:desc";
        } else {
            endpoint = "/library/sections/" + libraryId + "/all?type=1&sort=addedAt:desc";
        }
        
        lastFetchedEndpoint = endpoint;
        


        var cm = railRoot._connMgr;
        var primaryUrl = cm ? cm.activeUrl : "";
        var primaryToken = PlexUrlHelper.resolvePrimaryToken(cm, rootApp ? rootApp.appSettings : null);
        var overrideUrl = PlexUrlHelper.resolveNodeUrl(cm, serverName, serverUrl);
        var resolvedUrl = overrideUrl !== "" ? overrideUrl : primaryUrl;
        if (resolvedUrl === "") {
            retryTimer.restart();
            return false;
        }
        var ep = PlexUrlHelper.resolveServerEndpoint(overrideUrl, serverToken, primaryUrl, primaryToken);
        if (ep) {
            delegateRecentModel.fetchEndpoint(ep.url, ep.token, endpoint);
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
        target: railRoot._connMgr
        function onActiveUrlChanged() {
            var cm = railRoot._connMgr;
            if (railRoot._initialized && cm && cm.activeUrl !== "") {
                railRoot.refresh();
            }
        }
        function onServersChanged() {
            var prevNode = railRoot.serverNode;
            var prevActiveUrl = prevNode ? prevNode.activeUrl : "";
            railRoot.updateServerNode();
            var nextNode = railRoot.serverNode;
            var nextActiveUrl = nextNode ? nextNode.activeUrl : "";
            if (railRoot._initialized && nextNode !== null && nextActiveUrl !== "" && (nextNode !== prevNode || nextActiveUrl !== prevActiveUrl)) {
                railRoot.refresh();
            }
        }
    }
    Connections {
        target: railRoot.serverNode
        function onActiveUrlChanged() {
            if (railRoot._initialized && railRoot.serverNode && railRoot.serverNode.activeUrl !== "") {
                railRoot.refresh();
            }
        }
    }
    onLibraryIdChanged: if (_initialized) refresh()
    onLibraryTypeChanged: if (_initialized) refresh()
    onLibraryTitleChanged: if (_initialized) refresh()
    
    Timer {
        id: retryTimer
        objectName: "retryTimer"
        interval: 1000
        repeat: false
        onTriggered: railRoot.refresh()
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
        text: customTitle !== "" ? customTitle : "Recently Added in " + libraryTitle
        color: Theme.textPrimary
        font.pixelSize: 22
        font.bold: true
        Layout.leftMargin: 20
        visible: delegateRecentList.count > 0
    }

    PosterRailList {
        id: delegateRecentList
        Layout.fillWidth: true
        Layout.preferredHeight: 330
        Layout.leftMargin: 20
        visible: delegateRecentList.count > 0
        listObjectName: "recentlyAddedList"
        model: delegateRecentModel
        delegate: railRoot.movieDelegate
        accentColor: Theme.accent
    }
    }
}
