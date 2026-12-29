import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "SearchTest"

    function test_71_search_popup() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server2_2": { "id": "1", "type": "movie", "title": "Movies S2", "serverName": "Server 2", "serverUrl": "https://127.0.0.1:32401" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([
            {name: "Server 1", enabled: true, accessToken: "mocktoken", connections: [{address: "127.0.0.1", port: 32400, local: true}]},
            {name: "Server 2", enabled: true, accessToken: "server2-token", connections: [{address: "127.0.0.1", port: 32401, local: true}]}
        ]);
        mainWindow.controller.startupLogic();

        var topToolbar = findChild(mainWindow, "topToolbar");
        verify(topToolbar !== null, "Top toolbar should exist");

        var searchField = findChild(topToolbar, "searchField");
        verify(searchField !== null, "Search field should exist");

        searchField.text = "Test";
        var searchDebounce = findChild(searchField, "searchDebounce");
        verify(searchDebounce !== null, "Search debounce timer should exist");
        searchDebounce.restart();

        var searchPopup = findChild(searchField, "searchPopup");
        verify(searchPopup !== null, "Search popup should exist");
        tryCompare(searchPopup, "opened", true, 5000, "Search popup should be opened");

        var searchPopupList = findChild(searchPopup, "searchPopupList");
        verify(searchPopupList !== null, "Search popup list should exist");
        
        tryVerify(function() { return searchPopupList.count === 12; }, 5000, "Search popup should show 12 results from 2 servers");

        // Click an actual Server 2 movie delegate and verify its distinct serverToken flows end-to-end
        var searchModel = mainWindow.controller.searchResultsModel;
        var secIdx = -1;
        for (var j = 0; j < searchModel.count; j++) {
            var row = searchModel.get(j);
            if (row.serverUrl === "https://127.0.0.1:32401" && row.type === "movie") {
                secIdx = j;
                break;
            }
        }
        verify(secIdx >= 0, "Expected at least one movie result from Server 2");

        searchPopupList.positionViewAtIndex(secIdx, ListView.Beginning);
        waitForRendering(searchPopupList);
        var targetDelegate = searchPopupList.itemAtIndex(secIdx);
        verify(targetDelegate !== null, "Server 2 delegate item should be realized");
        var targetMouse = findChild(targetDelegate, "searchDelegateMouse");
        verify(targetMouse !== null, "searchDelegateMouse should exist on delegate");
        tryVerify(function() { return targetMouse.visible && targetMouse.width > 0 && targetMouse.height > 0; }, 2000, "searchDelegateMouse should be laid out");
        waitForRendering(searchPopupList);
        mouseClick(targetMouse, targetMouse.width / 2, targetMouse.height / 2);

        tryCompare(mainWindow, "currentTab", 3, 5000, "App should switch to Movie Details tab");
        tryCompare(mainWindow.controller.apiClient, "currentServerUrl", "https://127.0.0.1:32401", 5000, "Details model should route to Server 2");
        compare(mainWindow.controller.apiClient.currentServerToken, "server2-token", "Details model must receive Server 2's distinct token");

        // Multi-server token isolation: secondary server with no token must never inherit primary token
        compare(mainWindow.resolveNavigationEndpoint("https://secondary.invalid:32400", ""), null, "Secondary server without token must return null");
        var secEp = mainWindow.resolveNavigationEndpoint("https://secondary.invalid:32400", "sec-tok");
        verify(secEp !== null);
        compare(secEp.url, "https://secondary.invalid:32400");
        compare(secEp.token, "sec-tok");

        // Cleanup
        mainWindow.appSettings.enabledLibraries = "{}";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Mock Server", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
    }

    function test_72_search_more_results() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server2_2": { "id": "1", "type": "movie", "title": "Movies S2", "serverName": "Server 2", "serverUrl": "https://127.0.0.1:32401" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([
            {name: "Server 1", enabled: true, accessToken: "mocktoken", connections: [{address: "127.0.0.1", port: 32400, local: true}]},
            {name: "Server 2", enabled: true, accessToken: "server2-token", connections: [{address: "127.0.0.1", port: 32401, local: true}]}
        ]);
        mainWindow.controller.startupLogic();

        var topToolbar = findChild(mainWindow, "topToolbar");
        var searchField = findChild(topToolbar, "searchField");
        searchField.text = "Test";
        var searchDebounce = findChild(searchField, "searchDebounce");
        searchDebounce.restart();
        
        var searchPopup = findChild(searchField, "searchPopup");
        tryCompare(searchPopup, "opened", true, 5000);
        var moreBtn = findChild(searchPopup.contentItem, "moreResultsBtn");
        verify(moreBtn !== null, "More results button should exist");
        tryVerify(function() { return moreBtn.visible && moreBtn.width > 0 && moreBtn.height > 0; }, 3000);
        waitForRendering(searchPopup.contentItem);
        mouseClick(moreBtn, moreBtn.width / 2, moreBtn.height / 2);
        tryCompare(searchPopup, "opened", false, 3000, "Clicking moreResultsBtn should close searchPopup");
        tryCompare(mainWindow, "currentTab", 6, 5000, "App should switch to Search Results tab");
        
        var searchResultsView = findChild(mainWindow, "searchResultsView");
        verify(searchResultsView !== null, "Search Results View should exist");
        
        var grid = findChild(searchResultsView, "searchResultsGrid");
        verify(grid !== null, "Search Results Grid should exist");
        
        tryVerify(function() { return grid.count === 12; }, 5000, "Search results grid should show all 12 results");

        tryVerify(function() { return grid.itemAtIndex(0) !== null; }, 5000, "Poster should exist in search results grid");
        var poster = grid.itemAtIndex(0);
        
        mouseClick(poster, poster.width / 2, poster.height / 2);
        tryVerify(function() {
            return mainWindow.currentTab === 3 || mainWindow.currentTab === 8 || mainWindow.currentTab === 4 || mainWindow.currentTab === 5;
        }, 5000, "App should switch to a Details tab");
        
        // Cleanup
        mainWindow.appSettings.enabledLibraries = "{}";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Mock Server", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
    }
    function test_73_search_results_filter() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server2_2": { "id": "1", "type": "movie", "title": "Movies S2", "serverName": "Server 2", "serverUrl": "https://127.0.0.1:32401" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([
            {name: "Server 1", enabled: true, accessToken: "mocktoken", connections: [{address: "127.0.0.1", port: 32400, local: true}]},
            {name: "Server 2", enabled: true, accessToken: "server2-token", connections: [{address: "127.0.0.1", port: 32401, local: true}]}
        ]);
        mainWindow.controller.startupLogic();

        var topToolbar = findChild(mainWindow, "topToolbar");
        var searchField = findChild(topToolbar, "searchField");
        searchField.text = "TestFilter";
        var searchDebounce = findChild(searchField, "searchDebounce");
        searchDebounce.restart();
        
        var searchPopup = findChild(searchField, "searchPopup");
        tryCompare(searchPopup, "opened", true, 5000);
        var moreResultsBtn = findChild(searchPopup.contentItem, "moreResultsBtn");
        verify(moreResultsBtn !== null, "moreResultsBtn should exist inside searchPopup");
        tryVerify(function() { return moreResultsBtn.visible && moreResultsBtn.width > 0 && moreResultsBtn.height > 0; }, 3000);
        waitForRendering(searchPopup.contentItem);
        mouseClick(moreResultsBtn, moreResultsBtn.width / 2, moreResultsBtn.height / 2);
        tryCompare(searchPopup, "opened", false, 3000, "Clicking moreResultsBtn should close searchPopup");
        tryCompare(mainWindow, "currentTab", 6, 5000, "App should switch to Search Results tab");
        var searchResultsView = findChild(mainWindow, "searchResultsView");
        var grid = findChild(searchResultsView, "searchResultsGrid");
        
        tryVerify(function() { return grid.count === 12; }, 5000, "Search results grid should show 12 total results initially");

        var episodesFilterBtn = findChild(searchResultsView, "filterBtn_Episodes");
        verify(episodesFilterBtn !== null, "Episodes filter button should exist");
        tryVerify(function() { return episodesFilterBtn.visible && episodesFilterBtn.width > 0 && episodesFilterBtn.height > 0; }, 3000, "Episodes filter button should be laid out");
        waitForRendering(searchResultsView);
        mouseClick(episodesFilterBtn, episodesFilterBtn.width / 2, episodesFilterBtn.height / 2);
        tryCompare(searchResultsView, "currentFilter", "Episodes", 3000, "Clicking Episodes filter button should activate Episodes filter");
        
        tryVerify(function() { return grid.count === 2; }, 5000, "Search results grid should show 2 episodes");
        
        var topResultsFilterBtn = findChild(searchResultsView, "filterBtn_Topresults");
        verify(topResultsFilterBtn !== null, "Top results filter button should exist");
        tryVerify(function() { return topResultsFilterBtn.visible && topResultsFilterBtn.width > 0 && topResultsFilterBtn.height > 0; }, 3000, "Top results filter button should be laid out");
        waitForRendering(searchResultsView);
        mouseClick(topResultsFilterBtn, topResultsFilterBtn.width / 2, topResultsFilterBtn.height / 2);
        tryCompare(searchResultsView, "currentFilter", "Top results", 3000, "Clicking Top results filter button should activate Top results filter");
        
        tryVerify(function() { return grid.count === 12; }, 5000, "Search results grid should show 12 total results again");

        // Cleanup
        mainWindow.appSettings.enabledLibraries = "{}";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Mock Server", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
    }
    function test_74_search_library_filtering() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
            "server2_1": { "id": "1", "type": "movie", "title": "Movies S2", "serverName": "Server 2", "serverUrl": "https://127.0.0.1:32401" }
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([
            {name: "Server 1", enabled: true, accessToken: "mocktoken", connections: [{address: "127.0.0.1", port: 32400, local: true}]},
            {name: "Server 2", enabled: true, accessToken: "server2-token", connections: [{address: "127.0.0.1", port: 32401, local: true}]}
        ]);
        mainWindow.controller.startupLogic();

        var topToolbar = findChild(mainWindow, "topToolbar");
        var searchField = findChild(topToolbar, "searchField");
        searchField.text = "LibraryFilter";
        var searchDebounce = findChild(searchField, "searchDebounce");
        searchDebounce.restart();
        
        var searchPopup = findChild(searchField, "searchPopup");
        tryCompare(searchPopup, "opened", true, 5000);
        var searchPopupList = findChild(searchPopup, "searchPopupList");
        
        tryVerify(function() { return searchPopupList.count === 12; }, 5000, "Search popup should only show results for enabled libraries (12 items)");

        // Cleanup
        mainWindow.appSettings.enabledLibraries = "{}";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Mock Server", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
    }
    function test_75_search_results_watched_indicators() {
        var fakeEnabled = {
            "server1_1": { "id": "1", "type": "movie", "title": "Movies S1", "serverName": "Server 1", "serverUrl": "https://127.0.0.1:32400" },
        };
        mainWindow.appSettings.enabledLibraries = JSON.stringify(fakeEnabled);
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Server 1", enabled: true}]);
        mainWindow.controller.startupLogic();

        var topToolbar = findChild(mainWindow, "topToolbar");
        var searchField = findChild(topToolbar, "searchField");
        searchField.text = "WatchedTest";
        var searchDebounce = findChild(searchField, "searchDebounce");
        searchDebounce.restart();
        
        var searchPopup = findChild(searchField, "searchPopup");
        tryCompare(searchPopup, "opened", true, 5000);
        var moreBtn75 = findChild(searchPopup.contentItem, "moreResultsBtn");
        verify(moreBtn75 !== null, "More results button should exist");
        tryVerify(function() { return moreBtn75.visible && moreBtn75.width > 0 && moreBtn75.height > 0; }, 3000);
        waitForRendering(searchPopup.contentItem);
        mouseClick(moreBtn75, moreBtn75.width / 2, moreBtn75.height / 2);
        tryCompare(searchPopup, "opened", false, 3000, "Clicking moreResultsBtn should close searchPopup");
        tryCompare(mainWindow, "currentTab", 6, 5000, "App should switch to Search Results tab");
        var searchResultsView = findChild(mainWindow, "searchResultsView");
        var grid = findChild(searchResultsView, "searchResultsGrid");
        
        tryVerify(function() { return grid.count === 6; }, 5000, "Search results grid should show 6 total results for 1 server");

        // Search for movie poster (title contains 'Movie') and show poster (title contains 'Show')
        var moviePoster = null;
        var showPoster = null;
        tryVerify(function() {
            moviePoster = null;
            showPoster = null;
            for (var i = 0; i < grid.count; i++) {
                var item = grid.itemAtIndex(i);
                if (!item) continue;
                var titleText = findChild(item, "posterTitle");
                if (titleText && titleText.text.indexOf("Movie:") !== -1) moviePoster = item;
                if (titleText && titleText.text.indexOf("Show:") !== -1) showPoster = item;
            }
            return moviePoster !== null && showPoster !== null;
        }, 5000, "Wait for movie and show search result delegates to instantiate");

        verify(moviePoster !== null, "Movie poster should exist");
        
        var mItem = null;
        for (var idx = 0; idx < grid.model.count; idx++) {
            if (grid.model.get(idx).title.indexOf("Movie:") !== -1) {
                mItem = grid.model.get(idx);
                break;
            }
        }
        verify(mItem !== null, "Model item should exist");
        verify(mItem.isWatched === true, "Model item isWatched MUST be true! It is: " + mItem.isWatched);

        var watchedCheckmark = findChild(moviePoster, "watchedCheckmark");
        verify(watchedCheckmark !== null, "Watched checkmark should exist on movie poster");
        tryVerify(function() { return watchedCheckmark.visible; }, 5000, "Watched checkmark should be visible for watched movie");

        verify(showPoster !== null, "Show poster should exist");
        var found510 = false;
        function findText(item, targetStr) {
            if (item.text === targetStr) found510 = true;
            for (var k = 0; k < item.children.length; k++) {
                findText(item.children[k], targetStr);
            }
        }
        tryVerify(function() {
            found510 = false;
            findText(showPoster, "5/10");
            return found510;
        }, 5000, "Episode count 5/10 should be visible on show poster");

        // Cleanup
        mainWindow.appSettings.enabledLibraries = "{}";
        mainWindow.appSettings.serverList = JSON.stringify([{name: "Mock Server", enabled: true, connections: [{address: "127.0.0.1", port: 32400, local: true}]}]);
    }

}
