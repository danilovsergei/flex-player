import flex.plex 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

ColumnLayout {
    id: root
    objectName: "librariesTabCol"
    spacing: 20

    property var appSettings: null
    property var connectionManager: null
    property PlexModel allLibrariesModel: null
    property var localServersList: []
    property var rootApp: null
    property var localLibrariesMap: ({})

    signal closeRequested()
    signal applyLibrariesRequested()

    function getLibraryIcon(type) {
        if (type === "movie") return "🎬"
        if (type === "show") return "📺"
        if (type === "artist") return "🎵"
        if (type === "photo") return "📷"
        return "📁"
    }

    function loadLocalLibraries() {
        try {
            var raw = JSON.parse((root.appSettings && root.appSettings.enabledLibraries) ? root.appSettings.enabledLibraries : "{}");
            var filtered = {};
            var keys = Object.keys(raw);
            for (var i = 0; i < keys.length; i++) {
                if (keys[i].indexOf("_") !== -1) filtered[keys[i]] = raw[keys[i]];
            }
            localLibrariesMap = filtered;
        } catch (e) {
            localLibrariesMap = {};
        }
    }

    Component.onCompleted: loadLocalLibraries()

    onVisibleChanged: {
        if (visible) {
            loadLocalLibraries();
        }
    }

    Text { text: "Library Configuration"; color: "white"; font.pixelSize: 32; font.bold: true }
    Text { text: "Select which libraries to display on the Home screen:"; color: "gray"; font.pixelSize: 16 }

    ListView {
        id: serverLibrariesList
        objectName: "serverLibrariesList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: root.localServersList.filter(function(s) { return s.enabled })
        clip: true
        spacing: 30
        delegate: ColumnLayout {
            id: serverDelegateRoot
            width: serverLibrariesList.width
            spacing: 12

            property string serverUrl: ""
            property string serverName: modelData.name
            property bool isOwned: PlexUrlHelper.isOwnedServer(modelData)
            property string serverToken: (modelData.accessToken !== undefined && modelData.accessToken !== null && String(modelData.accessToken).trim() !== "")
                ? String(modelData.accessToken).trim()
                : (isOwned && root.appSettings && root.appSettings.token !== undefined && root.appSettings.token !== null
                    ? String(root.appSettings.token).trim()
                    : "")
            property string sourceTitle: modelData.sourceTitle !== undefined ? modelData.sourceTitle : ""

            property var serverNode: null
            property bool isOffline: serverNode ? !serverNode.isOnline : false
            property string fetchError: ""

            function updateServerNode() {
                serverNode = (root.connectionManager !== null && serverDelegateRoot.serverName !== "")
                    ? root.connectionManager.getServer(serverDelegateRoot.serverName)
                    : null;
            }

            onServerNameChanged: {
                updateServerNode();
                updateServerUrl();
            }

            Connections {
                target: root
                function onConnectionManagerChanged() {
                    serverDelegateRoot.updateServerNode();
                    if (root.connectionManager) {
                        serverDelegateRoot.updateServerUrl();
                    }
                }
            }

            Connections {
                target: root.connectionManager
                function onActiveUrlChanged() {
                    if (root.connectionManager && root.connectionManager.activeUrl !== "") {
                        serverDelegateRoot.updateServerUrl();
                    }
                }
                function onServersChanged() {
                    serverDelegateRoot.updateServerNode();
                    if (serverDelegateRoot.serverNode !== null && serverDelegateRoot.serverNode.activeUrl !== "") {
                        serverDelegateRoot.updateServerUrl();
                    }
                }
            }

            Connections {
                target: serverDelegateRoot.serverNode
                function onActiveUrlChanged() {
                    if (serverDelegateRoot.serverNode && serverDelegateRoot.serverNode.activeUrl !== "") {
                        serverDelegateRoot.updateServerUrl();
                    }
                }
            }

            function updateServerUrl() {
                var liveNodeUrl = PlexUrlHelper.resolveNodeUrl(root.connectionManager, serverDelegateRoot.serverName, "");
                if (liveNodeUrl !== "") {
                    serverUrl = liveNodeUrl;
                    return;
                }
                var hasController = (root.rootApp !== null && root.rootApp !== undefined && root.rootApp.controller);
                var hasConnManager = (root.connectionManager !== null && root.connectionManager !== undefined);
                var knownUrl = "";
                if (hasController && root.rootApp.controller.activeServersList) {
                    for (var j = 0; j < root.rootApp.controller.activeServersList.length; j++) {
                        if (root.rootApp.controller.activeServersList[j].serverName === serverDelegateRoot.serverName) {
                            knownUrl = root.rootApp.controller.activeServersList[j].serverUrl;
                            break;
                        }
                    }
                }
                if (knownUrl === "" && hasConnManager && root.connectionManager.activeUrl !== "") {
                    var activeU = root.connectionManager.activeUrl;
                    var activeOrigin = PlexUrlHelper.extractOrigin(activeU);
                    var activeHostPort = PlexUrlHelper.extractHostPort(activeOrigin);
                    var isThisServer = false;
                    if (activeOrigin !== "" && modelData.connections) {
                        for (var k = 0; k < modelData.connections.length; k++) {
                            var conn = modelData.connections[k];
                            if (!conn) continue;
                            if (conn.uri && PlexUrlHelper.extractOrigin(conn.uri) === activeOrigin) {
                                isThisServer = true;
                                break;
                            }
                            if (conn.uri) {
                                var sanitizedConn = PlexUrlHelper.sanitizePlexDirectUrl(conn.uri, conn.address, conn.port);
                                if (sanitizedConn !== "" && PlexUrlHelper.extractOrigin(sanitizedConn) === activeOrigin) {
                                    isThisServer = true;
                                    break;
                                }
                            }
                            if (conn.address && conn.address !== "") {
                                var connPort = (conn.port !== undefined && conn.port !== null && conn.port !== "") ? conn.port : 32400;
                                if ((conn.address + ":" + connPort).toLowerCase() === activeHostPort) {
                                    isThisServer = true;
                                    break;
                                }
                            }
                        }
                    }
                    if (isThisServer) {
                        knownUrl = activeU;
                    }
                }
                if (knownUrl !== "") {
                    serverUrl = knownUrl;
                    return;
                }

                if (modelData.connections && modelData.connections.length > 0) {
                    for (var i = 0; i < modelData.connections.length; i++) {
                        var c = modelData.connections[i];
                        if (c.local && PlexUrlHelper.isPrivateIpv4(c.address)) {
                            serverUrl = PlexUrlHelper.resolveConnectionUrl(c);
                            return;
                        }
                    }
                    var fb = modelData.connections[0];
                    serverUrl = PlexUrlHelper.resolveConnectionUrl(fb);
                    return;
                }
                serverUrl = "";
            }

            Component.onCompleted: {
                updateServerNode();
                updateServerUrl();
            }

            Text {
                text: "📁 Server: " + serverDelegateRoot.serverName + (serverDelegateRoot.isOwned ? "" : " (Shared by " + serverDelegateRoot.sourceTitle + ")") + (serverDelegateRoot.isOffline ? " ❌" : "");
                color: serverDelegateRoot.isOffline ? Theme.textMuted : Theme.accent;
                font.pixelSize: 22;
                font.bold: true
            }

            Text {
                text: "❌ Server unreachable. Please check connection."
                color: Theme.danger
                font.pixelSize: 16
                font.italic: true
                visible: serverDelegateRoot.isOffline
                Layout.leftMargin: 30
            }

            Text {
                objectName: "serverLibrariesErrorText"
                text: "❌ " + serverDelegateRoot.fetchError
                color: Theme.danger
                font.pixelSize: 15
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.leftMargin: 30
                visible: !serverDelegateRoot.isOffline && serverDelegateRoot.fetchError !== ""
            }

            PlexModel {
                id: serverLibrariesModel
                // DO NOT assign connectionManager here, otherwise speculative local fetches will poison the global ConnectionManager state

                function tryFetch() {
                    if (serverDelegateRoot.serverUrl !== "" && serverDelegateRoot.serverToken !== "") {
                        serverDelegateRoot.fetchError = "";
                        fetchEndpoint(serverDelegateRoot.serverUrl, serverDelegateRoot.serverToken, "/library/sections");
                    }
                }

                onModelReset: {
                    serverDelegateRoot.fetchError = "";
                }

                onRequestFailed: function(op, status, err) {
                    var detail = (err && err !== "") ? err : "Request failed";
                    if (status > 0 && detail.indexOf("HTTP " + status) !== 0) {
                        detail = "HTTP " + status + ": " + detail;
                    }
                    serverDelegateRoot.fetchError = "Failed to load libraries (" + detail + ").";
                }

                Component.onCompleted: tryFetch()
            }

            Connections {
                target: serverDelegateRoot
                function onServerUrlChanged() {
                    serverLibrariesModel.tryFetch();
                }
                function onServerTokenChanged() {
                    serverLibrariesModel.tryFetch();
                }
            }

            Repeater {
                model: serverLibrariesModel
                delegate: RowLayout {
                    objectName: "libraryRow"
                    visible: !serverDelegateRoot.isOffline
                    Layout.leftMargin: 30
                    spacing: 15

                    property string uniqueKey: serverDelegateRoot.serverName + "_" + model.ratingKey

                    FlexCheckBox {
                        objectName: "libraryCheckbox"
                        enabled: model.type === "movie" || model.type === "show" || model.type === "season" || model.type === "artist"
                        checked: !!root.localLibrariesMap[uniqueKey]
                        onToggled: {
                            var map = Object.assign({}, root.localLibrariesMap)
                            if (checked) {
                                map[uniqueKey] = {
                                    "id": model.ratingKey,
                                    "type": model.type,
                                    "title": model.title,
                                    "serverName": serverDelegateRoot.serverName,
                                    "serverUrl": serverDelegateRoot.serverUrl,
                                    "serverToken": serverDelegateRoot.serverToken
                                }
                            } else {
                                delete map[uniqueKey]
                            }
                            root.localLibrariesMap = map
                        }
                    }
                    Text { text: root.getLibraryIcon(model.type) + " " + model.title; color: "white"; font.pixelSize: 18 }
                    Text {
                        objectName: "unsupportedWarning"
                        text: " (Not supported yet)"
                        color: Theme.danger
                        font.pixelSize: 14
                        font.italic: true
                        visible: model.type !== "movie" && model.type !== "show" && model.type !== "season" && model.type !== "artist"
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.borderSubtle; Layout.topMargin: 10 }
        }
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
            id: saveLibrariesButton
            objectName: "saveLibrariesButton"
            variant: "primary"
            text: "Save & Apply"
            minWidth: 160
            onClicked: {
                if (root.appSettings) {
                    root.appSettings.enabledLibraries = JSON.stringify(root.localLibrariesMap)
                }
                root.applyLibrariesRequested()
            }
        }
    }
}
