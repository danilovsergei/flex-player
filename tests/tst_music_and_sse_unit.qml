import QtQuick
import QtTest
import flex.plex 1.0
import "../src"
import "../src/AppTabs.js" as AppTabs
import "../src/PlaylistApiHelper.js" as PlaylistApiHelper
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper
import "../src/PlexUrlHelper.js" as PlexUrlHelper

TestCase {
    id: testRoot
    name: "MusicAndSseUnitTest"
    when: windowShown
    width: 1280
    height: 720

    QtObject {
        id: mockAppSet
        property string serverUrl: "http://fallback:32400/"
        property string token: "tok-fallback"
    }

    function test_sse_refresh_coordinator_helpers() {
        var coordComponent = Qt.createComponent("../src/SseRefreshCoordinator.qml");
        verify(coordComponent.status === Component.Ready, "SseRefreshCoordinator should load");
        var coord = createTemporaryObject(coordComponent, testRoot.Window.contentItem, {
            hostWindow: {
                controller: {
                    connectionManager: { activeUrl: "https://192.0.2.5:32400/" }
                }
            }
        });
        verify(coord !== null);

        verify(coord.sseTabMatchesType(AppTabs.SeriesDetails, "show"));
        verify(!coord.sseTabMatchesType(AppTabs.SeriesDetails, "movie"));
        verify(coord.sseTabMatchesType(AppTabs.SeasonDetails, "season"));
        verify(coord.sseTabMatchesType(AppTabs.PlaylistDetails, "playlist"));
        verify(coord.sseTabMatchesType(AppTabs.MovieDetails, "movie"));
        verify(!coord.sseTabMatchesType(AppTabs.MovieDetails, "artist"));
        verify(!coord.sseTabMatchesType(AppTabs.MovieDetails, "album"));
        verify(!coord.sseTabMatchesType(AppTabs.Home, "movie"));

        verify(coord.isPrimaryServer(""));
        verify(coord.isPrimaryServer("https://192.0.2.5:32400"));
        verify(coord.isPrimaryServer("https://192.0.2.5:32400///"));
        verify(!coord.isPrimaryServer("https://other.invalid:32400"));

        // Null-view safety: calling with all view refs null (and invoking async callback) must not throw
        var tabTypes = {};
        tabTypes[AppTabs.MovieDetails] = "movie";
        tabTypes[AppTabs.SeriesDetails] = "show";
        tabTypes[AppTabs.SeasonDetails] = "season";
        tabTypes[AppTabs.PlaylistDetails] = "playlist";
        var tabs = [AppTabs.Library, AppTabs.MovieDetails, AppTabs.SeriesDetails, AppTabs.SeasonDetails, AppTabs.PlaylistDetails, AppTabs.Music];
        var nullCbCount = 0;
        for (var ti = 0; ti < tabs.length; ti++) {
            var curTab = tabs[ti];
            var curType = tabTypes[curTab] || "movie";
            var nullCoord = createTemporaryObject(coordComponent, testRoot.Window.contentItem, {
                hostWindow: {
                    currentTab: curTab,
                    currentCollectionId: "",
                    appSettings: mockAppSet,
                    resolveDetailsServerUrl: function() { return "https://192.0.2.5:32400"; },
                    resolveDetailsServerToken: function() { return "tok"; },
                    controller: {
                        currentLibraryId: "1",
                        currentLibraryType: "movie",
                        currentServerUrl: "https://192.0.2.5:32400",
                        currentServerToken: "tok",
                        connectionManager: {
                            activeUrl: "https://192.0.2.5:32400",
                            fetchJson: function(url, tok, cb) {
                                if (tabTypes[curTab]) {
                                    nullCbCount++;
                                    cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "100", type: curType }] } }));
                                }
                            }
                        },
                        libraryDeckModel: { fetchEndpoint: function() {} },
                        libraryRecentModel: { fetchEndpoint: function() {} },
                        libraryCollectionsModel: { fetchEndpoint: function() {} }
                    }
                }
            });
            nullCoord.handleRealtimeUpdate("timeline");
            nullCoord.startSseDetailsRefresh(curTab, "100");
        }
        compare(nullCbCount, 4, "Null-view safety test must execute startSseDetailsRefresh callback for all 4 details tabs");

        // Stale-gen invalidation: clearPendingSseDetailsRefresh must discard in-flight response
        var capturedCb = null;
        var fakeMovieView = Qt.createQmlObject('import QtQuick; QtObject { property bool isMutating: false; property string unmatchError: ""; property string rawJson: "initial" }', testRoot);
        try {
            var genCoord = createTemporaryObject(coordComponent, testRoot.Window.contentItem, {
                movieDetailsView: fakeMovieView,
                hostWindow: {
                    currentTab: AppTabs.MovieDetails,
                    playerView: { visible: false },
                    resolveDetailsServerUrl: function() { return "https://192.0.2.5:32400"; },
                    resolveDetailsServerToken: function() { return "tok"; },
                    controller: {
                        connectionManager: {
                            activeUrl: "https://192.0.2.5:32400",
                            fetchJson: function(url, tok, cb) { capturedCb = cb; }
                        }
                    }
                }
            });
            var moviePayload = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "100", type: "movie" }] } });
            genCoord.startSseDetailsRefresh(AppTabs.MovieDetails, "100");
            verify(capturedCb !== null, "fetchJson callback should be captured");
            genCoord.clearPendingSseDetailsRefresh();
            capturedCb(moviePayload);
            compare(fakeMovieView.rawJson, "initial", "Stale SSE response must be ignored after clearPendingSseDetailsRefresh");

            // Positive control: non-cancelled callback updates movieDetailsView.rawJson
            capturedCb = null;
            genCoord.startSseDetailsRefresh(AppTabs.MovieDetails, "100");
            verify(capturedCb !== null, "Second fetchJson callback should be captured");
            capturedCb(moviePayload);
            compare(fakeMovieView.rawJson, moviePayload, "Active SSE response must update movieDetailsView.rawJson when not cancelled");
        } finally {
            fakeMovieView.destroy();
        }
    }

    function test_playlist_queue_recursively_add_folder_dfs_order_and_cycle_guard() {
        var pqvComponent = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/PlaylistQueueView.qml");
        compare(pqvComponent.status, Component.Ready, "PlaylistQueueView.qml must load cleanly");

        var requestOrder = [];
        var folderResponses = {
            "root": {
                MediaContainer: {
                    Directory: [
                        { type: "folder", ratingKey: "subA" },
                        { type: "folder", ratingKey: "subB" }
                    ]
                }
            },
            "subA": {
                MediaContainer: {
                    Metadata: [
                        { type: "track", ratingKey: "t_a1", title: "A1", Media: [{ Part: [{ key: "/a1.flac" }] }] },
                        { type: "folder", ratingKey: "subA_child" },
                        { type: "folder", ratingKey: "root" }
                    ]
                }
            },
            "subA_child": {
                MediaContainer: {
                    Metadata: [
                        { type: "track", ratingKey: "t_a2", title: "A2", Media: [{ Part: [{ key: "/a2.flac" }] }] }
                    ]
                }
            },
            "subB": {
                MediaContainer: {
                    Metadata: [
                        { type: "track", ratingKey: "t_b1", title: "B1", Media: [{ Part: [{ key: "/b1.flac" }] }] }
                    ]
                }
            }
        };

        var fakeSettings = { serverUrl: "https://192.0.2.5:32400", token: "tok", defaultPlaylist: "[]" };
        var fakeCtrl = {
            currentLibraryId: "2",
            currentServerUrl: "https://192.0.2.5:32400",
            currentServerToken: "tok",
            connectionManager: {
                activeUrl: "https://192.0.2.5:32400",
                requestJson: function(method, url, token, cb) {
                    var m = url.match(/parent=([^&]+)/);
                    var key = m ? decodeURIComponent(m[1]) : "";
                    requestOrder.push(key);
                    var payload = JSON.stringify(folderResponses[key] || { MediaContainer: { Metadata: [] } });
                    Qt.callLater(function() { cb(payload, 200, ""); });
                }
            }
        };

        var pqv = createTemporaryObject(pqvComponent, testRoot.Window.contentItem, {
            width: 600,
            height: 400,
            appCtrl: fakeCtrl,
            appSettings: fakeSettings
        });
        verify(pqv !== null, "PlaylistQueueView instance should be created");

        pqv.recursivelyAddFolder("root");
        tryVerify(function() { return pqv.playlistModel.count === 3; }, 3000, "All 3 non-cyclic tracks should be appended");

        // Give any accidental cycle re-entry a turn on the event loop
        wait(50);
        compare(requestOrder.length, 4, "Each folder must be requested exactly once (cycle back-edge skipped)");
        compare(requestOrder[0], "root");
        compare(requestOrder[1], "subA");
        compare(requestOrder[2], "subA_child");
        compare(requestOrder[3], "subB");

        var titles = [];
        for (var i = 0; i < pqv.playlistModel.count; i++) {
            titles.push(pqv.playlistModel.get(i).title);
        }
        compare(titles.join(","), "A1,A2,B1", "Tracks must arrive in strict depth-first order");
    }

    function test_music_browser_load_folder_discards_stale_and_collapsed_inserts() {
        var mbvComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/MusicBrowserView.qml");
        compare(mbvComp.status, Component.Ready, "MusicBrowserView.qml must load cleanly");

        var pendingCallbacks = [];
        var fakeConnMgr = {
            activeUrl: "https://192.0.2.5:32400",
            requestJson: function(method, url, token, cb) {
                pendingCallbacks.push({ url: url, cb: cb });
            }
        };
        var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentLibraryId: "2"; property string currentLibraryTitle: "Music"; property string currentLibraryType: "artist"; property string currentServerUrl: "https://192.0.2.5:32400"; property string currentServerToken: "tok"; property var connectionManager: null }', testRoot);
        fakeCtrl.connectionManager = fakeConnMgr;
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://192.0.2.5:32400"; property string token: "tok"; property string defaultPlaylist: "[]"; property bool singleClickToPlaylist: false; property int musicRepeatMode: 0 }', testRoot);
        var fakeApp = Qt.createQmlObject('import QtQuick; QtObject { property var controller: null; property var appSettings: null; property int currentTab: 7 }', testRoot);
        fakeApp.controller = fakeCtrl;
        fakeApp.appSettings = fakeSettings;

        try {
            var mbv = createTemporaryObject(mbvComp, testRoot.Window.contentItem, {
                width: 800,
                height: 600,
                rootApp: fakeApp
            });
            verify(mbv !== null, "MusicBrowserView instance should be created");
            var treeView = findChild(mbv, "musicTreeView");
            verify(treeView !== null, "musicTreeView should exist");
            var treeModel = treeView.model;

            // (a) Library switch before async root load completes must discard stale response
            pendingCallbacks = [];
            mbv.loadFolder("2", "", 0, -1, "");
            compare(pendingCallbacks.length, 1);
            var staleRootCb = pendingCallbacks[0].cb;

            fakeCtrl.currentLibraryId = "3";
            compare(pendingCallbacks.length, 2, "onCurrentLibraryIdChanged should automatically trigger reload for library 3");
            var freshRootCb = pendingCallbacks[1].cb;

            staleRootCb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "stale_dir", title: "Stale Folder" }] } }), 200, "");
            compare(treeModel.count, 0, "Stale root response from previous library must be discarded");

            freshRootCb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "fresh_dir", title: "Fresh Folder" }] } }), 200, "");
            compare(treeModel.count, 1, "Fresh root response for current library must be inserted");
            compare(treeModel.get(0).nodeId, "fresh_dir");

            // (b) Collapsing parent folder before child response returns must discard child rows
            treeModel.setProperty(0, "expanded", true);
            pendingCallbacks = [];
            mbv.loadFolder("3", "fresh_dir", 1, 1, "fresh_dir");
            compare(pendingCallbacks.length, 1);
            var collapsedChildCb = pendingCallbacks[0].cb;

            treeModel.setProperty(0, "expanded", false);
            collapsedChildCb(JSON.stringify({ MediaContainer: { Metadata: [{ type: "track", ratingKey: "t1", title: "Should Not Insert" }] } }), 200, "");
            compare(treeModel.count, 1, "Child response for collapsed folder must be discarded");

            // (c) Same-library overlapping root loads must discard the older response via _treeLoadGen
            treeModel.clear();
            pendingCallbacks = [];
            mbv.loadFolder("3", "", 0, -1, "");
            mbv.loadFolder("3", "", 0, -1, "");
            compare(pendingCallbacks.length, 2);
            pendingCallbacks[0].cb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "old_dir", title: "Old Root" }] } }), 200, "");
            compare(treeModel.count, 0, "Superseded same-library root response must be discarded");
            pendingCallbacks[1].cb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "fresh_dir", title: "Fresh Folder" }] } }), 200, "");
            compare(treeModel.count, 1, "Latest same-library root response must be inserted");
            compare(treeModel.get(0).nodeId, "fresh_dir");

            // (d) Collapse + immediate re-expand (and concurrent child loads) must not insert duplicate children
            treeModel.setProperty(0, "expanded", true);
            pendingCallbacks = [];
            mbv.loadFolder("3", "fresh_dir", 1, 1, "fresh_dir");
            mbv.collapseNode(0);
            treeModel.setProperty(0, "expanded", true);
            mbv.loadFolder("3", "fresh_dir", 1, 1, "fresh_dir");
            compare(pendingCallbacks.length, 2);
            pendingCallbacks[0].cb(JSON.stringify({ MediaContainer: { Metadata: [{ type: "track", ratingKey: "t_stale", title: "Stale Child" }] } }), 200, "");
            compare(treeModel.count, 1, "Child response from before collapse/re-expand must be discarded");
            pendingCallbacks[1].cb(JSON.stringify({ MediaContainer: { Metadata: [{ type: "track", ratingKey: "t2", title: "Inserted Child" }] } }), 200, "");
            compare(treeModel.count, 2, "Latest child response for re-expanded folder must insert once");
            compare(treeModel.get(1).title, "Inserted Child");
        } finally {
            fakeApp.destroy();
            fakeSettings.destroy();
            fakeCtrl.destroy();
        }
    }

    function test_settings_libraries_tab_hides_rows_when_server_goes_offline() {
        var tabComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsLibrariesTab.qml");
        compare(tabComp.status, Component.Ready, "SettingsLibrariesTab.qml must load cleanly");

        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "libTabCm");
        cm.setIsTestMode(true);
        cm.setMockResponse("https://127.0.0.1:32400", true);
        var servers = [{
            name: "OfflineTestServer",
            enabled: true,
            accessToken: "mocktoken",
            connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, uri: "https://127.0.0.1:32400", local: true }]
        }];
        cm.syncServers(JSON.stringify(servers), "mocktoken");

        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string token: "mocktoken"; property string enabledLibraries: "{}" }', testRoot, "libTabSettings");
        var tab = createTemporaryObject(tabComp, testRoot.Window.contentItem, {
            width: 800,
            height: 600,
            visible: true,
            connectionManager: cm,
            appSettings: fakeSettings,
            localServersList: servers
        });
        verify(tab !== null, "SettingsLibrariesTab should instantiate");
        try {
            var row = null;
            tryVerify(function() {
                row = findChild(tab, "libraryRow");
                return row !== null && row.visible === true;
            }, 5000, "Library rows should render visibly while server is online");

            var node = cm.getServer("OfflineTestServer");
            verify(node !== null);
            cm.setMockResponse("https://127.0.0.1:32400", false);
            node.forceProbe();
            tryCompare(node, "isOnline", false, 5000, "Server node should transition offline");
            tryCompare(row, "visible", false, 2000, "Instantiated library rows must hide when server goes offline");

            cm.setMockResponse("https://127.0.0.1:32400", true);
            node.forceProbe();
            tryCompare(node, "isOnline", true, 5000, "Server node should transition back online");
            tryCompare(row, "visible", true, 2000, "Library rows must reappear when server returns online");
        } finally {
            tab.connectionManager = null;
            tab.appSettings = null;
            fakeSettings.destroy();
            cm.destroy();
        }
    }

    function test_playlist_api_and_locate_track_stale_session_guards() {
        var ep = { url: "https://127.0.0.1:32400", token: "tok" };
        var stale = false;
        var pending = [];
        var requestCount = 0;
        var fakeConn = {
            requestJson: function(method, url, token, cb) {
                requestCount++;
                pending.push({ url: url, cb: cb });
            }
        };
        var model = Qt.createQmlObject('import QtQuick; ListModel {}', testRoot, "staleApiModel");
        var plModel = Qt.createQmlObject('import QtQuick; ListModel {}', testRoot, "stalePlModel");

        try {
            // (a) crawlFolderTracksDfs stops issuing further requests and appends nothing once stale
            PlaylistApiHelper.crawlFolderTracksDfs(fakeConn, ep, "lib1", "root", model, 0, function() { return stale; });
            compare(requestCount, 1, "Initial DFS request should start");
            var firstCb = pending.shift().cb;
            firstCb(JSON.stringify({
                MediaContainer: {
                    Metadata: [
                        { ratingKey: "sub1", title: "Sub1", type: "folder" },
                        { ratingKey: "t1", title: "Track1", type: "track", duration: 1000, Media: [{ Part: [{ key: "/t1" }] }] }
                    ]
                }
            }), 200, "");
            compare(model.count, 1, "Fresh DFS response should insert Track1");
            compare(requestCount, 2, "DFS should advance to child folder while fresh");
            stale = true;
            var secondCb = pending.shift().cb;
            secondCb(JSON.stringify({
                MediaContainer: {
                    Metadata: [
                        { ratingKey: "sub2", title: "Sub2", type: "folder" },
                        { ratingKey: "t2", title: "Track2", type: "track", duration: 1000, Media: [{ Part: [{ key: "/t2" }] }] }
                    ]
                }
            }), 200, "");
            compare(model.count, 1, "Stale DFS callback must not append Track2");
            compare(requestCount, 2, "Stale DFS must not issue follow-up requests");

            // (b) fetchLatestAudioPlaylist, fetchAudioPlaylists, fetchPlexPlaylistTracks drop stale callbacks
            var latestCalled = false;
            PlaylistApiHelper.fetchLatestAudioPlaylist(fakeConn, ep, function() { latestCalled = true; }, function() { return true; });
            pending.shift().cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "p1", title: "PL" }] } }), 200, "");
            compare(latestCalled, false, "Stale fetchLatestAudioPlaylist must not invoke callback");

            PlaylistApiHelper.fetchAudioPlaylists(fakeConn, ep, plModel, function() { return true; });
            pending.shift().cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "p1", title: "PL", playlistType: "audio" }] } }), 200, "");
            compare(plModel.count, 0, "Stale fetchAudioPlaylists must not populate plexPlaylistsModel");

            PlaylistApiHelper.fetchPlexPlaylistTracks(fakeConn, ep, "p1", model, 0, function() { return true; });
            pending.shift().cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "t3", title: "Track3", type: "track", duration: 1000, Media: [{ Part: [{ key: "/t3" }] }] }] } }), 200, "");
            compare(model.count, 1, "Stale fetchPlexPlaylistTracks must not append Track3");

            // (c) MusicBrowserView.locateTrackInTree drops in-flight callbacks after resetSession()
            var locatePending = [];
            var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://127.0.0.1:32400"; property string token: "tok" }', testRoot, "locateSettings");
            var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentLibraryId: "3"; property string currentServerUrl: "https://127.0.0.1:32400"; property string currentServerToken: "tok"; property var connectionManager: null; property var apiClient: null; property var homeLibrariesList: [] }', testRoot, "locateCtrl");
            fakeCtrl.connectionManager = {
                activeUrl: "https://127.0.0.1:32400",
                token: "tok",
                requestJson: function(method, url, token, cb) { locatePending.push({ url: url, cb: cb }); },
                getServer: function() { return null; }
            };
            var musicComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/MusicBrowserView.qml");
            compare(musicComp.status, Component.Ready, "MusicBrowserView.qml must load cleanly");
            var musicView = createTemporaryObject(musicComp, testRoot.Window.contentItem, {
                width: 1000,
                height: 600,
                visible: true,
                appCtrl: fakeCtrl,
                appSettings: fakeSettings
            });
            verify(musicView !== null, "MusicBrowserView should instantiate");
            try {
                musicView.locateTrackInTree("trk1");
                compare(locatePending.length, 1, "locateTrackInTree should issue metadata request");
                musicView.resetSession();
                locatePending.shift().cb(JSON.stringify({
                    MediaContainer: { Metadata: [{ ratingKey: "trk1", Media: [{ Part: [{ file: "/Music/Artist/Track.mp3" }] }] }] }
                }), 200, "");
                compare(locatePending.length, 0, "Stale locateTrackInTree callback must not issue folder request");
                compare(musicView._pathToExpand.length, 0, "Stale locateTrackInTree must leave _pathToExpand empty");

                // Overlapping locateTrackInTree calls drop the earlier call via _locateGen
                musicView.locateTrackInTree("trkA");
                musicView.locateTrackInTree("trkB");
                compare(locatePending.length, 2, "Two overlapping locateTrackInTree calls issue two metadata requests");
                locatePending.shift().cb(JSON.stringify({
                    MediaContainer: { Metadata: [{ ratingKey: "trkA", Media: [{ Part: [{ file: "/Music/Artist/A.mp3" }] }] }] }
                }), 200, "");
                compare(locatePending.length, 1, "Superseded locateTrackInTree callback must not issue folder request");
            } finally {
                musicView.appCtrl = null;
                musicView.appSettings = null;
                fakeCtrl.destroy();
                fakeSettings.destroy();
            }

            // (d) PlexDetailsHelper.fetchMetadataList drops callbacks on sessionGen change or isStale()
            var detailsCbs = [];
            var detailsResults = [];
            var detailsApp = {
                appSettings: { serverUrl: "https://127.0.0.1:32400", token: "tok" },
                currentServerUrl: "https://127.0.0.1:32400",
                currentServerToken: "tok",
                controller: {
                    sessionGen: 1,
                    currentServerUrl: "https://127.0.0.1:32400",
                    currentServerToken: "tok",
                    connectionManager: {
                        activeUrl: "https://127.0.0.1:32400",
                        token: "tok",
                        fetchJson: function(url, token, cb) { detailsCbs.push(cb); }
                    }
                }
            };
            PlexDetailsHelper.fetchMetadataList(detailsApp, "/library/metadata/1/children", "testFresh", function(items) { detailsResults.push(items.length); });
            detailsCbs.shift()(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "e1" }] } }));
            compare(detailsResults.length, 1, "Fresh fetchMetadataList callback should fire");

            PlexDetailsHelper.fetchMetadataList(detailsApp, "/library/metadata/1/children", "testStaleSess", function(items) { detailsResults.push(items.length); });
            detailsApp.controller.sessionGen = 2;
            detailsCbs.shift()(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "e2" }] } }));
            compare(detailsResults.length, 1, "fetchMetadataList callback must drop after sessionGen change");

            PlexDetailsHelper.fetchMetadataList(detailsApp, "/library/metadata/1/children", "testStaleFn", function(items) { detailsResults.push(items.length); }, function() { return true; });
            detailsCbs.shift()(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "e3" }] } }));
            compare(detailsResults.length, 1, "fetchMetadataList callback must drop when isStale() returns true");
        } finally {
            model.destroy();
            plModel.destroy();
        }
    }
}
