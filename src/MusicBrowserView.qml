import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme
import "AppTabs.js" as AppTabs
import "PlexDetailsHelper.js" as PlexDetailsHelper
import "PlexUrlHelper.js" as PlexUrlHelper
import "MusicFolderTreeHelper.js" as MusicFolderTreeHelper

Item {
    id: root
    objectName: "musicBrowserView"
    focus: true

    property var rootApp: null

    FlexWheelHandler {
        objectName: "musicRecommendedWheelHandler"
        parent: musicRecommendedTab.flickable
        appSettings: root.appSettings
    }

    ServerOfflineOverlay {
        connectionManager: root.appCtrl ? root.appCtrl.connectionManager : null
        serverName: root.appCtrl ? root.appCtrl.currentServerName : ""
    }

    MusicBrowserMenus {
        id: browserMenus
        playlistQueue: playlistQueue
        rootApp: root.rootApp
        appCtrl: root.appCtrl
        appSettings: root.appSettings
        onLoadPlexPlaylistsRequested: root.loadPlexPlaylists()
        onRecursivelyAddFolderRequested: function(folderId, insertIndex) {
            root.recursivelyAddFolder(folderId, insertIndex);
        }
        onAddPlexPlaylistRequested: function(playlistId, insertIndex) {
            root.addPlexPlaylist(playlistId, insertIndex);
        }
    }

    property var appCtrl: root.rootApp ? root.rootApp.controller : null
    property var appSettings: root.rootApp ? root.rootApp.appSettings : null
    
    property color plexOrange: Theme.accent
    property int libraryTab: 0

    ListModel { id: treeModel }
    property int leftViewMode: 0
    property alias plexPlaylistsModel: playlistQueue.plexPlaylistsModel
    property alias treeListView: musicSidebarPanel.treeListView
    property alias plexPlaylistsListView: musicSidebarPanel.plexPlaylistsListView
    function loadPlexPlaylists() { playlistQueue.loadPlexPlaylists(); }
    property alias currentlyPlayingMediaUrl: playlistQueue.currentlyPlayingMediaUrl
    property alias currentlyPlayingIndex: playlistQueue.currentlyPlayingIndex
    property alias _isLoadingPlaylist: playlistQueue._isLoadingPlaylist
    function playTrackAtIndex(idx) { playlistQueue.playTrackAtIndex(idx); }

    function refreshRecommendedRails() {
        if (musicRecommendedTab && typeof musicRecommendedTab.refreshRails === "function") {
            musicRecommendedTab.refreshRails();
        }
    }

    function refreshRealtime(reason) {
        refreshRecommendedRails();
        if (reason === "timeline" || root.leftViewMode === 1) {
            loadPlexPlaylists();
        }
    }

    function resetSession() {
        root._treeLoadGen++;
        root._locateGen++;
        root._folderLoadGens = ({});
        _expandTimer.stop();
        root._pathToExpand = [];
        root._expandPathIndex = 0;
        root._expandRetries = 0;
        treeModel.clear();
        if (playlistQueue && typeof playlistQueue.resetSession === "function") {
            playlistQueue.resetSession();
        }
    }

    function refreshPage() {
        if (root.leftViewMode === 0 && appCtrl && appCtrl.currentLibraryId !== "") {
            loadFolder(appCtrl.currentLibraryId, "", 0, -1, "");
        } else if (root.leftViewMode === 1) {
            loadPlexPlaylists();
        }
        refreshRecommendedRails();
    }
    function deleteSelectedItems() { playlistQueue.deleteSelectedItems(); }
    function triggerShortcut(name) { playlistQueue.triggerShortcut(name); }
    function recursivelyAddFolder(id, idx) { playlistQueue.recursivelyAddFolder(id, idx); }

    function fetchAsync(endpoint, callback) {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager) {
            callback(null, "No server connection available");
            return;
        }
        appCtrl.connectionManager.requestJson("GET", ep.url + endpoint, ep.token, function(responseText, statusCode, errorString) {
            var res = null;
            var errDetail = "";
            if ((statusCode === undefined || statusCode === 200) && !(errorString && errorString !== "") && responseText) {
                try {
                    res = JSON.parse(responseText);
                } catch (e) {
                    console.warn("MusicBrowserView fetchAsync JSON parse error:", endpoint, e);
                    errDetail = "Invalid response";
                }
            } else {
                errDetail = (errorString && errorString !== "")
                    ? errorString
                    : (statusCode > 0 ? ("HTTP " + statusCode) : "Network error");
            }
            callback(res, errDetail);
        });
    }

    function locateTrackInTree(ratingKey) {
        root.leftViewMode = 0; // Switch to Folders
        var treeGen = root._treeLoadGen;
        var locateGen = ++root._locateGen;
        
        fetchAsync("/library/metadata/" + encodeURIComponent(ratingKey), function(meta, errDetail) {
            if (treeGen !== root._treeLoadGen || locateGen !== root._locateGen) return;
            if (errDetail && errDetail !== "") {
                if (appCtrl && typeof appCtrl.mutationError === "function") {
                    appCtrl.mutationError("Failed to locate track: " + errDetail);
                }
                return;
            }
            var metaItems = MusicFolderTreeHelper.extractMetadataItems(meta);
            if (!metaItems || metaItems.length === 0) {
                console.warn("Could not find track metadata");
                return;
            }
            var filePath = MusicFolderTreeHelper.extractTrackFilePath(metaItems[0]);
            if (!filePath) return;
            var parts = filePath.split("/").filter(function(p) { return p !== ""; });
            var libId = appCtrl ? appCtrl.currentLibraryId : "";
            if (!libId) return;

            fetchAsync("/library/sections/" + libId + "/folder", function(rootFoldersRaw, rootErr) {
                if (treeGen !== root._treeLoadGen || locateGen !== root._locateGen) return;
                if (rootErr && rootErr !== "") {
                    if (appCtrl && typeof appCtrl.mutationError === "function") {
                        appCtrl.mutationError("Failed to locate track: " + rootErr);
                    }
                    return;
                }
                var fList = MusicFolderTreeHelper.extractMetadataItems(rootFoldersRaw);
                if (!fList) return;
                var startIdx = MusicFolderTreeHelper.findMatchingRootIndex(parts, fList);
                if (startIdx === -1) {
                    console.warn("Could not match any path parts to root folders!");
                    return;
                }

                var pathNodes = [];
                var currentParent = "";
                function fetchNextLevel(k) {
                    if (treeGen !== root._treeLoadGen || locateGen !== root._locateGen) return;
                    if (k >= parts.length) {
                        if (pathNodes.length > 0) {
                            _pathToExpand = pathNodes;
                            _expandPathIndex = 0;
                            _expandRetries = 0;
                            _expandNextNode();
                        }
                        return;
                    }
                    var part = parts[k];
                    var endpoint = "/library/sections/" + libId + "/folder";
                    if (currentParent !== "") endpoint += "?parent=" + encodeURIComponent(currentParent);

                    fetchAsync(endpoint, function(levelData, levelErr) {
                        if (treeGen !== root._treeLoadGen || locateGen !== root._locateGen) return;
                        if (levelErr && levelErr !== "") {
                            if (appCtrl && typeof appCtrl.mutationError === "function") {
                                appCtrl.mutationError("Failed to locate track: " + levelErr);
                            }
                            return;
                        }
                        var items = MusicFolderTreeHelper.extractMetadataItems(levelData);
                        if (!items) { fetchNextLevel(parts.length); return; }

                        var matchedTrackKey = MusicFolderTreeHelper.matchTrackInLevel(items, ratingKey, filePath, part);
                        if (matchedTrackKey !== "") {
                            pathNodes.push({ ratingKey: matchedTrackKey });
                            fetchNextLevel(parts.length);
                            return;
                        }

                        var matchedFolderId = MusicFolderTreeHelper.matchFolderInLevel(items, part);
                        if (matchedFolderId !== "") {
                            pathNodes.push({ ratingKey: matchedFolderId });
                            currentParent = matchedFolderId;
                            fetchNextLevel(k + 1);
                        } else {
                            console.warn("Could not find part " + part + " in current directory");
                            fetchNextLevel(parts.length);
                        }
                    });
                }
                fetchNextLevel(startIdx);
            });
        });
    }

    property var _pathToExpand: []
    property int _expandPathIndex: 0
    property int _expandRetries: 0
    readonly property int _maxExpandRetries: 25
    property var _expandTimer: Timer {
        interval: 200
        repeat: false
        onTriggered: root._expandNextNode()
    }

    function _expandNextNode() {
        if (_expandPathIndex >= _pathToExpand.length) return;
        var targetKey = _pathToExpand[_expandPathIndex].ratingKey || _pathToExpand[_expandPathIndex].key || "";
        
        var foundIdx = -1;
        for (var i = 0; i < treeModel.count; i++) {
            var nId = treeModel.get(i).nodeId;
            if (nId === targetKey || nId.indexOf("parent=" + targetKey) !== -1) {
                foundIdx = i;
                break;
            }
        }
        
        if (foundIdx !== -1) {
            _expandRetries = 0;
            var node = treeModel.get(foundIdx);
            if (_expandPathIndex === _pathToExpand.length - 1) {
                treeListView.currentIndex = foundIdx;
                treeListView.positionViewAtIndex(foundIdx, ListView.Center);
                treeListView.forceActiveFocus();
                if (root.rootApp) {
                    root.rootApp.currentTab = AppTabs.Music; // Ensure tab is active
                }
            } else {
                if (!node.expanded) {
                    treeModel.setProperty(foundIdx, "expanded", true);
                    root.loadFolder(appCtrl.currentLibraryId, node.nodeId, node.depth + 1, foundIdx + 1, node.nodeId);
                    _expandTimer.start();
                    return;
                } else {
                    _expandPathIndex++;
                    _expandNextNode();
                }
            }
        } else {
            if (_expandRetries >= _maxExpandRetries) {
                console.warn("[MusicBrowserView] Stopping tree expansion after", _expandRetries, "retries for key:", targetKey);
                _expandRetries = 0;
                _pathToExpand = [];
                return;
            }
            _expandRetries++;
            _expandTimer.start();
        }
    }
    function addPlexPlaylist(id, idx) { playlistQueue.addPlexPlaylist(id, idx); }
    function getQueueRatingKeys() { return playlistQueue.getQueueRatingKeys(); }
    function saveQueueAsNewPlaylist(title) { playlistQueue.saveQueueAsNewPlaylist(title); }
    function replacePlaylistWithQueue(id) { playlistQueue.replacePlaylistWithQueue(id); }
    function appendQueueToPlaylist(id) { playlistQueue.appendQueueToPlaylist(id); }
    
    property int _treeLoadGen: 0
    property int _locateGen: 0
    property var _folderLoadGens: ({})

    function enqueueAndPlayTreeTrack(node) {
        var playUrl = (root.appCtrl && typeof root.appCtrl.resolveFreshMediaUrl === "function")
            ? root.appCtrl.resolveFreshMediaUrl(node.mediaUrl)
            : node.mediaUrl;
        playlistQueue.playlistModel.append({
            "title": node.title,
            "album": node.album !== undefined ? node.album : "",
            "artist": node.artist !== undefined ? node.artist : "",
            "mediaUrl": playUrl,
            "duration": node.duration,
            "isSelected": false,
            "ratingKey": node.nodeId || ""
        });
        playlistQueue.playTrackAtIndex(playlistQueue.playlistModel.count - 1);
    }
    onVisibleChanged: {
        if (visible) {
            if (treeModel.count === 0 && appCtrl && appCtrl.currentLibraryId !== "") {
                loadFolder(appCtrl.currentLibraryId, "", 0, -1, "");
            }
        }
    }


    Connections {
        target: appCtrl
        function onCurrentLibraryIdChanged() {
            root._treeLoadGen++;
            root._folderLoadGens = ({});
            treeModel.clear();
            if (root.visible && appCtrl && appCtrl.currentLibraryId !== "") {
                loadFolder(appCtrl.currentLibraryId, "", 0, -1, "");
            }
        }
    }

    function loadFolder(libId, parentId, depth, insertIndex, parentModelId) {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager) return;
        if (parentId === "" && insertIndex === -1) {
            root._treeLoadGen++;
            root._folderLoadGens = ({});
            treeModel.clear();
        }
        var gen = root._treeLoadGen;
        var folderGen = 0;
        if (insertIndex !== -1 && parentModelId !== "") {
            folderGen = (root._folderLoadGens[parentModelId] || 0) + 1;
            root._folderLoadGens[parentModelId] = folderGen;
        }
        var endpoint = "/library/sections/" + encodeURIComponent(libId) + "/folder";
        if (parentId !== "") {
            endpoint += "?parent=" + encodeURIComponent(parentId);
        }
        var url = ep.url;
        var token = ep.token;

        appCtrl.connectionManager.requestJson("GET", url + endpoint, token, function(responseText, statusCode, errorString) {
            if (gen !== root._treeLoadGen || !appCtrl || appCtrl.currentLibraryId !== libId) return;
            if (insertIndex !== -1 && parentModelId !== "" && folderGen !== (root._folderLoadGens[parentModelId] || 0)) return;
            if ((statusCode !== undefined && statusCode !== 200) || (errorString && errorString !== "") || !responseText) {
                var detail = (errorString && errorString !== "")
                    ? errorString
                    : (statusCode > 0 ? ("HTTP " + statusCode) : "Network error");
                console.warn("MusicBrowserView loadFolder error:", endpoint, detail);
                if (appCtrl && typeof appCtrl.mutationError === "function") {
                    appCtrl.mutationError("Failed to load music folder: " + detail);
                }
                return;
            }
            var json = null;
            try {
                json = JSON.parse(responseText);
            } catch (e) {
                console.warn("MusicBrowserView loadFolder JSON parse error:", endpoint, e);
                if (appCtrl && typeof appCtrl.mutationError === "function") {
                    appCtrl.mutationError("Failed to load music folder: Invalid response");
                }
                return;
            }
            var effectiveInsertIndex = -1;
            if (insertIndex !== -1) {
                var parentIdx = -1;
                for (var pi = 0; pi < treeModel.count; pi++) {
                    var candidateParent = treeModel.get(pi);
                    if (candidateParent && candidateParent.isFolder && candidateParent.nodeId === parentModelId) {
                        parentIdx = pi;
                        break;
                    }
                }
                if (parentIdx === -1 || !treeModel.get(parentIdx).expanded) return;
                effectiveInsertIndex = parentIdx + 1;
            }
            var items = MusicFolderTreeHelper.extractFolderItems(json);
            var offset = 0;
            for (var i = 0; i < items.length; i++) {
                var node = MusicFolderTreeHelper.parseFolderChildItem(items[i], depth, parentModelId, url, token, function(it) {
                    return playlistQueue.parseTrackMetadata(it);
                });
                if (effectiveInsertIndex === -1) {
                    treeModel.append(node);
                } else {
                    treeModel.insert(effectiveInsertIndex + offset, node);
                    offset++;
                }
            }
        });
    }
    
    function collapseNode(index) {
        var collapsedNode = treeModel.get(index);
        if (collapsedNode && collapsedNode.nodeId) {
            root._folderLoadGens[collapsedNode.nodeId] = (root._folderLoadGens[collapsedNode.nodeId] || 0) + 1;
        }
        var targetDepth = collapsedNode.depth;
        var i = index + 1;
        while (i < treeModel.count) {
            if (treeModel.get(i).depth > targetDepth) {
                treeModel.remove(i, 1);
            } else {
                break;
            }
        }
        treeModel.setProperty(index, "expanded", false);
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        LibrarySectionHeader {
            title: root.appCtrl ? root.appCtrl.currentLibraryTitle : "Music"
            currentTab: root.libraryTab
            accentColor: root.plexOrange
            tabs: [
                { label: "Player", objectName: "playerTab", visible: true },
                { label: "Recommended", objectName: "recommendedTab", visible: true }
            ]
            onTabSelected: function(idx) { root.libraryTab = idx; }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.libraryTab

            SplitView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                handle: Rectangle {
                    implicitWidth: 1
                    color: SplitHandle.hovered || SplitHandle.pressed ? Theme.accent : Theme.border
                }
        
        MusicLibrarySidebarPanel {
            id: musicSidebarPanel
            SplitView.preferredWidth: 350
            SplitView.minimumWidth: 200
            treeDataModel: treeModel
            playlistsDataModel: playlistQueue.plexPlaylistsModel
            appSettings: root.appSettings
            globalOverlay: globalOverlay
            leftViewMode: root.leftViewMode
            onLeftViewModeRequested: function(mode) {
                root.leftViewMode = mode;
                if (mode === 1 && plexPlaylistsModel.count === 0) {
                    root.loadPlexPlaylists();
                }
            }
            onFolderToggled: function(rowIndex, expanded, parentId, depth, nodeId) {
                if (expanded) {
                    root.collapseNode(rowIndex);
                } else {
                    treeModel.setProperty(rowIndex, "expanded", true);
                    root.loadFolder(root.appCtrl.currentLibraryId, parentId, depth + 1, rowIndex + 1, nodeId);
                }
            }
            onTrackDoubleClicked: function(trackNode) {
                root.enqueueAndPlayTreeTrack(trackNode);
            }
            onTrackSingleClicked: function(trackNode) {
                root.enqueueAndPlayTreeTrack(trackNode);
            }
            onFolderContextMenuRequested: function(folderId, folderTitle) {
                browserMenus.openFolderMenu(folderId, folderTitle);
            }
            onTrackContextMenuRequested: function(trackNode) {
                browserMenus.openTrackMenu(trackNode);
            }
            onPlaylistContextMenuRequested: function(playlistId, playlistTitle) {
                browserMenus.openPlaylistMenu(playlistId, playlistTitle);
            }
        }
        
        PlaylistQueueView {
            id: playlistQueue
            SplitView.fillWidth: true
            rootApp: root.rootApp
            appCtrl: root.appCtrl
            appSettings: root.appSettings
            onLocateTrackInTreeRequested: function(rk) {
                root.locateTrackInTree(rk);
            }
        }
    }
    
    MusicRecommendedTab {
        id: musicRecommendedTab
        Layout.fillWidth: true
        Layout.fillHeight: true
        rootApp: root.rootApp
        appCtrl: root.appCtrl
    }
    } // StackLayout
    } // ColumnLayout

    Item {
        id: globalOverlay
        anchors.fill: parent
        z: 998
        property var activeDragItem: null

        function syncDragVisualPosition() {
            if (!globalOverlay.activeDragItem) {
                globalDragVisual.x = 0;
                globalDragVisual.y = 0;
                return;
            }
            var pt = globalOverlay.activeDragItem.mapToItem(globalOverlay, 0, 0);
            globalDragVisual.x = pt.x;
            globalDragVisual.y = pt.y;
        }

        onActiveDragItemChanged: syncDragVisualPosition()

        Connections {
            target: globalOverlay.activeDragItem
            function onXChanged() { globalOverlay.syncDragVisualPosition() }
            function onYChanged() { globalOverlay.syncDragVisualPosition() }
        }

        Rectangle {
            id: globalDragVisual
            objectName: "globalDragVisual"
            visible: globalOverlay.activeDragItem !== null && globalOverlay.activeDragItem.Drag.active
            width: globalOverlay.activeDragItem ? globalOverlay.activeDragItem.width : 0
            height: globalOverlay.activeDragItem ? globalOverlay.activeDragItem.height : 0
            color: playlistQueue.playlistDropArea.containsDrag ? Theme.success : Theme.danger
            opacity: 0.9
            radius: 4
            
            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                
                Text {
                    text: (globalOverlay.activeDragItem && globalOverlay.activeDragItem.dragData) ? globalOverlay.activeDragItem.dragData.title : ""
                    color: Theme.textOnAccent
                    font.bold: true
                    font.pixelSize: 16
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: playlistQueue.playlistDropArea.containsDrag ? "➕" : "❌"
                    color: Theme.textOnAccent
                    font.pixelSize: 20
                    font.bold: true
                }
            }
        }
    }

}
