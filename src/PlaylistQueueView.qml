import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

Item {
    id: root
    objectName: "playlistQueueView"
    property var appCtrl: null
    property var appSettings: null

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
    
    property var _pendingPlaylistMutationIds: ({})

    Connections {
        target: root.boundPlayerView
        function onMediaEnded() {
            console.warn("PlaylistQueueView onMediaEnded triggered");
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
                if (typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.showActionErrorToast === "function") {
                    mainWindow.showActionErrorToast("Playlist update failed: " + errorMessage);
                } else {
                    console.warn("[PlaylistQueueView] Playlist mutation failed:", errorMessage);
                }
            }
        }
    }
    property alias playlistDropArea: playlistDropArea
    property var activeRequests: []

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
            appSettings ? appSettings.token : "",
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

    function fetchLatestPlaylist() {
        if (!appCtrl) return;
        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
        var token = appCtrl.currentServerToken || "dummy_token";
        if (!url) return;

        var req = new XMLHttpRequest();
        req.open("GET", url + "/playlists?playlistType=audio&sort=updatedAt:desc&limit=1");
        req.setRequestHeader("X-Plex-Token", token);
        req.setRequestHeader("Accept", "application/json");
        req.onreadystatechange = function() {
            if (req.readyState === XMLHttpRequest.DONE) {
                console.warn("fetchLatestPlaylist DONE, status:", req.status);
                if (req.status === 200) {
                    try {
                        var json = JSON.parse(req.responseText);
                        var items = (json.MediaContainer && json.MediaContainer.Metadata) ? json.MediaContainer.Metadata : [];
                        console.warn("fetchLatestPlaylist items length:", items.length);
                        if (items.length > 0) {
                            root.latestPlaylistId = items[0].ratingKey;
                            root.latestPlaylistTitle = items[0].title;
                            console.warn("Set latest to", root.latestPlaylistId, root.latestPlaylistTitle);
                        } else {
                            root.latestPlaylistId = "";
                            root.latestPlaylistTitle = "";
                        }
                    } catch (e) {
                        console.warn("fetchLatestPlaylist catch error:", e);
                    }
                }
            }
        };
        req.send();
    }

    function loadPlexPlaylists() {
        console.warn("loadPlexPlaylists called! appCtrl: " + !!appCtrl);
        if (!appCtrl) return;
        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
        var token = appCtrl.currentServerToken || "dummy_token";
        console.warn("loadPlexPlaylists url: " + url + " token: " + !!token);
        if (!url) return;

        var req = new XMLHttpRequest();
        console.warn("Sending request to " + url + "/playlists");
        req.open("GET", url + "/playlists");
        req.setRequestHeader("X-Plex-Token", token);
        req.setRequestHeader("Accept", "application/json");
        req.onreadystatechange = function() {
            if (req.readyState === XMLHttpRequest.DONE) {
                console.warn("loadPlexPlaylists DONE, status: " + req.status);
            }
            if (req.readyState === XMLHttpRequest.DONE) {
                if (req.status === 200) {
                    try {
                        var json = JSON.parse(req.responseText);
                        var items = (json.MediaContainer && json.MediaContainer.Metadata) ? json.MediaContainer.Metadata : [];
                        plexPlaylistsModel.clear();
                        for (var i = 0; i < items.length; i++) {
                            var item = items[i];
                            if (item.playlistType === "audio") {
                                plexPlaylistsModel.append({
                                    "title": item.title,
                                    "ratingKey": item.ratingKey,
                                    "smart": item.smart || false,
                                    "duration": item.duration || 0,
                                    "leafCount": item.leafCount || 0
                                });
                            }
                        }
                    } catch (e) {
                        console.error("Error parsing playlists", e);
                    }
                }
            }
        };
        req.send();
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
            var pw = null;
            if (typeof mainWindow !== "undefined" && mainWindow.playerView) pw = mainWindow.playerView;
            else if (typeof app !== "undefined" && app.playerView) pw = app.playerView;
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
                        var streams = [{"id": 0, "streamType": 2, "codec": "mp3", "displayTitle": "Audio"}];
                        pw.playMedia(freshUrl, 0, "", modelItem.duration, "auto", "no", streams);
                        root.currentlyPlayingMediaUrl = freshUrl;
                        root.currentlyPlayingIndex = playlistView.currentIndex;
                        root.boundPlayerView = pw;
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
        if (!appSettings) return;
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
            if (!_hasLoadedPlaylist) {
                _hasLoadedPlaylist = true;
                loadPlaylist();
            }
            if (plexPlaylistsModel.count === 0) {
                root.loadPlexPlaylists();
            }
        }
    }
    
    
    function getPlayerView() {
        if (typeof mainWindow !== "undefined" && mainWindow.playerView) return mainWindow.playerView;
        if (typeof app !== "undefined" && app.playerView) return app.playerView;
        
        // Dynamic fallback for headless testing where playerView isn't bound on mainWindow root
        var mw = typeof mainWindow !== "undefined" ? mainWindow : null;
        if (mw && mw.contentItem && mw.contentItem.children) {
            for (var i = 0; i < mw.contentItem.children.length; i++) {
                if (mw.contentItem.children[i] && mw.contentItem.children[i].objectName === "playerView") return mw.contentItem.children[i];
            }
        } else if (mw && mw.children) {
            for (var j = 0; j < mw.children.length; j++) {
                if (mw.children[j] && mw.children[j].objectName === "playerView") return mw.children[j];
            }
        }
        return null;
    }

    function mediaEndedHandler() {
        if (!root.currentlyPlayingMediaUrl) return;
        var pw = root.getPlayerView();
        
        if (pw && pw.currentMediaUrl !== root.currentlyPlayingMediaUrl) return;

        var rm = (appCtrl && appSettings) ? appSettings.musicRepeatMode : 0;
        var idx = playlistView.currentIndex;
        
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
        color: "#111"
        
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
            
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 10
                spacing: 15
                Button {
                    id: playPauseButton
                    objectName: "musicPlayPauseButton"
                    readonly property bool showPlayIcon: {
                        if (typeof mainWindow === "undefined" || !mainWindow.playerView || !mainWindow.playerView.mpvObject) return true;
                        return mainWindow.playerView.mpvObject.paused || mainWindow.playerView.mpvObject.idleActive;
                    }
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    padding: 0
                    Accessible.name: playPauseButton.showPlayIcon ? "Play" : "Pause"
                    background: Rectangle { color: "transparent" }
                    contentItem: Item {
                        Image {
                            id: musicPlayPauseIcon
                            objectName: "musicPlayPauseIcon"
                            anchors.centerIn: parent
                            width: 32
                            height: 32
                            sourceSize.width: 32
                            sourceSize.height: 32
                            source: playPauseButton.showPlayIcon ? "../assets/play.svg" : "../assets/pause.svg"
                            fillMode: Image.PreserveAspectFit
                            layer.enabled: true
                            visible: false
                        }
                        MultiEffect {
                            id: musicPlayPauseIconEffect
                            objectName: "musicPlayPauseIconEffect"
                            anchors.fill: musicPlayPauseIcon
                            source: musicPlayPauseIcon
                            colorization: playPauseButton.hovered ? 1.0 : 0.0
                            colorizationColor: typeof mainWindow !== "undefined" ? mainWindow.plexOrange : Theme.accent
                        }
                    }
                    onClicked: {
                        if (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject) {
                            var mpv = mainWindow.playerView.mpvObject;
                            if (mpv.idleActive) {
                                if (playlistModel.count > 0) {
                                    var idx = (playlistView.currentIndex >= 0 && playlistView.currentIndex < playlistModel.count) ? playlistView.currentIndex : 0;
                                    root.playTrackAtIndex(idx);
                                }
                            } else {
                                mpv.paused = !mpv.paused;
                            }
                        }
                    }
                }
                Text {
                    text: (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject) ? mainWindow.formatTime(mainWindow.playerView.mpvObject.position) : "00:00"
                    color: "white"
                    font.pixelSize: 14
                    font.bold: true
                }
                Slider {
                    id: progressBar
                    objectName: "musicProgressBar"
                    Layout.fillWidth: true
                    from: 0
                    to: (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject && mainWindow.playerView.mpvObject.duration > 0) ? mainWindow.playerView.mpvObject.duration : 1
                    value: (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject) ? mainWindow.playerView.mpvObject.position : 0
                    onMoved: {
                        if (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject) {
                            mainWindow.playerView.mpvObject.position = value;
                        }
                    }
                    
                    background: Rectangle {
                        x: progressBar.leftPadding
                        y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
                        implicitWidth: 200
                        implicitHeight: 6
                        width: progressBar.availableWidth
                        height: implicitHeight
                        radius: 3
                        color: "#444444"
                        Rectangle {
                            width: progressBar.visualPosition * parent.width
                            height: parent.height
                            color: typeof mainWindow !== "undefined" ? mainWindow.plexOrange : "orange"
                            radius: 3
                        }
                    }
                    handle: Rectangle {
                        x: progressBar.leftPadding + progressBar.visualPosition * (progressBar.availableWidth - width)
                        y: progressBar.topPadding + progressBar.availableHeight / 2 - height / 2
                        implicitWidth: 16
                        implicitHeight: 16
                        radius: 8
                        color: progressBar.pressed ? "white" : (typeof mainWindow !== "undefined" ? mainWindow.plexOrange : "orange")
                    }
                }
                Text {
                    text: (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject) ? mainWindow.formatTime(mainWindow.playerView.mpvObject.duration) : "00:00"
                    color: "white"
                    font.pixelSize: 14
                    font.bold: true
                }
                Button {
                    id: repeatButton
                    objectName: "repeatButton"
                    property int repeatMode: root.appSettings ? root.appSettings.musicRepeatMode : 0
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    background: Rectangle { color: "transparent" }
                    
                    contentItem: Item {
                        anchors.fill: parent
                        Image {
                            id: repeatIconImg
                            objectName: "repeatIconImg"
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            sourceSize.width: 26
                            sourceSize.height: 26
                            source: {
                                if (repeatButton.repeatMode === 0) return "../assets/repeat.svg";
                                if (repeatButton.repeatMode === 1) return "../assets/repeat_on.svg";
                                return "../assets/repeat_one.svg";
                            }
                            fillMode: Image.PreserveAspectFit
                        }
                    }
                    
                    onClicked: {
                        if (root.appSettings) {
                            root.appSettings.musicRepeatMode = (root.appSettings.musicRepeatMode + 1) % 3;
                        }
                    }
                }
                Slider {
                    id: volumeSlider
                    objectName: "musicVolumeSlider"
                    Layout.preferredWidth: 100
                    from: 0
                    to: 100
                    value: (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject) ? mainWindow.playerView.mpvObject.volume : 100
                    onValueChanged: {
                        if (typeof mainWindow !== "undefined" && mainWindow.playerView && mainWindow.playerView.mpvObject && mainWindow.playerView.mpvObject.volume !== value) {
                            mainWindow.playerView.mpvObject.volume = value;
                        }
                    }
                    
                    background: Rectangle {
                        x: volumeSlider.leftPadding
                        y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                        implicitWidth: 100
                        implicitHeight: 4
                        width: volumeSlider.availableWidth
                        height: implicitHeight
                        radius: 2
                        color: "#444444"
                        Rectangle {
                            width: volumeSlider.visualPosition * parent.width
                            height: parent.height
                            color: typeof mainWindow !== "undefined" ? mainWindow.plexOrange : "orange"
                            radius: 2
                        }
                    }
                    handle: Rectangle {
                        x: volumeSlider.leftPadding + volumeSlider.visualPosition * (volumeSlider.availableWidth - width)
                        y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                        implicitWidth: 12
                        implicitHeight: 12
                        radius: 6
                        color: volumeSlider.pressed ? "white" : (typeof mainWindow !== "undefined" ? mainWindow.plexOrange : "orange")
                    }
                }
            }
            
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicDeleteHotkey : "Delete"
                enabled: root.visible
                onActivated: root.triggerShortcut("Delete")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicPlayPauseHotkey : "Space"
                enabled: root.visible
                onActivated: root.triggerShortcut("PlayPause")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.seekForwardHotkey : "Right"
                enabled: root.visible
                onActivated: {
                    if (root.appCtrl) root.appCtrl.throttleSeek(1);
                }
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.seekBackwardHotkey : "Left"
                enabled: root.visible
                onActivated: {
                    if (root.appCtrl) root.appCtrl.throttleSeek(-1);
                }
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicSelectAllHotkey : "Ctrl+A"
                enabled: root.visible
                onActivated: root.triggerShortcut("Ctrl+A")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicShiftUpHotkey : "Shift+Up"
                enabled: root.visible
                onActivated: root.triggerShortcut("Shift+Up")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicShiftDownHotkey : "Shift+Down"
                enabled: root.visible
                onActivated: root.triggerShortcut("Shift+Down")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicUpHotkey : "Up"
                enabled: root.visible
                onActivated: root.triggerShortcut("Up")
            }
            Shortcut {
                sequence: (root.appCtrl && root.appSettings) ? root.appSettings.musicDownHotkey : "Down"
                enabled: root.visible
                onActivated: root.triggerShortcut("Down")
            }
            
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 10
                Layout.topMargin: 0
                Layout.bottomMargin: 0
                
                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: playlistContainer.width * playlistContainer.colTitleWidth
                    height: 30
                    Text { text: "TITLE"; color: "#666"; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        width: 12; height: parent.height; anchors.right: parent.right; anchors.rightMargin: -6; color: "transparent"
                        Rectangle { width: 1; height: 16; anchors.centerIn: parent; color: "#333" }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.SplitHCursor
                            property real startX: 0
                            property real startLeft: 0
                            property real startRight: 0
                            onPressed: function(mouse) { 
                                playlistContainer.userHasResizedColumns = true;
                                startX = mapToItem(null, mouse.x, mouse.y).x; 
                                startLeft = playlistContainer.colTitleWidth; 
                                startRight = playlistContainer.colAlbumWidth; 
                            }
                            onPositionChanged: function(mouse) {
                                if (pressed) {
                                    var pt = mapToItem(null, mouse.x, mouse.y);
                                    var delta = (pt.x - startX) / playlistContainer.width;
                                    var newLeft = startLeft + delta;
                                    var newRight = startRight - delta;
                                    if (newLeft >= 0.1 && newRight >= 0.1) {
                                        playlistContainer.colTitleWidth = newLeft;
                                        playlistContainer.colAlbumWidth = newRight;
                                    } else if (newLeft < 0.1) {
                                        playlistContainer.colTitleWidth = 0.1;
                                        playlistContainer.colAlbumWidth = startLeft + startRight - 0.1;
                                    } else if (newRight < 0.1) {
                                        playlistContainer.colAlbumWidth = 0.1;
                                        playlistContainer.colTitleWidth = startLeft + startRight - 0.1;
                                    }
                                }
                            }
                        }
                    }
                }
                Item {
                    Layout.preferredWidth: playlistContainer.width * playlistContainer.colAlbumWidth
                    height: 30
                    Text { text: "ALBUM"; color: "#666"; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        width: 12; height: parent.height; anchors.right: parent.right; anchors.rightMargin: -6; color: "transparent"
                        Rectangle { width: 1; height: 16; anchors.centerIn: parent; color: "#333" }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.SplitHCursor
                            property real startX: 0
                            property real startLeft: 0
                            property real startRight: 0
                            onPressed: function(mouse) { 
                                playlistContainer.userHasResizedColumns = true;
                                startX = mapToItem(null, mouse.x, mouse.y).x; 
                                startLeft = playlistContainer.colAlbumWidth; 
                                startRight = playlistContainer.colArtistWidth; 
                            }
                            onPositionChanged: function(mouse) {
                                if (pressed) {
                                    var pt = mapToItem(null, mouse.x, mouse.y);
                                    var delta = (pt.x - startX) / playlistContainer.width;
                                    var newLeft = startLeft + delta;
                                    var newRight = startRight - delta;
                                    if (newLeft >= 0.1 && newRight >= 0.1) {
                                        playlistContainer.colAlbumWidth = newLeft;
                                        playlistContainer.colArtistWidth = newRight;
                                    } else if (newLeft < 0.1) {
                                        playlistContainer.colAlbumWidth = 0.1;
                                        playlistContainer.colArtistWidth = startLeft + startRight - 0.1;
                                    } else if (newRight < 0.1) {
                                        playlistContainer.colArtistWidth = 0.1;
                                        playlistContainer.colAlbumWidth = startLeft + startRight - 0.1;
                                    }
                                }
                            }
                        }
                    }
                }
                Item {
                    Layout.preferredWidth: playlistContainer.width * playlistContainer.colArtistWidth
                    height: 30
                    Text { text: "ARTIST"; color: "#666"; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        width: 12; height: parent.height; anchors.right: parent.right; anchors.rightMargin: -6; color: "transparent"
                        Rectangle { width: 1; height: 16; anchors.centerIn: parent; color: "#333" }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.SplitHCursor
                            property real startX: 0
                            property real startLeft: 0
                            property real startRight: 0
                            onPressed: function(mouse) { 
                                playlistContainer.userHasResizedColumns = true;
                                startX = mapToItem(null, mouse.x, mouse.y).x; 
                                startLeft = playlistContainer.colArtistWidth; 
                                startRight = playlistContainer.colTimeWidth; 
                            }
                            onPositionChanged: function(mouse) {
                                if (pressed) {
                                    var pt = mapToItem(null, mouse.x, mouse.y);
                                    var delta = (pt.x - startX) / playlistContainer.width;
                                    var newLeft = startLeft + delta;
                                    var newRight = startRight - delta;
                                    if (newLeft >= 0.1 && newRight >= 0.08) {
                                        playlistContainer.colArtistWidth = newLeft;
                                        playlistContainer.colTimeWidth = newRight;
                                    } else if (newLeft < 0.1) {
                                        playlistContainer.colArtistWidth = 0.1;
                                        playlistContainer.colTimeWidth = startLeft + startRight - 0.1;
                                    } else if (newRight < 0.08) {
                                        playlistContainer.colTimeWidth = 0.08;
                                        playlistContainer.colArtistWidth = startLeft + startRight - 0.08;
                                    }
                                }
                            }
                        }
                    }
                }
                Item {
                    Layout.preferredWidth: playlistContainer.width * playlistContainer.colTimeWidth
                    height: 30
                    Text { text: "TIME"; color: "#666"; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: "#222"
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
                
                delegate: Item {
                    width: playlistView.width
                    height: 50 + (playlistView.hoveredDropIndex === index ? 40 : 0)
                    
                    Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                    
                    property bool isContextMenuOpen: false
                    
                    property bool isPlayingTrack: {
                        var pw = (typeof mainWindow !== "undefined" && mainWindow.playerView) ? mainWindow.playerView : ((typeof app !== "undefined" && app.playerView) ? app.playerView : null);
                        if (!pw && root.appCtrl && root.appCtrl.parent) pw = root.appCtrl.parent.playerView;
                        return pw ? (pw.currentMediaUrl === model.mediaUrl && index === root.currentlyPlayingIndex) : false;
                    }
                    
                    Rectangle {
                        width: parent.width
                        height: 40
                        y: 0
                        visible: playlistView.hoveredDropIndex === index
                        color: "transparent"
                        Rectangle {
                            width: parent.width - 20
                            height: 2
                            anchors.centerIn: parent
                            color: typeof mainWindow !== "undefined" ? mainWindow.plexOrange : Theme.accent
                        }
                    }
                    
                    Rectangle {
                        objectName: "trackRowBackground"
                        width: parent.width
                        height: 50
                        y: playlistView.hoveredDropIndex === index ? 40 : 0
                        color: (isContextMenuOpen || model.isSelected || playlistView.currentIndex === index) ? "#444444" : (isPlayingTrack ? "#3d2200" : (index % 2 === 0 ? "#222" : "#1a1a1a"))
                        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                    }
                    
                    RowLayout {
                        width: parent.width
                        height: 50
                        y: playlistView.hoveredDropIndex === index ? 40 : 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                        
                        Text {
                            text: (isPlayingTrack ? "🔊 " : "🎵 ") + model.title
                            color: isPlayingTrack ? (typeof mainWindow !== "undefined" ? mainWindow.plexOrange : Theme.accent) : "white"
                            font.bold: isPlayingTrack
                            Layout.fillWidth: true
                            Layout.preferredWidth: playlistContainer.width * playlistContainer.colTitleWidth
                            elide: Text.ElideRight
                            font.pixelSize: 16
                        }
                        
                        Text {
                            text: model.album !== undefined ? model.album : ""
                            color: "#ccc"
                            Layout.preferredWidth: playlistContainer.width * playlistContainer.colAlbumWidth
                            elide: Text.ElideRight
                            font.pixelSize: 14
                        }
                        
                        Text {
                            text: model.artist !== undefined ? model.artist : ""
                            color: "#ccc"
                            Layout.preferredWidth: playlistContainer.width * playlistContainer.colArtistWidth
                            elide: Text.ElideRight
                            font.pixelSize: 14
                        }
                        
                        Text {
                            text: (typeof mainWindow !== "undefined" && model.duration) ? mainWindow.formatTime(model.duration / 1000) : "00:00"
                            color: "#aaa"
                            Layout.preferredWidth: playlistContainer.width * playlistContainer.colTimeWidth
                            font.pixelSize: 14
                        }
                    }
                    
                    MouseArea {
                        objectName: "itemMouseArea"
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(mouse) {
                            root.forceActiveFocus();
                            if (mouse.button === Qt.LeftButton) {
                                if (mouse.modifiers & Qt.ControlModifier) {
                                    var curSel = model.isSelected || false;
                                    playlistModel.setProperty(index, "isSelected", !curSel);
                                    root.selectionAnchor = -1;
                                    playlistView.currentIndex = index;
                                } else if (mouse.modifiers & Qt.ShiftModifier) {
                                    root.selectRangeTo(index);
                                } else {
                                    root.selectionAnchor = -1;
                                    for (var k = 0; k < playlistModel.count; k++) {
                                        playlistModel.setProperty(k, "isSelected", false);
                                    }
                                    playlistView.currentIndex = index;
                                }
                            }
                            if (mouse.button === Qt.RightButton) {
                                if (!model.isSelected) {
                                    root.selectionAnchor = -1;
                                    for (var k2 = 0; k2 < playlistModel.count; k2++) {
                                        playlistModel.setProperty(k2, "isSelected", false);
                                    }
                                    playlistModel.setProperty(index, "isSelected", true);
                                    playlistView.currentIndex = index;
                                }
                                isContextMenuOpen = true;
                                var pt = mapToItem(null, mouse.x, mouse.y);
                                var clickedItem = playlistModel.get(index);
                                playlistItemContextMenu.trackRatingKey = clickedItem ? (clickedItem.ratingKey || "") : "";
                                playlistItemContextMenu.trackTitle = (clickedItem && clickedItem.title) ? clickedItem.title : "";
                                playlistItemContextMenu.clickX = pt.x;
                                playlistItemContextMenu.clickY = pt.y;
                                root.fetchLatestPlaylist();
                                playlistItemContextMenu.popup();
                            }
                        }
                        onDoubleClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton) {
                                playTrackAtIndex(index);
                            }
                        }
                    }
                    
                    Menu {
                        id: playlistItemContextMenu
                        objectName: "playlistItemContextMenu"
                        property string trackRatingKey: ""
                        property string trackTitle: ""
                        property real clickX: 0
                        property real clickY: 0
                        onClosed: {
                            isContextMenuOpen = false;
                        }
                        background: Rectangle {
                            implicitWidth: 220
                            color: "#222"
                            radius: 4
                            border.color: "#757575"
                            border.width: 1
                        }
                        FlexMenuItem {
                            objectName: "showInTreeMenuItem"
                            text: "Show in TreeView"
                            onTriggered: {
                                var rk = playlistItemContextMenu.trackRatingKey;
                                if (root.boundPlayerView && root.boundPlayerView.parent && root.boundPlayerView.parent.locateTrackInTree) {
                                    root.boundPlayerView.parent.locateTrackInTree(rk);
                                } else {
                                    var p = root;
                                    while (p && p.objectName !== "musicBrowserView") {
                                        p = p.parent;
                                    }
                                    if (p && p.locateTrackInTree) {
                                        p.locateTrackInTree(rk);
                                    }
                                }
                            }
                        }
                        FlexMenuItem {
                            objectName: "detailsMenuItem"
                            text: "Details"
                            onTriggered: {
                                root.openTrackDetails(playlistItemContextMenu.trackRatingKey, playlistItemContextMenu.clickX, playlistItemContextMenu.clickY);
                            }
                        }
                        FlexMenuItem {
                            objectName: "appendLatestContextMenuBtn"
                            visible: root.latestPlaylistId !== ""
                            text: "Append to \"" + root.latestPlaylistTitle + "\" Playlist"
                            onTriggered: {
                                var keysStr = root.getSelectedOrCurrentRatingKeys();
                                root.appendQueueToPlaylist(root.latestPlaylistId, keysStr);
                            }
                        }
                        FlexMenuItem {
                            objectName: "appendContextMenuBtn"
                            text: "Append to Playlist"
                            onTriggered: {
                                saveQueueDialog.targetKeys = root.getSelectedOrCurrentRatingKeys();
                                saveQueueDialog.isSelectionMode = true;
                                if (plexPlaylistsModel.count === 0) root.loadPlexPlaylists();
                                saveQueueDialog.open();
                            }
                        }
                        FlexMenuItem {
                            objectName: "queueCopyTitleMenuItem"
                            text: "Copy Title"
                            onTriggered: {
                                if (typeof mainWindow !== "undefined" && mainWindow && mainWindow.copyToClipboard) {
                                    mainWindow.copyToClipboard(playlistItemContextMenu.trackTitle);
                                }
                            }
                        }
                        FlexMenuItem {
                            text: "Delete"
                            danger: true
                            onTriggered: {
                                root.deleteSelectedItems();
                            }
                        }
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
        var title = (item && item.title !== undefined && item.title !== null) ? String(item.title).trim() : "";
        var album = (item && item.parentTitle !== undefined && item.parentTitle !== null) ? String(item.parentTitle).trim() : "";
        var artist = (item && item.grandparentTitle !== undefined && item.grandparentTitle !== null) ? String(item.grandparentTitle).trim() : "";
        if (!artist && item && item.originalTitle !== undefined && item.originalTitle !== null) artist = String(item.originalTitle).trim();

        if (!album && fallbackAlbum !== undefined && fallbackAlbum !== null) album = String(fallbackAlbum).trim();
        if (!artist && fallbackArtist !== undefined && fallbackArtist !== null) artist = String(fallbackArtist).trim();

        if (!title || !album || !artist) {
            var filePath = "";
            if (item && item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
                filePath = String(item.Media[0].Part[0].file || "").trim();
            }
            if (filePath !== "") {
                var parts = filePath.split(/[\\/]/).filter(function(p) { return p !== ""; });
                if (!title && parts.length > 0) {
                    var fileName = parts[parts.length - 1];
                    var lastDot = fileName.lastIndexOf(".");
                    title = (lastDot > 0) ? fileName.slice(0, lastDot) : fileName;
                }
                if (parts.length >= 3) {
                    if (!album) {
                        album = parts[parts.length - 2].replace(/^\d{4}\s*-\s*/, "").replace(/^\d{4}\s+/, "").replace(/!$/, "").trim();
                    }
                    if (!artist) {
                        var aStr = parts[parts.length - 3].trim();
                        if (aStr === aStr.toUpperCase() && aStr.length > 1) {
                            aStr = aStr.charAt(0) + aStr.slice(1).toLowerCase();
                        }
                        artist = aStr;
                    }
                }
            }
        }
        return { "title": title, "album": album, "artist": artist };
    }

    function addPlexPlaylist(playlistId, insertIndex) {
        console.warn("addPlexPlaylist called with playlistId: " + playlistId);
        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
        var token = appCtrl.currentServerToken || "dummy";
        if (!url) return;
        
        var state = { currentIndex: insertIndex !== undefined ? insertIndex : playlistModel.count };
        var req = new XMLHttpRequest();
        var arr = root.activeRequests; arr.push(req); root.activeRequests = arr;
        var endpoint = "/playlists/" + playlistId + "/items";
        console.warn("addPlexPlaylist fetching: " + url + endpoint);
        req.open("GET", url + endpoint);
        req.setRequestHeader("X-Plex-Token", token);
        req.setRequestHeader("Accept", "application/json");
        req.onreadystatechange = function() {
            if (req.readyState === XMLHttpRequest.DONE && req.status === 200) {
                console.warn("addPlexPlaylist DONE status 200");
                try {
                    var json = JSON.parse(req.responseText);
                    var items = (json.MediaContainer && json.MediaContainer.Metadata) ? json.MediaContainer.Metadata : [];
                    console.warn("Found " + items.length + " items in playlist");
                    for (var i = 0; i < items.length; i++) {
                        var item = items[i];
                        if (item.type === "track") {
                            var trackUrl = "";
                            if (item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
                                var partKey = item.Media[0].Part[0].key || item.Media[0].Part[0].file;
                                trackUrl = url + partKey + "?X-Plex-Token=" + token;
                            }
                            var meta = root.parseTrackMetadata(item);
                            var trackData = {"title": meta.title, "album": meta.album, "artist": meta.artist, "mediaUrl": trackUrl, "duration": item.duration || 0, "isSelected": false, "ratingKey": item.ratingKey || item.key || ""};
                            if (state.currentIndex >= playlistModel.count) {
                                playlistModel.append(trackData);
                            } else {
                                playlistModel.insert(state.currentIndex, trackData);
                            }
                            state.currentIndex++;
                        }
                    }
                } catch (e) {
                    console.error("Error parsing playlist items", e);
                }
                var arr2 = root.activeRequests;
                var idx = arr2.indexOf(req);
                if (idx !== -1) { arr2.splice(idx, 1); root.activeRequests = arr2; }
            }
        };
        req.send();
    }

    function recursivelyAddFolder(folderId, insertIndex) {
        var libId = appCtrl.currentLibraryId;
        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
        var token = appCtrl.currentServerToken;
        
        var state = { currentIndex: insertIndex !== undefined ? insertIndex : playlistModel.count };
        
        function fetchDir(pId) {
            var endpoint = "/library/sections/" + libId + "/folder";
            if (pId !== "") endpoint += "?parent=" + pId;
            var req = new XMLHttpRequest();
            var arr = root.activeRequests; arr.push(req); root.activeRequests = arr;
            console.warn("fetchDir fetching: " + endpoint);
            req.open("GET", url + endpoint);
            req.setRequestHeader("X-Plex-Token", token);
            req.setRequestHeader("Accept", "application/json");
            req.onreadystatechange = function() {
                if (req.readyState === XMLHttpRequest.DONE && req.status === 200) {
                    var json = JSON.parse(req.responseText);
                    var items = [];
                    if (json.MediaContainer && json.MediaContainer.Metadata) items = json.MediaContainer.Metadata;
                    else if (json.MediaContainer && json.MediaContainer.Directory) items = json.MediaContainer.Directory;
                    
                    for (var i = 0; i < items.length; i++) {
                        var item = items[i];
                        var isDir = (item.type === undefined || item.type === "folder" || item.type === "artist" || item.type === "album");
                        if (isDir) {
                            var itemKey = item.ratingKey || item.key || "";
                            var childPId = "";
                            if (itemKey) {
                                var pMatch = itemKey.match(/parent=(\d+)/);
                                childPId = pMatch ? pMatch[1] : itemKey;
                            }
                            if (childPId !== "") fetchDir(childPId);
                        } else if (item.type === "track") {
                            var trackUrl = "";
                            if (item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
                                var partKey = item.Media[0].Part[0].key || item.Media[0].Part[0].file;
                                trackUrl = url + partKey + "?X-Plex-Token=" + token;
                            }
                            var meta = root.parseTrackMetadata(item);
                            var trackData = {"title": meta.title, "album": meta.album, "artist": meta.artist, "mediaUrl": trackUrl, "duration": item.duration || 0, "isSelected": false, "ratingKey": item.ratingKey || item.key || ""};
                            if (state.currentIndex >= playlistModel.count) {
                                playlistModel.append(trackData);
                            } else {
                                playlistModel.insert(state.currentIndex, trackData);
                            }
                            state.currentIndex++;
                        }
                    }
                }
                var arr2 = root.activeRequests;
                var idx = arr2.indexOf(req);
                if (idx !== -1) { arr2.splice(idx, 1); root.activeRequests = arr2; }
            }
            req.send();
        }
        
        fetchDir(folderId);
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
        var primaryUrl = appCtrl.connectionManager ? appCtrl.connectionManager.activeUrl : "";
        var primaryToken = (typeof appSettings !== "undefined" && appSettings) ? appSettings.token : "";
        return PlexUrlHelper.resolveServerEndpoint(
            appCtrl.currentServerUrl,
            appCtrl.currentServerToken,
            primaryUrl,
            primaryToken
        );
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
        detailsDialog.trackPath = "Loading...";
        detailsDialog.trackSize = "Loading...";
        detailsDialog.trackBitrate = "Loading...";
        detailsDialog.clickX = cx;
        detailsDialog.clickY = cy;
        detailsDialog.open();
        
        if (rk !== "") {
            var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : appCtrl.connectionManager.activeUrl;
            var token = appCtrl.currentServerToken;
            var req = new XMLHttpRequest();
            
            var endpoint = rk.indexOf("/library/metadata/") === 0 ? rk : ("/library/metadata/" + rk);
            req.open("GET", url + endpoint);
            req.setRequestHeader("X-Plex-Token", token);
            req.setRequestHeader("Accept", "application/json");
            req.onreadystatechange = function() {
                if (req.readyState === XMLHttpRequest.DONE) {
                    if (req.status === 200) {
                        try {
                            var json = JSON.parse(req.responseText);
                            if (json.MediaContainer && json.MediaContainer.Metadata && json.MediaContainer.Metadata.length > 0) {
                                var meta = json.MediaContainer.Metadata[0];
                                var physicalPath = "Unknown";
                                var sizeBytes = 0;
                                var bitrate = 0;
                                if (meta.Media && meta.Media.length > 0) {
                                    bitrate = meta.Media[0].bitrate || 0;
                                    if (meta.Media[0].Part && meta.Media[0].Part.length > 0) {
                                        var part = meta.Media[0].Part[0];
                                        physicalPath = part.file || "Unknown";
                                        sizeBytes = part.size || 0;
                                    }
                                }
                                var sMB = sizeBytes > 0 ? (sizeBytes / (1024 * 1024)).toFixed(2) + " MB" : "Unknown";
                                
                                detailsDialog.trackPath = physicalPath;
                                detailsDialog.trackSize = sMB;
                                detailsDialog.trackBitrate = bitrate > 0 ? bitrate + " kbps" : "Unknown";
                            } else {
                                detailsDialog.trackPath = "Failed to parse details.";
                                detailsDialog.trackSize = "Failed";
                                detailsDialog.trackBitrate = "Failed";
                            }
                        } catch (e) {
                            detailsDialog.trackPath = "Failed to parse details response.";
                            detailsDialog.trackSize = "Error";
                            detailsDialog.trackBitrate = "Error";
                        }
                    } else {
                        detailsDialog.trackPath = "Failed to fetch details (HTTP " + req.status + ").";
                        detailsDialog.trackSize = "Error";
                        detailsDialog.trackBitrate = "Error";
                    }
                }
            }
            req.send();
        } else {
            detailsDialog.trackPath = "No rating key available.";
            detailsDialog.trackSize = "Unknown";
            detailsDialog.trackBitrate = "Unknown";
        }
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
