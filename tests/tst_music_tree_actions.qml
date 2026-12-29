import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "MusicTreeActionsTest"

    function test_120_single_click_playlist_setting() {
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.controller.startupLogic();

        mainWindow.currentTab = 7;
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var treeView = findChild(musicView, "musicTreeView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        mainWindow.appSettings.singleClickToPlaylist = false;

        tryVerify(function() { return treeView && treeView.count > 0 && treeView.itemAtIndex(0) !== null; }, 5000, "Music tree should load root folders");

        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode);
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return treeView.itemAtIndex(2) !== null; }, 5000, "Track node must exist");
        var trackNode = treeView.itemAtIndex(2);

        mouseClick(trackNode);
        wait(200);
        verify(playlistView.count === 0, "Single click should do nothing by default");

        mainWindow.appSettings.singleClickToPlaylist = true;
        try {
            mouseClick(trackNode);
            tryVerify(function() { return playlistView.count === 1; }, 5000, "Single click should add to playlist when setting is true");

            musicView.playlistQueue._isLoadingPlaylist = true;
            playlistModel.clear();
            musicView.playlistQueue._isLoadingPlaylist = false;
            tryCompare(playlistView, "count", 0, 2000);

            mouseDoubleClickSequence(trackNode);
            tryCompare(playlistView, "count", 1, 5000, "Double click should enqueue track once when singleClickToPlaylist is true");
            wait(150);
            compare(playlistView.count, 1, "Double click must not enqueue a duplicate track when singleClickToPlaylist is true");
        } finally {
            mainWindow.appSettings.singleClickToPlaylist = false;
            mainWindow.appSettings.enabledLibraries = "{}";
        }
    }

    function test_121_music_tree_track_context_menu() {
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

        tryVerify(function() { return treeView && treeView.count > 0 && treeView.itemAtIndex(0) !== null; }, 5000, "Music tree should load root folders");

        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode);
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return treeView.itemAtIndex(2) !== null; }, 5000, "Track node must exist");
        var trackNode = treeView.itemAtIndex(2);

        mouseClick(trackNode, trackNode.width / 2, trackNode.height / 2, Qt.RightButton);
        var trackContextMenu = findChild(musicView, "trackContextMenu");
        verify(trackContextMenu !== null, "trackContextMenu should exist on track right click");
        tryVerify(function() { return trackContextMenu.opened && trackContextMenu.count > 0; }, 5000, "Track context menu should open with items");

        var menuItem = trackContextMenu.itemAt(0);
        verify(menuItem !== null, "MenuItem should exist");
        menuItem.triggered();

        tryVerify(function() { return playlistView.count === 1; }, 5000, "Playlist should have 1 song after context menu Add to Queue");

        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_122_music_tree_playlist_context_menus() {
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

        tryVerify(function() { return treeView && treeView.count > 0 && treeView.itemAtIndex(0) !== null; }, 5000, "Music tree should load root folders");

        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode);
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");

        tryVerify(function() { return treeView.itemAtIndex(2) !== null; }, 5000, "Track node must exist");
        var trackNode = treeView.itemAtIndex(2);
        mouseClick(trackNode, trackNode.width / 2, trackNode.height / 2, Qt.RightButton);

        var trackContextMenu = findChild(musicView, "trackContextMenu");
        verify(trackContextMenu !== null, "trackContextMenu should exist on track right click");
        tryVerify(function() { return trackContextMenu.opened && trackContextMenu.count >= 2; }, 5000, "Track context menu should have playlist items");

        var appendToPlaylistBtn = findChild(trackContextMenu, "trackAppendContextMenuBtn");
        verify(appendToPlaylistBtn !== null, "trackAppendContextMenuBtn should exist");
        appendToPlaylistBtn.triggered();

        var saveQueueDialog = findChild(musicView, "saveQueueDialog");
        tryVerify(function() { return saveQueueDialog && saveQueueDialog.opened; }, 5000, "Save queue dialog should open for track");
        saveQueueDialog.close();
        tryCompare(saveQueueDialog, "opened", false, 2000);

        mouseClick(folderNode, folderNode.width / 2, folderNode.height / 2, Qt.RightButton);
        var contextMenu = findChild(musicView, "contextMenu");
        verify(contextMenu !== null, "contextMenu should exist on folder right click");
        tryCompare(contextMenu, "opened", true, 5000);

        var folderAppendToPlaylistBtn = findChild(contextMenu, "folderAppendContextMenuBtn");
        verify(folderAppendToPlaylistBtn !== null, "folderAppendContextMenuBtn should exist");
        folderAppendToPlaylistBtn.triggered();

        tryVerify(function() { return saveQueueDialog && saveQueueDialog.opened; }, 5000, "Save queue dialog should open for folder");
        saveQueueDialog.close();

        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_123_delete_playlist_context_menu() {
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

        musicView.leftViewMode = 1;
        musicView.playlistQueue.loadPlexPlaylists();

        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var plexPlaylistsModel = playlistQueueView.plexPlaylistsModel;

        tryVerify(function() { return plexPlaylistsModel.count > 0; }, 5000, "Playlists should load");
        plexPlaylistsView.forceLayout();

        var initialCount = plexPlaylistsModel.count;
        tryVerify(function() { return plexPlaylistsView.itemAtIndex(0) !== null; }, 5000, "Playlist item 0 should render");
        var pItem = plexPlaylistsView.itemAtIndex(0);

        mouseClick(pItem, pItem.width / 2, pItem.height / 2, Qt.RightButton);
        var plContextMenu = findChild(musicView, "plContextMenu");
        verify(plContextMenu !== null, "plContextMenu should exist on right click");
        tryCompare(plContextMenu, "opened", true, 5000);

        var deleteBtn = findChild(plContextMenu, "plContextMenuDelete");
        verify(deleteBtn !== null, "plContextMenuDelete should exist");
        deleteBtn.triggered();

        tryVerify(function() { return plexPlaylistsModel.count === initialCount - 1; }, 5000, "Playlist should be deleted and removed from view");

        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_124_playlist_details_context_menu() {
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

        musicView.leftViewMode = 1;
        musicView.playlistQueue.loadPlexPlaylists();

        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var plexPlaylistsModel = playlistQueueView.plexPlaylistsModel;

        tryVerify(function() { return plexPlaylistsModel.count > 0; }, 5000, "Playlists should load");
        plexPlaylistsView.forceLayout();

        tryVerify(function() { return plexPlaylistsView.itemAtIndex(0) !== null; }, 5000, "Playlist item 0 should render");
        var pItem = plexPlaylistsView.itemAtIndex(0);

        mouseClick(pItem, pItem.width / 2, pItem.height / 2, Qt.RightButton);
        var plContextMenu = findChild(musicView, "plContextMenu");
        verify(plContextMenu !== null, "plContextMenu should exist on right click");
        tryCompare(plContextMenu, "opened", true, 5000);

        var detailsBtn = findChild(plContextMenu, "plContextMenuDetails");
        verify(detailsBtn !== null, "plContextMenuDetails should exist");
        detailsBtn.triggered();

        tryVerify(function() { return mainWindow.currentTab === 10; }, 5000, "Should open playlist details view");
        var pdv = findChild(mainWindow, "playlistDetailsView");
        verify(pdv !== null, "playlistDetailsView should exist");

        tryVerify(function() {
            return pdv.detailsData !== null && pdv.detailsData.ratingKey === "p1";
        }, 5000, "Playlist Details should load the clicked playlist");

        var pdvQueue = findChild(pdv, "playlistQueueView");
        tryVerify(function() { return pdvQueue && pdvQueue.playlistModel && pdvQueue.playlistModel.count > 0; }, 5000, "Playlist Details tracks should load and be non empty");

        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_125_track_details_context_menu() {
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

        tryVerify(function() { return treeView && treeView.count > 0 && treeView.itemAtIndex(0) !== null; }, 5000, "Music tree should load root folders");

        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode);
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");

        tryVerify(function() { return treeView.itemAtIndex(2) !== null; }, 5000, "Track node must exist");
        var trackNode = treeView.itemAtIndex(2);
        mouseClick(trackNode, trackNode.width / 2, trackNode.height / 2, Qt.RightButton);

        var trackContextMenu = findChild(musicView, "trackContextMenu");
        verify(trackContextMenu !== null, "trackContextMenu should exist on track right click");
        tryCompare(trackContextMenu, "opened", true, 5000);

        var detailsBtn = findChild(trackContextMenu, "trackDetailsContextMenuBtn");
        verify(detailsBtn !== null, "trackDetailsContextMenuBtn should exist");
        detailsBtn.triggered();

        var detailsDialog = findChild(mainWindow, "detailsDialog");
        tryVerify(function() { return detailsDialog && detailsDialog.opened; }, 5000, "Track Details dialog should open");
        detailsDialog.close();

        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_126_show_in_treeview() {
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
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;

        var treeView = findChild(musicView, "musicTreeView");
        tryVerify(function() { return treeView && treeView.count > 0; }, 5000, "Music tree should load root folders initially");

        musicView.playlistQueue._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Test Track", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "603"});
        musicView.playlistQueue._isLoadingPlaylist = false;

        tryVerify(function() { return playlistView.itemAtIndex(0) !== null; }, 5000, "track delegate 0 must exist");
        var trackDel = playlistView.itemAtIndex(0);

        var playlistsBtn = findChild(musicView, "playlistsTabButton");
        verify(playlistsBtn !== null, "playlistsTabButton must exist");
        mouseClick(playlistsBtn);
        compare(musicView.leftViewMode, 1, "Clicking Playlists tab should switch leftViewMode to 1");
        tryCompare(treeView, "visible", false, 2000, "Clicking Playlists tab must hide treeView");

        playlistModel.setProperty(0, "isSelected", true);
        var showInTreeItem = findChild(trackDel, "showInTreeMenuItem");
        verify(showInTreeItem !== null, "showInTreeMenuItem must exist on PlaylistTrackRow");
        var ctxMenu = findChild(trackDel, "playlistItemContextMenu");
        verify(ctxMenu !== null, "playlistItemContextMenu must exist");
        ctxMenu.trackRatingKey = "603";
        ctxMenu.open();
        try {
            tryCompare(ctxMenu, "opened", true, 2000, "Context menu should open");
            verify(showInTreeItem.visible, "showInTreeMenuItem must be visible in queue mode");
            showInTreeItem.triggered();
        } finally {
            ctxMenu.close();
        }

        tryCompare(musicView, "leftViewMode", 0, 5000, "Show in TreeView must switch sidebar back to Folders even after clicking Playlists");
        tryCompare(treeView, "visible", true, 5000, "Show in TreeView must switch sidebar StackLayout back to visible treeView");
        tryVerify(function() { return mainWindow.currentTab === 7; }, 5000, "Should switch to Music tab");

        tryVerify(function() {
            var selectedIdx = treeView.currentIndex;
            if (selectedIdx === -1) return false;
            var node = treeView.model.get(selectedIdx);
            return node && node.ratingKey === "603";
        }, 5000, "Target track should be selected in the tree view");

        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_126_folder_playlist_context_menu_expands_descendant_tracks() {
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, owned: true, accessToken: "mocktoken", connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.controller.startupLogic();

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        waitForRendering(mainWindow.contentItem);

        try {
            tryVerify(function() {
                mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
                return mainWindow.currentTab === 7;
            }, 5000, "Should open MusicBrowserView after sidebar click");

            var musicView = findChild(mainWindow, "musicBrowserView");
            verify(musicView !== null);
            var treeView = findChild(musicView, "musicTreeView");
            var playlistQueue = findChild(musicView, "playlistQueueView");
            var saveQueueDialog = findChild(musicView, "saveQueueDialog");
            verify(treeView !== null && playlistQueue !== null && saveQueueDialog !== null);

            tryVerify(function() { return treeView.count > 0 && treeView.itemAtIndex(0) !== null; }, 5000, "Music tree should load folder 500");
            var folderNode = treeView.itemAtIndex(0);

            // 1. Add to Playlist expands folder 500 into descendant track ratingKeys in DFS order
            mouseClick(folderNode, folderNode.width / 2, folderNode.height / 2, Qt.RightButton);
            var contextMenu = findChild(musicView, "contextMenu");
            verify(contextMenu !== null);
            tryVerify(function() { return contextMenu.opened && playlistQueue.latestPlaylistId !== ""; }, 5000, "Folder context menu should open and load latest playlist");

            var latestId = playlistQueue.latestPlaylistId;
            var folderAppendBtn = findChild(contextMenu, "folderAppendContextMenuBtn");
            verify(folderAppendBtn !== null);
            folderAppendBtn.triggered();

            tryVerify(function() { return saveQueueDialog.opened; }, 5000, "Save queue dialog should open after crawling folder tracks");
            compare(saveQueueDialog.targetKeys, "601,602,603", "Folder Add to Playlist must pass descendant track keys, not folderId 500");
            saveQueueDialog.close();
            tryCompare(saveQueueDialog, "opened", false, 2000);

            // 2. Add to latest playlist actually appends descendant track keys 601, 602, 603 (never 500)
            mouseClick(folderNode, folderNode.width / 2, folderNode.height / 2, Qt.RightButton);
            tryCompare(contextMenu, "opened", true, 5000);
            var appendLatestBtn = findChild(contextMenu, "folderAppendLatestContextMenuBtn");
            verify(appendLatestBtn !== null && appendLatestBtn.visible);
            appendLatestBtn.triggered();

            var foundKeys = [];
            tryVerify(function() {
                var done = false;
                mainWindow.controller.connectionManager.fetchJson(
                    "https://127.0.0.1:32400/playlists/" + encodeURIComponent(latestId) + "/items",
                    "mocktoken",
                    function(body, status) {
                        if (status === 200 && body !== "") {
                            try {
                                var parsed = JSON.parse(body);
                                var items = (parsed.MediaContainer && parsed.MediaContainer.Metadata) ? parsed.MediaContainer.Metadata : [];
                                foundKeys = items.map(function(it) { return String(it.ratingKey); });
                            } catch (e) {
                                console.warn("Failed to parse playlist items JSON in test:", e);
                            }
                        }
                        done = true;
                    }
                );
                var deadline = Date.now() + 2000;
                while (!done && Date.now() < deadline) {
                    wait(20);
                }
                return foundKeys.indexOf("601") !== -1 && foundKeys.indexOf("602") !== -1 && foundKeys.indexOf("603") !== -1;
            }, 6000, "Latest playlist must contain crawled descendant tracks 601, 602, 603 (got: " + foundKeys.join(",") + ")");
            verify(foundKeys.indexOf("500") === -1, "Raw folderId 500 must never be appended to playlist");
        } finally {
            mainWindow.appSettings.enabledLibraries = "{}";
        }
    }
}
