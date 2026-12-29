import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "MusicRecommendedAndDetailsTest"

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

        mainWindow.controller.startupLogic();

        var sidebar = findChild(mainWindow, "sidebarView");
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        tryVerify(function() { return libraryRepeater && libraryRepeater.count >= 2; }, 5000);

        var moviesBtn = libraryRepeater.itemAt(0);
        var musicBtn = libraryRepeater.itemAt(1);
        tryVerify(function() { return moviesBtn !== null && musicBtn !== null && moviesBtn.y !== musicBtn.y; }, 5000, "Sidebar buttons should be laid out");
        waitForRendering(sidebar);
        mouseClick(moviesBtn);
        tryCompare(mainWindow, "currentTab", 1, 5000);
        verify(mainWindow.sidebarCollapsed === false, "Sidebar should not minimize for Movies");

        mouseClick(musicBtn);
        tryCompare(mainWindow, "sidebarCollapsed", true, 5000, "Sidebar should minimize for Music");

        mouseClick(moviesBtn);
        tryCompare(mainWindow, "sidebarCollapsed", false, 5000, "Sidebar should un-minimize when switching back to Movies");

        // Ensure manual collapse doesn't un-collapse
        mouseClick(musicBtn);
        tryCompare(mainWindow, "sidebarCollapsed", true, 5000, "Sidebar should minimize for Music again");
        mainWindow.sidebarCollapsed = false;
        mouseClick(moviesBtn);
        tryCompare(mainWindow, "currentTab", 1, 5000);
        verify(mainWindow.sidebarCollapsed === false, "Sidebar should remain un-minimized");

        // User minimizes manually
        mainWindow.sidebarCollapsed = true;
        mouseClick(musicBtn);
        tryCompare(mainWindow, "currentTab", 7, 5000);
        verify(mainWindow.sidebarCollapsed === true, "Should stay minimized");
        mouseClick(moviesBtn);
        tryCompare(mainWindow, "currentTab", 1, 5000);
        verify(mainWindow.sidebarCollapsed === true, "Should stay minimized if manually minimized before switching");
    }

    function test_99_artist_search_and_view() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.startupLogic();

        var topToolbar = findChild(mainWindow, "topToolbar");
        verify(topToolbar !== null, "Top toolbar should exist");
        var searchField = findChild(topToolbar, "searchField");
        verify(searchField !== null, "Search field should exist");

        searchField.text = "Nightwish";
        var searchDebounce = findChild(searchField, "searchDebounce");
        searchDebounce.restart();

        var searchPopup = findChild(searchField, "searchPopup");
        tryCompare(searchPopup, "opened", true, 5000, "Search popup should be opened");

        var searchPopupList = findChild(searchPopup, "searchPopupList");
        tryVerify(function() { return searchPopupList.count > 0; }, 5000, "Search popup should have results");

        searchPopup.resultClicked("ar1", "https://127.0.0.1:32400", "mocktoken", "artist", "Artist: Nightwish");

        tryVerify(function() { return mainWindow.currentTab === 8; }, 5000, "Should switch to ArtistDetailsView (tab 8)");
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
        mainWindow.controller.startupLogic();

        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy");
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should switch to AlbumDetailsView (tab 9)");

        mainWindow.sidebarCollapsed = true;

        var albumView = findChild(mainWindow, "albumDetailsView");
        verify(albumView !== null, "albumDetailsView should exist");
        verify(albumView.visible === true, "albumDetailsView should be visible");

        var playlistQueue = findChild(albumView, "playlistQueueView");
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
                return playlistQueue.mapToItem(albumView, 0, 0).y >= posterBottom - 50;
            }
        }, 5000, "PlaylistQueueView must not overlap the album poster in test_100");
    }

    function test_100b_album_details_responsive() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
        mainWindow.controller.startupLogic();

        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy");
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should switch to AlbumDetailsView (tab 9)");

        mainWindow.sidebarCollapsed = true;

        var albumView = findChild(mainWindow, "albumDetailsView");
        verify(albumView !== null, "albumDetailsView should exist");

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
            return albumView.responsiveBreakpoint > 900;
        }, 5000, "responsiveBreakpoint MUST dynamically grow larger than 900 due to track lengths");

        // Large window
        mainWindow.width = 1800;
        mainWindow.height = 800;
        mainWindow.sidebarCollapsed = true;

        tryVerify(function() {
            var posterX = albumThumb.mapToItem(albumView, 0, 0).x;
            var posterRight = posterX + albumThumb.width;
            var queueX = playlistQueue.mapToItem(albumView, 0, 0).x;
            return queueX >= posterRight;
        }, 5000, "Queue should be to the right of the poster in horizontal layout");

        // Small window
        mainWindow.width = 600;
        tryVerify(function() {
            var scrollY = albumScrollView.mapToItem(albumView, 0, 0).y;
            var scrollBottom = scrollY + albumScrollView.height;
            var queueY = playlistQueue.mapToItem(albumView, 0, 0).y;
            return queueY >= scrollBottom - 1;
        }, 5000, "Queue should be below the scroll view in vertical layout");
    }

    function test_100c_album_details_layout_setting() {
        mainWindow.appSettings.albumLayoutMode = 0; // Auto
        mainWindow.width = 1280;
        mainWindow.height = 720;

        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy");
        tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should switch to AlbumDetailsView (tab 9)");

        var albumView = findChild(mainWindow, "albumDetailsView");
        verify(albumView !== null, "albumDetailsView should exist");
        var mainSplitView = findChild(albumView, "mainSplitView");

        // Force Vertical
        mainWindow.appSettings.albumLayoutMode = 1;
        mainWindow.width = 1800;
        tryCompare(mainSplitView, "orientation", Qt.Vertical, 5000, "Orientation should be forced to Vertical even on large window");

        // Force Horizontal
        mainWindow.appSettings.albumLayoutMode = 2;
        mainWindow.width = 600;
        tryCompare(mainSplitView, "orientation", Qt.Horizontal, 5000, "Orientation should be forced to Horizontal even on small window");

        // Reset
        mainWindow.appSettings.albumLayoutMode = 0;
        mainWindow.width = 1280;
        mainWindow.height = 720;
    }

    function test_105_home_recently_added_music() {
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.appSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;
        var oldHeight = mainWindow.height;

        try {
            mainWindow.appSettings.enabledLibraries = JSON.stringify({
                "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
                "server1_2": { "id": "2", "type": "show", "title": "Series S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
                "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
            });
            mainWindow.appSettings.serverUrl = "https://127.0.0.1:32400";
            mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);

            mainWindow.controller.startupLogic();
            mainWindow.height = 1800;
            mainWindow.currentTab = 0;

            var homeView = findChild(mainWindow, "homeView");
            verify(homeView !== null, "Home view should exist");

            var musicRail = null;
            tryVerify(function() {
                musicRail = findChild(homeView, "libraryRail_3");
                return musicRail !== null;
            }, 5000, "Music LibraryRail should be found");
            compare(musicRail.lastFetchedEndpoint, "/library/sections/3/all?type=9&sort=addedAt:desc", "Music rail endpoint should be correct for artist library");

            var musicList = findChild(musicRail, "recentlyAddedList");
            verify(musicList !== null, "Recently added list should exist");

            tryVerify(function() { return musicList.count > 0; }, 10000, "Music rail should fetch items");
            tryVerify(function() { return musicList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");

            if (homeView.scrollFlickable) {
                homeView.scrollFlickable.contentY = Math.max(0, musicRail.y - 40);
            }
            var poster = musicList.itemAtIndex(0);
            var posterMouseArea = findChild(poster, "posterMouseArea");
            verify(posterMouseArea !== null, "posterMouseArea should exist");
            waitForRendering(posterMouseArea);

            mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2);
            tryVerify(function() { return mainWindow.currentTab !== 0; }, 5000, "Should navigate away from home when an item is clicked");
        } finally {
            mainWindow.height = oldHeight;
            mainWindow.appSettings.enabledLibraries = oldLibs;
            mainWindow.appSettings.serverUrl = oldServerUrl;
            mainWindow.appSettings.serverList = oldServerList;
        }
    }

    function test_106_music_recommended_recently_played_artists() {
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.appSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;

        try {
            mainWindow.appSettings.enabledLibraries = JSON.stringify({
                "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
            });
            mainWindow.appSettings.serverUrl = "https://127.0.0.1:32400";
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

            var recommendedTab = findChild(musicView, "recommendedTab");
            verify(recommendedTab !== null, "Recommended tab should exist");
            mouseClick(recommendedTab, recommendedTab.width/2, recommendedTab.height/2, Qt.LeftButton);
            tryCompare(musicView, "libraryTab", 1, 5000, "Should switch to Recommended tab");

            var recommendedContentLayout = findChild(musicView, "recommendedContentLayout");
            verify(recommendedContentLayout !== null, "recommendedContentLayout should exist");

            var artistRail = recommendedContentLayout.children[1];
            verify(artistRail !== null && artistRail.customTitle === "Recently Played Artists", "Artist rail should exist");
            compare(artistRail.lastFetchedEndpoint, "/library/sections/3/all?type=8&sort=lastViewedAt:desc", "Artist rail endpoint should be correct");

            var artistList = findChild(artistRail, "recentlyAddedList");
            verify(artistList !== null, "Artist list should exist");
            tryVerify(function() { return artistList.count > 0; }, 5000, "Artist rail should fetch items");
            tryVerify(function() { return artistList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");

            var artistPoster = artistList.itemAtIndex(0);
            var posterMouseArea = findChild(artistPoster, "posterMouseArea");
            verify(posterMouseArea !== null, "posterMouseArea should exist");
            mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2, Qt.LeftButton);

            tryVerify(function() { return mainWindow.currentTab === 8; }, 5000, "Should navigate to ArtistDetailsView (tab 8) when an artist is clicked");

            var artistDetailsView = findChild(mainWindow, "artistDetailsView");
            verify(artistDetailsView !== null, "artistDetailsView should exist");
            var backButton = findChild(artistDetailsView, "backButton");
            verify(backButton !== null, "backButton should exist");

            tryVerify(function() {
                mouseClick(backButton, backButton.width/2, backButton.height/2, Qt.LeftButton);
                return mainWindow.currentTab === 7;
            }, 5000, "Should navigate back to MusicBrowserView (tab 7)");
            verify(musicView.libraryTab === 1, "Should remain on Recommended tab");
        } finally {
            mainWindow.appSettings.enabledLibraries = oldLibs;
            mainWindow.appSettings.serverUrl = oldServerUrl;
            mainWindow.appSettings.serverList = oldServerList;
        }
    }

    function test_107_music_recommended_recently_added_albums() {
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.appSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;
        var oldHeight = mainWindow.height;

        try {
            mainWindow.appSettings.enabledLibraries = JSON.stringify({
                "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
            });
            mainWindow.appSettings.serverUrl = "https://127.0.0.1:32400";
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

            var recommendedTab = findChild(musicView, "recommendedTab");
            verify(recommendedTab !== null, "Recommended tab should exist");
            mouseClick(recommendedTab, recommendedTab.width/2, recommendedTab.height/2, Qt.LeftButton);
            tryCompare(musicView, "libraryTab", 1, 5000, "Should switch to Recommended tab");

            var recommendedContentLayout = findChild(musicView, "recommendedContentLayout");
            verify(recommendedContentLayout !== null, "recommendedContentLayout should exist");

            var albumRail = recommendedContentLayout.children[2];
            verify(albumRail !== null && albumRail.customTitle === "Recently Added in Music S1", "Album rail should exist");
            compare(albumRail.lastFetchedEndpoint, "/library/sections/3/all?type=9&sort=addedAt:desc", "Album rail endpoint should be correct");

            var albumList = findChild(albumRail, "recentlyAddedList");
            verify(albumList !== null, "Album list should exist");
            tryVerify(function() { return albumList.count > 0; }, 5000, "Album rail should fetch items");

            mainWindow.height = 1500;
            waitForRendering(mainWindow.contentItem);
            tryVerify(function() { return albumList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
            var albumPoster = albumList.itemAtIndex(0);
            var posterMouseArea = findChild(albumPoster, "posterMouseArea");
            verify(posterMouseArea !== null, "posterMouseArea should exist");
            mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2, Qt.LeftButton);

            tryVerify(function() { return mainWindow.currentTab === 9; }, 5000, "Should navigate to AlbumDetailsView (tab 9) when an album is clicked");

            var albumDetailsView = findChild(mainWindow, "albumDetailsView");
            verify(albumDetailsView !== null, "albumDetailsView should exist");
            var backButton = findChild(albumDetailsView, "backButton");
            verify(backButton !== null, "backButton should exist");

            tryVerify(function() {
                mouseClick(backButton, backButton.width/2, backButton.height/2, Qt.LeftButton);
                return mainWindow.currentTab === 7;
            }, 5000, "Should navigate back to MusicBrowserView (tab 7)");
            verify(musicView.libraryTab === 1, "Should remain on Recommended tab");
        } finally {
            mainWindow.height = oldHeight;
            mainWindow.appSettings.enabledLibraries = oldLibs;
            mainWindow.appSettings.serverUrl = oldServerUrl;
            mainWindow.appSettings.serverList = oldServerList;
        }
    }

    function test_108_music_recommended_recently_played_playlists() {
        var oldLibs = mainWindow.appSettings.enabledLibraries;
        var oldServerUrl = mainWindow.appSettings.serverUrl;
        var oldServerList = mainWindow.appSettings.serverList;

        try {
            mainWindow.appSettings.enabledLibraries = JSON.stringify({
                "server1_3": { "id": "3", "type": "artist", "title": "Music S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" }
            });
            mainWindow.appSettings.serverUrl = "https://127.0.0.1:32400";
            mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);

            mainWindow.controller.startupLogic();

            var sidebar = findChild(mainWindow, "sidebarView");
            var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
            tryVerify(function() { return libraryRepeater.count === 1; }, 5000);
            var musicBtn = libraryRepeater.itemAt(0);

            mainWindow.width = 1280;
            mainWindow.height = 1500;
            waitForRendering(mainWindow.contentItem);

            tryVerify(function() {
                mouseClick(musicBtn, musicBtn.width/2, musicBtn.height/2);
                return mainWindow.currentTab === 7;
            }, 5000, "Should open MusicBrowserView after sidebar click");

            var musicView = findChild(mainWindow, "musicBrowserView");
            verify(musicView !== null, "MusicBrowserView was null");

            musicView.libraryTab = 1;
            tryCompare(musicView, "libraryTab", 1, 5000, "Should switch to Recommended tab");

            var recommendedContentLayout = findChild(musicView, "recommendedContentLayout");
            verify(recommendedContentLayout !== null, "recommendedContentLayout should exist");

            var playlistRail = recommendedContentLayout.children[3];
            verify(playlistRail !== null && playlistRail.customTitle === "Recently Played Playlists", "Playlist rail should exist");
            compare(playlistRail.lastFetchedEndpoint, "/playlists?playlistType=audio&sort=lastViewedAt:desc", "Playlist rail endpoint should be correct");

            var playlistList = findChild(playlistRail, "recentlyAddedList");
            verify(playlistList !== null, "Playlist list should exist");
            tryVerify(function() { return playlistList.count > 0; }, 5000, "Playlist rail should fetch items");

            tryVerify(function() { return playlistList.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
            var playlistPoster = playlistList.itemAtIndex(0);
            var posterMouseArea = findChild(playlistPoster, "posterMouseArea");
            verify(posterMouseArea !== null, "posterMouseArea should exist");

            var posterTitle = findChild(playlistPoster, "posterTitle");
            verify(posterTitle !== null, "posterTitle should exist");
            compare(posterTitle.text, "Mock Playlist - 1h30min", "Playlist poster title should include formatted duration");

            var episodeCountText = findChild(playlistPoster, "episodeCountText");
            verify(episodeCountText !== null, "episodeCountText should exist");
            compare(episodeCountText.text, "15", "Playlist poster should show correct track count");

            mouseClick(posterMouseArea, posterMouseArea.width/2, posterMouseArea.height/2, Qt.LeftButton);
            tryVerify(function() { return mainWindow.currentTab === 10; }, 5000, "Should navigate to PlaylistDetailsView (tab 10) when a playlist is clicked");

            var playlistDetailsView = findChild(mainWindow, "playlistDetailsView");
            verify(playlistDetailsView !== null, "playlistDetailsView should exist");
            var backButton = findChild(playlistDetailsView, "backButton");
            verify(backButton !== null, "backButton should exist");

            tryVerify(function() {
                mouseClick(backButton, backButton.width/2, backButton.height/2, Qt.LeftButton);
                return mainWindow.currentTab === 7;
            }, 5000, "Should navigate back to MusicBrowserView (tab 7)");
            verify(musicView.libraryTab === 1, "Should remain on Recommended tab");
        } finally {
            mainWindow.appSettings.enabledLibraries = oldLibs;
            mainWindow.appSettings.serverUrl = oldServerUrl;
            mainWindow.appSettings.serverList = oldServerList;
        }
    }
}
