import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0
import "qrc:/qt/qml/flex_player_test_module/src/AppTabs.js" as AppTabs

FlexMainTestCase {
    name: "MusicPlaylistsTest"

    function test_96t_playlist_toggle() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView must exist");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");

        musicView.leftViewMode = 0;
        verify(musicView.leftViewMode === 0, "Default view mode should be Folders");

        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        var treeListView = findChild(musicView, "musicTreeView");

        // 1. Toggle to Playlists
        musicView.leftViewMode = 1;
        musicView.playlistQueue.loadPlexPlaylists();

        var listModel = plexPlaylistsView.model;
        verify(listModel !== null, "Playlists model should not be null");
        tryCompare(listModel, "count", 5, 5000, "Should load 5 audio playlists from mock server");
        verify(listModel.get(0).title === "Chill Vibes", "First playlist title match");
        verify(listModel.get(1).title === "Workout Mix", "Second playlist title match");

        // 2. Toggle to Folders
        musicView.leftViewMode = 0;
        tryCompare(musicView, "leftViewMode", 0, 2000);
        var treeModel = treeListView.model;
        verify(treeModel !== null, "Tree model should not be null");
    }

    function test_96u_playlist_add_context_menu() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");

        musicView.leftViewMode = 0;
        musicView.leftViewMode = 1;
        musicView.playlistQueue.loadPlexPlaylists();

        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        tryVerify(function() { return plexPlaylistsView.model && plexPlaylistsView.model.count > 0; }, 5000, "Playlists should load");
        plexPlaylistsView.forceLayout();

        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;

        var plItem0 = null;
        tryVerify(function() {
            plItem0 = plexPlaylistsView.itemAtIndex(0);
            return plItem0 !== null;
        }, 3000, "Playlist item 0 should render");

        var plContextMenu = findChild(musicView, "plContextMenu");
        verify(plContextMenu !== null, "plContextMenu must exist");
        var plContextMenuAdd = findChild(plContextMenu, "plContextMenuAdd");
        verify(plContextMenuAdd !== null, "plContextMenuAdd must exist");

        plContextMenuAdd.triggered();

        tryCompare(playlistModel, "count", 2, 5000, "Should have added 2 tracks to the main playlist");
        verify(playlistModel.get(0).title === "Playlist Track 1", "First track matched");
        verify(playlistModel.get(1).title === "Playlist Track 2", "Second track matched");
    }

    function test_96v_playlist_add_drag_drop() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.leftViewMode = 1;
        musicView.playlistQueue.loadPlexPlaylists();

        var listModel = plexPlaylistsView.model;
        tryVerify(function() { return listModel && listModel.count > 0; }, 5000, "Playlists should load");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;

        // Test the DropArea action logic directly (QTest internal drag-and-drop limitation in headless QML)
        var mockDragData = {"title": listModel.get(0).title, "isPlexPlaylist": true, "ratingKey": listModel.get(0).ratingKey};
        musicView.playlistQueue.addPlexPlaylist(mockDragData.ratingKey, playlistModel.count);

        tryCompare(playlistModel, "count", 2, 5000, "Drag and drop should have added 2 tracks to the main playlist");
        verify(playlistModel.get(0).title === "Playlist Track 1", "First track matched");
    }

    function test_96x_queue_width_and_drag() {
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

        var playlistQueueView = findChild(musicView, "playlistQueueView");
        verify(playlistQueueView !== null, "PlaylistQueueView was null");

        tryVerify(function() { return playlistQueueView.width > 200 && playlistQueueView.height > 200; }, 5000, "Playlist queue dimensions should be substantially large, not collapsed");

        var playlistContainer = null;
        for (var i = 0; i < playlistQueueView.children.length; i++) {
            if (playlistQueueView.children[i].toString().indexOf("Rectangle") !== -1) {
                playlistContainer = playlistQueueView.children[i];
                break;
            }
        }

        verify(playlistContainer !== null, "playlistContainer should exist");
        verify(playlistContainer.width === playlistQueueView.width, "playlistContainer should fill width");
        verify(playlistContainer.height === playlistQueueView.height, "playlistContainer should fill height");

        var treeView = findChild(musicView, "musicTreeView");
        tryVerify(function() { return treeView && treeView.count > 0 && treeView.itemAtIndex(0) !== null; }, 5000, "Music tree should load root folders and instantiate first delegate");

        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        var folderNode = treeView.itemAtIndex(0);
        var dropTargetX = playlistQueueView.mapToItem(null, playlistQueueView.width / 2, playlistQueueView.height / 2).x;
        var dropTargetY = playlistQueueView.mapToItem(null, playlistQueueView.width / 2, playlistQueueView.height / 2).y;
        var srcX = folderNode.mapToItem(null, folderNode.width / 2, folderNode.height / 2).x;
        var srcY = folderNode.mapToItem(null, folderNode.width / 2, folderNode.height / 2).y;

        mouseDrag(folderNode, folderNode.width / 2, folderNode.height / 2, dropTargetX - srcX, dropTargetY - srcY, Qt.LeftButton, Qt.NoModifier, 500);

        tryVerify(function() { return playlistModel.count > 0; }, 5000, "Playlist should populate after REAL directory drag and drop");
    }

    function test_96w_save_playlist_dialog() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Test 1", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "t1"});
        playlistModel.append({"title": "Test 2", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "t2"});
        musicView.playlistQueue._isLoadingPlaylist = false;
        tryCompare(playlistModel, "count", 2, 2000);

        var saveQueueBtn = findChild(musicView, "saveQueueBtn");
        verify(saveQueueBtn !== null, "saveQueueBtn must exist");
        saveQueueBtn.visible = true;

        var saveQueueDialog = findChild(musicView, "saveQueueDialog");
        verify(saveQueueDialog !== null, "saveQueueDialog must exist");

        musicView.playlistQueue.loadPlexPlaylists();
        saveQueueDialog.open();
        tryCompare(saveQueueDialog, "opened", true, 5000, "Dialog should be open");

        var playlistNameInput = findChild(saveQueueDialog, "playlistNameInput");
        verify(playlistNameInput !== null, "playlistNameInput must exist");

        playlistNameInput.text = "New UI Test Playlist";
        musicView.playlistQueue.saveQueueAsNewPlaylist(playlistNameInput.text);
        saveQueueDialog.close();
        tryCompare(saveQueueDialog, "opened", false, 5000, "Dialog should close after creating");

        saveQueueDialog.open();
        tryCompare(saveQueueDialog, "opened", true, 5000, "Dialog should be open");

        var existingPlaylistsView = findChild(saveQueueDialog, "existingPlaylistsView");
        verify(existingPlaylistsView !== null, "existingPlaylistsView must exist");

        var eplModel = existingPlaylistsView.model;
        // Stateful POST /playlists adds "New UI Test Playlist" on top of the 5 base audio playlists
        tryCompare(eplModel, "count", 6, 5000, "existing playlists model should have 6 items after creating one");

        var lastItemIdx = eplModel.count - 1;
        compare(eplModel.get(lastItemIdx).title, "New UI Test Playlist", "Newly created playlist must appear in list");
        var pOpt = null;
        tryVerify(function() {
            existingPlaylistsView.forceLayout();
            existingPlaylistsView.positionViewAtIndex(lastItemIdx, ListView.Visible);
            pOpt = existingPlaylistsView.itemAtIndex(lastItemIdx);
            return pOpt !== null && pOpt.height > 0 && pOpt.visible;
        }, 3000, "Newly created playlist item must exist and be physically visible");

        pOpt.clicked();

        var appendPlaylistBtn = findChild(saveQueueDialog, "appendPlaylistBtn");
        verify(appendPlaylistBtn !== null, "appendPlaylistBtn must exist");
        tryCompare(appendPlaylistBtn, "visible", true, 2000, "appendPlaylistBtn must be visible when an item is selected");

        var mutationSpy = Qt.createQmlObject('import QtTest 1.0; SignalSpy { signalName: "playlistMutated" }', mainWindow, "appendMutationSpy");
        mutationSpy.target = mainWindow.controller.apiClient;
        try {
            mouseClick(appendPlaylistBtn);
            tryCompare(saveQueueDialog, "opened", false, 5000, "Dialog should close after appending");
            tryVerify(function() { return mutationSpy.count >= 1; }, 5000, "Append PUT mutation must complete before opening playlist");
            compare(mutationSpy.signalArguments[0][1], true, "Append playlist mutation must succeed");
        } finally {
            mutationSpy.destroy();
        }
    }

    function test_96y_playlist_queue_append_context_menu() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Test 1", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "t1"});
        playlistModel.append({"title": "Test 2", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "t2"});
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return playlistView.itemAtIndex(0) !== null; }, 5000, "track delegate 0 must exist");
        var trackDel = playlistView.itemAtIndex(0);

        playlistModel.setProperty(0, "isSelected", true);

        var playlistItemContextMenu = findChild(trackDel, "playlistItemContextMenu");
        verify(playlistItemContextMenu !== null, "playlistItemContextMenu must exist");

        var appendContextMenuBtn = null;
        for (var i = 0; i < playlistItemContextMenu.count; i++) {
            var it = playlistItemContextMenu.itemAt(i);
            if (it && it.objectName === "appendContextMenuBtn") { appendContextMenuBtn = it; break; }
        }
        verify(appendContextMenuBtn !== null, "appendContextMenuBtn must exist");

        // Trigger via .triggered() because physical clicks on QML Menu popups crash headless Weston
        appendContextMenuBtn.triggered();

        var saveQueueDialog = findChild(musicView, "saveQueueDialog");
        verify(saveQueueDialog !== null, "saveQueueDialog must exist");
        tryCompare(saveQueueDialog, "isSelectionMode", true, 5000, "saveQueueDialog should be in selection mode");
        compare(saveQueueDialog.targetKeys, "t1", "Target keys should contain just the clicked track");

        playlistQueueView.loadPlexPlaylists();

        var existingPlaylistsView = findChild(saveQueueDialog, "existingPlaylistsView");
        verify(existingPlaylistsView !== null, "existingPlaylistsView must exist");
        tryVerify(function() { return existingPlaylistsView.model.count === 5; }, 5000, "Playlists should load");

        saveQueueDialog.selectedPlaylistId = "p5";
        saveQueueDialog.selectedPlaylistTitle = "Party Time";

        var appendPlaylistBtn = findChild(saveQueueDialog, "appendPlaylistBtn");
        verify(appendPlaylistBtn !== null, "appendPlaylistBtn must exist");
        tryCompare(appendPlaylistBtn, "visible", true, 2000, "appendPlaylistBtn must be visible");

        var replacePlaylistBtn = findChild(saveQueueDialog, "replacePlaylistBtn");
        verify(replacePlaylistBtn !== null, "replacePlaylistBtn must exist");
        verify(replacePlaylistBtn.visible === false, "replacePlaylistBtn must be hidden in selection mode");

        var mutationSpy = Qt.createQmlObject('import QtTest 1.0; SignalSpy { signalName: "playlistMutated" }', mainWindow, "appendMutationSpy");
        mutationSpy.target = mainWindow.controller.apiClient;
        try {
            mouseClick(appendPlaylistBtn);
            tryCompare(saveQueueDialog, "opened", false, 5000, "Dialog should close after appending");
            tryVerify(function() { return mutationSpy.count >= 1; }, 5000, "Append PUT mutation must complete before opening playlist");
            compare(mutationSpy.signalArguments[0][1], true, "Append playlist mutation must succeed");
        } finally {
            mutationSpy.destroy();
        }

        var playlistDetailsView = findChild(mainWindow, "playlistDetailsView");
        verify(playlistDetailsView !== null, "playlistDetailsView must exist");

        mainWindow.openPlaylist("p5", "https://127.0.0.1:32400", "mocktoken");
        tryCompare(mainWindow, "currentTab", 10, 5000, "Should navigate to Playlist Details (tab 10)");

        var pqv = findChild(playlistDetailsView, "playlistQueueView");
        verify(pqv !== null, "PlaylistQueueView in Details must exist");
        var pv = findChild(pqv, "musicPlaylistView");
        verify(pv !== null, "musicPlaylistView in Details must exist");

        var appendedModel = pv.model;
        tryVerify(function() { return appendedModel.count >= 2; }, 5000, "Playlist p5 should now have at least 2 tracks");

        var firstTrack = appendedModel.get(0);
        var lastTrack = appendedModel.get(appendedModel.count - 1);
        verify(lastTrack.ratingKey === "t1" || firstTrack.ratingKey === "t1", "One of the tracks should be t1");

        var backBtn = findChild(playlistDetailsView, "backButton");
        if (backBtn) {
            mouseClick(backBtn);
            tryVerify(function() { return mainWindow.currentTab !== 10; }, 5000);
        }
    }

    function test_96z_append_latest_playlist_context_menu() {
        mainWindow.currentTab = AppTabs.Music;
        var musicView = findChild(mainWindow, "musicBrowserView");
        tryCompare(musicView, "visible", true, 5000, "MusicBrowserView must be visible on AppTabs.Music");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Test 1", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "t1"});
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return playlistView.itemAtIndex(0) !== null; }, 5000, "track delegate 0 must exist");
        var trackDel = playlistView.itemAtIndex(0);

        playlistModel.setProperty(0, "isSelected", true);
        var playlistItemContextMenu = findChild(trackDel, "playlistItemContextMenu");
        verify(playlistItemContextMenu !== null, "playlistItemContextMenu must exist");

        playlistQueueView.fetchLatestPlaylist();
        var appendLatestContextMenuBtn = null;
        for (var j = 0; j < playlistItemContextMenu.count; j++) {
            var it2 = playlistItemContextMenu.itemAt(j);
            if (it2 && it2.objectName === "appendLatestContextMenuBtn") { appendLatestContextMenuBtn = it2; break; }
        }
        verify(appendLatestContextMenuBtn !== null, "appendLatestContextMenuBtn must exist");
        tryVerify(function() { return playlistQueueView.latestPlaylistId !== ""; }, 5000, "Latest playlist should load from mock server");

        var mutationSpy = Qt.createQmlObject('import QtTest 1.0; SignalSpy { signalName: "playlistMutated" }', mainWindow, "mutationSpy96z");
        mutationSpy.target = mainWindow.controller.apiClient;
        try {
            appendLatestContextMenuBtn.triggered();
            tryVerify(function() { return mutationSpy.count >= 1; }, 5000, "appendLatestContextMenuBtn PUT mutation must complete before GET");
            compare(mutationSpy.signalArguments[0][1], true, "appendLatest playlist mutation must succeed");
        } finally {
            mutationSpy.destroy();
        }

        mainWindow.openPlaylist("p1", "https://127.0.0.1:32400", "mocktoken");
        tryCompare(mainWindow, "currentTab", 10, 5000, "Should navigate to Playlist Details (tab 10)");

        var playlistDetailsView = findChild(mainWindow, "playlistDetailsView");
        verify(playlistDetailsView !== null, "playlistDetailsView must exist");

        var pqv = findChild(playlistDetailsView, "playlistQueueView");
        verify(pqv !== null, "PlaylistQueueView in Details must exist");
        var pv = findChild(pqv, "musicPlaylistView");
        verify(pv !== null, "musicPlaylistView in Details must exist");

        var appendedModel = pv.model;
        tryVerify(function() { return appendedModel.count >= 2; }, 5000, "Playlist p1 should have tracks appended");

        var lastTrack = appendedModel.get(appendedModel.count - 1);
        var firstTrack = appendedModel.get(0);
        verify(lastTrack.ratingKey === "t1" || firstTrack.ratingKey === "t1", "One of the tracks should be t1");

        var backBtn = findChild(playlistDetailsView, "backButton");
        if (backBtn) {
            mouseClick(backBtn);
            tryVerify(function() { return mainWindow.currentTab !== 10; }, 5000);
        }
    }
}
