import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme
import "AppTabs.js" as AppTabs
import "PlexDetailsHelper.js" as PlexDetailsHelper
import "PlexUrlHelper.js" as PlexUrlHelper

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

    FlexMenu {
        id: trackContextMenu
        objectName: "trackContextMenu"
        menuMinWidth: 220
        property string trackId: ""
        property string trackTitle: ""
        property string trackAlbum: ""
        property string trackArtist: ""
        property string trackMediaUrl: ""
        property int trackDuration: 0
        onAboutToShow: {
            if (playlistQueue.plexPlaylistsModel.count === 0) {
                root.loadPlexPlaylists();
            }
            playlistQueue.fetchLatestPlaylist();
        }
        FlexMenuItem {
            text: "Add to Queue"
            onTriggered: {
                playlistQueue.playlistModel.append({"title": trackContextMenu.trackTitle, "album": trackContextMenu.trackAlbum, "artist": trackContextMenu.trackArtist, "mediaUrl": trackContextMenu.trackMediaUrl, "duration": trackContextMenu.trackDuration, "isSelected": false, "ratingKey": trackContextMenu.trackId});
            }
        }
        FlexMenuItem {
            objectName: "trackAppendLatestContextMenuBtn"
            visible: playlistQueue.latestPlaylistId !== ""
            text: "Add to \"" + playlistQueue.latestPlaylistTitle + "\" Playlist"
            onTriggered: {
                playlistQueue.appendQueueToPlaylist(playlistQueue.latestPlaylistId, trackContextMenu.trackId);
            }
        }
        FlexMenuItem {
            objectName: "trackAppendContextMenuBtn"
            text: "Add to Playlist"
            onTriggered: {
                playlistQueue.openSaveQueueDialogForItems(trackContextMenu.trackId);
            }
        }
        FlexMenuItem {
            objectName: "trackDetailsContextMenuBtn"
            text: "Details"
            onTriggered: {
                playlistQueue.openTrackDetails(trackContextMenu.trackId, trackContextMenu.x, trackContextMenu.y);
            }
        }
        FlexMenuItem {
            objectName: "trackCopyTitleMenuItem"
            text: "Copy Title"
            onTriggered: {
                if (root.rootApp && root.rootApp.copyToClipboard) {
                    root.rootApp.copyToClipboard(trackContextMenu.trackTitle);
                }
            }
        }
    }

    FlexMenu {
        id: contextMenu
        objectName: "contextMenu"
        menuMinWidth: 220
        property string folderId: ""
        property string folderTitle: ""
        onAboutToShow: {
            if (playlistQueue.plexPlaylistsModel.count === 0) {
                root.loadPlexPlaylists();
            }
            playlistQueue.fetchLatestPlaylist();
        }
        FlexMenuItem {
            text: "Add to Queue"
            onTriggered: {
                root.recursivelyAddFolder(contextMenu.folderId, playlistQueue.playlistModel.count);
            }
        }
        FlexMenuItem {
            objectName: "folderAppendLatestContextMenuBtn"
            visible: playlistQueue.latestPlaylistId !== ""
            text: "Add to \"" + playlistQueue.latestPlaylistTitle + "\" Playlist"
            onTriggered: {
                playlistQueue.appendFolderToPlaylist(playlistQueue.latestPlaylistId, contextMenu.folderId);
            }
        }
        FlexMenuItem {
            objectName: "folderAppendContextMenuBtn"
            text: "Add to Playlist"
            onTriggered: {
                playlistQueue.openSaveQueueDialogForFolder(contextMenu.folderId);
            }
        }
        FlexMenuItem {
            objectName: "folderCopyTitleMenuItem"
            text: "Copy Title"
            onTriggered: {
                if (root.rootApp && root.rootApp.copyToClipboard) {
                    root.rootApp.copyToClipboard(contextMenu.folderTitle);
                }
            }
        }
    }

    FlexMenu {
        id: plContextMenu
        objectName: "plContextMenu"
        menuMinWidth: 220
        property string playlistId: ""
        property string playlistTitle: ""
        FlexMenuItem {
            objectName: "plContextMenuAdd"
            text: "Add to Queue"
            onTriggered: {
                root.addPlexPlaylist(plContextMenu.playlistId, playlistQueue.playlistModel.count);
            }
        }
        FlexMenuItem {
            objectName: "plContextMenuDetails"
            text: "Details"
            onTriggered: {
                var ep = PlexDetailsHelper.resolveLibraryEndpoint(root.appCtrl, root.appSettings);
                if (ep && root.rootApp) {
                    root.rootApp.openPlaylist(plContextMenu.playlistId, ep.url, ep.token);
                }
            }
        }
        FlexMenuItem {
            objectName: "plContextMenuCopyTitle"
            text: "Copy Title"
            onTriggered: {
                if (root.rootApp && root.rootApp.copyToClipboard) {
                    root.rootApp.copyToClipboard(plContextMenu.playlistTitle);
                }
            }
        }
        FlexMenuItem {
            objectName: "plContextMenuDelete"
            text: "Delete Playlist"
            danger: true
            onTriggered: {
                playlistQueue.deletePlexPlaylist(plContextMenu.playlistId);
            }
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
            var metaItems = meta && meta.MediaContainer ? (meta.MediaContainer.Metadata || meta.MediaContainer.MetadataItem) : null;
            if (!metaItems || metaItems.length === 0) {
                console.warn("Could not find track metadata");
                return;
            }
            
            var trackObj = metaItems[0];
            var firstMedia = (trackObj.Media && trackObj.Media.length > 0) ? trackObj.Media[0] : null;
            var firstPart = (firstMedia && firstMedia.Part && firstMedia.Part.length > 0) ? firstMedia.Part[0] : null;
            var filePath = firstPart ? firstPart.file : "";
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
                var fList = rootFoldersRaw && rootFoldersRaw.MediaContainer ? (rootFoldersRaw.MediaContainer.Metadata || rootFoldersRaw.MediaContainer.MetadataItem) : null;
                if (!fList) return;
                
                var startIdx = -1;
                for (var i = 0; i < parts.length; i++) {
                    for (var j = 0; j < fList.length; j++) {
                        if (fList[j].title === parts[i]) {
                            startIdx = i;
                            break;
                        }
                    }
                    if (startIdx !== -1) break;
                }
                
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
                        var items = levelData && levelData.MediaContainer ? (levelData.MediaContainer.Metadata || levelData.MediaContainer.MetadataItem) : null;
                        if (!items) {
                            fetchNextLevel(parts.length); // break
                            return;
                        }
                        
                        var foundTrack = false;
                        for (var m = 0; m < items.length; m++) {
                            var item = items[m];
                            if (item.type === "track") {
                                var mfile = (item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) ? item.Media[0].Part[0].file : "";
                                if (item.ratingKey === ratingKey || item.id == ratingKey || mfile === filePath || item.title === part || item.title + ".flac" === part || item.title + ".mp3" === part) {
                                    var tKey = item.ratingKey ? String(item.ratingKey) : (item.id ? String(item.id) : (item.key ? String(item.key) : ""));
                                    pathNodes.push({ratingKey: tKey});
                                    foundTrack = true;
                                    break;
                                }
                            }
                        }
                        
                        if (foundTrack) {
                            fetchNextLevel(parts.length); // break
                            return;
                        }
                        
                        var foundFolder = false;
                        for (var n = 0; n < items.length; n++) {
                            if (items[n].title === part) {
                                var pId = items[n].ratingKey ? String(items[n].ratingKey) : (items[n].id ? String(items[n].id) : "");
                                if (!pId) {
                                    var fKey = items[n].key || "";
                                    var pMatch = fKey.match(/parent=(\d+)/);
                                    pId = pMatch ? pMatch[1] : fKey;
                                }
                                pathNodes.push({ratingKey: pId});
                                currentParent = pId;
                                foundFolder = true;
                                break;
                            }
                        }
                        
                        if (foundFolder) {
                            fetchNextLevel(k + 1);
                        } else {
                            console.warn("Could not find part " + part + " in current directory");
                            fetchNextLevel(parts.length); // break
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
            var items = [];
            if (json.MediaContainer && json.MediaContainer.Metadata) {
                items = json.MediaContainer.Metadata;
            } else if (json.MediaContainer && json.MediaContainer.Directory) {
                items = json.MediaContainer.Directory;
            }
            
            var offset = 0;
            for (var i = 0; i < items.length; i++) {
                var item = items[i];
                var isDir = (item.type === undefined || item.type === "folder" || item.type === "artist" || item.type === "album");
                
                var itemKey = item.ratingKey ? String(item.ratingKey) : (item.id ? String(item.id) : (item.key ? String(item.key) : ""));
                var pId = "";
                if (isDir && itemKey) {
                    var pMatch = itemKey.match(/parent=(\d+)/);
                    if (pMatch) pId = pMatch[1];
                    else pId = itemKey;
                }
                
                var trackUrl = "";
                if (item.type === "track" && item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
                    var partKey = item.Media[0].Part[0].key || item.Media[0].Part[0].file;
                    trackUrl = PlexUrlHelper.appendPlexToken(url + partKey, token);
                }
                
                var parsedAlbum = "";
                var parsedArtist = "";
                var parsedTitle = "";
                if (item.type === "track") {
                    var trackMeta = playlistQueue.parseTrackMetadata(item);
                    parsedTitle = trackMeta.title;
                    parsedAlbum = trackMeta.album;
                    parsedArtist = trackMeta.artist;
                } else {
                    parsedAlbum = item.parentTitle || "";
                    parsedArtist = item.grandparentTitle || item.originalTitle || "";
                    parsedTitle = item.title || "";
                }

                var node = {
                    "nodeId": (isDir && pId) ? pId : itemKey,
                    "title": parsedTitle,
                    "album": parsedAlbum,
                    "artist": parsedArtist,
                    "type": item.type || "folder",
                    "isFolder": isDir,
                    "parentId": pId,
                    "depth": depth,
                    "expanded": false,
                    "mediaUrl": trackUrl,
                    "duration": item.duration || 0,
                    "parentTreeId": parentModelId || "",
                    "ratingKey": (isDir && pId) ? pId : (itemKey || "")
                };
                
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

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: Theme.bgSurface
            
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 20
                spacing: 30
                
                Text {
                    id: libraryTitleText
                    text: root.appCtrl ? root.appCtrl.currentLibraryTitle : "Music"
                    color: "white"
                    font.pixelSize: 24
                    font.bold: true
                    renderType: Text.NativeRendering
                    anchors.baseline: playerTab.baseline
                }

                Text {
                    id: playerTab
                    text: "Player"
                    color: root.libraryTab === 0 ? root.plexOrange : "gray"
                    font.pixelSize: 18
                    font.bold: root.libraryTab === 0
                    renderType: Text.NativeRendering
                    anchors.baseline: recommendedTab.baseline
                    
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.libraryTab = 0
                        cursorShape: Qt.PointingHandCursor
                    }
                }

                Text {
                    id: recommendedTab
                    objectName: "recommendedTab"
                    text: "Recommended"
                    color: root.libraryTab === 1 ? root.plexOrange : "gray"
                    font.pixelSize: 18
                    font.bold: root.libraryTab === 1
                    renderType: Text.NativeRendering
                    anchors.baseline: playerTab.baseline
                    
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.libraryTab = 1
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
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
                contextMenu.folderId = folderId;
                contextMenu.folderTitle = folderTitle;
                contextMenu.popup();
            }
            onTrackContextMenuRequested: function(trackNode) {
                trackContextMenu.trackId = trackNode.nodeId;
                trackContextMenu.trackTitle = trackNode.title;
                trackContextMenu.trackAlbum = trackNode.album;
                trackContextMenu.trackArtist = trackNode.artist;
                trackContextMenu.trackMediaUrl = trackNode.mediaUrl;
                trackContextMenu.trackDuration = trackNode.duration;
                trackContextMenu.popup();
            }
            onPlaylistContextMenuRequested: function(playlistId, playlistTitle) {
                plContextMenu.playlistId = playlistId;
                plContextMenu.playlistTitle = playlistTitle;
                plContextMenu.popup();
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
