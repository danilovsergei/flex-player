import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper
import "PlexDetailsHelper.js" as PlexDetailsHelper
import "PlaylistQueueHelper.js" as PlaylistQueueHelper
import "PlaylistApiHelper.js" as PlaylistApiHelper

Item {
    id: root
    objectName: "playlistQueueView"
    property var rootApp: null
    property var appCtrl: null
    property var appSettings: null
    signal locateTrackInTreeRequested(string ratingKey)
    readonly property var resolvedPlayerView: boundPlayerView ? boundPlayerView : (rootApp ? rootApp.playerView : null)

    FlexWheelHandler {
        objectName: "playlistQueueWheelHandler"
        parent: playlistView
        appSettings: root.appSettings
    }
    property bool isActiveView: visible
    property bool isAlbumMode: false
    property bool hideHeader: false
    property string latestPlaylistId: ""
    property string latestPlaylistTitle: "" 
    property alias playlistModel: playlistModel
    property alias saveQueueDialog: saveQueueDialog
    property var boundPlayerView: null
    
    property int _trackDetailsGen: 0
    property int _sessionGen: 0
    property int _latestPlaylistGen: 0
    property int _playlistsGen: 0
    property var _pendingPlaylistMutationIds: ({})
    readonly property bool shortcutsActive: root.visible &&
        !saveQueueDialog.opened &&
        !detailsDialog.opened &&
        (!root.rootApp || !root.rootApp.overlayActive)

    function canHandleShortcut() {
        if (!root.shortcutsActive) return false;
        if (root.rootApp && typeof root.rootApp.hasActivePopupOrOverlay === "function" && root.rootApp.hasActivePopupOrOverlay()) {
            return false;
        }
        return true;
    }

    function resetSession() {
        root._sessionGen++;
        root._latestPlaylistGen++;
        root._playlistsGen++;
        root._pendingPlaylistMutationIds = ({});
        root._trackDetailsGen++;
        root.latestPlaylistId = "";
        root.latestPlaylistTitle = "";
        root.currentlyPlayingIndex = -1;
        root.currentlyPlayingMediaUrl = "";
        root.selectionAnchor = -1;
        root._hasLoadedPlaylist = false;
        plexPlaylistsModel.clear();
        root._isLoadingPlaylist = true;
        try {
            playlistModel.clear();
        } finally {
            root._isLoadingPlaylist = false;
        }
    }

    Connections {
        target: root.boundPlayerView
        function onMediaEnded() {
            root.mediaEndedHandler();
        }
    }

    Connections {
        target: (root.appCtrl && root.appCtrl.detailsModel) ? root.appCtrl.detailsModel : null
        function onPlaylistMutated(requestId, success, errorMessage) {
            var key = requestId.toString();
            if (!root._pendingPlaylistMutationIds.hasOwnProperty(key)) return;
            delete root._pendingPlaylistMutationIds[key];
            if (success) {
                root.loadPlexPlaylists();
            } else {
                if (errorMessage && errorMessage.indexOf("was cleared") !== -1) {
                    root.loadPlexPlaylists();
                }
                if (root.rootApp && typeof root.rootApp.showActionErrorToast === "function") {
                    root.rootApp.showActionErrorToast("Playlist update failed: " + errorMessage);
                } else {
                    console.warn("[PlaylistQueueView] Playlist mutation failed:", errorMessage);
                }
            }
        }
    }
    property alias playlistDropArea: playlistDropArea

    TextMetrics {
        id: titleMetrics
        font.pixelSize: 16
        font.bold: true
    }
    TextMetrics {
        id: textMetrics
        font.pixelSize: 14
    }
    
    property real requiredPlaylistWidth: 400
    property bool _isUpdatingWidth: false
    
    function updateRequiredWidth() {
        if (!playlistContainer) return;
        var maxT = 0, maxA = 0, maxAr = 0;
        for (var i = 0; i < playlistModel.count; i++) {
            var item = playlistModel.get(i);
            titleMetrics.text = "🔊 " + (item.title || "");
            if (titleMetrics.advanceWidth > maxT) maxT = titleMetrics.advanceWidth;
            textMetrics.text = (item.album || "");
            if (textMetrics.advanceWidth > maxA) maxA = textMetrics.advanceWidth;
            textMetrics.text = (item.artist || "");
            if (textMetrics.advanceWidth > maxAr) maxAr = textMetrics.advanceWidth;
        }
        if (_isUpdatingWidth) return;
        _isUpdatingWidth = true;
        
        var totalText = maxT + maxA + maxAr;
        if (totalText > 0 && !playlistContainer.userHasResizedColumns) {
            var remaining = 1.0 - playlistContainer.colTimeWidth - 0.05; // 0.85 for main text columns
            var nT = Math.max(0.15, (maxT / totalText) * remaining);
            var nA = Math.max(0.15, (maxA / totalText) * remaining);
            var nAr = Math.max(0.15, (maxAr / totalText) * remaining);
            
            var normTotal = nT + nA + nAr;
            playlistContainer.colTitleWidth = (nT / normTotal) * remaining;
            playlistContainer.colAlbumWidth = (nA / normTotal) * remaining;
            playlistContainer.colArtistWidth = (nAr / normTotal) * remaining;
        }

        var reqW = 0;
        if (playlistContainer.colTitleWidth > 0) reqW = Math.max(reqW, maxT / playlistContainer.colTitleWidth);
        if (playlistContainer.colAlbumWidth > 0) reqW = Math.max(reqW, maxA / playlistContainer.colAlbumWidth);
        if (playlistContainer.colArtistWidth > 0) reqW = Math.max(reqW, maxAr / playlistContainer.colArtistWidth);
        
        reqW += 40; // Only add scrollbar margins, columns manage their own ratios
        requiredPlaylistWidth = Math.max(400, reqW);
        _isUpdatingWidth = false;
    }
    
    property string currentlyPlayingMediaUrl: ""
    property int currentlyPlayingIndex: -1
    property int selectionAnchor: -1
    property bool _updatingShiftSelection: false

    function selectRangeTo(targetIndex) {
        if (targetIndex < 0 || targetIndex >= playlistModel.count) return;
        if (root.selectionAnchor < 0 || root.selectionAnchor >= playlistModel.count) {
            root.selectionAnchor = (playlistView.currentIndex >= 0 && playlistView.currentIndex < playlistModel.count)
                ? playlistView.currentIndex
                : targetIndex;
        }
        var startIdx = Math.min(root.selectionAnchor, targetIndex);
        var endIdx = Math.max(root.selectionAnchor, targetIndex);
        for (var i = 0; i < playlistModel.count; i++) {
            var desired = (i >= startIdx && i <= endIdx);
            if ((playlistModel.get(i).isSelected || false) !== desired) {
                playlistModel.setProperty(i, "isSelected", desired);
            }
        }
        root._updatingShiftSelection = true;
        try {
            playlistView.currentIndex = targetIndex;
        } finally {
            root._updatingShiftSelection = false;
        }
    }

    function resolveFreshUrl(url) {
        if (appCtrl && typeof appCtrl.resolveFreshMediaUrl === "function") {
            return appCtrl.resolveFreshMediaUrl(url);
        }
        return PlexUrlHelper.refreshMediaUrlToken(
            url,
            appSettings ? appSettings.serverList : "[]",
            appSettings ? appSettings.serverUrl : "",
            PlexUrlHelper.resolvePrimaryToken(appCtrl ? appCtrl.connectionManager : null, appSettings),
            null
        );
    }

    function playTrackAtIndex(idx) {
        if (idx >= 0 && idx < playlistModel.count) {
            root.selectionAnchor = -1;
            playlistView.currentIndex = idx;
            var item = playlistModel.get(idx);
            var freshUrl = root.resolveFreshUrl(item.mediaUrl);
            if (freshUrl !== item.mediaUrl) {
                playlistModel.setProperty(idx, "mediaUrl", freshUrl);
            }
            
            for (var k2 = 0; k2 < playlistModel.count; k2++) {
                playlistModel.setProperty(k2, "isSelected", false);
            }
            playlistModel.setProperty(idx, "isSelected", true);
            
            var pw = root.getPlayerView();
            if (pw) {
                var streams = [{"id": 0, "streamType": 2, "codec": "mp3", "displayTitle": "Audio"}];
                pw.playMedia(freshUrl, 0, item.ratingKey, item.duration, "auto", "no", streams);
                root.currentlyPlayingMediaUrl = freshUrl;
                root.currentlyPlayingIndex = idx;
                root.boundPlayerView = pw;
            }
        }
    }


    property alias plexPlaylistsModel: plexPlaylistsModel
    ListModel {
        id: plexPlaylistsModel
        objectName: "plexPlaylistsModel"
    }

    function reportFetchError(msg) {
        if (root.appCtrl && typeof root.appCtrl.mutationError === "function") {
            root.appCtrl.mutationError(msg);
        } else if (root.rootApp && typeof root.rootApp.showActionErrorToast === "function") {
            root.rootApp.showActionErrorToast(msg);
        } else {
            console.warn("[PlaylistQueueView]", msg);
        }
    }

    function fetchLatestPlaylist() {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager) return;
        var gen = ++root._latestPlaylistGen;
        PlaylistApiHelper.fetchLatestAudioPlaylist(appCtrl.connectionManager, ep, function(id, title) {
            root.latestPlaylistId = id;
            root.latestPlaylistTitle = title;
        }, function() { return gen !== root._latestPlaylistGen; }, function(err) {
            console.warn("[PlaylistQueueView] Failed to fetch latest playlist:", err);
        });
    }

    function loadPlexPlaylists() {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager) return;
        var gen = ++root._playlistsGen;
        PlaylistApiHelper.fetchAudioPlaylists(appCtrl.connectionManager, ep, plexPlaylistsModel, function() { return gen !== root._playlistsGen; }, function(err) {
            root.reportFetchError("Failed to load playlists: " + err);
        });
    }

    property bool _isLoadingPlaylist: false
    ListModel {
        id: playlistModel
        objectName: "playlistModel" 
        onCountChanged: {
            root.selectionAnchor = -1;
            root.updateRequiredWidth();
            if (!root._isLoadingPlaylist) {
                root.savePlaylist();
            }
        }
    }

    function deleteSelectedItems() {
        if (root.isAlbumMode) return;
        root.selectionAnchor = -1;
        var hasSelection = false;
        for (var i = playlistModel.count - 1; i >= 0; i--) {
            var m = playlistModel.get(i);
            if (m && m.isSelected) {
                hasSelection = true;
                if (i < root.currentlyPlayingIndex) root.currentlyPlayingIndex--;
                else if (i === root.currentlyPlayingIndex) root.currentlyPlayingIndex = -1;
                playlistModel.remove(i);
            }
        }
        if (!hasSelection && playlistView.currentIndex >= 0 && playlistView.currentIndex < playlistModel.count) {
            if (playlistView.currentIndex < root.currentlyPlayingIndex) root.currentlyPlayingIndex--;
            else if (playlistView.currentIndex === root.currentlyPlayingIndex) root.currentlyPlayingIndex = -1;
            playlistModel.remove(playlistView.currentIndex);
        }
    }

    function triggerShortcut(name) {
        if (name === "Delete") {
            root.deleteSelectedItems();
        } else if (name === "PlayPause") {
            var pw = root.getPlayerView();
            if (pw) {
                var modelItem = playlistModel.get(playlistView.currentIndex);
                if (modelItem) {
                    var freshUrl = root.resolveFreshUrl(modelItem.mediaUrl);
                    if (freshUrl !== modelItem.mediaUrl) {
                        playlistModel.setProperty(playlistView.currentIndex, "mediaUrl", freshUrl);
                    }
                    if (pw.currentMediaUrl === freshUrl && root.currentlyPlayingIndex === playlistView.currentIndex) {
                        pw.mpvObject.paused = !pw.mpvObject.paused;
                    } else {
                        root.playTrackAtIndex(playlistView.currentIndex);
                    }
                }
            }
        } else if (name === "Ctrl+A") {
            root.selectionAnchor = -1;
            for (var i = 0; i < playlistModel.count; i++) playlistModel.setProperty(i, "isSelected", true);
        } else if (name === "Shift+Up") {
            if (playlistView.currentIndex > 0) {
                root.selectRangeTo(playlistView.currentIndex - 1);
            }
        } else if (name === "Shift+Down") {
            if (playlistView.currentIndex >= 0 && playlistView.currentIndex < playlistModel.count - 1) {
                root.selectRangeTo(playlistView.currentIndex + 1);
            } else if (playlistView.currentIndex < 0 && playlistModel.count > 0) {
                root.selectRangeTo(0);
            }
        } else if (name === "Up") {
            root.selectionAnchor = -1;
            for (var j = 0; j < playlistModel.count; j++) playlistModel.setProperty(j, "isSelected", false);
            if (playlistView.currentIndex > 0) {
                playlistView.currentIndex--;
            }
        } else if (name === "Down") {
            root.selectionAnchor = -1;
            for (var k = 0; k < playlistModel.count; k++) playlistModel.setProperty(k, "isSelected", false);
            if (playlistView.currentIndex < playlistModel.count - 1) {
                playlistView.currentIndex++;
            }
        }
    }

    function savePlaylist() {
        if (!appSettings || root.isAlbumMode) return;
        try {
            var list = [];
            for (var i = 0; i < playlistModel.count; i++) {
                var item = playlistModel.get(i);
                if (item) {
                    list.push({"title": item.title || "", "album": item.album !== undefined ? item.album : "", "artist": item.artist !== undefined ? item.artist : "", "mediaUrl": item.mediaUrl || "", "duration": item.duration || 0, "ratingKey": item.ratingKey || ""});
                }
            }
            appSettings.defaultPlaylist = JSON.stringify(list);
        } catch (e) {
            console.error("Error saving playlist: " + e);
        }
    }
    
    function loadPlaylist() {
        if (!appSettings || root.isAlbumMode) return;
        try {
            var listStr = appSettings.defaultPlaylist;
            if (!listStr || listStr === "[]" || listStr === "") return;
            var list = JSON.parse(listStr);
            root._isLoadingPlaylist = true;
            root.selectionAnchor = -1;
            playlistModel.clear();
            var changed = false;
            for (var i = 0; i < list.length; i++) {
                var l = list[i];
                l.isSelected = false;
                if (l.ratingKey === undefined) l.ratingKey = "";
                var origUrl = l.mediaUrl || "";
                var freshUrl = root.resolveFreshUrl(origUrl);
                if (freshUrl !== origUrl) {
                    l.mediaUrl = freshUrl;
                    changed = true;
                }
                playlistModel.append(l);
            }
            root._isLoadingPlaylist = false;
            if (changed) {
                savePlaylist();
            }
        } catch(e) {
            console.warn("Failed to load defaultPlaylist: " + e);
            root._isLoadingPlaylist = false;
        }
    }

    property bool _hasLoadedPlaylist: false
    onVisibleChanged: {
        if (visible) {
            if (!root.isAlbumMode && !_hasLoadedPlaylist) {
                _hasLoadedPlaylist = true;
                loadPlaylist();
            }
            if (plexPlaylistsModel.count === 0) {
                root.loadPlexPlaylists();
            }
        }
    }
    
    
    function getPlayerView() {
        return root.resolvedPlayerView ? root.resolvedPlayerView : null;
    }

    function mediaEndedHandler() {
        if (!root.currentlyPlayingMediaUrl) return;
        var pw = root.getPlayerView();
        
        if (pw && pw.currentMediaUrl !== root.currentlyPlayingMediaUrl) return;

        var rm = (appCtrl && appSettings) ? appSettings.musicRepeatMode : 0;
        var idx = (root.currentlyPlayingIndex >= 0 && root.currentlyPlayingIndex < playlistModel.count)
            ? root.currentlyPlayingIndex
            : playlistView.currentIndex;
        
        if (rm === 2) {
            playTrackAtIndex(idx);
        } else {
            var nextIdx = idx + 1;
            if (nextIdx < playlistModel.count) {
                playTrackAtIndex(nextIdx);
            } else if (rm === 1 && playlistModel.count > 0) {
                playTrackAtIndex(0);
            } else {
                root.currentlyPlayingMediaUrl = "";
                root.currentlyPlayingIndex = -1;
            }
        }
    }

    Rectangle {
        id: playlistContainer
        anchors.fill: parent
        color: Theme.bgBase
        
        property real colTitleWidth: 0.40
        property real colAlbumWidth: 0.25
        property real colArtistWidth: 0.20
        property bool userHasResizedColumns: false
        onColTitleWidthChanged: root.updateRequiredWidth()
        onColAlbumWidthChanged: root.updateRequiredWidth()
        onColArtistWidthChanged: root.updateRequiredWidth()
        property real colTimeWidth: 0.10
        
        ColumnLayout {
            anchors.fill: parent
            
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 15
                visible: !root.hideHeader
                Text {
                    text: root.isAlbumMode ? "Tracks" : "Playlist"
                    color: "white"
                    font.pixelSize: 24
                    font.bold: true
                    Layout.fillWidth: true
                }
                FlexButton {
                    id: saveQueueBtn
                    objectName: "saveQueueBtn"
                    variant: "primary"
                    text: "Save"
                    visible: playlistModel.count > 0 && !root.isAlbumMode
                    implicitHeight: 30
                    font.pixelSize: 14
                    buttonRadius: 6
                    leftPadding: 15
                    rightPadding: 15

                    ToolTip.visible: hovered
                    ToolTip.text: "Save as new playlist, append, or update"
                    ToolTip.delay: 500
                    ToolTip.timeout: 5000

                    onClicked: {
                        saveQueueDialog.targetKeys = root.getQueueRatingKeys();
                        saveQueueDialog.isSelectionMode = false;
                        if (plexPlaylistsModel.count === 0) root.loadPlexPlaylists();
                        saveQueueDialog.open()
                    }
                }
            }
            
            MusicTransportBar {
                Layout.fillWidth: true
                Layout.margins: 10
                rootApp: root.rootApp
                appSettings: root.appSettings
                mpvObject: (root.resolvedPlayerView && root.resolvedPlayerView.mpvObject) ? root.resolvedPlayerView.mpvObject : null
                onPlayIdleRequested: {
                    if (playlistModel.count > 0) {
                        var idx = (playlistView.currentIndex >= 0 && playlistView.currentIndex < playlistModel.count) ? playlistView.currentIndex : 0;
                        root.playTrackAtIndex(idx);
                    }
                }
            }
            
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicDeleteHotkey : "Delete"
                enabled: root.shortcutsActive && !root.isAlbumMode
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("Delete")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicPlayPauseHotkey : "Space"
                enabled: root.shortcutsActive
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("PlayPause")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.seekForwardHotkey : "Right"
                enabled: root.shortcutsActive
                onActivated: {
                    if (root.canHandleShortcut() && root.appCtrl) root.appCtrl.throttleSeek(1);
                }
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.seekBackwardHotkey : "Left"
                enabled: root.shortcutsActive
                onActivated: {
                    if (root.canHandleShortcut() && root.appCtrl) root.appCtrl.throttleSeek(-1);
                }
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicSelectAllHotkey : "Ctrl+A"
                enabled: root.shortcutsActive
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("Ctrl+A")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicShiftUpHotkey : "Shift+Up"
                enabled: root.shortcutsActive
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("Shift+Up")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicShiftDownHotkey : "Shift+Down"
                enabled: root.shortcutsActive
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("Shift+Down")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicUpHotkey : "Up"
                enabled: root.shortcutsActive
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("Up")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicDownHotkey : "Down"
                enabled: root.shortcutsActive
                onActivated: if (root.canHandleShortcut()) root.triggerShortcut("Down")
            }
            
            PlaylistColumnHeader {
                Layout.fillWidth: true
                Layout.margins: 10
                Layout.topMargin: 0
                Layout.bottomMargin: 0
                container: playlistContainer
            }
            
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: "#222222"
                Layout.leftMargin: 10
                Layout.rightMargin: 10
            }
            
            ListView {
                id: playlistView
                objectName: "musicPlaylistView"
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: playlistModel
                clip: true
                keyNavigationEnabled: false
                
                ScrollBar.vertical: ScrollBar {
                    active: hovered || playlistView.moving
                    policy: ScrollBar.AsNeeded
                    background: Rectangle { color: "transparent" }
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.active ? "#80ffffff" : "#40ffffff"
                    }
                }
                
                onCurrentIndexChanged: {
                    if (!root._updatingShiftSelection) {
                        root.selectionAnchor = -1;
                    }
                }
                
                property int hoveredDropIndex: -1
                
                delegate: PlaylistTrackRow {
                    queueView: root
                    queueModel: playlistModel
                    listView: playlistView
                    columnContainer: playlistContainer
                    rootApp: root.rootApp
                    rowIndex: index
                    rowModel: model
                    onLocateTrackInTreeRequested: function(rk) {
                        root.locateTrackInTreeRequested(rk);
                    }
                }
            }
        }
        
        DropArea {
            id: playlistDropArea
            objectName: "playlistDropArea"
            anchors.fill: parent
            enabled: !root.isAlbumMode
            keys: ["text/plain"]
            onEntered: function(drag) {
                                    drag.accept(Qt.CopyAction);
            }
            onExited: {
                playlistView.hoveredDropIndex = -1;
            }
            onPositionChanged: function(drag) {
                var pt = playlistDropArea.mapToItem(playlistView.contentItem, drag.x, drag.y);
                var idx = playlistView.indexAt(pt.x, pt.y);
                if (idx !== -1) {
                    playlistView.hoveredDropIndex = idx;
                } else {
                    playlistView.hoveredDropIndex = -1;
                }
            }
            onDropped: function(drop) {
                playlistView.hoveredDropIndex = -1;
                                    if (drop.source && drop.source.dragData) {
                    var data = drop.source.dragData;
                    var pt = playlistDropArea.mapToItem(playlistView.contentItem, drop.x, drop.y);
                    var insertIndex = playlistView.indexAt(pt.x, pt.y);
                    if (insertIndex === -1) {
                        insertIndex = playlistModel.count;
                    }
                    if (data.isFolder) {
                        root.recursivelyAddFolder(data.parentId, insertIndex);
                    } else if (data.isPlexPlaylist) {
                        root.addPlexPlaylist(data.ratingKey, insertIndex);
                    } else {
                        playlistModel.insert(insertIndex, {"title": data.title, "album": data.album !== undefined ? data.album : "", "artist": data.artist !== undefined ? data.artist : "", "mediaUrl": data.mediaUrl, "duration": data.duration, "isSelected": false, "ratingKey": data.ratingKey || ""});
                    }
                    drop.accept();
                }
            }
        }
    }

    function parseTrackMetadata(item, fallbackAlbum, fallbackArtist) {
        return PlaylistQueueHelper.parseTrackMetadata(item, fallbackAlbum, fallbackArtist);
    }

    function addPlexPlaylist(playlistId, insertIndex) {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager) return;
        var sessGen = root._sessionGen;
        PlaylistApiHelper.fetchPlexPlaylistTracks(appCtrl.connectionManager, ep, playlistId, playlistModel, insertIndex, function() { return sessGen !== root._sessionGen; }, function(err) {
            root.reportFetchError("Failed to load playlist tracks: " + err);
        });
    }

    function recursivelyAddFolder(folderId, insertIndex) {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager) return;
        var sessGen = root._sessionGen;
        PlaylistApiHelper.crawlFolderTracksDfs(appCtrl.connectionManager, ep, appCtrl.currentLibraryId, folderId, playlistModel, insertIndex, function() { return sessGen !== root._sessionGen; }, function(err) {
            root.reportFetchError("Failed to load folder tracks: " + err);
        });
    }

    function withFolderTrackKeys(folderId, onKeys) {
        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        if (!ep || !appCtrl || !appCtrl.connectionManager || !appCtrl.currentLibraryId || appCtrl.currentLibraryId === "") return;
        var sessGen = root._sessionGen;
        PlaylistApiHelper.collectFolderTrackKeysDfs(appCtrl.connectionManager, ep, appCtrl.currentLibraryId, folderId, function(keys, hadError) {
            if (keys.length > 0) {
                onKeys(keys.join(","));
            } else if (!hadError) {
                root.reportFetchError("No audio tracks found in this folder.");
            }
        }, function() { return sessGen !== root._sessionGen; }, function(err) {
            root.reportFetchError("Failed to load folder tracks: " + err);
        });
    }

    function appendFolderToPlaylist(playlistId, folderId) {
        if (!playlistId) return;
        withFolderTrackKeys(folderId, function(keysStr) {
            root.appendQueueToPlaylist(playlistId, keysStr);
        });
    }

    function openSaveQueueDialogForFolder(folderId) {
        withFolderTrackKeys(folderId, function(keysStr) {
            root.openSaveQueueDialogForItems(keysStr);
        });
    }

    function getQueueRatingKeys() {
        var keys = [];
        for (var i = 0; i < playlistModel.count; i++) {
            var rk = playlistModel.get(i).ratingKey;
            if (rk) keys.push(rk);
        }
        return keys.join(",");
    }

    function getSelectedOrCurrentRatingKeys() {
        var keys = [];
        var hasSelection = false;
        for (var i = 0; i < playlistModel.count; i++) {
            var m = playlistModel.get(i);
            if (m && m.isSelected && m.ratingKey) {
                hasSelection = true;
                keys.push(m.ratingKey);
            }
        }
        if (!hasSelection && playlistView.currentIndex >= 0 && playlistView.currentIndex < playlistModel.count) {
            var cm = playlistModel.get(playlistView.currentIndex);
            if (cm && cm.ratingKey) keys.push(cm.ratingKey);
        }
        return keys.join(",");
    }

    function resolvePlaylistEndpoint() {
        if (!appCtrl || !appCtrl.detailsModel) return null;
        return PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
    }

    function trackPlaylistMutation(requestId) {
        if (requestId > 0) {
            root._pendingPlaylistMutationIds[requestId.toString()] = true;
        }
    }

    function saveQueueAsNewPlaylist(title, keysStr) {
        var ep = resolvePlaylistEndpoint();
        if (!ep) return;
        if (!keysStr) keysStr = getQueueRatingKeys();
        if (!keysStr) return;
        trackPlaylistMutation(appCtrl.detailsModel.createAudioPlaylist(ep.url, ep.token, title, keysStr));
    }

    function replacePlaylistWithQueue(playlistId, keysStr) {
        var ep = resolvePlaylistEndpoint();
        if (!ep) return;
        if (!keysStr) keysStr = getQueueRatingKeys();
        if (!keysStr) return;
        trackPlaylistMutation(appCtrl.detailsModel.replacePlaylistItems(ep.url, ep.token, playlistId, keysStr));
    }

    function openSaveQueueDialogForItems(targetKeys) {
        saveQueueDialog.targetKeys = targetKeys;
        saveQueueDialog.isSelectionMode = true;
        if (plexPlaylistsModel.count === 0) root.loadPlexPlaylists();
        saveQueueDialog.open();
    }

    function openTrackDetails(rk, cx, cy) {
        var gen = ++root._trackDetailsGen;
        detailsDialog.trackPath = "Loading...";
        detailsDialog.trackSize = "Loading...";
        detailsDialog.trackBitrate = "Loading...";
        detailsDialog.clickX = cx;
        detailsDialog.clickY = cy;
        detailsDialog.open();

        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSettings);
        var connMgr = appCtrl ? appCtrl.connectionManager : null;
        PlaylistApiHelper.fetchTrackDetails(connMgr, ep, rk, function(result) {
            if (root._trackDetailsGen !== gen) return;
            detailsDialog.trackPath = result.trackPath;
            detailsDialog.trackSize = result.trackSize;
            detailsDialog.trackBitrate = result.trackBitrate;
        });
    }

    function appendQueueToPlaylist(playlistId, keysStr) {
        var ep = resolvePlaylistEndpoint();
        if (!ep) return;
        if (!keysStr) keysStr = getQueueRatingKeys();
        if (!keysStr) return;
        trackPlaylistMutation(appCtrl.detailsModel.appendPlaylistItems(ep.url, ep.token, playlistId, keysStr));
    }


    function deletePlexPlaylist(playlistId) {
        var ep = resolvePlaylistEndpoint();
        if (!ep) return;
        trackPlaylistMutation(appCtrl.detailsModel.deletePlaylist(ep.url, ep.token, playlistId));
    }

    SavePlaylistDialog {
        id: saveQueueDialog
        playlistsModel: plexPlaylistsModel
        onCreatePlaylistRequested: function(title, targetKeys) {
            root.saveQueueAsNewPlaylist(title, targetKeys);
        }
        onReplacePlaylistRequested: function(playlistId, targetKeys) {
            root.replacePlaylistWithQueue(playlistId, targetKeys);
        }
        onAppendPlaylistRequested: function(playlistId, targetKeys) {
            root.appendQueueToPlaylist(playlistId, targetKeys);
        }
    }

    TrackDetailsDialog {
        id: detailsDialog
    }
}
