import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "MusicViewsTest"

    function test_98_minimize_sidebar_on_music() {
        var fakeEnabled = { 
            "server1_1": { "id": "1", "type": "movie", "title": "Movies", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } 
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        
        mainWindow.appSettings.minimizeSidebarOnMusic = true;
        mainWindow.sidebarCollapsed = false;
        
        mainWindow.startupLogic();
        wait(500);
        
        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater && libraryRepeater.count >= 2; }, 5000);
        
        var moviesBtn = libraryRepeater.itemAt(0);
        mouseClick(moviesBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === false, "Sidebar should not minimize for Movies");
        
        var musicBtn = libraryRepeater.itemAt(1);
        mouseClick(musicBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === true, "Sidebar should minimize for Music");
        
        mouseClick(moviesBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === false, "Sidebar should un-minimize when switching back to Movies");
        
        // Ensure manual collapse doesn't un-collapse
        mouseClick(musicBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === true, "Sidebar should minimize for Music again");
        mainWindow.sidebarCollapsed = false; // user un-minimizes manually
        mouseClick(moviesBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === false, "Sidebar should remain un-minimized");
        
        // User minimizes manually
        mainWindow.sidebarCollapsed = true;
        mouseClick(musicBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === true, "Should stay minimized");
        mouseClick(moviesBtn);
        wait(500);
        verify(mainWindow.sidebarCollapsed === true, "Should stay minimized if manually minimized before switching");
    }

    function test_99_artist_search_and_view() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.startupLogic();
        wait(500);

        var topToolbar = findChild(mainWindow, "topToolbar");
        verify(topToolbar !== null, "Top toolbar should exist");
        var searchField = findChild(topToolbar, "searchField");
        verify(searchField !== null, "Search field should exist");

        searchField.text = "Nightwish";
        var searchDebounce = findChild(searchField, "searchDebounce");
        searchDebounce.restart();
        
        wait(2000); // Wait for debounce and network

        var searchPopup = findChild(searchField, "searchPopup");
        verify(searchPopup.opened, "Search popup should be opened");

        var searchPopupList = findChild(searchPopup, "searchPopupList");
        tryVerify(function() { return searchPopupList.count > 0; }, 5000, "Search popup should have results");

        // Simulate click on an artist result
        searchPopup.resultClicked("ar1", "https://127.0.0.1:32400", "mocktoken", "artist", "Artist: Nightwish");
        
        tryVerify(function() { 
            console.log("Current tab is: " + mainWindow.currentTab);
            return mainWindow.currentTab === 8; 
        }, 5000, "Should switch to ArtistDetailsView (tab 8)");
        var artistView = findChild(mainWindow, "artistDetailsView");
        verify(artistView !== null, "artistDetailsView should exist");
        verify(artistView.visible === true, "artistDetailsView should be visible");
    }

    function test_100_album_details_view() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.startupLogic();
        wait(500);
        
        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy");
        
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should switch to AlbumDetailsView (tab 9)");
        
        var sidebar = findChild(mainWindow, "sidebarView");
        mainWindow.sidebarCollapsed = true;
        wait(500);
        
        var albumView = findChild(mainWindow, "albumDetailsView");
        verify(albumView !== null, "albumDetailsView should exist");
        verify(albumView.visible === true, "albumDetailsView should be visible");
        
        wait(500); // Wait for mock data to load
        
        var playlistQueue = findChild(albumView, "playlistQueueView");
        var albumScrollView = findChild(albumView, "albumScrollView");
        var mainSplitView = findChild(albumView, "mainSplitView");
        verify(playlistQueue !== null, "PlaylistQueueView should exist");
        
        var albumThumb = null;
        var findThumb = function(node) {
            for (var i = 0; i < node.children.length; i++) {
                if (node.children[i].toString().indexOf("Image") !== -1 && node.children[i].source !== undefined) {
                    albumThumb = node.children[i];
                } else if (!albumThumb) {
                    findThumb(node.children[i]);
                }
            }
        };
        findThumb(albumView);
        verify(albumThumb !== null, "Album poster (thumb) should exist");
        
        tryVerify(function() {
            var mainSplitView = findChild(albumView, "mainSplitView");
            var isHoriz = mainSplitView ? mainSplitView.orientation === Qt.Horizontal : true;
            if (isHoriz) {
                var posterX = albumThumb.mapToItem(albumView, 0, 0).x;
                var posterRight = posterX + albumThumb.width;
                return playlistQueue.mapToItem(albumView, 0, 0).x >= posterRight;
            } else {
                var posterY = albumThumb.mapToItem(albumView, 0, 0).y;
                var posterBottom = posterY + albumThumb.height;
                return playlistQueue.mapToItem(albumView, 0, 0).y >= posterBottom - 50; // allow some margin
            }
        }, 5000, "PlaylistQueueView must not overlap the album poster in test_100");
    }    function test_100b_album_details_responsive() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.startupLogic();
        wait(500);
        
        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy");
        
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should switch to AlbumDetailsView (tab 9)");
        
        var sidebar = findChild(mainWindow, "sidebarView");
        mainWindow.sidebarCollapsed = true;
        wait(500);
        
        var albumView = findChild(mainWindow, "albumDetailsView");
        verify(albumView !== null, "albumDetailsView should exist");
        
        wait(500); // Wait for mock data to load
        
        var playlistQueue = findChild(albumView, "playlistQueueView");
        var albumScrollView = findChild(albumView, "albumScrollView");
        var mainSplitView = findChild(albumView, "mainSplitView");
        verify(playlistQueue !== null, "PlaylistQueueView should exist");
        
        var albumThumb = null;
        var findThumb = function(node) {
            for (var i = 0; i < node.children.length; i++) {
                if (node.children[i].toString().indexOf("Image") !== -1 && node.children[i].source !== undefined) {
                    albumThumb = node.children[i];
                } else if (!albumThumb) {
                    findThumb(node.children[i]);
                }
            }
        };
        findThumb(albumView);
        verify(albumThumb !== null, "Album poster (thumb) should exist");
        
        // Wait for dynamic layout to compute
        tryVerify(function() {
            return albumView.responsiveBreakpoint > 900;
        }, 5000, "responsiveBreakpoint MUST dynamically grow larger than 900 due to track lengths");

        // Large window
        mainWindow.width = 1800;
        mainWindow.height = 800;
        var sidebar = findChild(mainWindow, "sidebarView");
        mainWindow.sidebarCollapsed = true;
        wait(500);
        
        tryVerify(function() {
            var posterX = albumThumb.mapToItem(albumView, 0, 0).x;
            var posterWidth = albumThumb.width;
            var posterRight = posterX + posterWidth;
            var queueX = playlistQueue.mapToItem(albumView, 0, 0).x;
            console.warn("DEBUG LARGE: root.width=" + albumView.width + " reqDetails=" + albumView.requiredDetailsWidth + " reqPlaylist=" + playlistQueue.requiredPlaylistWidth + " breakpoint=" + albumView.responsiveBreakpoint + " orientation=" + mainSplitView.orientation);
            return queueX >= posterRight;
        }, 5000, "Queue should be to the right of the poster in horizontal layout");
        
        // Small window
        mainWindow.width = 600;
        wait(500);
        
        var scrollY = albumScrollView.mapToItem(albumView, 0, 0).y;
        var scrollHeight = albumScrollView.height;
        var scrollBottom = scrollY + scrollHeight;
        var queueY = playlistQueue.mapToItem(albumView, 0, 0).y;
        var qX2 = playlistQueue.mapToItem(albumView, 0, 0).x;
        
        console.warn("Small Window -> Scroll Bottom: " + scrollBottom + ", Queue Y: " + queueY + ", Queue X: " + qX2);
        verify(queueY >= scrollBottom - 1, "Queue should be below the scroll view in vertical layout");        
    }

    function test_100c_album_details_layout_setting() {
        mainWindow.appSettings.albumLayoutMode = 0; // Auto
        
        mainWindow.width = 1280;
        mainWindow.height = 720;
        
        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy");
        
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should switch to AlbumDetailsView (tab 9)");
        
        wait(500);
        
        var albumView = findChild(mainWindow, "albumDetailsView");
        verify(albumView !== null, "albumDetailsView should exist");
        
        var mainSplitView = findChild(albumView, "mainSplitView");
        
        // Force Vertical
        mainWindow.appSettings.albumLayoutMode = 1; // Vertical
        wait(200);
        
        mainWindow.width = 1800; // Large window, normally would be horizontal
        wait(500);
        verify(mainSplitView.orientation === Qt.Vertical, "Orientation should be forced to Vertical even on large window");
        
        // Force Horizontal
        mainWindow.appSettings.albumLayoutMode = 2; // Horizontal
        wait(200);
        
        mainWindow.width = 600; // Small window, normally would be vertical
        wait(500);
        verify(mainSplitView.orientation === Qt.Horizontal, "Orientation should be forced to Horizontal even on small window");
        
        // Reset
        mainWindow.appSettings.albumLayoutMode = 0;
        mainWindow.width = 1280;
        mainWindow.height = 720;
    
    function test_105_home_recently_added_music() {
        console.log("Setting app settings for Recently Added Music test...");
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.testAppSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;
        
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server1_2": { "id": "2", "type": "show", "title": "Series S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
        });
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        
        mainWindow.startupLogic();
        wait(500);
        
        mainWindow.currentTab = 0; // Home tab
        wait(500);
        
        var homeView = findChild(mainWindow, "homeView");
        verify(homeView !== null, "Home view should exist");
        
        var musicRail = findChild(homeView, "libraryRail_3"); 
        verify(musicRail !== null, "Music LibraryRail should be found");
        compare(musicRail.lastFetchedEndpoint, "/library/sections/3/all?type=9&sort=addedAt:desc", "Music rail endpoint should be correct for artist library");

        var musicList = findChild(musicRail, "recentlyAddedList");
        verify(musicList !== null, "Recently added list should exist");
        
        tryVerify(function() { return musicList.count > 0; }, 10000, "Music rail should fetch items");
        tryVerify(function() { return musicList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
        
        var poster = musicList.itemAtIndex(0);
        verify(poster !== null, "Poster should exist");
        
        // Find the mouse area to trigger click
        var posterMouseArea = findChild(poster, "posterMouseArea");
        verify(posterMouseArea !== null, "posterMouseArea should exist");
        
        mouseClick(poster, poster.width/2, poster.height/2);
        
        tryVerify(function() { return mainWindow.currentTab !== 0; }, 5000, "Should navigate away from home when an item is clicked");
        
        // Cleanup
        mainWindow.testAppSettings.enabledLibraries = oldLibs;
        mainWindow.testAppSettings.serverUrl = oldServerUrl;
        mainWindow.appSettings.serverList = oldServerList;
    }
}


    function test_106_music_recommended_recently_played_artists() {
        console.log("Setting app settings for Recently Played Artists test...");
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.testAppSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;
        
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
        });
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        
        mainWindow.startupLogic();
        wait(500);
        
        // 1. Open Sidebar and click Music
        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);
        // Reset window size from previous tests
        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        
        // 2. Open recommended tab
        var recommendedTab = findChild(musicView, "recommendedTab");
        verify(recommendedTab !== null, "Recommended tab should exist");
        mouseClick(recommendedTab, recommendedTab.width/2, recommendedTab.height/2, Qt.LeftButton);
        wait(500);
        
        verify(musicView.libraryTab === 1, "Should switch to Recommended tab");
        
        var recommendedContentLayout = findChild(musicView, "recommendedContentLayout");
        verify(recommendedContentLayout !== null, "recommendedContentLayout should exist");
        
        // 3. Find Recently Played Artists rail
        var artistRail = recommendedContentLayout.children[1];
        verify(artistRail !== null && artistRail.customTitle === "Recently Played Artists", "Artist rail should exist");
        compare(artistRail.lastFetchedEndpoint, "/library/sections/3/all?type=8&sort=lastViewedAt:desc", "Artist rail endpoint should be correct");

        var artistList = findChild(artistRail, "recentlyAddedList");
        verify(artistList !== null, "Artist list should exist");
        
        tryVerify(function() { return artistList.count > 0; }, 5000, "Artist rail should fetch items");
        
        // 4. Click artist poster natively
        tryVerify(function() { return artistList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
        var artistPoster = artistList.itemAtIndex(0);
        verify(artistPoster !== null, "Artist poster should exist natively");
        var posterMouseArea = findChild(artistPoster, "posterMouseArea");
        verify(posterMouseArea !== null, "posterMouseArea should exist");
        console.warn("TEST 106 currentTab BEFORE poster click is: " + mainWindow.currentTab);
        mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2, Qt.LeftButton);
        wait(500);
        
        tryVerify(function() { return mainWindow.currentTab === 8; }, 5000, "Should navigate to ArtistDetailsView (tab 8) when an artist is clicked");
        console.warn("TEST 106 previousTab is: " + mainWindow.previousTab);
        
        // 5. Click back and make sure we are back on Recommended page
        var artistDetailsView = findChild(mainWindow, "artistDetailsView");
        verify(artistDetailsView !== null, "artistDetailsView should exist");
        var backButton = findChild(artistDetailsView, "backButton");
        verify(backButton !== null, "backButton should exist");
        
        tryVerify(function() {
            mouseClick(backButton, backButton.width/2, backButton.height/2, Qt.LeftButton);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should navigate back to MusicBrowserView (tab 7)");
        verify(musicView.libraryTab === 1, "Should remain on Recommended tab");
        
        // Cleanup
        mainWindow.testAppSettings.enabledLibraries = oldLibs;
        mainWindow.testAppSettings.serverUrl = oldServerUrl;
        mainWindow.appSettings.serverList = oldServerList;
    }

    function test_107_music_recommended_recently_added_albums() {
        console.log("Setting app settings for Recently Added Albums test...");
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.testAppSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;
        
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
        });
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        
        mainWindow.startupLogic();
        wait(500);
        
        // 1. Open Sidebar and click Music
        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);
        // Reset window size from previous tests
        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        
        // 2. Open recommended tab
        var recommendedTab = findChild(musicView, "recommendedTab");
        verify(recommendedTab !== null, "Recommended tab should exist");
        mouseClick(recommendedTab, recommendedTab.width/2, recommendedTab.height/2, Qt.LeftButton);
        wait(500);
        
        verify(musicView.libraryTab === 1, "Should switch to Recommended tab");
        
        var recommendedContentLayout = findChild(musicView, "recommendedContentLayout");
        verify(recommendedContentLayout !== null, "recommendedContentLayout should exist");
        
        // 3. Find Recently Added Albums rail
        var albumRail = recommendedContentLayout.children[2];
        verify(albumRail !== null && albumRail.customTitle === "Recently Added in Music S1", "Album rail should exist");
        compare(albumRail.lastFetchedEndpoint, "/library/sections/3/all?type=9&sort=addedAt:desc", "Album rail endpoint should be correct");

        var albumList = findChild(albumRail, "recentlyAddedList");
        verify(albumList !== null, "Album list should exist");
        
        tryVerify(function() { return albumList.count > 0; }, 5000, "Album rail should fetch items");
        
        // 4. Click album poster natively
        mainWindow.height = 1500;
        wait(500);
        
        tryVerify(function() { return albumList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
        var albumPoster = albumList.itemAtIndex(0);
        verify(albumPoster !== null, "Album poster should exist natively");
        var posterMouseArea = findChild(albumPoster, "posterMouseArea");
        verify(posterMouseArea !== null, "posterMouseArea should exist");
        console.warn("TEST 106 currentTab BEFORE poster click is: " + mainWindow.currentTab);
        mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2, Qt.LeftButton);
        wait(500);
        
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should navigate to AlbumDetailsView (tab 9) when an album is clicked");
        console.warn("TEST 107 previousTab is: " + mainWindow.previousTab);
        
        // 5. Click back and make sure we are back on Recommended page
        var albumDetailsView = findChild(mainWindow, "albumDetailsView");
        verify(albumDetailsView !== null, "albumDetailsView should exist");
        var backButton = findChild(albumDetailsView, "backButton");
        verify(backButton !== null, "backButton should exist");
        
        tryVerify(function() {
            mouseClick(backButton, backButton.width/2, backButton.height/2, Qt.LeftButton);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should navigate back to MusicBrowserView (tab 7)");
        verify(musicView.libraryTab === 1, "Should remain on Recommended tab");
        
        // Cleanup
        mainWindow.testAppSettings.enabledLibraries = oldLibs;
        mainWindow.testAppSettings.serverUrl = oldServerUrl;
        mainWindow.appSettings.serverList = oldServerList;
    }


    function test_108_music_recommended_recently_played_playlists() {
        console.log("Setting app settings for Recently Played Playlists test...");
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.testAppSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;
        
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
        });
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        
        mainWindow.startupLogic();
        wait(500);
        
        // 1. Open Sidebar and click Music
        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        // Reset window size from previous tests
        mainWindow.width = 1280;
        mainWindow.height = 1500;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        
        // 2. Open recommended tab
        musicView.libraryTab = 1;
        wait(500);
        
        verify(musicView.libraryTab === 1, "Should switch to Recommended tab");
        
        var recommendedContentLayout = findChild(musicView, "recommendedContentLayout");
        verify(recommendedContentLayout !== null, "recommendedContentLayout should exist");
        
        // 3. Find Recently Played Playlists rail
        var playlistRail = recommendedContentLayout.children[3];
        verify(playlistRail !== null && playlistRail.customTitle === "Recently Played Playlists", "Playlist rail should exist");
        compare(playlistRail.lastFetchedEndpoint, "/playlists?playlistType=audio&sort=lastViewedAt:desc", "Playlist rail endpoint should be correct");

        var playlistList = findChild(playlistRail, "recentlyAddedList");
        verify(playlistList !== null, "Playlist list should exist");
        
        tryVerify(function() { return playlistList.count > 0; }, 5000, "Playlist rail should fetch items");
        
        // 4. Click playlist poster natively
        tryVerify(function() { return playlistList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
        var playlistPoster = playlistList.itemAtIndex(0);
        verify(playlistPoster !== null, "Playlist poster should exist natively");
        var posterMouseArea = findChild(playlistPoster, "posterMouseArea");
        verify(posterMouseArea !== null, "posterMouseArea should exist");
        
        var posterTitle = findChild(playlistPoster, "posterTitle");
        verify(posterTitle !== null, "posterTitle should exist");
        compare(posterTitle.text, "Mock Playlist - 1h30min", "Playlist poster title should include formatted duration");

        var episodeCountText = findChild(playlistPoster, "episodeCountText");
        verify(episodeCountText !== null, "episodeCountText should exist");
        compare(episodeCountText.text, "15", "Playlist poster should show correct track count");
        
        console.warn("TEST 108 currentTab BEFORE poster click is: " + mainWindow.currentTab + " (MusicBrowserView)");
        mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2, Qt.LeftButton);
        wait(500);
        
        tryVerify(function() { return mainWindow.currentTab === 10; }, 5000, "Should navigate to PlaylistDetailsView (tab 10) when a playlist is clicked");
        console.warn("TEST 108 previousTab is: " + mainWindow.previousTab);
        
        // 5. Click back and make sure we are back on Recommended page
        var playlistDetailsView = findChild(mainWindow, "playlistDetailsView");
        verify(playlistDetailsView !== null, "playlistDetailsView should exist");
        var backButton = findChild(playlistDetailsView, "backButton");
        verify(backButton !== null, "backButton should exist");
        
        tryVerify(function() {
            mouseClick(backButton, backButton.width/2, backButton.height/2, Qt.LeftButton);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should navigate back to MusicBrowserView (tab 7)");
        verify(musicView.libraryTab === 1, "Should remain on Recommended tab");
        
        // Cleanup
        mainWindow.testAppSettings.enabledLibraries = oldLibs;
        mainWindow.testAppSettings.serverUrl = oldServerUrl;
        mainWindow.appSettings.serverList = oldServerList;
    }


    function test_120_single_click_playlist_setting() {
        console.warn("Starting test_120_single_click_playlist_setting");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        mainWindow.currentTab = 7;
        wait(500);
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var treeView = findChild(musicView, "musicTreeView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;
        
        // Ensure default setting is false
        mainWindow.appSettings.singleClickToPlaylist = false;
        
        tryVerify(function() { return treeView && treeView.count > 0; }, 5000, "Music tree should load root folders");
        
        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode); 
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");
        
        musicView._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView._isLoadingPlaylist = false;
        
        // Get track node
        var trackNode = treeView.itemAtIndex(2);
        verify(trackNode !== null, "Track node must exist");
        
        // Single click (should do nothing since setting is false)
        mouseClick(trackNode);
        wait(500);
        verify(playlistView.count === 0, "Single click should do nothing by default");
        

        
        // Change setting to true
        mainWindow.appSettings.singleClickToPlaylist = true;
        
        // Single click should now add and play
        mouseClick(trackNode);
        tryVerify(function() { return playlistView.count === 1; }, 5000, "Single click should add to playlist when setting is true");
        
        // Clean up
        mainWindow.appSettings.singleClickToPlaylist = false;
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_121_music_tree_track_context_menu() {
        console.warn("Starting test_121_music_tree_track_context_menu");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var treeView = findChild(musicView, "musicTreeView");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;
        
        tryVerify(function() { return treeView && treeView.count > 0; }, 5000, "Music tree should load root folders");
        
        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode); 
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");
        
        musicView._isLoadingPlaylist = true;
        playlistModel.clear();
        musicView._isLoadingPlaylist = false;
        
        var trackNode = treeView.itemAtIndex(2);
        verify(trackNode !== null, "Track node must exist");
        
        // Right click track node
        mouseClick(trackNode, trackNode.width / 2, trackNode.height / 2, Qt.RightButton);
        wait(500);
        
        var trackContextMenu = findChild(musicView, "trackContextMenu");
        verify(trackContextMenu !== null, "trackContextMenu should exist on track right click");
        
        verify(trackContextMenu.count > 0, "Track context menu should have items");
        var menuItem = trackContextMenu.itemAt(0);
        verify(menuItem !== null, "MenuItem should exist");
        menuItem.triggered();
        
        tryVerify(function() { return playlistView.count === 1; }, 5000, "Playlist should have 1 song after context menu Add to Queue");
        
        // Clean up
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_122_music_tree_playlist_context_menus() {
        console.warn("Starting test_122_music_tree_playlist_context_menus");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var treeView = findChild(musicView, "musicTreeView");
        
        tryVerify(function() { return treeView && treeView.count > 0; }, 5000, "Music tree should load root folders");
        
        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode); 
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");
        
        // Right click track node
        var trackNode = treeView.itemAtIndex(2);
        verify(trackNode !== null, "Track node must exist");
        mouseClick(trackNode, trackNode.width / 2, trackNode.height / 2, Qt.RightButton);
        wait(500);
        
        var trackContextMenu = findChild(musicView, "trackContextMenu");
        verify(trackContextMenu !== null, "trackContextMenu should exist on track right click");
        
        verify(trackContextMenu.count >= 2, "Track context menu should have playlist items");
        var appendToPlaylistBtn = findChild(trackContextMenu, "trackAppendContextMenuBtn");
        verify(appendToPlaylistBtn !== null, "trackAppendContextMenuBtn should exist");
        appendToPlaylistBtn.triggered();
        
        var saveQueueDialog = findChild(musicView, "saveQueueDialog");
        tryVerify(function() { return saveQueueDialog && saveQueueDialog.opened; }, 5000, "Save queue dialog should open for track");
        saveQueueDialog.close();
        wait(200);

        // Right click folder node
        mouseClick(folderNode, folderNode.width / 2, folderNode.height / 2, Qt.RightButton);
        wait(500);
        
        var contextMenu = findChild(musicView, "contextMenu");
        verify(contextMenu !== null, "contextMenu should exist on folder right click");
        
        var folderAppendToPlaylistBtn = findChild(contextMenu, "folderAppendContextMenuBtn");
        verify(folderAppendToPlaylistBtn !== null, "folderAppendContextMenuBtn should exist");
        folderAppendToPlaylistBtn.triggered();
        
        tryVerify(function() { return saveQueueDialog && saveQueueDialog.opened; }, 5000, "Save queue dialog should open for folder");
        saveQueueDialog.close();
        
        // Clean up
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_123_delete_playlist_context_menu() {
        console.warn("Starting test_123_delete_playlist_context_menu");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        
        // Ensure Playlists mode
        musicView.leftViewMode = 1;
        musicView.loadPlexPlaylists();
        wait(1000);
        
        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        plexPlaylistsView.forceLayout();
        
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var plexPlaylistsModel = playlistQueueView.plexPlaylistsModel;
        
        tryVerify(function() { return plexPlaylistsModel.count > 0; }, 5000, "Playlists should load");
        
        var initialCount = plexPlaylistsModel.count;
        var pItem = plexPlaylistsView.itemAtIndex(0);
        verify(pItem !== null, "Playlist item 0 should render");
        
        // Right click playlist node
        mouseClick(pItem, pItem.width / 2, pItem.height / 2, Qt.RightButton);
        wait(500);
        
        var plContextMenu = findChild(musicView, "plContextMenu");
        verify(plContextMenu !== null, "plContextMenu should exist on right click");
        
        var deleteBtn = findChild(plContextMenu, "plContextMenuDelete");
        verify(deleteBtn !== null, "plContextMenuDelete should exist");
        deleteBtn.triggered();
        
        tryVerify(function() { return plexPlaylistsModel.count === initialCount - 1; }, 5000, "Playlist should be deleted and removed from view");
        
        // Clean up
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_124_playlist_details_context_menu() {
        console.warn("Starting test_124_playlist_details_context_menu");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        
        // Ensure Playlists mode
        musicView.leftViewMode = 1;
        musicView.loadPlexPlaylists();
        wait(1000);
        
        var plexPlaylistsView = findChild(musicView, "plexPlaylistsListView");
        plexPlaylistsView.forceLayout();
        
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var plexPlaylistsModel = playlistQueueView.plexPlaylistsModel;
        
        tryVerify(function() { return plexPlaylistsModel.count > 0; }, 5000, "Playlists should load");
        
        var pItem = plexPlaylistsView.itemAtIndex(0);
        verify(pItem !== null, "Playlist item 0 should render");
        
        // Right click playlist node
        mouseClick(pItem, pItem.width / 2, pItem.height / 2, Qt.RightButton);
        wait(500);
        
        var plContextMenu = findChild(musicView, "plContextMenu");
        verify(plContextMenu !== null, "plContextMenu should exist on right click");
        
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
        
        // Clean up
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_125_track_details_context_menu() {
        console.warn("Starting test_125_track_details_context_menu_v2");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var treeView = findChild(musicView, "musicTreeView");
        
        tryVerify(function() { return treeView && treeView.count > 0; }, 5000, "Music tree should load root folders");
        
        var folderNode = treeView.itemAtIndex(0);
        var initialCount = treeView.count;
        mouseClick(folderNode); 
        tryVerify(function() { return treeView.count > initialCount; }, 5000, "Tree should expand");
        
        // Right click track node
        var trackNode = treeView.itemAtIndex(2);
        verify(trackNode !== null, "Track node must exist");
        mouseClick(trackNode, trackNode.width / 2, trackNode.height / 2, Qt.RightButton);
        wait(500);
        
        var trackContextMenu = findChild(musicView, "trackContextMenu");
        verify(trackContextMenu !== null, "trackContextMenu should exist on track right click");
        
        var detailsBtn = findChild(trackContextMenu, "trackDetailsContextMenuBtn");
        verify(detailsBtn !== null, "trackDetailsContextMenuBtn should exist");
        detailsBtn.triggered();
        
        var detailsDialog = findChild(mainWindow, "detailsDialog");
        tryVerify(function() { return detailsDialog && detailsDialog.opened; }, 5000, "Track Details dialog should open");
        detailsDialog.close();
        wait(200);
        
        // Clean up
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_126_show_in_treeview() {
        console.warn("Starting test_126_show_in_treeview_v2");
        
        var fakeEnabled = { "server1_2": { "id": "2", "type": "artist", "title": "Music", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" } };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        wait(500);

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
        var musicBtn = libraryRepeater.itemAt(0);

        mainWindow.width = 1280;
        mainWindow.height = 720;
        wait(200);

        tryVerify(function() { 
            mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
            wait(200);
            return mainWindow.currentTab === 7; 
        }, 5000, "Should open MusicBrowserView after sidebar click");
        
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "MusicBrowserView was null");
        var playlistQueueView = findChild(musicView, "playlistQueueView");
        var playlistView = findChild(playlistQueueView, "musicPlaylistView");
        var playlistModel = playlistView.model;
        
        var treeView = findChild(musicView, "musicTreeView");
        tryVerify(function() { return treeView && treeView.count > 0; }, 5000, "Music tree should load root folders initially");
        
        musicView._isLoadingPlaylist = true;
        playlistModel.clear();
        playlistModel.append({"title": "Test Track", "mediaUrl": "test", "duration": 100, "isSelected": false, "ratingKey": "603"});
        musicView._isLoadingPlaylist = false;
        wait(1000);
        
        var trackDel = playlistView.itemAtIndex(0);
        verify(trackDel !== null, "track delegate 0 must exist");

        // Switch to Playlists tab via real click first to verify leftViewMode binding stays intact
        var playlistsBtn = findChild(musicView, "playlistsTabButton");
        verify(playlistsBtn !== null, "playlistsTabButton must exist");
        mouseClick(playlistsBtn);
        compare(musicView.leftViewMode, 1, "Clicking Playlists tab should switch leftViewMode to 1");
        tryCompare(treeView, "visible", false, 2000, "Clicking Playlists tab must hide treeView");

        // Trigger the Show in TreeView signal relay from PlaylistTrackRow -> PlaylistQueueView -> MusicBrowserView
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

        // Wait for tab switch back to Folders (leftViewMode === 0) and visible tree expansion
        tryCompare(musicView, "leftViewMode", 0, 5000, "Show in TreeView must switch sidebar back to Folders even after clicking Playlists");
        tryCompare(treeView, "visible", true, 5000, "Show in TreeView must switch sidebar StackLayout back to visible treeView");
        tryVerify(function() { return mainWindow.currentTab === 7; }, 5000, "Should switch to Music tab");
        
        tryVerify(function() {
            var selectedIdx = treeView.currentIndex;
            if (selectedIdx === -1) return false;
            var node = treeView.model.get(selectedIdx);
            return node && node.ratingKey === "603";
        }, 5000, "Target track should be selected in the tree view");
        
        // Clean up
        mainWindow.appSettings.enabledLibraries = "{}";
    }
}
