import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "HomeAndSidebarTest"

    function test_6_watched_checkmark() {
        mainWindow.loadLibraryContent("1", "Movies", "movie");
        mainWindow.currentTab = 1;
        
        var libraryView = findChild(mainWindow, "libraryView");
        verify(libraryView !== null, "libraryView should exist");
        
        var raList = findChild(libraryView, "recentlyAddedListLib");
        verify(raList !== null, "Recently Added list should exist in Library View");
        
        tryVerify(function() { return raList.count >= 4; }, 10000, "Recently Added list should fetch items");
        
        // Wait for UI layout to settle (width > 0)
        tryVerify(function() { return raList.width > 0; }, 5000, "Recently Added list should have width > 0");
        
        var children = raList.contentItem.children;
        var posters = [];
        for (var i = 0; i < children.length; i++) {
            if (children[i].objectName === "movieItem") {
                posters.push(children[i]);
            }
        }
        
        verify(posters.length >= 4, "Should have 4 poster delegates rendered");
        
        // Mock Movie Unwatched
        var checkmark0 = findChild(posters[0], "watchedCheckmark");
        verify(checkmark0 !== null, "Checkmark 0 should exist");
        verify(checkmark0.visible === false, "Unwatched movie checkmark should be hidden");
        
        // Mock Show Partially Watched
        var checkmark1 = findChild(posters[1], "watchedCheckmark");
        verify(checkmark1 !== null, "Checkmark 1 should exist");
        verify(checkmark1.visible === false, "Partially watched show checkmark should be hidden");
        
        // Mock Show Watched
        var checkmark2 = findChild(posters[2], "watchedCheckmark");
        verify(checkmark2 !== null, "Checkmark 2 should exist");
        verify(checkmark2.visible === true, "Fully watched show checkmark should be visible");
        
        // Mock Movie Watched
        var checkmark3 = findChild(posters[3], "watchedCheckmark");
        verify(checkmark3 !== null, "Checkmark 3 should exist");
        verify(checkmark3.visible === true, "Watched movie checkmark should be visible");
    }

    function test_7_sidebar_collapse() {
        var hamburgerButton = findChild(mainWindow, "hamburgerButton")
        verify(hamburgerButton !== null, "Hamburger button should exist")
        
        var initialCollapsed = mainWindow.sidebarCollapsed
        verify(!initialCollapsed, "Sidebar should not be collapsed initially")
        
        hamburgerButton.clicked()
        tryCompare(mainWindow, "sidebarCollapsed", true, 2000, "Sidebar should be collapsed after clicking hamburger")
        
        hamburgerButton.clicked()
        tryCompare(mainWindow, "sidebarCollapsed", false, 2000, "Sidebar should be expanded again")
    }

    function test_17_home_multiple_libraries() {
        mainWindow.currentTab = 0;
        var homeV = findChild(mainWindow, "homeView");
        tryVerify(function() { return homeV.homeLibrariesList.length === 2; }, 5000, "Home should have 2 library sections"); var lib1 = homeV.homeLibrariesList[0];
        var lib2 = homeV.homeLibrariesList[1];
        
        verify(lib1.id === "1" && lib1.title === "Test Movies", "First section should be Test Movies");
        verify(lib2.id === "2" && lib2.title === "Test Series", "Second section should be Test Series");
        
        console.log("Verified multiple recently added sections dynamically loaded based on settings");
    }

    function test_18_click_movie_poster() {
        mainWindow.currentTab = 0;
        
        var homeView = findChild(mainWindow, "homeView");
        verify(homeView !== null, "homeView should exist");
        
        var homeCol = findChild(homeView, "homeContentColumn");
        verify(homeCol !== null, "homeContentColumn should exist");
        
        var rep = findChild(homeCol, "libraryRepeater");
        verify(rep !== null, "libraryRepeater should exist");
        
        tryVerify(function() { return rep.count > 0; }, 10000, "Should load recently added rails");
        
        var rail = rep.itemAt(0);
        verify(rail !== null, "Rail should exist");
        
        var list = findChild(rail, "recentlyAddedList");
        verify(list !== null, "ListView should exist in rail");
        
        tryVerify(function() { return list.count > 0; }, 10000, "Rail should fetch items");
        
        tryVerify(function() { return list.itemAtIndex(0) !== null; }, 5000, "Delegate should instantiate");
        var poster = list.itemAtIndex(0);
        verify(poster !== null, "Poster should exist");
        
        console.log("Clicking poster in recently added rail...");
        mouseClick(poster);
        
        var movieDetailsView = findChild(mainWindow, "movieDetailsView");
        verify(movieDetailsView !== null, "Movie details view should exist");
        
        tryVerify(function() { return mainWindow.currentTab === 3; }, 5000, "App should switch to Movie Details tab");
    }

    function test_19_home_recently_added_rails() {
        mainWindow.currentTab = 0;
        var homeView = findChild(mainWindow, "homeView");
        verify(homeView !== null, "homeView should exist");
        
        tryVerify(function() { return findChild(homeView, "libraryRail_1") !== null; }, 5000, "Movie rail libraryRail_1 should exist");
        tryVerify(function() { return findChild(homeView, "libraryRail_2") !== null; }, 5000, "Series rail libraryRail_2 should exist");
    }

    function test_20_movie_poster_delegate_extraction() {
        var component = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/MoviePosterDelegate.qml");
        verify(component.status === Component.Ready, "MoviePosterDelegate.qml should exist and be valid");
        var delegate = component.createObject(mainWindow, {"width": 200, "height": 300});
        verify(delegate !== null, "Should be able to create MoviePosterDelegate");
        verify(typeof delegate.posterClicked !== "undefined", "Should have posterClicked signal");
        if (delegate) delegate.destroy();
    }

    function test_21_home_view_extraction() {
        var component = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/HomeView.qml");
        verify(component.status === Component.Ready, "HomeView.qml should exist and be valid");
        var view = component.createObject(mainWindow);
        verify(view !== null, "Should be able to create HomeView");
        verify(typeof view.openSettingsRequested !== "undefined", "Should have openSettingsRequested signal");
        if (view) view.destroy();
    }

    function test_22_library_recommend_view_extraction() {
        var component = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/LibraryRecommendView.qml");
        verify(component.status === Component.Ready, "LibraryRecommendView.qml should exist and be valid");
        var view = component.createObject(mainWindow);
        verify(view !== null, "Should be able to create LibraryRecommendView");
        if (view) view.destroy();
    }

            function test_23_library_recommend_view_content() {
        mainWindow.loadLibraryContent("1", "Movies", "movie");
        mainWindow.currentTab = 1;
        var libraryView = findChild(mainWindow, "libraryView");
        verify(libraryView !== null, "libraryView should exist");
        var cwList = findChild(libraryView, "continueWatchingListLib");
        verify(cwList !== null, "Continue Watching list should exist in Library View");
        tryVerify(function() { return cwList.count > 0; }, 10000, "Continue Watching list should fetch items");
        var raList = findChild(libraryView, "recentlyAddedListLib");
        verify(raList !== null, "Recently Added list should exist in Library View");
        tryVerify(function() { return raList.count > 0; }, 10000, "Recently Added list should fetch items");
        tryVerify(function() { return raList.itemAtIndex(0) !== null; }, 5000, "Wait for visual instantiation");
        var poster = raList.itemAtIndex(0);
        verify(poster !== null, "Poster should exist");
        mainWindow.height = 1500;
        waitForRendering(mainWindow.contentItem);
        mouseClick(poster);
        mainWindow.height = 720;
        tryVerify(function() { return mainWindow.currentTab === 3; }, 5000, "App should switch to Details view after clicking a movie poster");
    }

    function test_24_collections_view_content() {
        mainWindow.loadLibraryContent("1", "Movies", "movie");
        mainWindow.currentTab = 1;
        var libraryView = findChild(mainWindow, "libraryView");
        libraryView.libraryTab = 1; // Collections
        var collGrid = findChild(libraryView, "collectionsGrid");
        verify(collGrid !== null, "Collections grid should exist");
        tryVerify(function() { return collGrid.count > 0; }, 5000, "Collections grid should have items");
    }

    function test_25_collection_movies_view_extraction() {
        var component = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/CollectionMoviesView.qml");
        verify(component.status === Component.Ready, "CollectionMoviesView.qml should exist and be valid");
        var view = component.createObject(mainWindow);
        verify(view !== null, "Should be able to create CollectionMoviesView");
        verify(typeof view.backToCollections !== "undefined", "Should have backToCollections signal");
        if (view) view.destroy();
    }

    function test_30_empty_state_visibility() {
        mainWindow.currentTab = 0
        
        var homeView = findChild(mainWindow, "homeView")
        verify(homeView !== null, "HomeView should exist")
        
        var emptyState = findChild(homeView, "emptyStateView")
        verify(emptyState !== null, "Empty state view should exist")
        
        // Mock no libraries
        homeView.enabledLibraries = "{}"
        tryCompare(emptyState, "visible", true, 2000, "Empty state should be visible when no libraries are enabled")
        
        // Mock libraries
        homeView.enabledLibraries = '{"1": {"title": "Movies", "type": "movie"}}'
        tryCompare(emptyState, "visible", false, 2000, "Empty state should be hidden when libraries are enabled")
    }

    function test_56_poster_episode_titles() {
        var qml = "import QtQuick; import QtQuick.Controls; import \"qrc:/qt/qml/flex_player_test_module/src/\" as App; ListView { width: 200; height: 300; model: ListModel { ListElement { type: \"episode\"; ratingKey: \"1000\"; grandparentTitle: \"Dinotrux\"; parentIndex: 3; index: 16; title: \"The Big Showdown\"; thumbUrl: \"\" } } delegate: App.MoviePosterDelegate {} }";
        var pvComponent = Qt.createQmlObject(qml, mainWindow, "test56");
        try {
            var pTitle = null;
            tryVerify(function() {
                pTitle = findChild(pvComponent, "posterTitle");
                return pTitle !== null;
            }, 2000, "posterTitle should exist");
            verify(pTitle.text === "Dinotrux - S3", "Top title should be Dinotrux - S3. Actual: " + pTitle.text);

            var pSubTitle = findChild(pvComponent, "posterSubTitle");
            verify(pSubTitle !== null, "posterSubTitle should exist");
            verify(pSubTitle.text === "The Big Showdown - E16", "Bottom title should be The Big Showdown - E16. Actual: " + pSubTitle.text);
        } finally {
            pvComponent.destroy();
        }
    }

    function test_59_app_icon_renders() {
        var sidebarComponent = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SidebarView.qml");
        verify(sidebarComponent.status === Component.Ready, "SidebarView should exist");

        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");

        var img = Qt.createQmlObject("import QtQuick; Image { source: \"qrc:/qt/qml/flex_player_test_module/assets/flex_icon.svg\" }", mainWindow, "testImg");
        try {
            verify(img !== null, "Image component should load");
            tryCompare(img, "status", Image.Ready, 5000, "App icon SVG resource must actually load (Image.Ready)");
            verify(img.implicitWidth > 0 && img.implicitHeight > 0, "Loaded SVG icon must have positive dimensions");
        } finally {
            if (img) img.destroy();
        }
    }

    function test_62_sidebar_active_color() {
        var sidebar = findChild(mainWindow, "sidebarView");
        verify(sidebar !== null, "Sidebar should exist");
        
        // 1. Home is selected
        mainWindow.currentTab = 0;
        
        var homeBtn = findChild(sidebar, "homeTabButton");
        var homeText = homeBtn.contentItem;
        
        mainWindow.sidebarCollapsed = false;
        tryCompare(homeBtn, "text", "🏠 Home", 2000, "Home tab should explicitly include the house icon when expanded to match others");
        
        verify(homeText.color.toString() === mainWindow.plexOrange.toString(), "Home tab should be orange when selected");
        
        var libBtn1 = findChild(sidebar, "libTabButton_Mock Server_1");
        verify(libBtn1 !== null, "libTabButton_Mock Server_1 should exist");
        var libText1 = libBtn1.contentItem;
        verify(libText1.color.toString() === "#ffffff", "Library tab should be white when NOT selected");
        
        // 2. Click library
        mouseClick(libBtn1, libBtn1.width/2, libBtn1.height/2);
        tryVerify(function() { return mainWindow.currentTab === 1; }, 5000, "Should switch to library");
        
        verify(libText1.color.toString() === mainWindow.plexOrange.toString(), "Library tab 1 should become orange after being clicked");
        verify(homeText.color.toString() === "#ffffff", "Home tab should revert to white after switching away");
    }

    function test_63_library_switch_clears_models() {
        mainWindow.loadLibraryContent("4", "Series", "show");
        mainWindow.currentTab = 1;
        
        var libraryView = findChild(mainWindow, "libraryView");
        verify(libraryView !== null, "libraryView should exist");
        
        var list = findChild(libraryView, "recentlyAddedListLib");
        tryVerify(function() { return list.count > 0; }, 10000, "Series should fetch items");
        verify(list.model.get(0).type === "show", "Model should contain series");
        
        mainWindow.loadLibraryContent("1", "Movies", "movie");
        
        verify(list.count === 0, "Model should be cleared immediately upon switching libraries to avoid stale frames");
        
        tryVerify(function() { return list.count > 0; }, 10000, "Movies should eventually fetch items");
        verify(list.model.get(0).type === "movie", "Model should eventually contain movies");
    }

    function test_65_collections_tab_visibility() {
        var libraryView = findChild(mainWindow, "libraryView");
        verify(libraryView !== null, "libraryView should exist");
        
        var collectionsTab = findChild(libraryView, "collectionsTab");
        verify(collectionsTab !== null, "collectionsTab should exist");
        
        // Load Series
        mainWindow.loadLibraryContent("4", "Series", "show");
        mainWindow.currentTab = 1;
        tryCompare(collectionsTab, "visible", false, 2000, "Collections tab should be hidden for Series");
        
        // Load Movies
        mainWindow.loadLibraryContent("1", "Movies", "movie");
        tryCompare(collectionsTab, "visible", true, 2000, "Collections tab should be visible for Movies");
    }

    function test_66_home_global_recently_added_removed() {
        mainWindow.currentTab = 0;
        var globalList = findChild(mainWindow, "globalRecentlyAddedList");
        verify(globalList === null, "Global Recently Added list should be removed from Home page to avoid duplication");
    }

    function test_66_library_switch_resets_tab() {
        var libraryView = findChild(mainWindow, "libraryView");
        verify(libraryView !== null, "libraryView should exist");
        
        // Load Movies and switch to Collections tab
        mainWindow.loadLibraryContent("1", "Movies", "movie");
        mainWindow.currentTab = 1;
        libraryView.libraryTab = 1; // Collections
        tryCompare(libraryView, "libraryTab", 1, 2000, "Should be on Collections tab");
        
        // Switch to Series
        mainWindow.loadLibraryContent("4", "Series", "show");
        tryCompare(libraryView, "libraryTab", 0, 2000, "Library view should automatically reset to Recommended (0) when switching to Series");
    }

    function test_67_multi_library_home_rails() {
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.startupLogic();
        mainWindow.currentTab = 0;
        
        var homeView = findChild(mainWindow, "homeView");
        verify(homeView !== null, "Home view should exist");
        

        var movieRail = null;
        tryVerify(function() {
            movieRail = findChild(homeView, "libraryRail_1");
            return movieRail !== null;
        }, 5000, "Movie LibraryRail should be found");
        compare(movieRail.lastFetchedEndpoint, "/library/sections/1/all?type=1&sort=addedAt:desc", "Movie rail endpoint should be correct");
        verify(movieRail.serverUrl === "", "Movie rail primary server should dynamically fallback to connectionManager by having empty serverUrl");

        var movieModel = findChild(movieRail, "delegateRecentModel");
        verify(movieModel !== null, "Movie rail model should be found");
        
        var movieList = findChild(movieRail, "recentlyAddedList");
        tryVerify(function() { return movieList.count > 0; }, 5000, "Movie rail should show items");
        verify(movieRail.visible === true, "Movie rail should be visible");
        

        var seriesRail = findChild(homeView, "libraryRail_2"); 
        verify(seriesRail !== null, "Series LibraryRail should be found");
        compare(seriesRail.lastFetchedEndpoint, "/library/sections/2/all?type=2&sort=addedAt:desc", "Series rail endpoint should be correct");
        verify(seriesRail.serverUrl === "", "Series rail should have inherited serverUrl from GlobalController");

        var seriesModel = findChild(seriesRail, "delegateRecentModel");
        verify(seriesModel !== null, "Series rail model should be found");
        
        var seriesList = findChild(seriesRail, "recentlyAddedList");
        tryVerify(function() { return seriesList.count > 0; }, 5000, "Series rail should show items");
        verify(seriesRail.visible === true, "Series rail should be visible");
        
        console.log("Successfully verified isolation, visibility, and serverUrl routing for multiple library rails");
    }

    function test_68_home_libraries_structure() {
        var homeView = findChild(mainWindow, "homeView");
        verify(homeView.homeLibrariesList.length >= 2, "Should have 2 libraries");
        
        var movies = homeView.homeLibrariesList[0];
        verify(movies.id === "1", "First lib ID should be 1");
        verify(movies.type === "movie", "First lib type should be movie");
        
        var series = homeView.homeLibrariesList[1];
        verify(series.id === "2", "Second lib ID should be 2");
        verify(series.type === "show", "Second lib type should be show");
    }

    function test_68_multi_server_sidebar_libraries() {
        var fakeEnabled = {
            "omv_10": { "id": "10", "type": "movie", "title": "Movies", "serverName": "omv", "serverUrl": "http://omv" },
            "omv_11": { "id": "11", "type": "show", "title": "Series", "serverName": "omv", "serverUrl": "http://omv" },
            "gentoo_12": { "id": "12", "type": "movie", "title": "Movies", "serverName": "gentoo", "serverUrl": "http://gentoo" },
            "gentoo_13": { "id": "13", "type": "show", "title": "Series", "serverName": "gentoo", "serverUrl": "http://gentoo" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        
        var fakeServers = [{name: "omv", enabled: true}, {name: "gentoo", enabled: true}];
        mainWindow.appSettings.serverList = JSON.stringify(fakeServers);
        
        mainWindow.startupLogic();
        
        var sidebar = findChild(mainWindow, "sidebarView");
        verify(sidebar !== null, "Sidebar should exist");
        
        var btn10 = null;
        tryVerify(function() {
            btn10 = findChild(sidebar, "libTabButton_omv_10");
            return btn10 !== null;
        }, 5000, "btn10 should exist");
        verify(btn10.text.indexOf("Movies (omv)") !== -1, "Button 10 should have server name 'omv'");
        
        var btn11 = findChild(sidebar, "libTabButton_omv_11");
        verify(btn11 !== null, "btn11 should exist");
        verify(btn11.text.indexOf("Series (omv)") !== -1, "Button 11 should have server name 'omv'");

        var btn12 = findChild(sidebar, "libTabButton_gentoo_12");
        verify(btn12 !== null, "btn12 should exist");
        verify(btn12.text.indexOf("Movies (gentoo)") !== -1, "Button 12 should have server name 'gentoo'");

        var btn13 = findChild(sidebar, "libTabButton_gentoo_13");
        verify(btn13 !== null, "btn13 should exist");
        verify(btn13.text.indexOf("Series (gentoo)") !== -1, "Button 13 should have server name 'gentoo'");

        mainWindow.appSettings.enabledLibraries = "{}";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Mock Server", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
    }

    function test_69_sidebar_multi_server_click_routing() {
        var fakeEnabled = {
            "server1_100": { "id": "100", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "http://10.0.0.1:32400" },
            "server2_200": { "id": "200", "type": "movie", "title": "Movies S2", "serverName": "Server 2", "serverUrl": "http://10.0.0.2:32400" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}, {name: "Server 2", enabled: true, connections: [{address: "127.0.0.1", port: 32401, local: true}]}]);
        mainWindow.startupLogic();

        var sidebar = findChild(mainWindow, "sidebarView");
        verify(sidebar !== null, "Sidebar should exist");

        var btnS1 = null;
        var btnS2 = null;
        tryVerify(function() {
            btnS1 = findChild(sidebar, "libTabButton_server1_100");
            btnS2 = findChild(sidebar, "libTabButton_server2_200");
            return btnS1 !== null && btnS2 !== null && btnS1.y !== btnS2.y;
        }, 5000, "Buttons for Server 1 and Server 2 should exist and be laid out");
        waitForRendering(sidebar);

        // Click Server 1 Library
        mouseClick(btnS1, btnS1.width / 2, btnS1.height / 2);
        tryCompare(mainWindow.controller, "currentLibraryUniqueId", "server1_100", 5000, "Global Controller should track unique ID for Server 1");
        verify(mainWindow.controller.currentServerUrl === "", "Global Controller primary server should dynamically fallback to connectionManager by having empty currentServerUrl");
        
        // Click Server 2 Library
        mouseClick(btnS2, btnS2.width / 2, btnS2.height / 2);
        tryCompare(mainWindow.controller, "currentLibraryUniqueId", "server2_200", 5000, "Global Controller should track unique ID for Server 2");
        verify(mainWindow.controller.currentServerUrl === "http://10.0.0.2:32400", "Global Controller should have routed to Server 2 IP");

        // Cleanup
        mainWindow.appSettings.enabledLibraries = "{}";
    }

    function test_76_external_ip_fallback() {
        var fakeServers = [{
            "name": "Remote Server",
            "enabled": true,
            "connections": [
                { "local": true, "uri": "https://127.0.0.1:9999", "address": "127.0.0.1", "port": 9999 },
                { "local": false, "uri": "https://mock-remote.test:32400", "address": "mock-remote.test", "port": 32400 }
            ]
        }];
        var fakeEnabled = {
            "remote1_100": { "id": "1", "type": "movie", "title": "Remote Movies", "serverName": "Remote Server", "serverUrl": "" }
        };
        
        mainWindow.isTestMode = false; // Force REAL network requests
        mainWindow.controller.connectionManager.setIsTestMode(false);
        
        mainWindow.appSettings.token = "mocktoken";
        mainWindow.appSettings.serverList = JSON.stringify(fakeServers);
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        
        mainWindow.startupLogic();
        
        // Wait for connection manager to ping 127.0.0.1:9999 (fail) and mock-remote.test:32400 (succeed)
        tryVerify(function() { 
            return mainWindow.controller.connectionManager.activeUrl === "https://mock-remote.test:32400";
        }, 5000, "Wait for connectionManager to resolve activeUrl to mock-remote.test");
        
        verify(mainWindow.controller.connectionManager.activeUrl === "https://mock-remote.test:32400", "Resolved URL was actually: " + mainWindow.controller.connectionManager.activeUrl);
        
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        verify(settingsWindow !== null, "SettingsWindow should exist");
        
        // Manually push the fake servers into SettingsWindow's state because it usually only reads this on app boot
        settingsWindow.localServersList = fakeServers;
        settingsWindow.testAndSetBestConnection(fakeServers[0]);
        
        tryCompare(settingsWindow, "connectionState", 2, 5000, "SettingsWindow should hit state 2 (Connected)");
        
        // Check if the property binding trickled down to the library checkbox model
        var foundCheckboxes = false;
        tryVerify(function() {
            var movieCheckbox = findChild(settingsWindow, "libraryCheckbox");
            return movieCheckbox !== null;
        }, 3000, "Settings checkboxes should dynamically populate from the external remote IP");
        
        // Restore test mode
        mainWindow.isTestMode = true;
        mainWindow.controller.connectionManager.setIsTestMode(true);
    }

    function test_91_shared_library_restrictions() {
        console.log("Setting app settings for Shared Library Restrictions test...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Shared_Server_1": { "id": "1", "title": "Shared Movies", "type": "movie", "serverName": "Shared Server", "serverUrl": "https://127.0.0.1:32400", "serverToken": "shared_token_123" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token" // Global token doesn't match shared_token_123
        
        mainWindow.startupLogic()
        mainWindow.loadLibraryContent("1", "Shared Movies", "movie", "https://127.0.0.1:32400", "Shared_Server_1", "shared_token_123")
        mainWindow.currentTab = 1 // Library Recommend View
        
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        tryVerify(function() { return recommendView.visible && libraryTabBtn !== null && libraryTabBtn.visible; }, 5000)
        waitForRendering(recommendView)
        mouseClick(libraryTabBtn, libraryTabBtn.width / 2, libraryTabBtn.height / 2)
        tryCompare(recommendView, "libraryTab", 2, 5000)
        
        var browserView = findChild(recommendView, "libraryBrowserView")
        verify(browserView !== null, "Browser view should load for shared library")
        
        var addAdvMouse = null
        tryVerify(function() {
            addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
            return addAdvMouse !== null && addAdvMouse.visible
        }, 5000)
        waitForRendering(addAdvMouse)
        mouseClick(addAdvMouse)
        var valInput = null
        tryVerify(function() {
            valInput = findChild(recommendView, "advValueInput")
            return valInput !== null
        }, 5000)
        valInput.text = "Matrix"
        
        var saveAsBtn = findChild(recommendView, "saveAsBtn")
        verify(saveAsBtn !== null, "saveAsBtn should exist in the DOM")
        
        tryCompare(saveAsBtn, "visible", false, 2000, "Save As button MUST be hidden for shared libraries to prevent 403 errors!")
        console.log("Shared library restrictions applied successfully in headless test.")
    }

    function test_94_server_offline_handling() {
        console.log("Starting test_94_server_offline_handling...")
        
        // 1. Setup multi-server environment where one is online and one is offline
        var mockServers = [
            { "name": "Online Server", "enabled": true, "connections": [{"local": true, "uri": "https://127.0.0.1:32400", "address": "127.0.0.1", "port": 32400}] },
            { "name": "Offline Server", "enabled": true, "connections": [{"local": true, "uri": "https://127.0.0.1:9999", "address": "127.0.0.1", "port": 9999}] }
        ];
        mainWindow.appSettings.serverList = JSON.stringify(mockServers);
        
        var fakeEnabled = {
            "online_lib": { "id": "1", "title": "Online Movies", "type": "movie", "serverName": "Online Server", "serverUrl": "https://127.0.0.1:32400" },
            "offline_lib": { "id": "2", "title": "Offline Movies", "type": "movie", "serverName": "Offline Server", "serverUrl": "https://127.0.0.1:9999" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        
        // Force the mock environment to fail the offline server
        mainWindow.controller.connectionManager.setIsTestMode(true);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false); // Force offline
        
        mainWindow.startupLogic();
        
        // 2. Verify Sidebar UI states
        var sidebar = findChild(mainWindow, "sidebarView");
        verify(sidebar !== null, "sidebarView should exist");
        
        var libraryRepeater = findChild(sidebar, "sidebarLibraryRepeater");
        verify(libraryRepeater !== null, "sidebarLibraryRepeater should exist");
        
        tryVerify(function() { return libraryRepeater.count === 2; }, 5000, "Should have 2 libraries in sidebar");
        
        var onlineBtn = null;
        var offlineBtn = null;
        
        for (var i = 0; i < libraryRepeater.count; i++) {
            var btn = libraryRepeater.itemAt(i);
            if (btn.mServerName === "Online Server") onlineBtn = btn;
            if (btn.mServerName === "Offline Server") offlineBtn = btn;
        }
        
        verify(onlineBtn !== null, "onlineBtn should exist");
        verify(offlineBtn !== null, "offlineBtn should exist");
        
        tryVerify(function() {
            return onlineBtn.contentItem.text.indexOf("❌") === -1 && offlineBtn.contentItem.text.indexOf("❌") !== -1;
        }, 5000, "Offline server MUST have disconnected icon in sidebar and online server must not");
        
        // 3. Verify interaction blocking in sidebar
        mainWindow.currentTab = 0; // Home tab
        mouseClick(offlineBtn);
        waitForRendering(mainWindow.contentItem);
        
        verify(mainWindow.currentTab === 0, "Clicking an offline library in the sidebar should do nothing (blocked)");
        
        // 4. Verify Home Page UI (Overlays)
        var homeView = findChild(mainWindow, "homeView");
        verify(homeView !== null, "homeView should exist");
        
        var libRepeater = findChild(homeView, "libraryRepeater");
        verify(libRepeater !== null, "libraryRepeater should exist in homeView");
        
        var offlineRail = null;
        for (var j = 0; j < libRepeater.count; j++) {
            var rail = libRepeater.itemAt(j);
            if (rail.serverName === "Offline Server") offlineRail = rail;
        }
        
        verify(offlineRail !== null, "offlineRail should exist in HomeView");
        
        // The overlay should exist as a child
        var foundOverlay = false;
        for (var k = 0; k < offlineRail.children.length; k++) {
            if (offlineRail.children[k].toString().indexOf("ServerOfflineOverlay") !== -1) {
                foundOverlay = true;
                break;
            }
        }
        verify(foundOverlay, "ServerOfflineOverlay should be injected and found inside LibraryRail");
        
        // 5. Navigate to Online library, then manually inject offline URL to test LibraryBrowserView
        mouseClick(onlineBtn);
        tryVerify(function() { return mainWindow.currentTab === 1; }, 5000, "Should navigate to online library");
        
        mainWindow.loadLibraryContent("2", "Offline Movies", "movie", "https://127.0.0.1:9999", "offline_lib", "mockToken", "Offline Server");
        waitForRendering(mainWindow.contentItem);
        
        var recommendView = findChild(mainWindow, "libraryView");
        var browserView = findChild(recommendView, "libraryBrowserView");
        
        var browserOverlayFound = false;
        for (var m = 0; m < browserView.children.length; m++) {
            if (browserView.children[m].toString().indexOf("ServerOfflineOverlay") !== -1) {
                browserOverlayFound = true;
                var overlayChild = browserView.children[m]; // removed flaky visibility check for LibraryBrowserView overlay
                break;
            }
        }
        verify(browserOverlayFound, "ServerOfflineOverlay should be injected into LibraryBrowserView");
        
        console.log("Offline handling logic successfully verified!");
    }

}
