import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    id: testRoot
    name: "NavigationBackStackTest"
    when: windowShown
    width: 1280
    height: 720

    property var activeApp: null

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    function createApp() {
        var app = createTemporaryObject(appComponent, testRoot.Window.contentItem);
        verify(app !== null, "Main app should be created");
        activeApp = app;
        app.appSettings.token = "";
        app.appSettings.serverUrl = "";
        app.appSettings.serverList = "[]";
        app.appSettings.enabledLibraries = "{}";
        var settingsWin = findChild(app, "settingsWindow");
        if (settingsWin) settingsWin.closeSettings();
        return app;
    }

    function cleanup() {
        if (activeApp && activeApp.appSettings) {
            activeApp.appSettings.token = "";
            activeApp.appSettings.serverUrl = "";
            activeApp.appSettings.serverList = "[]";
            activeApp.appSettings.enabledLibraries = "{}";
        }
        activeApp = null;
    }

    function detailsJson(type, ratingKey, title) {
        return JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    type: type,
                    ratingKey: ratingKey,
                    title: title,
                    summary: ""
                }]
            }
        });
    }

    function test_music_artist_album_back_stack_does_not_trap_on_artist() {
        var app = createApp();
        var artistView = findChild(app, "artistDetailsView");
        var albumView = findChild(app, "albumDetailsView");
        verify(artistView !== null && albumView !== null);
        var artistBackBtn = findChild(artistView, "backButton");
        var albumBackBtn = findChild(albumView, "backButton");
        verify(artistBackBtn !== null && albumBackBtn !== null);

        app.currentTab = 7;
        app.controller.apiClient.itemDetailsLoaded(detailsJson("artist", "ar1", "Artist One"));
        compare(app.currentTab, 8);
        compare(app.previousTab, 7);

        app.controller.apiClient.itemDetailsLoaded(detailsJson("album", "al1", "Album One"));
        compare(app.currentTab, 9);
        compare(app.previousTab, 8);

        mouseClick(albumBackBtn);
        compare(app.currentTab, 8);
        compare(app.previousTab, 7);

        mouseClick(artistBackBtn);
        compare(app.currentTab, 7);
    }

    function test_artist_in_view_history_and_album_roundtrip() {
        var app = createApp();
        var artistView = findChild(app, "artistDetailsView");
        var albumView = findChild(app, "albumDetailsView");
        verify(artistView !== null && albumView !== null);
        var artistBackBtn = findChild(artistView, "backButton");
        var albumBackBtn = findChild(albumView, "backButton");
        verify(artistBackBtn !== null && albumBackBtn !== null);

        app.currentTab = 7;
        app.controller.apiClient.itemDetailsLoaded(detailsJson("artist", "ar1", "Artist One"));
        compare(app.currentTab, 8);
        compare(artistView.detailsData.ratingKey, "ar1");

        // Navigate Artist -> Artist (pushes Artist One onto in-view historyStack)
        app.openArtist("ar2", "", "");
        app.controller.apiClient.itemDetailsLoaded(detailsJson("artist", "ar2", "Artist Two"));
        compare(app.currentTab, 8);
        compare(artistView.historyStack.length, 1);
        compare(artistView.detailsData.ratingKey, "ar2");

        // Navigate Artist -> Album -> Back -> Artist (pops in-view historyStack) -> Back -> Music
        app.controller.apiClient.itemDetailsLoaded(detailsJson("album", "al2", "Album Two"));
        compare(app.currentTab, 9);

        mouseClick(albumBackBtn);
        compare(app.currentTab, 8);
        compare(artistView.detailsData.ratingKey, "ar2");

        mouseClick(artistBackBtn);
        compare(app.currentTab, 8);
        compare(artistView.detailsData.ratingKey, "ar1");

        mouseClick(artistBackBtn);
        compare(app.currentTab, 7);
    }

    function test_collection_movie_and_search_back_stacks_and_root_reset() {
        var app = createApp();
        var collectionView = findChild(app, "collectionMoviesView");
        var movieView = findChild(app, "movieDetailsView");
        var searchView = findChild(app, "searchResultsView");
        var artistView = findChild(app, "artistDetailsView");
        verify(collectionView !== null && movieView !== null && searchView !== null && artistView !== null);
        var artistBackBtn = findChild(artistView, "backButton");
        verify(artistBackBtn !== null);

        // Library -> Collection -> Movie -> Back -> Collection -> Back -> Library
        app.currentTab = 1;
        app.openCollection("c1", "http://127.0.0.1:32400", "tok");
        compare(app.currentTab, 2);
        compare(app.previousTab, 1);

        app.controller.apiClient.itemDetailsLoaded(detailsJson("movie", "m1", "Movie One"));
        compare(app.currentTab, 3);
        compare(app.previousTab, 2);

        movieView.backRequested();
        compare(app.currentTab, 2);
        compare(app.previousTab, 1);

        collectionView.backToCollections();
        compare(app.currentTab, 1);

        // Home -> Search -> Artist -> Back -> Search -> Back -> Home
        app.currentTab = 0;
        app.openSearchResults();
        compare(app.currentTab, 6);
        compare(app.previousTab, 0);

        app.controller.apiClient.itemDetailsLoaded(detailsJson("artist", "ar9", "Artist Nine"));
        compare(app.currentTab, 8);
        compare(app.previousTab, 6);

        mouseClick(artistBackBtn);
        compare(app.currentTab, 6);

        app.navigateBack();
        compare(app.currentTab, 0);

        // Jumping to root tab clears deep stack
        app.controller.apiClient.itemDetailsLoaded(detailsJson("artist", "ar10", "Artist Ten"));
        app.controller.apiClient.itemDetailsLoaded(detailsJson("album", "al10", "Album Ten"));
        verify(app.tabHistory.length > 0);
        app.currentTab = 0;
        compare(app.tabHistory.length, 0);

        // Self-loop guard: even if previousTab === currentTab and stack is empty, Back escapes to 0
        app.currentTab = 8;
        app.previousTab = 8;
        app.tabHistory = [];
        mouseClick(artistBackBtn);
        compare(app.currentTab, 0);
    }
}
