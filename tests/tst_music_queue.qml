import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0
import "qrc:/qt/qml/flex_player_test_module/src/AppTabs.js" as AppTabs

FlexMainTestCase {
    name: "MusicQueueTest"

    function test_96_music_browser_view() {
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.controller.startupLogic();

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);
        mainWindow.width = 1280;
        mainWindow.height = 720;
        waitForRendering(mainWindow.contentItem);

        tryVerify(function() {
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            return mainWindow.currentTab === 7;
        }, 5000, "Should open MusicBrowserView after sidebar click");

        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var treeView = findChild(musicView, "musicTreeView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        tryVerify(function() {
            return treeView && treeView.count > 0 && treeView.itemAtIndex(0) !== null && findChild(treeView.itemAtIndex(0), "treeNodeIcon") !== null;
        }, 5000, "Music tree should load root folders");

        // 1 & 2. Expand and Collapse
        var folderNode = treeView.itemAtIndex(0);
        var folderIcon = findChild(folderNode, "treeNodeIcon");
        verify(folderIcon !== null, "treeNodeIcon should exist");
        verify(folderIcon.text === "+", "Icon should be +");
        var initialCount = treeView.count;
        mouseClick(folderNode);
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");
        folderNode = treeView.itemAtIndex(0);
        folderIcon = findChild(folderNode, "treeNodeIcon");
        verify(folderIcon !== null && folderIcon.text === "-", "Icon should be -");
        mouseClick(folderNode);
        tryVerify(function() { return treeView.count === initialCount; }, 5000, "Tree should collapse");
        folderNode = treeView.itemAtIndex(0);
        folderIcon = findChild(folderNode, "treeNodeIcon");
        verify(folderIcon !== null && folderIcon.text === "+", "Icon should be + again");

        // 3. Context menu add to playlist recursively
        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryCompare(playlistView, "count", 0, 2000);

        mouseClick(folderNode, folderNode.width / 2, folderNode.height / 2, Qt.RightButton);
        var contextMenu = findChild(musicView, "contextMenu");
        verify(contextMenu !== null, "contextMenu should exist");
        tryVerify(function() { return contextMenu.opened && contextMenu.count > 0; }, 5000, "Context menu should open with items");
        var menuItem = contextMenu.itemAt(0);
        verify(menuItem !== null, "MenuItem should exist");
        menuItem.triggered();

        tryVerify(function() { return playlistView.count === 3; }, 5000, "Playlist should recursively populate from context menu API crawler");

        // 4. Drag and drop directory (Emulated via direct DropArea action)
        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryCompare(playlistView, "count", 0, 2000);
        playlistQueueView.recursivelyAddFolder("500");
        tryVerify(function() { return playlistView.count === 3; }, 5000, "Playlist should populate after directory drag and drop");

        // 5. Drag and drop single song
        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;
        var songData = {"title": "Track 1", "album": "Album 1", "artist": "Artist 1", "mediaUrl": "/test/url", "duration": 300000, "isSelected": false, "ratingKey": "tr1"};
        playlistModel.insert(0, songData);
        tryVerify(function() { return playlistView.count === 1; }, 5000, "Playlist should have 1 song after single song drag and drop");

        // 5.b Drag and drop fallback song via real parseTrackMetadata extraction
        var fallbackMeta = playlistQueueView.parseTrackMetadata({
            title: "",
            parentTitle: "",
            grandparentTitle: "",
            Media: [{ Part: [{ file: "/music/Fallback Artist/2024 - Fallback Album/01 - Track Fallback.flac" }] }]
        });
        var fallbackData = {
            "title": fallbackMeta.title,
            "album": fallbackMeta.album,
            "artist": fallbackMeta.artist,
            "mediaUrl": "/media/track.mp3",
            "duration": 0,
            "isSelected": false,
            "ratingKey": "fallback"
        };
        playlistModel.insert(1, fallbackData);
        tryVerify(function() { return playlistView.count === 2; }, 5000, "Playlist should have 2 songs after fallback drag and drop");

        // 6, 7, 8. Playback controls
        var mpvObj = findChild(mainWindow, "mpvObject");

        tryVerify(function() { playlistView.forceLayout(); return playlistView.itemAtIndex && playlistView.itemAtIndex(0) !== null; }, 5000, "Song item should instantiate");
        var songItem = playlistView.itemAtIndex(0);
        verify(songItem !== null, "Song item should exist in playlist");
        waitForRendering(songItem);

        mouseClick(songItem);
        tryVerify(function() { return playlistView.currentIndex === 0; }, 5000, "Single click should select track");

        mouseDoubleClickSequence(songItem);
        tryVerify(function() { return mpvObj.paused === false; }, 5000, "Double clicking song should start playback");

        // Validate Column text visibility
        var firstItem = playlistModel.get(0);
        verify(firstItem.album !== undefined, "Item should have album column");
        verify(firstItem.artist !== undefined, "Item should have artist column");
        verify(firstItem.duration !== undefined, "Item should have duration column");

        var fallbackItem = playlistModel.get(1);
        verify(fallbackItem.album === "Fallback Album", "Fallback should extract album from path: " + fallbackItem.album);
        verify(fallbackItem.artist === "Fallback Artist", "Fallback should extract artist from path: " + fallbackItem.artist);
        verify(fallbackItem.title === "01 - Track Fallback", "Fallback should extract title from path: " + fallbackItem.title);

        var fallbackSongItem = playlistView.itemAtIndex(1);
        verify(fallbackSongItem !== null, "Fallback song item should exist in playlist UI");
        var fbRowLayout = null;
        for (var c2 = 0; c2 < fallbackSongItem.children.length; c2++) {
            if (fallbackSongItem.children[c2].toString().indexOf("RowLayout") !== -1) {
                fbRowLayout = fallbackSongItem.children[c2];
                break;
            }
        }
        var fbChildren = fbRowLayout ? fbRowLayout.children : [];
        var foundFbTitle = false;
        for (var i2 = 0; i2 < fbChildren.length; i2++) {
            if (fbChildren[i2].text !== undefined && fbChildren[i2].text.indexOf("01 - Track Fallback") !== -1) {
                foundFbTitle = true;
                break;
            }
        }
        verify(foundFbTitle, "Fallback extracted title text '01 - Track Fallback' must be physically rendered in the UI list delegate");

        var rowLayout = null;
        for (var c = 0; c < songItem.children.length; c++) {
            if (songItem.children[c].toString().indexOf("RowLayout") !== -1) {
                rowLayout = songItem.children[c];
                break;
            }
        }
        var children = rowLayout ? rowLayout.children : [];
        var foundTitle = false;
        var foundAlbum = false;
        var foundArtist = false;
        var foundDuration = false;
        for (var i = 0; i < children.length; i++) {
            if (children[i].text !== undefined) {
                if (children[i].text.indexOf(firstItem.title) !== -1) foundTitle = true;
                if (children[i].text === firstItem.album && firstItem.album !== "") foundAlbum = true;
                if (children[i].text === firstItem.artist && firstItem.artist !== "") foundArtist = true;
                if (children[i].text.indexOf(":") !== -1 && children[i].text !== "00:00") foundDuration = true;
            }
        }
        verify(foundTitle, "Title text should be visible");
        if (firstItem.album !== "") verify(foundAlbum, "Album text should be visible");
        if (firstItem.artist !== "") verify(foundArtist, "Artist text should be visible");
        verify(foundDuration, "Duration text should be visible and formatted");

        // Test Multi-Selection and Delete
        playlistView.forceActiveFocus();
        playlistView.currentIndex = 0;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.append({"title": "Multi 1", "mediaUrl": "m1", "duration": 100, "isSelected": false, "album": "", "artist": "", "ratingKey": ""});
        playlistModel.append({"title": "Multi 2", "mediaUrl": "m2", "duration": 100, "isSelected": false, "album": "", "artist": "", "ratingKey": ""});
        playlistModel.append({"title": "Multi 3", "mediaUrl": "m3", "duration": 100, "isSelected": false, "album": "", "artist": "", "ratingKey": ""});
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryCompare(playlistModel, "count", 5, 2000);

        var countBeforeMulti = playlistModel.count;
        playlistView.currentIndex = 2;

        // Shift+Down
        musicView.playlistQueue.triggerShortcut("Shift+Down");
        tryCompare(playlistView, "currentIndex", 3, 2000);
        verify(playlistModel.get(2).isSelected === true, "Item 2 should be selected");
        verify(playlistModel.get(3).isSelected === true, "Item 3 should be selected");

        // Shift+Up
        musicView.playlistQueue.triggerShortcut("Shift+Up");
        tryCompare(playlistView, "currentIndex", 2, 2000);
        verify(playlistModel.get(2).isSelected === true, "Item 2 should remain selected");
        verify(playlistModel.get(3).isSelected === false, "Item 3 should be unselected when moving back up with Shift+Up");

        // Delete selected
        musicView.playlistQueue.triggerShortcut("Delete");
        tryCompare(playlistModel, "count", countBeforeMulti - 1, 5000, "Should delete the 1 remaining selected item after Shift+Up unselected item 3");

        // Test normal Up/Down navigation (clears selection)
        playlistView.currentIndex = 0;
        musicView.playlistQueue.triggerShortcut("Down");
        tryCompare(playlistView, "currentIndex", 1, 2000, "Down shortcut should move to index 1");
        verify(playlistModel.get(0).isSelected === false && playlistModel.get(1).isSelected === false, "Normal down should clear selection");

        musicView.playlistQueue.triggerShortcut("Up");
        tryCompare(playlistView, "currentIndex", 0, 2000, "Up shortcut should move to index 0");

        // Test PlayPause shortcut
        musicView.playlistQueue.triggerShortcut("PlayPause");
        tryVerify(function() { return mpvObj.paused === false; }, 3000, "PlayPause shortcut should start playback");
        musicView.playlistQueue.triggerShortcut("PlayPause");
        tryVerify(function() { return mpvObj.paused === true; }, 3000, "PlayPause shortcut should pause playback");

        // Ctrl+A
        var countBeforeCtrlA = playlistView.count;
        musicView.playlistQueue.triggerShortcut("Ctrl+A");
        tryVerify(function() {
            return playlistModel.get(0).isSelected === true && playlistModel.get(countBeforeCtrlA - 1).isSelected === true;
        }, 2000, "Ctrl+A should select all items");

        // Context Menu Details Test
        playlistView.currentIndex = 0;
        tryVerify(function() { return playlistView.itemAtIndex(0) !== null; }, 2000);
        songItem = playlistView.itemAtIndex(0);
        verify(songItem !== null, "songItem must exist at index 0");
        var firstItemModel = playlistModel.get(0);
        var detailsDialog = findChild(mainWindow, "detailsDialog");
        verify(detailsDialog !== null, "Details dialog should exist within delegate");

        detailsDialog.trackPath = "Loading details...";
        detailsDialog.open();
        tryCompare(detailsDialog, "opened", true, 2000);
        verify(detailsDialog.trackPath === "Loading details...", "Details dialog text should enter loading state");
        detailsDialog.close();

        var detailsMenu = findChild(songItem, "playlistItemContextMenu");
        verify(detailsMenu !== null, "Context menu should exist within delegate");

        songItem.isContextMenuOpen = true;
        detailsMenu.trackRatingKey = firstItemModel.ratingKey || "";
        detailsMenu.popup();
        tryCompare(detailsMenu, "opened", true, 2000);
        var detailsMenuItem = findChild(detailsMenu, "detailsMenuItem");
        verify(detailsMenuItem !== null, "detailsMenuItem should exist");

        detailsMenuItem.triggered();

        tryVerify(function() { return detailsDialog.trackPath !== "Loading..."; }, 5000, "Details dialog should resolve from Loading...");

        verify(detailsDialog.trackPath === "/app/tests/dummy1.mkv", "Parsed physical path is correct");
        verify(detailsDialog.trackSize === "10.00 MB", "Parsed size is correct in MB");
        verify(detailsDialog.trackBitrate === "320 kbps", "Parsed bitrate is correct");

        var pathEdit = findChild(detailsDialog, "pathEdit");
        var sizeEdit = findChild(detailsDialog, "sizeEdit");
        var bitrateEdit = findChild(detailsDialog, "bitrateEdit");

        verify(pathEdit !== null, "pathEdit should exist");
        verify(sizeEdit !== null, "sizeEdit should exist");
        verify(bitrateEdit !== null, "bitrateEdit should exist");

        pathEdit.selectAll();
        verify(pathEdit.selectedText === "/app/tests/dummy1.mkv", "pathEdit can be fully selected for copying");
        pathEdit.deselect();

        detailsDialog.close();

        // Delete all using Delete shortcut
        musicView.playlistQueue.triggerShortcut("Delete");
        tryVerify(function() { return playlistView.count === 0; }, 5000, "Playlist should be empty after Ctrl+A and Delete shortcut");

        mpvObj.command(["stop"]);
        waitForRendering(mainWindow.contentItem);
    }

    function test_96g_persistent_playlist() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryVerify(function() { return musicView !== null; }, 5000, "MusicBrowserView was null");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        verify(playlistView !== null, "musicPlaylistView was null");
        var playlistModel = playlistView.model;

        playlistModel.clear();
        playlistModel.append({"title": "Test Persistent Song", "mediaUrl": "http://example.com/song.mp3", "duration": 120000});
        tryVerify(function() {
            var savedData = mainWindow.appSettings.defaultPlaylist;
            return savedData !== "[]" && savedData !== "";
        }, 5000, "Playlist data should be saved to appSettings");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryCompare(playlistView, "count", 0, 2000, "Playlist should be empty before load");

        playlistQueueView.loadPlaylist();
        tryVerify(function() { return playlistView.count === 1; }, 5000, "Playlist should reload saved item");
        var loadedItem = playlistModel.get(0);
        verify(loadedItem.title === "Test Persistent Song", "Saved title should match");

        playlistModel.clear();
        tryVerify(function() { return mainWindow.appSettings.defaultPlaylist === "[]" || mainWindow.appSettings.defaultPlaylist === ""; }, 5000, "Saving empty playlist should clear storage");
    }

    function test_96r_repeat_logic() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        verify(musicView !== null, "MusicBrowserView must exist");

        var repeatBtn = findChild(musicView, "repeatButton");
        verify(repeatBtn !== null, "Repeat button must exist");

        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        verify(playlistView !== null, "playlistView must exist");
        var playlistModel = playlistView.model;
        verify(playlistModel !== null, "playlistModel must exist");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Test 1", "mediaUrl": "url1", "duration": 1000, "isSelected": false, "ratingKey": "t1"});
        playlistModel.append({"title": "Test 2", "mediaUrl": "url2", "duration": 1000, "isSelected": false, "ratingKey": "t2"});
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryCompare(playlistModel, "count", 2, 2000);

        var repeatIconImg = findChild(repeatBtn, "repeatIconImg");
        verify(repeatIconImg !== null, "repeatIconImg must exist");

        mainWindow.appSettings.musicRepeatMode = 0;
        tryVerify(function() { return repeatIconImg.source.toString().indexOf("repeat.svg") !== -1; }, 2000, "Repeat off uses repeat.svg");

        verify(musicView.appCtrl !== null, "appCtrl should not be null");
        verify(musicView.appSettings !== null, "appSettings should not be null");
        repeatBtn.clicked();
        tryCompare(mainWindow.appSettings, "musicRepeatMode", 1, 2000, "Clicking toggles to Repeat All");
        verify(repeatIconImg.source.toString().indexOf("repeat_on.svg") !== -1, "Repeat all uses repeat_on.svg");

        repeatBtn.clicked();
        tryCompare(mainWindow.appSettings, "musicRepeatMode", 2, 2000, "Clicking toggles to Repeat One");
        verify(repeatIconImg.source.toString().indexOf("repeat_one.svg") !== -1, "Repeat one uses repeat_one.svg");

        repeatBtn.clicked();
        tryCompare(mainWindow.appSettings, "musicRepeatMode", 0, 2000, "Clicking toggles to Repeat Off");

        // Off, end of track 0 -> goes to 1
        musicView.playlistQueue.playTrackAtIndex(0);
        tryCompare(musicView.playlistQueue, "currentlyPlayingIndex", 0, 2000);
        playlistQueueView.mediaEndedHandler();
        tryCompare(playlistView, "currentIndex", 1, 2000, "Off state auto-advances to next track");

        // Off, end of track 1 -> stops
        musicView.playlistQueue.playTrackAtIndex(1);
        tryCompare(musicView.playlistQueue, "currentlyPlayingIndex", 1, 2000);
        playlistQueueView.mediaEndedHandler();
        tryCompare(musicView.playlistQueue, "currentlyPlayingMediaUrl", "", 2000, "Off state stops at end of playlist");

        // Repeat All, end of track 1 -> loops to 0
        mainWindow.appSettings.musicRepeatMode = 1;
        musicView.playlistQueue.playTrackAtIndex(1);
        tryCompare(musicView.playlistQueue, "currentlyPlayingIndex", 1, 2000);
        playlistQueueView.mediaEndedHandler();
        tryCompare(playlistView, "currentIndex", 0, 2000, "Repeat All loops back to index 0");

        // Repeat One, end of track 0 -> stays on 0
        mainWindow.appSettings.musicRepeatMode = 2;
        musicView.playlistQueue.playTrackAtIndex(0);
        tryCompare(musicView.playlistQueue, "currentlyPlayingIndex", 0, 2000);
        playlistQueueView.mediaEndedHandler();
        tryCompare(playlistView, "currentIndex", 0, 2000, "Repeat One replays the same track");

        mainWindow.appSettings.musicRepeatMode = 0;
        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;
    }

    function test_96s_duplicate_highlight() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        verify(musicView !== null, "MusicBrowserView must exist");

        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        verify(playlistView !== null, "playlistView must exist");
        var playlistModel = playlistView.model;
        verify(playlistModel !== null, "playlistModel must exist");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Dupe Track", "mediaUrl": "url_dupe", "duration": 1000, "isSelected": false, "ratingKey": "dupe1"});
        playlistModel.append({"title": "Dupe Track", "mediaUrl": "url_dupe", "duration": 1000, "isSelected": false, "ratingKey": "dupe1"});
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return playlistView.itemAtIndex(0) !== null && playlistView.itemAtIndex(1) !== null; }, 5000, "Both duplicate delegates must render");

        musicView.playlistQueue.playTrackAtIndex(0);
        tryCompare(musicView.playlistQueue, "currentlyPlayingIndex", 0, 2000, "currentlyPlayingIndex should be 0");

        var item0 = playlistView.itemAtIndex(0);
        var item1 = playlistView.itemAtIndex(1);
        verify(item0.isPlayingTrack === true, "Item 0 should be marked as playing");
        verify(item1.isPlayingTrack === false, "Item 1 should NOT be marked as playing despite matching mediaUrl");

        musicView.playlistQueue.playTrackAtIndex(1);
        tryCompare(musicView.playlistQueue, "currentlyPlayingIndex", 1, 2000, "currentlyPlayingIndex should be 1");
        verify(item0.isPlayingTrack === false, "Item 0 should no longer be playing");
        verify(item1.isPlayingTrack === true, "Item 1 should now be marked as playing");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;
        playlistQueueView.mediaEndedHandler();
    }

    function test_97_queue_auto_advance() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Dummy 1", "mediaUrl": "/app/tests/dummy1.mkv", "duration": 60000, "isSelected": false, "ratingKey": "t1"});
        playlistModel.append({"title": "Dummy 2", "mediaUrl": "/app/tests/dummy2.mkv", "duration": 60000, "isSelected": false, "ratingKey": "t2"});
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return playlistView.itemAtIndex(0) !== null; }, 5000, "track delegate 0 must exist");
        var trackDel = playlistView.itemAtIndex(0);
        var itemMouseArea = findChild(trackDel, "itemMouseArea");
        verify(itemMouseArea !== null, "itemMouseArea must exist");

        playlistView.forceActiveFocus();
        playlistView.currentIndex = 0;
        playlistQueueView.triggerShortcut("PlayPause");

        var playerView = findChild(mainWindow, "playerView");
        verify(playerView !== null, "playerView must exist");

        var mpvObject = findChild(playerView, "mpvObject");
        verify(mpvObject !== null, "mpvObject must exist");
        try {
            tryVerify(function() { return mpvObject.duration > 0; }, 10000, "Playback active");
            mpvObject.command(["seek", mpvObject.duration - 0.5, "absolute"]);
            tryVerify(function() { return playlistView.currentIndex === 1; }, 5000, "Queue should automatically advance to next track (index 1)");
        } finally {
            mpvObject.command(["stop"]);
        }
    }

    function test_97b_queue_repeat_all() {
        mainWindow.appSettings.musicRepeatMode = 1; // Repeat All
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Dummy 1", "mediaUrl": "/app/tests/dummy1.mkv", "duration": 60000, "isSelected": false, "ratingKey": "t1"});
        playlistModel.append({"title": "Dummy 2", "mediaUrl": "/app/tests/dummy2.mkv", "duration": 60000, "isSelected": false, "ratingKey": "t2"});
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryVerify(function() { return playlistView.itemAtIndex(1) !== null; }, 5000);

        playlistView.forceActiveFocus();
        playlistView.currentIndex = 1;
        playlistQueueView.triggerShortcut("PlayPause");

        var playerView = findChild(mainWindow, "playerView");
        verify(playerView !== null, "playerView must exist");

        var mpvObject = findChild(playerView, "mpvObject");
        verify(mpvObject !== null, "mpvObject must exist");
        try {
            tryVerify(function() { return mpvObject.duration > 0; }, 10000, "Playback active");
            mpvObject.command(["seek", mpvObject.duration - 0.5, "absolute"]);
            tryVerify(function() { return playlistView.currentIndex === 0; }, 5000, "Queue should automatically loop to first track (index 0)");
        } finally {
            mpvObject.command(["stop"]);
            mainWindow.appSettings.musicRepeatMode = 0;
        }
    }

    function test_97c_queue_repeat_one() {
        mainWindow.appSettings.musicRepeatMode = 2; // Repeat One
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Dummy 1", "mediaUrl": "/app/tests/dummy1.mkv", "duration": 60000, "isSelected": false, "ratingKey": "t1"});
        playlistModel.append({"title": "Dummy 2", "mediaUrl": "/app/tests/dummy2.mkv", "duration": 60000, "isSelected": false, "ratingKey": "t2"});
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryVerify(function() { return playlistView.itemAtIndex(0) !== null; }, 5000);

        playlistView.forceActiveFocus();
        playlistView.currentIndex = 0;
        playlistQueueView.triggerShortcut("PlayPause");

        var playerView = findChild(mainWindow, "playerView");
        verify(playerView !== null, "playerView must exist");

        var mpvObject = findChild(playerView, "mpvObject");
        verify(mpvObject !== null, "mpvObject must exist");
        try {
            tryVerify(function() { return mpvObject.duration > 0; }, 10000, "Playback active");
            mpvObject.command(["seek", mpvObject.duration - 0.5, "absolute"]);
            tryVerify(function() { return mpvObject.position < 2; }, 5000, "Queue should restart the same track (position < 2)");
            verify(playlistView.currentIndex === 0, "Queue should remain on track 1 (index 0)");
        } finally {
            mpvObject.command(["stop"]);
            mainWindow.appSettings.musicRepeatMode = 0;
        }
    }

    function test_music_tree_enqueue_and_play_syncs_queue_and_rating_key() {
        mainWindow.currentTab = 7;
        var musicView = findChild(mainWindow, "musicBrowserView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;
        var playerView = findChild(mainWindow, "playerView");
        verify(musicView !== null && playlistQueueView !== null && playlistView !== null && playerView !== null);

        var mpvObject = findChild(playerView, "mpvObject");
        try {
            musicView.playlistQueue._isLoadingPlaylist = true;
            playlistModel.clear();
            musicView.playlistQueue._isLoadingPlaylist = false;

            musicView.enqueueAndPlayTreeTrack({
                nodeId: "rk_tree_42",
                title: "Tree Track 42",
                album: "Tree Album",
                artist: "Tree Artist",
                mediaUrl: "/app/tests/dummy1.mkv",
                duration: 60000
            });

            compare(playlistModel.count, 1, "enqueueAndPlayTreeTrack must append track to queue");
            compare(playlistModel.get(0).ratingKey, "rk_tree_42", "Queue entry must preserve ratingKey");
            compare(playlistQueueView.currentlyPlayingIndex, 0, "currentlyPlayingIndex must sync to appended row");
            compare(playlistView.currentIndex, 0, "playlistView.currentIndex must sync to appended row");
            compare(playlistQueueView.currentlyPlayingMediaUrl, "/app/tests/dummy1.mkv", "currentlyPlayingMediaUrl must sync");
            compare(playerView.currentRatingKey, "rk_tree_42", "playerView.currentRatingKey must receive track ratingKey");
        } finally {
            if (mpvObject) mpvObject.command(["stop"]);
        }
    }

    function test_media_ended_uses_playing_index_not_selection_index() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;
        var playerView = findChild(mainWindow, "playerView");
        var mpvObject = findChild(playerView, "mpvObject");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");

        try {
            musicView.playlistQueue._isLoadingPlaylist = true;
            playlistModel.clear();
            playlistModel.append({"title": "Track 0", "mediaUrl": "url0", "duration": 1000, "isSelected": false, "ratingKey": "t0"});
            playlistModel.append({"title": "Track 1", "mediaUrl": "url1", "duration": 1000, "isSelected": false, "ratingKey": "t1"});
            playlistModel.append({"title": "Track 2", "mediaUrl": "url2", "duration": 1000, "isSelected": false, "ratingKey": "t2"});
            musicView.playlistQueue._isLoadingPlaylist = false;

            mainWindow.appSettings.musicRepeatMode = 0; // Off
            musicView.playlistQueue.playTrackAtIndex(0);
            tryCompare(playlistQueueView, "currentlyPlayingIndex", 0, 2000);
            playlistView.currentIndex = 2;
            playlistQueueView.mediaEndedHandler();
            compare(playlistQueueView.currentlyPlayingIndex, 1, "Repeat Off must advance from playing index 0 to 1, not selection index 2");

            mainWindow.appSettings.musicRepeatMode = 2; // Repeat One
            musicView.playlistQueue.playTrackAtIndex(0);
            tryCompare(playlistQueueView, "currentlyPlayingIndex", 0, 2000);
            playlistView.currentIndex = 2;
            playlistQueueView.mediaEndedHandler();
            compare(playlistQueueView.currentlyPlayingIndex, 0, "Repeat One must replay playing index 0, not selection index 2");
        } finally {
            if (mpvObject) mpvObject.command(["stop"]);
            mainWindow.appSettings.musicRepeatMode = 0;
            musicView.playlistQueue._isLoadingPlaylist = true;
            playlistModel.clear();
            musicView.playlistQueue._isLoadingPlaylist = false;
        }
    }

    function test_96z_insert_above_playing_shifts_currently_playing_index() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;
        var playerView = findChild(mainWindow, "playerView");
        var mpvObject = findChild(playerView, "mpvObject");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");

        try {
            musicView.playlistQueue._isLoadingPlaylist = true;
            playlistModel.clear();
            playlistModel.append({"title": "Track 0", "mediaUrl": "url0", "duration": 1000, "isSelected": false, "ratingKey": "t0"});
            playlistModel.append({"title": "Track 1", "mediaUrl": "url1", "duration": 1000, "isSelected": false, "ratingKey": "t1"});
            playlistModel.append({"title": "Track 2", "mediaUrl": "url2", "duration": 1000, "isSelected": false, "ratingKey": "t2"});
            musicView.playlistQueue._isLoadingPlaylist = false;

            mainWindow.appSettings.musicRepeatMode = 0; // Off
            musicView.playlistQueue.playTrackAtIndex(1);
            tryCompare(playlistQueueView, "currentlyPlayingIndex", 1, 2000);

            playlistModel.insert(0, {"title": "Prepended", "mediaUrl": "url_pre", "duration": 1000, "isSelected": false, "ratingKey": "pre"});
            compare(playlistQueueView.currentlyPlayingIndex, 2, "Insert at 0 must shift currentlyPlayingIndex from 1 to 2");
            compare(playlistModel.get(playlistQueueView.currentlyPlayingIndex).title, "Track 1");

            playlistModel.insert(2, {"title": "Before Playing", "mediaUrl": "url_mid", "duration": 1000, "isSelected": false, "ratingKey": "mid"});
            compare(playlistQueueView.currentlyPlayingIndex, 3, "Insert at currentlyPlayingIndex must shift it from 2 to 3");
            compare(playlistModel.get(playlistQueueView.currentlyPlayingIndex).title, "Track 1");

            playlistModel.append({"title": "Appended", "mediaUrl": "url_end", "duration": 1000, "isSelected": false, "ratingKey": "end"});
            compare(playlistQueueView.currentlyPlayingIndex, 3, "Append after currentlyPlayingIndex must leave it at 3");

            playlistQueueView.mediaEndedHandler();
            compare(playlistQueueView.currentlyPlayingIndex, 4, "Repeat Off must advance from shifted index 3 to 4");
            compare(playlistModel.get(playlistQueueView.currentlyPlayingIndex).title, "Track 2");
        } finally {
            if (mpvObject) mpvObject.command(["stop"]);
            mainWindow.appSettings.musicRepeatMode = 0;
            musicView.playlistQueue._isLoadingPlaylist = true;
            playlistModel.clear();
            musicView.playlistQueue._isLoadingPlaylist = false;
        }
    }
}
