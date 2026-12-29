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

    ServerOfflineOverlay {
        connectionManager: railRoot.rootApp ? railRoot.rootApp.controller.connectionManager : null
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
        var cm = (rootApp && rootApp.controller) ? rootApp.controller.connectionManager : null;
        serverNode = (cm && serverName !== "") ? cm.getServer(serverName) : null;
    }

    signal railLoaded(bool isLatest)

    PlexModel {
        id: delegateRecentModel
        objectName: "delegateRecentModel"
        connectionManager: railRoot.rootApp && railRoot.rootApp.controller ? railRoot.rootApp.controller.connectionManager : null
        onEndpointLoaded: function(isLatest) {
            railRoot.railLoaded(isLatest);
        }
        onRequestFailed: function(op, status, err) {
            if (railRoot.rootApp && railRoot.rootApp.controller && typeof railRoot.rootApp.controller.handleModelRequestFailed === "function") {
                railRoot.rootApp.controller.handleModelRequestFailed(op, status, err);
            }
        }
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
        


        var cm = (rootApp && rootApp.controller) ? rootApp.controller.connectionManager : null;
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
        target: rootApp && rootApp.controller && rootApp.controller.connectionManager ? rootApp.controller.connectionManager : null
        function onActiveUrlChanged() {
            if (railRoot._initialized && target && target.activeUrl !== "") {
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
        color: "white"
        font.pixelSize: 22
        font.bold: true
        Layout.leftMargin: 20
        visible: delegateRecentList.count > 0
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 330
        Layout.leftMargin: 20
        visible: delegateRecentList.count > 0

        ListView {
            id: delegateRecentList
            objectName: "recentlyAddedList"
            anchors.fill: parent
            orientation: ListView.Horizontal
            spacing: 20
            model: delegateRecentModel
            delegate: movieDelegate
            clip: true
            interactive: false
            
            Behavior on contentX {
                NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
            }
        }

        HoverHandler { id: delegateRecentHover }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 50
            color: delegateRecentLeftHover.hovered ? Theme.scrimDark : Theme.scrimMedium
            visible: delegateRecentList.contentX > 0
            opacity: delegateRecentHover.hovered ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Text {
                anchors.centerIn: parent
                text: "❮"
                color: (rootApp && delegateRecentLeftHover.hovered) ? rootApp.plexOrange : "white"
                font.pixelSize: 32
                font.bold: true
            }
            
            HoverHandler { id: delegateRecentLeftHover }
            MouseArea {
                anchors.fill: parent
                onClicked: delegateRecentList.contentX = Math.max(0, delegateRecentList.contentX - 880)
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 50
            color: delegateRecentRightHover.hovered ? Theme.scrimDark : Theme.scrimMedium
            visible: delegateRecentList.contentWidth > delegateRecentList.width && delegateRecentList.contentX < (delegateRecentList.contentWidth - delegateRecentList.width)
            opacity: delegateRecentHover.hovered ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Text {
                anchors.centerIn: parent
                text: "❯"
                color: (rootApp && delegateRecentRightHover.hovered) ? rootApp.plexOrange : "white"
                font.pixelSize: 32
                font.bold: true
            }
            
            HoverHandler { id: delegateRecentRightHover }
            MouseArea {
                anchors.fill: parent
                onClicked: delegateRecentList.contentX = Math.min(delegateRecentList.contentWidth - delegateRecentList.width, delegateRecentList.contentX + 880)
            }
        }
    }
    }
}
