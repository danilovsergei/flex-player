import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0

Item {
    id: root
    objectName: "musicBrowserView"
    focus: true

    FlexWheelHandler {
        objectName: "musicTreeWheelHandler"
        parent: treeListView
        appSettings: root.appSettings
    }

    FlexWheelHandler {
        objectName: "plexPlaylistsWheelHandler"
        parent: plexPlaylistsListView
        appSettings: root.appSettings
    }

    FlexWheelHandler {
        objectName: "musicRecommendedWheelHandler"
        parent: musicRecommendedTab.contentItem
        appSettings: root.appSettings
    }

    ServerOfflineOverlay {
        connectionManager: typeof mainWindow !== "undefined" && mainWindow.controller ? mainWindow.controller.connectionManager : null
        serverName: typeof mainWindow !== "undefined" && mainWindow.controller ? mainWindow.controller.currentServerName : ""
    }

                    Menu {
                        id: trackContextMenu
                        objectName: "trackContextMenu"
                        property string trackId: ""
                        property string trackTitle: ""
                        property string trackAlbum: ""
                        property string trackArtist: ""
                        property string trackMediaUrl: ""
                        property int trackDuration: 0
                        onAboutToShow: {
                            if (root.getPlayerView().plexPlaylistsModel.count === 0) {
                                root.loadPlexPlaylists();
                            }
                            root.getPlayerView().fetchLatestPlaylist();
                        }
                        background: Rectangle {
                            implicitWidth: 220
                            color: "#222"
                            radius: 4
                            border.color: "#757575"
                            border.width: 1
                        }
                        MenuItem {
                            text: "Add to Queue"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().playlistModel.append({"title": trackContextMenu.trackTitle, "album": trackContextMenu.trackAlbum, "artist": trackContextMenu.trackArtist, "mediaUrl": trackContextMenu.trackMediaUrl, "duration": trackContextMenu.trackDuration, "isSelected": false});
                            }
                        }
                        MenuItem {
                            objectName: "trackAppendLatestContextMenuBtn"
                            visible: root.getPlayerView().latestPlaylistId !== ""
                            text: "Add to \"" + root.getPlayerView().latestPlaylistTitle + "\" Playlist"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().appendQueueToPlaylist(root.getPlayerView().latestPlaylistId, trackContextMenu.trackId);
                            }
                        }
                        MenuItem {
                            objectName: "trackAppendContextMenuBtn"
                            text: "Add to Playlist"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().openSaveQueueDialogForItems(trackContextMenu.trackId);
                            }
                        }
                        MenuItem {
                            objectName: "trackDetailsContextMenuBtn"
                            text: "Details"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().openTrackDetails(trackContextMenu.trackId, trackContextMenu.x, trackContextMenu.y);
                            }
                        }
                        MenuItem {
                            objectName: "trackCopyTitleMenuItem"
                            text: "Copy Title"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                if (typeof mainWindow !== "undefined" && mainWindow && mainWindow.copyToClipboard) {
                                    mainWindow.copyToClipboard(trackContextMenu.trackTitle);
                                }
                            }
                        }
                    }

                    Menu {
                        id: contextMenu
                        objectName: "contextMenu"
                        property string folderId: ""
                        property string folderTitle: ""
                        onAboutToShow: {
                            if (root.getPlayerView().plexPlaylistsModel.count === 0) {
                                root.loadPlexPlaylists();
                            }
                            root.getPlayerView().fetchLatestPlaylist();
                        }
                        background: Rectangle {
                            implicitWidth: 220
                            color: "#222"
                            radius: 4
                            border.color: "#757575"
                            border.width: 1
                        }
                        MenuItem {
                            text: "Add to Queue"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.recursivelyAddFolder(contextMenu.folderId, root.getPlayerView().playlistModel.count);
                            }
                        }
                        MenuItem {
                            objectName: "folderAppendLatestContextMenuBtn"
                            visible: root.getPlayerView().latestPlaylistId !== ""
                            text: "Add to \"" + root.getPlayerView().latestPlaylistTitle + "\" Playlist"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().appendQueueToPlaylist(root.getPlayerView().latestPlaylistId, contextMenu.folderId);
                            }
                        }
                        MenuItem {
                            objectName: "folderAppendContextMenuBtn"
                            text: "Add to Playlist"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().openSaveQueueDialogForItems(contextMenu.folderId);
                            }
                        }
                        MenuItem {
                            objectName: "folderCopyTitleMenuItem"
                            text: "Copy Title"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                if (typeof mainWindow !== "undefined" && mainWindow && mainWindow.copyToClipboard) {
                                    mainWindow.copyToClipboard(contextMenu.folderTitle);
                                }
                            }
                        }
                    }

                    Menu {
                        id: plContextMenu
                        objectName: "plContextMenu"
                        property string playlistId: ""
                        property string playlistTitle: ""
                        background: Rectangle {
                            implicitWidth: 220
                            color: "#222"
                            radius: 4
                            border.color: "#757575"
                            border.width: 1
                        }
                        MenuItem {
                            objectName: "plContextMenuAdd"
                            text: "Add to Queue"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.addPlexPlaylist(plContextMenu.playlistId, root.getPlayerView().playlistModel.count);
                            }
                        }
                        MenuItem {
                            objectName: "plContextMenuDetails"
                            text: "Details"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                var url = root.appCtrl && root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl ? root.appCtrl.connectionManager.activeUrl : "");
                                var token = root.appCtrl && root.appCtrl.currentServerToken ? root.appCtrl.currentServerToken : "dummy";
                                if (typeof mainWindow !== "undefined") {
                                    mainWindow.openPlaylist(plContextMenu.playlistId, url, token);
                                }
                            }
                        }
                        MenuItem {
                            objectName: "plContextMenuCopyTitle"
                            text: "Copy Title"
                            contentItem: Text {
                                text: parent.text
                                color: "#E5A00D"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                if (typeof mainWindow !== "undefined" && mainWindow && mainWindow.copyToClipboard) {
                                    mainWindow.copyToClipboard(plContextMenu.playlistTitle);
                                }
                            }
                        }
                        MenuItem {
                            objectName: "plContextMenuDelete"
                            text: "Delete Playlist"
                            contentItem: Text {
                                text: parent.text
                                color: "#FF6B6B"
                                font.pixelSize: 16
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle { color: parent.highlighted ? "#333333" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.getPlayerView().deletePlexPlaylist(plContextMenu.playlistId);
                            }
                        }
                    }

    property var appCtrl: typeof mainWindow !== "undefined" ? mainWindow.controller : null
    property var appSettings: typeof mainWindow !== "undefined" ? mainWindow.appSettings : null
    
    property var activeRequests: []
    property color plexOrange: "#E5A00D"
    property int libraryTab: 0

    ListModel { id: treeModel }
    property int leftViewMode: 0
    property alias plexPlaylistsModel: playlistQueue.plexPlaylistsModel
    function loadPlexPlaylists() { playlistQueue.loadPlexPlaylists(); }
    property alias currentlyPlayingMediaUrl: playlistQueue.currentlyPlayingMediaUrl
    property alias currentlyPlayingIndex: playlistQueue.currentlyPlayingIndex
    property alias _isLoadingPlaylist: playlistQueue._isLoadingPlaylist
    function playTrackAtIndex(idx) { playlistQueue.playTrackAtIndex(idx); }

    function refreshRecommendedRails() {
        if (typeof recommendedContentLayout !== "undefined" && recommendedContentLayout) {
            for (var i = 0; i < recommendedContentLayout.children.length; i++) {
                var child = recommendedContentLayout.children[i];
                if (typeof child.refresh === "function") {
                    child.refresh();
                }
            }
        }
    }

    function refreshRealtime(reason) {
        refreshRecommendedRails();
        if (reason === "timeline" || root.leftViewMode === 1) {
            loadPlexPlaylists();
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
        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
        var token = appCtrl.currentServerToken;
        var req = new XMLHttpRequest();
        var arr = root.activeRequests;
        arr.push(req);
        root.activeRequests = arr;
        
        req.open("GET", url + endpoint); // Async
        req.setRequestHeader("X-Plex-Token", token);
        req.setRequestHeader("Accept", "application/json");
        req.onreadystatechange = function() {
            if (req.readyState === XMLHttpRequest.DONE) {
                console.warn("DEBUG fetchAsync endpoint: " + endpoint + " status: " + req.status);
                var res = null;
                if (req.status === 200) {
                    try { res = JSON.parse(req.responseText); } catch (e) {}
                }
                
                var arr2 = root.activeRequests;
                var idx = arr2.indexOf(req);
                if (idx !== -1) { arr2.splice(idx, 1); root.activeRequests = arr2; }
                
                callback(res);
            }
        };
        req.send();
    }

    function locateTrackInTree(ratingKey) {
        root.leftViewMode = 0; // Switch to Folders
        console.warn("Locating track " + ratingKey);
        
        fetchAsync("/library/metadata/" + ratingKey, function(meta) {
            console.warn("RAW META: " + JSON.stringify(meta));
            var metaItems = meta && meta.MediaContainer ? (meta.MediaContainer.Metadata || meta.MediaContainer.MetadataItem) : null;
            if (!metaItems || metaItems.length === 0) {
                console.warn("Could not find track metadata");
                return;
            }
            
            var trackObj = metaItems[0];
            if (!trackObj.Media || trackObj.Media.length === 0 || !trackObj.Media[0].Part || trackObj.Media[0].Part.length === 0) return;
            var filePath = trackObj.Media[0].Part[0].file;
            if (!filePath) return;
            
            console.warn("Track physical path: " + filePath);
            var parts = filePath.split("/").filter(function(p) { return p !== ""; });
            var libId = appCtrl.currentLibraryId;
            
            fetchAsync("/library/sections/" + libId + "/folder", function(rootFoldersRaw) {
                var fList = rootFoldersRaw && rootFoldersRaw.MediaContainer ? (rootFoldersRaw.MediaContainer.Metadata || rootFoldersRaw.MediaContainer.MetadataItem) : null;
                if (!fList) return;
                
                var startIdx = -1;
                console.warn("DEBUG root folder parsing - path parts length: " + parts.length + ", parts: " + JSON.stringify(parts));
                for (var i = 0; i < parts.length; i++) {
                    for (var j = 0; j < fList.length; j++) {
                        if (i === 0) console.warn("DEBUG checking against root folder: " + fList[j].title);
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
                    if (k >= parts.length) {
                        console.warn("Computed pathNodes length: " + pathNodes.length);
                        if (pathNodes.length > 0) {
                            _pathToExpand = pathNodes;
                            _expandPathIndex = 0;
                            _expandNextNode();
                        }
                        return;
                    }
                    
                    var part = parts[k];
                    var endpoint = "/library/sections/" + libId + "/folder";
                    if (currentParent !== "") endpoint += "?parent=" + encodeURIComponent(currentParent);
                    
                    fetchAsync(endpoint, function(levelData) {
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
                                    console.warn("Found target track!");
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
                                console.warn("Found folder " + part + " -> " + pId);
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
    property var _expandTimer: Timer {
        interval: 200
        repeat: false
        onTriggered: root._expandNextNode()
    }

    function _expandNextNode() {
        console.warn("DEBUG _expandNextNode: index=" + _expandPathIndex + " len=" + _pathToExpand.length);
        if (_expandPathIndex >= _pathToExpand.length) return;
        var targetKey = _pathToExpand[_expandPathIndex].ratingKey || _pathToExpand[_expandPathIndex].key || "";
        console.warn("DEBUG _expandNextNode: targetKey=" + targetKey);
        
        var foundIdx = -1;
        for (var i = 0; i < treeModel.count; i++) {
            var nId = treeModel.get(i).nodeId;
            if (nId === targetKey || nId.indexOf("parent=" + targetKey) !== -1) {
                foundIdx = i;
                break;
            }
        }
        console.warn("DEBUG _expandNextNode: foundIdx=" + foundIdx);
        
        if (foundIdx !== -1) {
            var node = treeModel.get(foundIdx);
            if (_expandPathIndex === _pathToExpand.length - 1) {
                treeListView.currentIndex = foundIdx;
                treeListView.positionViewAtIndex(foundIdx, ListView.Center);
                treeListView.forceActiveFocus();
                if (typeof mainWindow !== "undefined") {
                    mainWindow.currentTab = 7; // Ensure tab is active
                }
            } else {
                if (!node.expanded) {
                    treeModel.setProperty(foundIdx, "expanded", true);
                    root.loadFolder(appCtrl.currentLibraryId, node.nodeId, node.depth + 1, foundIdx + 1, node.nodeId);
                    // Wait for load to finish
                    _expandTimer.start();
                    return;
                } else {
                    _expandPathIndex++;
                    _expandNextNode();
                }
            }
        } else {
            // Wait for node to load
            _expandTimer.start();
        }
    }
    function addPlexPlaylist(id, idx) { playlistQueue.addPlexPlaylist(id, idx); }
    function getQueueRatingKeys() { return playlistQueue.getQueueRatingKeys(); }
    function saveQueueAsNewPlaylist(title) { playlistQueue.saveQueueAsNewPlaylist(title); }
    function replacePlaylistWithQueue(id) { playlistQueue.replacePlaylistWithQueue(id); }
    function appendQueueToPlaylist(id) { playlistQueue.appendQueueToPlaylist(id); }
    
    function getPlayerView() { return playlistQueue; }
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
            treeModel.clear();
            if (root.visible && appCtrl && appCtrl.currentLibraryId !== "") {
                loadFolder(appCtrl.currentLibraryId, "", 0, -1, "");
            }
        }
    }

    function loadFolder(libId, parentId, depth, insertIndex, parentModelId) {
        var endpoint = "/library/sections/" + libId + "/folder";
        if (parentId !== "") {
            endpoint += "?parent=" + parentId;
        }
        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
        var fullUrl = url + endpoint;
        var token = appCtrl.currentServerToken;
        
        console.warn("MusicBrowserView loadFolder: " + fullUrl);
        
        var req = new XMLHttpRequest();
        var arr = root.activeRequests;
        arr.push(req);
        root.activeRequests = arr;
        req.open("GET", fullUrl);
        req.setRequestHeader("X-Plex-Token", token);
        req.setRequestHeader("Accept", "application/json");
        req.onreadystatechange = function() {
            if (req.readyState === XMLHttpRequest.DONE) {
                console.warn("MusicBrowserView loadFolder DONE, status: " + req.status);
                if (req.status === 200) {
                    var json = JSON.parse(req.responseText);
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
                            trackUrl = url + partKey + "?X-Plex-Token=" + token;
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
                        
                        if (insertIndex === -1) {
                            treeModel.append(node);
                        } else {
                            treeModel.insert(insertIndex + offset, node);
                            offset++;
                        }
                    }
                }
                // Cleanup req from activeRequests
                var arr2 = root.activeRequests;
                var idx = arr2.indexOf(req);
                if (idx !== -1) { arr2.splice(idx, 1); root.activeRequests = arr2; }
            }
        }
        req.send();
    }
    
    function collapseNode(index) {
        var targetDepth = treeModel.get(index).depth;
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
            color: "#1a1a1a"
            
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 20
                spacing: 30
                
                Text {
                    id: libraryTitleText
                    text: typeof mainWindow !== "undefined" && mainWindow.controller ? mainWindow.controller.currentLibraryTitle : "Music"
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
        
        Rectangle {
            SplitView.preferredWidth: 350
            SplitView.minimumWidth: 200
            color: "#1a1a1a"
            
            ColumnLayout {
                anchors.fill: parent
                spacing: 0
                
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    Layout.margins: 10
                    
                    Button {
                        objectName: "foldersTabButton"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        background: Rectangle { 
                            color: root.leftViewMode === 0 ? "#444" : "transparent"
                            radius: 4 
                        }
                        contentItem: RowLayout {
                            anchors.centerIn: parent
                            Image {
                                source: Qt.resolvedUrl("../assets/folder.svg")
                                width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
                            }
                            Text { text: "Folders"; color: "white"; font.pixelSize: 14 }
                        }
                        onClicked: root.leftViewMode = 0
                    }
                    Button {
                        objectName: "playlistsTabButton"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        background: Rectangle { 
                            color: root.leftViewMode === 1 ? "#444" : "transparent"
                            radius: 4 
                        }
                        contentItem: RowLayout {
                            anchors.centerIn: parent
                            Image {
                                source: Qt.resolvedUrl("../assets/list-ul.svg")
                                width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
                            }
                            Text { text: "Playlists"; color: "white"; font.pixelSize: 14 }
                        }
                        onClicked: {
                            root.leftViewMode = 1;
                            if (plexPlaylistsModel.count === 0) {
                                root.loadPlexPlaylists();
                            }
                        }
                    }
                }
                
                StackLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentIndex: root.leftViewMode
                    
                    ListView {
                        id: treeListView
                        objectName: "musicTreeView"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: treeModel
                        clip: true
                        Layout.margins: 10
                        
                        ScrollBar.vertical: ScrollBar {
                            active: hovered || treeListView.moving
                            policy: ScrollBar.AsNeeded
                            background: Rectangle { color: "transparent" }
                            contentItem: Rectangle {
                                implicitWidth: 6
                                radius: 3
                                color: parent.active ? "#80ffffff" : "#40ffffff"
                            }
                        }
                
                delegate: Item {
                    width: treeListView.width
                    height: 40
                    
                    Rectangle {
                        anchors.fill: parent
                        color: treeListView.currentIndex === index ? "#444444" : (mouseArea.containsMouse ? "#333" : "transparent")
                        radius: 4
                        
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: model.depth * 20
                            spacing: 10
                            
                            Text {
                                text: model.isFolder ? (model.expanded ? "-" : "+") : "🎵"
                                color: "white"
                                font.pixelSize: 16
                            }
                            
                            Text {
                                text: model.title
                                color: "white"
                                font.pixelSize: 16
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                        
                        MouseArea {
                            id: mouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            
                            drag.target: dragProxyItem
                            
                            onPressed: function(mouse) {
                                treeListView.currentIndex = index;
                                treeListView.forceActiveFocus();
                                globalOverlay.activeDragItem = dragProxyItem;
                            }
                            
                            onReleased: function(mouse) {
                                globalOverlay.activeDragItem = null;
                                if (dragProxyItem.Drag.active) {
                                    dragProxyItem.Drag.drop();
                                }
                                dragProxyItem.x = 0; dragProxyItem.y = 0;
                            }
                            
                            onDoubleClicked: function(mouse) {
                                if (mouse.button !== Qt.RightButton && !model.isFolder) {
                                    playlistQueue.playlistModel.append({"title": model.title, "album": model.album !== undefined ? model.album : "", "artist": model.artist !== undefined ? model.artist : "", "mediaUrl": model.mediaUrl, "duration": model.duration, "isSelected": false});
                                    
                                    var pw = null;
                                    if (typeof mainWindow !== "undefined" && mainWindow.playerView) pw = mainWindow.playerView;
                                    else if (typeof app !== "undefined" && app.playerView) pw = app.playerView;
                                    
                                    if (pw) {
                                        var streams = [{"id": 0, "streamType": 2, "codec": "mp3", "displayTitle": "Audio"}];
                                        pw.playMedia(model.mediaUrl, 0, "", model.duration, "auto", "none", streams);
                                    }
                                }
                            }
                            
                            onClicked: function(mouse) {
                                console.warn("Tree item clicked! index=" + index + " isFolder=" + model.isFolder + " title=" + model.title + " parentId=" + model.parentId);
                                if (mouse.button === Qt.RightButton) {
                                    root.getPlayerView().fetchLatestPlaylist();
                                    if (model.isFolder) {
                                        contextMenu.folderId = model.parentId;
                                        contextMenu.folderTitle = model.title || "";
                                        contextMenu.popup();
                                    } else {
                                        trackContextMenu.trackId = model.nodeId || "";
                                        trackContextMenu.trackTitle = model.title || "";
                                        trackContextMenu.trackAlbum = model.album !== undefined ? model.album : "";
                                        trackContextMenu.trackArtist = model.artist !== undefined ? model.artist : "";
                                        trackContextMenu.trackMediaUrl = model.mediaUrl || "";
                                        trackContextMenu.trackDuration = model.duration || 0;
                                        trackContextMenu.popup();
                                    }
                                } else {
                                    if (model.isFolder) {
                                        if (model.expanded) {
                                            root.collapseNode(index);
                                        } else {
                                            treeModel.setProperty(index, "expanded", true);
                                            root.loadFolder(root.appCtrl.currentLibraryId, model.parentId, model.depth + 1, index + 1, model.nodeId);
                                        }
                                    } else {
                                        if (root.appSettings && root.appSettings.singleClickToPlaylist) {
                                            playlistQueue.playlistModel.append({"title": model.title, "album": model.album !== undefined ? model.album : "", "artist": model.artist !== undefined ? model.artist : "", "mediaUrl": model.mediaUrl, "duration": model.duration, "isSelected": false});
                                            
                                            var pw = null;
                                            if (typeof mainWindow !== "undefined" && mainWindow.playerView) pw = mainWindow.playerView;
                                            else if (typeof app !== "undefined" && app.playerView) pw = app.playerView;
                                            
                                            if (pw) {
                                                var streams = [{"id": 0, "streamType": 2, "codec": "mp3", "displayTitle": "Audio"}];
                                                pw.playMedia(model.mediaUrl, 0, "", model.duration, "auto", "none", streams);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    Item {
                        id: dragProxyItem
                        width: parent.width; height: parent.height
                        visible: false
                        Drag.active: mouseArea.drag.active
                        Drag.dragType: Drag.Internal
                        Drag.supportedActions: Qt.CopyAction
                        Drag.keys: ["text/plain"]
                        Drag.hotSpot.x: width / 2
                        Drag.hotSpot.y: height / 2
                        property var dragData: {"title": model.title, "album": model.album !== undefined ? model.album : "", "artist": model.artist !== undefined ? model.artist : "", "mediaUrl": model.mediaUrl, "duration": model.duration, "isFolder": model.isFolder, "parentId": model.parentId, "ratingKey": model.nodeId || ""}
                    }
                    



                }
            }
            
            ListView {
                id: plexPlaylistsListView
                objectName: "plexPlaylistsListView"
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: plexPlaylistsModel
                clip: true
                Layout.margins: 10
                
                ScrollBar.vertical: ScrollBar {
                    active: hovered || plexPlaylistsListView.moving
                    policy: ScrollBar.AsNeeded
                    background: Rectangle { color: "transparent" }
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.active ? "#80ffffff" : "#40ffffff"
                    }
                }
                
                delegate: Item {
                    width: plexPlaylistsListView.width
                    height: 40
                    
                    Rectangle {
                        anchors.fill: parent
                        color: plMouseArea.containsMouse ? "#333" : "transparent"
                        radius: 4
                        
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            spacing: 10
                            
                            Image {
                                source: Qt.resolvedUrl("../assets/list-ul.svg")
                                width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
                            }
                            
                            Text {
                                text: model.title
                                color: "white"
                                font.pixelSize: 16
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            
                            Text {
                                text: model.leafCount + " tracks"
                                color: "#aaa"
                                font.pixelSize: 12
                                Layout.rightMargin: 10
                            }
                        }
                        
                        MouseArea {
                            id: plMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            
                            drag.target: plDragProxyItem
                            
                            onPressed: function(mouse) {
                                globalOverlay.activeDragItem = plDragProxyItem;
                            }
                            
                            onReleased: function(mouse) {
                                globalOverlay.activeDragItem = null;
                                if (plDragProxyItem.Drag.active) {
                                    plDragProxyItem.Drag.drop();
                                }
                                plDragProxyItem.x = 0; plDragProxyItem.y = 0;
                            }
                            
                            onClicked: function(mouse) {
                                console.log("Clicked plex playlist: " + model.title);
                                if (mouse.button === Qt.RightButton) {
                                    plContextMenu.playlistId = model.ratingKey;
                                    plContextMenu.playlistTitle = model.title || "";
                                    plContextMenu.popup();
                                }
                            }
                        }
                    }
                    
                    Item {
                        id: plDragProxyItem
                        width: parent.width; height: parent.height
                        visible: false
                        Drag.active: plMouseArea.drag.active
                        Drag.dragType: Drag.Internal
                        Drag.supportedActions: Qt.CopyAction
                        Drag.keys: ["text/plain"]
                        Drag.hotSpot.x: width / 2
                        Drag.hotSpot.y: height / 2
                        property var dragData: {"title": model.title, "isPlexPlaylist": true, "ratingKey": model.ratingKey || ""}
                    }
                    

                }
            }
        } // end StackLayout
        } // end ColumnLayout
        } // end Rectangle
        
        PlaylistQueueView {
            id: playlistQueue
            SplitView.fillWidth: true
            appCtrl: root.appCtrl
            appSettings: root.appSettings
        }
    }
    
    ScrollView {
        id: musicRecommendedTab
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        contentHeight: recommendedContentLayout.implicitHeight
        clip: true
        
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            id: recommendedContentLayout
            objectName: "recommendedContentLayout"
            width: musicRecommendedTab.availableWidth
            spacing: 30
            
            Item { Layout.preferredHeight: 10 }
            
            LibraryRail {
                libraryTitle: root.appCtrl && root.appCtrl.currentLibraryTitle ? root.appCtrl.currentLibraryTitle : "Music"
                libraryId: root.appCtrl && root.appCtrl.currentLibraryId ? root.appCtrl.currentLibraryId : ""
                libraryType: "artist"
                serverName: root.appCtrl && root.appCtrl.currentServerName ? root.appCtrl.currentServerName : ""
                serverUrl: root.appCtrl && root.appCtrl.currentServerUrl ? root.appCtrl.currentServerUrl : ""
                serverToken: root.appCtrl && root.appCtrl.currentServerToken ? root.appCtrl.currentServerToken : ""
                rootApp: typeof mainWindow !== "undefined" ? mainWindow : null
                movieDelegate: typeof mainWindow !== "undefined" ? mainWindow.globalMovieDelegate : null
                customTitle: "Recently Played Artists"
                customEndpoint: libraryId !== "" ? "/library/sections/" + libraryId + "/all?type=8&sort=lastViewedAt:desc" : ""
                Layout.fillWidth: true
                Layout.preferredHeight: hasItems ? 400 : 0
                visible: hasItems
            }

            LibraryRail {
                libraryTitle: root.appCtrl && root.appCtrl.currentLibraryTitle ? root.appCtrl.currentLibraryTitle : "Music"
                libraryId: root.appCtrl && root.appCtrl.currentLibraryId ? root.appCtrl.currentLibraryId : ""
                libraryType: "artist"
                serverName: root.appCtrl && root.appCtrl.currentServerName ? root.appCtrl.currentServerName : ""
                serverUrl: root.appCtrl && root.appCtrl.currentServerUrl ? root.appCtrl.currentServerUrl : ""
                serverToken: root.appCtrl && root.appCtrl.currentServerToken ? root.appCtrl.currentServerToken : ""
                rootApp: typeof mainWindow !== "undefined" ? mainWindow : null
                movieDelegate: typeof mainWindow !== "undefined" ? mainWindow.globalMovieDelegate : null
                customTitle: "Recently Added in " + libraryTitle
                customEndpoint: libraryId !== "" ? "/library/sections/" + libraryId + "/all?type=9&sort=addedAt:desc" : ""
                Layout.fillWidth: true
                Layout.preferredHeight: hasItems ? 400 : 0
                visible: hasItems
            }

            LibraryRail {
                objectName: "recentlyPlayedPlaylistsRail"
                libraryTitle: root.appCtrl && root.appCtrl.currentLibraryTitle ? root.appCtrl.currentLibraryTitle : "Music"
                libraryId: root.appCtrl && root.appCtrl.currentLibraryId ? root.appCtrl.currentLibraryId : ""
                libraryType: "artist"
                serverName: root.appCtrl && root.appCtrl.currentServerName ? root.appCtrl.currentServerName : ""
                serverUrl: root.appCtrl && root.appCtrl.currentServerUrl ? root.appCtrl.currentServerUrl : ""
                serverToken: root.appCtrl && root.appCtrl.currentServerToken ? root.appCtrl.currentServerToken : ""
                rootApp: typeof mainWindow !== "undefined" ? mainWindow : null
                movieDelegate: typeof mainWindow !== "undefined" ? mainWindow.globalMovieDelegate : null
                customTitle: "Recently Played Playlists"
                customEndpoint: "/playlists?playlistType=audio&sort=lastViewedAt:desc"
                Layout.fillWidth: true
                Layout.preferredHeight: hasItems ? 400 : 0
                visible: hasItems
            }
            
            Item { Layout.fillHeight: true }
        }
    }
    } // StackLayout
    } // ColumnLayout

    Item {
        id: globalOverlay
        anchors.fill: parent
        z: 999
        property var activeDragItem: null
        
        Rectangle {
            id: globalDragVisual
            objectName: "globalDragVisual"
            visible: globalOverlay.activeDragItem !== null && globalOverlay.activeDragItem.Drag.active
            width: globalOverlay.activeDragItem ? globalOverlay.activeDragItem.width : 0
            height: globalOverlay.activeDragItem ? globalOverlay.activeDragItem.height : 0
            x: {
                if (!globalOverlay.activeDragItem) return 0;
                var dummyX = globalOverlay.activeDragItem.x;
                return globalOverlay.activeDragItem.mapToItem(globalOverlay, 0, 0).x;
            }
            y: {
                if (!globalOverlay.activeDragItem) return 0;
                var dummyY = globalOverlay.activeDragItem.y;
                return globalOverlay.activeDragItem.mapToItem(globalOverlay, 0, 0).y;
            }
            color: playlistQueue.playlistDropArea.containsDrag ? "#2E8B57" : "#aa0000"
            opacity: 0.9
            radius: 4
            
            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                
                Text {
                    text: globalOverlay.activeDragItem ? globalOverlay.activeDragItem.dragData.title : ""
                    color: "white"
                    font.bold: true
                    font.pixelSize: 16
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: playlistQueue.playlistDropArea.containsDrag ? "➕" : "❌"
                    color: "white"
                    font.pixelSize: 20
                    font.bold: true
                }
            }
        }
    }

}
