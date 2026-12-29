import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "RefreshF5Test"

    function triggerF5() {
        mainWindow.triggerShortcut("Refresh");
    }

    function setMockRefreshMode(enabled) {
        var done = false;
        var target = enabled ? "1" : "0";
        mainWindow.controller.connectionManager.fetchJson(
            "https://127.0.0.1:32400/tests/set_refresh_mode?enabled=" + target,
            "dummy",
            function() { done = true; }
        );
        tryVerify(function() { return done; }, 5000, "set_refresh_mode(" + target + ") should respond");
    }

    function verifyToast() {
        var toast = findChild(mainWindow, "refreshToast");
        verify(toast !== null, "refreshToast should exist");
        tryVerify(function() { return toast.yOffset > 0; }, 2000, "Toast should slide into view");
    }

    function test_110_refresh_f5_home() {
        mainWindow.currentTab = 0;
        var rm = null;
        tryVerify(function() {
            var homeView = findChild(mainWindow, "homeView");
            var rail = homeView ? findChild(homeView, "libraryRail_1") : null;
            rm = rail ? findChild(rail, "delegateRecentModel") : null;
            return rm !== null && rm.rowCount() > 0;
        }, 5000, "Home initial data loaded");
        wait(200); // Let concurrent startup Home requests settle before toggling mock refresh mode

        var spy = Qt.createQmlObject('import QtTest 1.0; SignalSpy { target: mainWindow; signalName: "globalRefreshTriggered" }', mainWindow, "refreshSpy");
        try {
            setMockRefreshMode(true);
            triggerF5();
            spy.wait(2000);
            verify(spy.count > 0, "F5 hotkey should trigger globalRefreshTriggered signal on Home tab");
            verifyToast();
            tryVerify(function() { return rm && rm.rowCount() > 0 && String(rm.get(0).title).indexOf("(v") !== -1; }, 5000, "Home should load new versioned data");
        } finally {
            setMockRefreshMode(false);
            spy.destroy();
        }
    }

    function test_111_refresh_f5_library() {
        mainWindow.loadLibraryContent("1", "Mock Movies", "movie", "https://127.0.0.1:32400", "uuid-movies", "dummy_token", "Mock Server");
        mainWindow.currentTab = 1;
        var libraryView = findChild(mainWindow, "libraryView");
        verify(libraryView !== null, "libraryView should exist");
        libraryView.libraryTab = 2;
        var lm = mainWindow.controller.libraryAllModel;
        tryVerify(function() { return lm && lm.rowCount() > 0; }, 5000, "Library initial data loaded");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return lm && lm.rowCount() > 0 && String(lm.get(0).title).indexOf("(v") !== -1; }, 5000, "Library should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_112_refresh_f5_collection() {
        mainWindow.openCollection("300", "https://127.0.0.1:32400", "dummy_token");
        mainWindow.currentTab = 2;
        var cm = mainWindow.controller.collectionMoviesModel;
        tryVerify(function() { return cm && cm.rowCount() > 0; }, 5000, "Collection initial data loaded");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return cm && cm.rowCount() > 0 && String(cm.get(0).title).indexOf("(v") !== -1; }, 5000, "Collection should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_113_refresh_f5_details() {
        mainWindow.openDetails("100", "https://127.0.0.1:32400", "dummy_token");
        mainWindow.currentTab = 3;
        var mv = findChild(mainWindow, "movieDetailsView");
        tryVerify(function() { return mv && mv.detailsData && mv.detailsData.title; }, 5000, "Movie details initial load");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return mv.detailsData && mv.detailsData.title && mv.detailsData.title.indexOf("(v") !== -1; }, 5000, "Movie Details should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_114_refresh_f5_series() {
        mainWindow.openShow("200", "https://127.0.0.1:32400", "dummy_token");
        mainWindow.currentTab = 4;
        var sv = findChild(mainWindow, "seriesDetailsView");
        tryVerify(function() { return sv && sv.detailsData && sv.detailsData.title; }, 5000, "Series details initial load");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return sv.detailsData && sv.detailsData.title && sv.detailsData.title.indexOf("(v") !== -1; }, 5000, "Series Details should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_115_refresh_f5_music() {
        mainWindow.currentTab = 7;
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "musicBrowserView should exist");
        musicView.libraryTab = 1;
        tryVerify(function() {
            var rail = findChild(mainWindow, "recentlyPlayedPlaylistsRail");
            var railModel = rail ? findChild(rail, "delegateRecentModel") : null;
            return railModel && railModel.rowCount() > 0;
        }, 5000, "Music initial data loaded");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() {
                var rail = findChild(mainWindow, "recentlyPlayedPlaylistsRail");
                var railModel = rail ? findChild(rail, "delegateRecentModel") : null;
                return railModel && railModel.rowCount() > 0 && String(railModel.get(0).title).indexOf("(v") !== -1;
            }, 5000, "Music should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_115b_refresh_f5_music_folders_no_duplicate() {
        mainWindow.currentTab = 7;
        var musicView = findChild(mainWindow, "musicBrowserView");
        verify(musicView !== null, "musicBrowserView should exist");
        musicView.libraryTab = 0;
        musicView.leftViewMode = 0;
        var treeView = findChild(musicView, "musicTreeView");
        verify(treeView !== null, "musicTreeView should exist");
        tryVerify(function() { return treeView.count > 0; }, 5000, "Music Folders initial root load");
        var initialCount = treeView.count;
        triggerF5();
        verifyToast();
        tryVerify(function() { return treeView.count > 0; }, 5000, "Music Folders reloaded after F5");
        waitForRendering(treeView);
        compare(treeView.count, initialCount, "F5 in Music Folders must not duplicate root folders");
    }

    function test_116_refresh_f5_artist() {
        mainWindow.openArtist("ar1", "https://127.0.0.1:32400", "dummy_token");
        mainWindow.currentTab = 8;
        var av = findChild(mainWindow, "artistDetailsView");
        tryVerify(function() { return av && av.detailsData && av.detailsData.title; }, 5000, "Artist details initial load");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return av.detailsData && av.detailsData.title && av.detailsData.title.indexOf("(v") !== -1; }, 5000, "Artist Details should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_117_refresh_f5_album() {
        mainWindow.openAlbum("al1", "https://127.0.0.1:32400", "dummy_token");
        mainWindow.currentTab = 9;
        var alv = findChild(mainWindow, "albumDetailsView");
        tryVerify(function() { return alv && alv.detailsData && alv.detailsData.title; }, 5000, "Album details initial load");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return alv.detailsData && alv.detailsData.title && alv.detailsData.title.indexOf("(v") !== -1; }, 5000, "Album Details should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }

    function test_119_refresh_button_click() {
        mainWindow.currentTab = 0;
        var topToolbar = findChild(mainWindow, "topToolbar");
        verify(topToolbar !== null, "topToolbar should exist");
        var refreshBtn = findChild(topToolbar, "refreshButton");
        verify(refreshBtn !== null, "refreshButton should exist");

        var spy = Qt.createQmlObject('import QtTest 1.0; SignalSpy { target: mainWindow; signalName: "globalRefreshTriggered" }', mainWindow, "refreshSpy");
        try {
            mouseClick(refreshBtn);
            spy.wait(2000);
            verify(spy.count > 0, "Refresh button click should trigger globalRefreshTriggered signal");
            verifyToast();
        } finally {
            setMockRefreshMode(false);
            spy.destroy();
        }
    }

    function test_118_refresh_f5_playlist() {
        mainWindow.openPlaylist("p1", "https://127.0.0.1:32400", "dummy_token");
        mainWindow.currentTab = 10;
        var pv = findChild(mainWindow, "playlistDetailsView");
        tryVerify(function() { return pv && pv.detailsData && pv.detailsData.title; }, 5000, "Playlist details initial load");
        try {
            setMockRefreshMode(true);
            triggerF5();
            verifyToast();
            tryVerify(function() { return pv.detailsData && pv.detailsData.title && pv.detailsData.title.indexOf("(v") !== -1; }, 5000, "Playlist Details should load new versioned data");
        } finally {
            setMockRefreshMode(false);
        }
    }
}
