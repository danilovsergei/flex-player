import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"
import "../src/PlexUrlHelper.js" as PlexUrlHelper
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper

TestCase {
    name: "PlexModelHardeningTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    property var app: null

    function init() {
        app = createTemporaryObject(appComponent, this)
        verify(app !== null, "Main should instantiate")
    }

    function test_player_view_redacts_plex_token_from_log_url() {
        var playerView = findChild(app, "playerView")
        verify(playerView !== null, "playerView should exist")
        verify(typeof playerView.sanitizeUrlForLog === "function", "sanitizeUrlForLog should be defined on PlayerView")
        compare(
            playerView.sanitizeUrlForLog("https://plex.example:32400/library/parts/1/file.mkv?X-Plex-Token=supersecret"),
            "https://plex.example:32400/library/parts/1/file.mkv?X-Plex-Token=<redacted>"
        )
        compare(
            playerView.sanitizeUrlForLog("https://plex.example:32400/video?foo=1&X-Plex-Token=supersecret&bar=2"),
            "https://plex.example:32400/video?foo=1&X-Plex-Token=<redacted>&bar=2"
        )
        compare(
            playerView.sanitizeUrlForLog("https://plex.example:32400/library/metadata/100"),
            "https://plex.example:32400/library/metadata/100"
        )
        compare(
            playerView.sanitizeUrlForLog("https://plex.example:32400/video?x-plex-token=secret123#t=30"),
            "https://plex.example:32400/video?x-plex-token=<redacted>#t=30"
        )
    }

    function test_perform_search_completes_when_servers_have_empty_urls() {
        app.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
        app.controller.activeServersList = [
            { serverName: "UnresolvedOnly", serverUrl: "", serverToken: "tok1" }
        ]
        app.controller.performSearch("Matrix")
        compare(app.controller.isSearching, false, "Search with only unresolved servers must not hang in isSearching=true")

        app.controller.activeServersList = [
            { serverName: "UnresolvedServer", serverUrl: "", serverToken: "tok1" },
            { serverName: "MockServer", serverUrl: "https://127.0.0.1:32400", serverToken: "mocktoken" }
        ]
        app.controller.performSearch("Matrix")
        tryVerify(function() {
            return !app.controller.isSearching
        }, 5000, "Search with mixed unresolved and reachable servers must clear isSearching after dispatched requests finish")
    }

    function test_plex_model_mutations_preserve_model_server_and_emit_smart_collection_updated() {
        var model = app.controller.libraryAllModel
        var api = app.controller.apiClient
        verify(model !== null, "libraryAllModel should exist")
        verify(api !== null, "apiClient should exist")
        model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/library/sections/1/all")
        compare(model.currentServerUrl, "https://127.0.0.1:32400")
        compare(model.currentServerToken, "mocktoken")

        api.putEndpoint("https://other.invalid:32400", "other-token", "/noop")
        api.postEndpoint("https://other.invalid:32400", "other-token", "/noop")
        api.deleteEndpoint("https://other.invalid:32400", "other-token", "/noop")
        api.addToCollection("https://other.invalid:32400", "other-token", "900", "100")
        api.createSmartCollection("https://other.invalid:32400", "other-token", "Temp", "1", "1", "type=1")
        api.updateSmartCollection("https://other.invalid:32400", "other-token", "900", "1", "type=1")

        compare(model.currentServerUrl, "https://127.0.0.1:32400", "Fire-and-forget mutations must not overwrite model currentServerUrl")
        compare(model.currentServerToken, "mocktoken", "Fire-and-forget mutations must not overwrite model currentServerToken")

        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "smartCollectionUpdated" }', this)
        spy.target = api
        try {
            api.updateSmartCollection("https://127.0.0.1:32400", "mocktoken", "900", "1", "type=1")
            tryVerify(function() {
                return spy.count >= 1
            }, 5000, "updateSmartCollection must emit smartCollectionUpdated on PUT success")
        } finally {
            spy.destroy()
        }

        // Switching servers with empty token must not leak the previous server's token
        model.fetchEndpoint("https://other.invalid:32400", "", "/noop")
        compare(model.currentServerUrl, "https://other.invalid:32400")
        compare(model.currentServerToken, "", "Cross-server fetchEndpoint with empty token must clear token instead of reusing previous server token")
    }

    function test_connection_manager_prunes_removed_servers_and_private_ipv4_helper() {
        var cm = app.controller.connectionManager
        cm.setMockResponse("https://127.0.0.1:32400", true)
        var initialServers = [
            { name: "ServerA", enabled: true, accessToken: "tA", connections: [{ address: "127.0.0.1", port: 32400, local: true }] },
            { name: "ServerB", enabled: true, accessToken: "tB", connections: [{ address: "127.0.0.1", port: 32400, local: true }] }
        ]
        cm.syncServers(JSON.stringify(initialServers), "global")
        verify(cm.getServer("ServerA") !== null, "ServerA should exist after initial sync")
        verify(cm.getServer("ServerB") !== null, "ServerB should exist after initial sync")

        var updatedServers = [
            { name: "ServerA", enabled: true, accessToken: "tA", connections: [{ address: "127.0.0.1", port: 32400, local: true }] },
            { name: "ServerB", enabled: false, accessToken: "tB", connections: [{ address: "127.0.0.1", port: 32400, local: true }] }
        ]
        cm.syncServers(JSON.stringify(updatedServers), "global")
        verify(cm.getServer("ServerA") !== null, "ServerA should remain after disabling ServerB")
        verify(cm.getServer("ServerB") === null, "Disabled ServerB should be pruned from ConnectionManager")

        var removedServers = [
            { name: "ServerA", enabled: true, accessToken: "tA", connections: [{ address: "127.0.0.1", port: 32400, local: true }] }
        ]
        cm.syncServers(JSON.stringify(removedServers), "global")
        verify(cm.getServer("ServerA") !== null)

        // Direct removal of a previously enabled server (without disabling first)
        var withServerC = [
            { name: "ServerA", enabled: true, accessToken: "tA", connections: [{ address: "127.0.0.1", port: 32400, local: true }] },
            { name: "ServerC", enabled: true, accessToken: "tC", connections: [{ address: "127.0.0.1", port: 32400, local: true }] }
        ]
        cm.syncServers(JSON.stringify(withServerC), "global")
        verify(cm.getServer("ServerC") !== null, "ServerC should exist when enabled")
        cm.syncServers(JSON.stringify(removedServers), "global")
        verify(cm.getServer("ServerC") === null, "Enabled ServerC should be pruned when omitted from syncServers")

        var settingsWindow = findChild(app, "settingsWindow")
        verify(settingsWindow !== null, "settingsWindow should exist")
        verify(typeof settingsWindow.isPrivateIpv4 === "function", "settingsWindow.isPrivateIpv4 should exist")
        compare(settingsWindow.isPrivateIpv4("10.0.0.5"), true)
        compare(settingsWindow.isPrivateIpv4("192.168.1.2"), true)
        compare(settingsWindow.isPrivateIpv4("172.16.0.1"), true)
        compare(settingsWindow.isPrivateIpv4("172.31.255.254"), true)
        compare(settingsWindow.isPrivateIpv4("172.15.0.1"), false)
        compare(settingsWindow.isPrivateIpv4("172.32.0.1"), false)
        compare(settingsWindow.isPrivateIpv4("8.8.8.8"), false)
        compare(settingsWindow.isPrivateIpv4(""), false)
    }

    function test_clear_pending_sse_refresh_cancels_debounced_notification() {
        var listener = app.controller.notificationListener
        verify(listener !== null, "notificationListener should exist")
        verify(typeof listener.clearPendingRefresh === "function", "clearPendingRefresh should be invokable on PlexNotificationListener")
        listener.debounceMs = 200
        listener.connectToServer("https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() { return listener.connected === true }, 5000, "SSE listener should connect to mock server")

        var serverSeesClient = false
        var inFlight = false
        tryVerify(function() {
            if (serverSeesClient) return true
            if (!inFlight) {
                inFlight = true
                app.controller.connectionManager.fetchJson("https://127.0.0.1:32400/tests/sse_status", "mocktoken", function(resp) {
                    inFlight = false
                    if (!resp) return
                    try {
                        var s = JSON.parse(resp)
                        if (s.connectedClients >= 1) serverSeesClient = true
                    } catch (e) {
                        console.warn("sse_status parse error:", e)
                    }
                })
            }
            return serverSeesClient
        }, 5000, "Mock server should report connected SSE client")

        var receivedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "notificationReceived" }', this)
        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "libraryRefreshNeeded" }', this)
        receivedSpy.target = listener
        spy.target = listener
        try {
            var genBefore = app._sseDetailsGen
            app.controller.apiClient.postEndpoint(
                "https://127.0.0.1:32400",
                "mocktoken",
                "/tests/push_sse_event?event=timeline&itemID=p1&sectionID=3&state=5"
            )
            tryVerify(function() { return receivedSpy.count >= 1 }, 5000, "SSE notification should arrive before cancelling debounce")
            app.clearPendingSseDetailsRefresh()
            app.clearSupersededSseRefresh()
            compare(app._sseDetailsGen, genBefore + 1, "clearPendingSseDetailsRefresh should bump _sseDetailsGen")
            wait(300)
            compare(spy.count, 0, "clearSupersededSseRefresh must cancel the debounced libraryRefreshNeeded emission")
        } finally {
            receivedSpy.destroy()
            spy.destroy()
            listener.disconnectFromServer()
        }

        // Also verify setLibraryEnabled normalizes keys and handles underscores in serverName and raw id
        var prevEnabled = app.appSettings.enabledLibraries
        try {
            app.appSettings.enabledLibraries = "{}"
            app.setLibraryEnabled("1", true, "movie", "Movies", "my_plex_server")
            app.setLibraryEnabled("lib_1", true, "show", "Shows", "my_plex_server")
            var parsed = JSON.parse(app.appSettings.enabledLibraries)
            verify(parsed["my_plex_server_1"] !== undefined, "Composite key should be normalized when raw id + serverName are passed")
            compare(parsed["my_plex_server_1"].id, "1")
            compare(parsed["my_plex_server_1"].serverName, "my_plex_server")
            verify(parsed["my_plex_server_lib_1"] !== undefined, "Raw id containing underscore should still be prefixed with serverName")
            compare(parsed["my_plex_server_lib_1"].id, "lib_1", "Raw id containing underscore must not be truncated")
        } finally {
            app.appSettings.enabledLibraries = prevEnabled
        }
    }

    function test_secondary_server_live_node_url_and_servers_changed() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', this)
        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "serversChanged" }', this)
        var overlay = null
        var rail = null
        var fakeRoot = null
        try {
            cm.setIsTestMode(true)
            cm.setMockResponse("http://192.168.1.99:32400", true)
            cm.setMockResponse("http://stale-secondary.invalid:32400", false)
            spy.target = cm

            overlay = Qt.createQmlObject('import "../src"; ServerOfflineOverlay { serverName: "SecLive" }', this)
            overlay.connectionManager = cm
            compare(overlay.serverNode, null, "Overlay serverNode should be null before syncServers")

            fakeRoot = Qt.createQmlObject(
                'import QtQuick; Item { property var controller: QtObject { property var connectionManager: null } property var appSettings: QtObject { property string token: "account-tok" } }',
                this
            )
            fakeRoot.controller.connectionManager = cm
            rail = Qt.createQmlObject(
                'import "../src"; LibraryRail { libraryId: "7"; libraryType: "movie"; libraryTitle: "Sec Movies"; serverName: "SecLive"; serverUrl: "http://stale-secondary.invalid:32400"; serverToken: "sec-tok" }',
                this
            )
            rail.rootApp = fakeRoot
            compare(rail.serverNode, null, "LibraryRail serverNode should be null before syncServers")

            var serverListJson = JSON.stringify([
                {
                    name: "SecLive",
                    enabled: true,
                    accessToken: "sec-tok",
                    connections: [
                        { protocol: "http", address: "stale-secondary.invalid", port: 32400, local: true },
                        { protocol: "http", address: "192.168.1.99", port: 32400, local: false }
                    ]
                }
            ])
            cm.syncServers(serverListJson, "account-tok")
            compare(spy.count, 1, "syncServers must emit serversChanged")
            verify(overlay.serverNode !== null, "ServerOfflineOverlay must bind serverNode after late syncServers")
            verify(rail.serverNode !== null, "LibraryRail must bind serverNode after late syncServers")
            compare(
                PlexUrlHelper.resolveNodeUrl(cm, "SecLive", "http://stale-secondary.invalid:32400"),
                "http://192.168.1.99:32400",
                "resolveNodeUrl must prefer live PlexServerNode.activeUrl over stale stored URL"
            )

            var model = findChild(rail, "delegateRecentModel")
            verify(model !== null, "delegateRecentModel should exist on LibraryRail")
            compare(model.currentServerUrl, "http://192.168.1.99:32400", "LibraryRail onServersChanged must switch to live PlexServerNode.activeUrl")

            cm.clearSession()
            compare(spy.count, 2, "clearSession must emit serversChanged")
            compare(overlay.serverNode, null, "ServerOfflineOverlay must clear serverNode on clearSession")
            compare(rail.serverNode, null, "LibraryRail must clear serverNode on clearSession")
            compare(model.currentServerUrl, "http://192.168.1.99:32400", "LibraryRail must not fall back to stale serverUrl during clearSession")
        } finally {
            if (rail) rail.destroy()
            if (fakeRoot) fakeRoot.destroy()
            if (overlay) overlay.destroy()
            spy.destroy()
            cm.destroy()
        }
    }

    function test_primary_token_single_source_of_truth() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', this)
        var fakeRoot = null
        var holder = null
        try {
            cm.setIsTestMode(true)
            cm.token = "primary-srv-tok"
            cm.setMockResponse("http://primary.invalid:32400", true)
            cm.startExhaustiveProbe([{ protocol: "http", address: "primary.invalid", port: 32400, local: true }])

            fakeRoot = Qt.createQmlObject(
                'import QtQuick; Item { property string serverUrl: "http://primary.invalid:32400"; property string token: "account-tok"; property var appSettings: QtObject { property string serverUrl: "http://primary.invalid:32400"; property string token: "account-tok" } property var controller: QtObject { property var connectionManager: null; property var apiClient: null; property string currentServerUrl: ""; property string currentServerToken: ""; property string primaryToken: "primary-srv-tok" } }',
                this
            )
            fakeRoot.controller.connectionManager = cm

            compare(
                PlexUrlHelper.resolvePrimaryToken(cm, fakeRoot.appSettings),
                "primary-srv-tok",
                "resolvePrimaryToken must prefer connectionManager.token over appSettings.token"
            )
            var detEp = PlexDetailsHelper.resolveDetailsEndpoint(fakeRoot)
            verify(detEp !== null, "resolveDetailsEndpoint should succeed")
            compare(detEp.token, "primary-srv-tok", "resolveDetailsEndpoint must use primary connectionManager.token")

            var libEp = PlexDetailsHelper.resolveLibraryEndpoint(fakeRoot.controller, fakeRoot.appSettings)
            verify(libEp !== null, "resolveLibraryEndpoint should succeed")
            compare(libEp.token, "primary-srv-tok", "resolveLibraryEndpoint must use primary connectionManager.token")

            compare(
                PlexDetailsHelper.buildDetailsResourceUrl(fakeRoot, "   "),
                "",
                "buildDetailsResourceUrl must return empty string for whitespace-only path"
            )

            holder = Qt.createQmlObject(
                'import QtQuick; import "../src"; Item { property var testRootApp: null; property alias testModel: lm; ListModel { id: lm; ListElement { type: "collection"; smart: true; title: "Smart"; ratingKey: "c1"; serverUrl: "http://primary.invalid:32400"; serverToken: "primary-srv-tok"; guid: ""; thumbUrl: ""; isWatched: false; leafCount: 0; viewedLeafCount: 0 } } Repeater { id: rep; model: lm; delegate: MoviePosterDelegate { rootApp: holderRoot.testRootApp } } id: holderRoot; function delegateAt(i) { return rep.itemAt(i); } }',
                this
            )
            holder.testRootApp = fakeRoot
            var del = holder.delegateAt(0)
            verify(del !== null, "MoviePosterDelegate should instantiate")
            del.contextMenu.open()
            tryCompare(del.contextMenu, "opened", true, 2000, "contextMenu should open to evaluate item visibility")
            var editItem = findChild(del, "editFilterMenuItem")
            var deleteItem = findChild(del, "deleteCollectionMenuItem")
            verify(editItem !== null && deleteItem !== null, "Collection menu items should exist")
            compare(editItem.visible, true, "editFilterMenuItem must be visible when serverToken matches connectionManager.token")
            compare(deleteItem.visible, true, "deleteCollectionMenuItem must be visible when serverToken matches connectionManager.token")

            holder.testModel.setProperty(0, "serverToken", "sec-tok")
            compare(editItem.visible, false, "editFilterMenuItem must hide for secondary serverToken")
            compare(deleteItem.visible, false, "deleteCollectionMenuItem must hide for secondary serverToken")
            del.contextMenu.close()

            // Exercise live GlobalController.primaryToken trimming & fallback
            var prevSettingsToken = app.appSettings.token
            var prevCmToken = app.controller.connectionManager.token
            try {
                app.appSettings.token = "account-tok"
                app.controller.connectionManager.token = " primary-srv-tok "
                compare(app.controller.primaryToken, "primary-srv-tok", "GlobalController.primaryToken must trim and prefer connectionManager.token")
                app.controller.connectionManager.token = "   "
                compare(app.controller.primaryToken, "account-tok", "GlobalController.primaryToken must fall back to appSettings.token when connectionManager.token is whitespace")
            } finally {
                app.controller.connectionManager.token = prevCmToken
                app.appSettings.token = prevSettingsToken
            }
        } finally {
            if (holder) holder.destroy()
            if (fakeRoot) fakeRoot.destroy()
            cm.destroy()
        }
    }

    function test_clear_active_session_stops_mutation_polling_and_timers() {
        var tracker = findChild(app, "posterMutationTracker")
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        var collectionsTimer = findChild(app, "refreshCollectionsTimer")
        verify(tracker !== null, "posterMutationTracker should exist")
        verify(pollTimer !== null, "unmatchThumbPollTimer should exist")
        verify(collectionsTimer !== null, "refreshCollectionsTimer should exist")

        tracker.startThumbPolling("https://127.0.0.1:32400", "revoked-tok", "100", "unmatch", "/thumb/old")
        app.setMutationPending("https://127.0.0.1:32400", "100", "unmatch")
        tracker.recordMatchPreThumb("https://127.0.0.1:32400", "100", "/thumb/old")
        collectionsTimer.start()
        var prevPollGen = pollTimer.pollGeneration

        compare(pollTimer.running, true, "Polling timer should be running before clearActiveSession")
        compare(Object.keys(pollTimer.activePolls).length, 1, "activePolls should contain the seeded entry")
        compare(app.isMutationPending("https://127.0.0.1:32400", "100"), true, "Pending mutation should be set before clearActiveSession")
        compare(collectionsTimer.running, true, "refreshCollectionsTimer should be running before clearActiveSession")

        app.controller.clearActiveSession(false)

        compare(pollTimer.running, false, "clearActiveSession must stop unmatchThumbPollTimer")
        compare(Object.keys(pollTimer.activePolls).length, 0, "clearActiveSession must clear activePolls")
        verify(pollTimer.pollGeneration > prevPollGen, "clearActiveSession must bump pollGeneration to ignore in-flight replies")
        compare(app.isMutationPending("https://127.0.0.1:32400", "100"), false, "clearActiveSession must clear pendingPosterMutations")
        compare(Object.keys(app._pendingMatchPreThumbs).length, 0, "clearActiveSession must clear _pendingMatchPreThumbs")
        compare(collectionsTimer.running, false, "clearActiveSession must stop refreshCollectionsTimer")
    }

    function test_fetch_item_details_failure_shows_toast_without_navigating() {
        var dm = app.controller.apiClient
        var failSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "requestFailed" }', this)
        var loadSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "itemDetailsLoaded" }', this)
        failSpy.target = dm
        loadSpy.target = dm
        try {
            var startTab = app.currentTab
            var startHistoryLen = app.tabHistory.length
            var toast = findChild(app, "actionErrorToast")
            verify(toast !== null, "actionErrorToast should exist")

            // Malformed/empty itemDetailsLoaded payload must toast and NOT navigate or push history
            dm.itemDetailsLoaded("{}")
            compare(app.currentTab, startTab, "Empty itemDetailsLoaded must not switch tabs")
            compare(app.tabHistory.length, startHistoryLen, "Empty itemDetailsLoaded must not push tabHistory")
            verify(toast.visible && app.actionErrorToastMessage.indexOf("Failed to load item details") !== -1, "Empty itemDetailsLoaded must show error toast")

            // Dismiss toast before testing real unreachable fetchItemDetails
            var dismissBtn = findChild(app, "actionErrorToastDismiss")
            verify(dismissBtn !== null, "actionErrorToastDismiss should exist")
            dismissBtn.clicked()
            tryVerify(function() { return !toast.visible }, 2000, "Toast should dismiss before real fetchItemDetails failure test")

            // Real unreachable fetchItemDetails must emit requestFailed, show toast, and NOT emit itemDetailsLoaded("{}")
            loadSpy.clear()
            failSpy.clear()
            dm.fetchItemDetails("http://127.0.0.1:1", "mocktoken", "999")
            tryVerify(function() { return failSpy.count >= 1 }, 5000, "Unreachable fetchItemDetails must emit requestFailed")
            compare(failSpy.signalArguments[0][0], "fetchItemDetails", "requestFailed operation must be fetchItemDetails")
            compare(loadSpy.count, 0, "Failed fetchItemDetails must not emit itemDetailsLoaded")
            compare(app.currentTab, startTab, "Failed fetchItemDetails must not switch tabs")
            tryVerify(function() { return toast.visible && app.actionErrorToastMessage.indexOf("Failed to load item details") === 0 }, 2000, "Failed fetchItemDetails must show user error toast")

            // clearActiveSession must clear ALL 6 details views, history stacks, and tokenized track queues
            var movieDetailsView = findChild(app, "movieDetailsView")
            var seriesDetailsView = findChild(app, "seriesDetailsView")
            var seasonDetailsView = findChild(app, "seasonDetailsView")
            var artistDetailsView = findChild(app, "artistDetailsView")
            var albumDetailsView = findChild(app, "albumDetailsView")
            var playlistDetailsView = findChild(app, "playlistDetailsView")
            verify(movieDetailsView && seriesDetailsView && seasonDetailsView && artistDetailsView && albumDetailsView && playlistDetailsView, "All 6 details views should exist")
            movieDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "m1", type: "movie", title: "Cached Movie" }] } })
            seriesDetailsView.detailsData = { ratingKey: "s1", type: "show", title: "Cached Show" }
            seriesDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "s1", type: "show", title: "Cached Show" }] } })
            seasonDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "se1", type: "season", title: "Season 1" }] } })
            artistDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "ar1", type: "artist", title: "Cached Artist" }] } })
            artistDetailsView.historyStack = ["prev-artist"]
            albumDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "al1", type: "album", title: "Cached Album" }] } })
            albumDetailsView.historyStack = ["prev-album"]
            playlistDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "p1", type: "playlist", title: "Cached Playlist" }] } })
            playlistDetailsView.historyStack = ["prev-playlist"]
            var albumQueue = findChild(albumDetailsView, "playlistQueueView")
            var playlistQueue = findChild(playlistDetailsView, "playlistQueueView")
            verify(albumQueue && playlistQueue, "Music detail queues should exist")
            albumQueue.playlistModel.append({ title: "T1", album: "A", artist: "R", mediaUrl: "https://old:32400/track?X-Plex-Token=revoked", duration: 1000, isSelected: false, ratingKey: "t1" })
            playlistQueue.playlistModel.append({ title: "T2", album: "A", artist: "R", mediaUrl: "https://old:32400/track2?X-Plex-Token=revoked", duration: 1000, isSelected: false, ratingKey: "t2" })
            verify(movieDetailsView.detailsData !== null && albumDetailsView.detailsData !== null && playlistDetailsView.detailsData !== null)

            app.controller.clearActiveSession(false)
            compare(movieDetailsView.detailsData, null, "clearActiveSession must clear movieDetailsView.detailsData")
            compare(seriesDetailsView.detailsData, null, "clearActiveSession must clear seriesDetailsView.detailsData")
            compare(seasonDetailsView.detailsData, null, "clearActiveSession must clear seasonDetailsView.detailsData")
            compare(artistDetailsView.detailsData, null, "clearActiveSession must clear artistDetailsView.detailsData")
            compare(albumDetailsView.detailsData, null, "clearActiveSession must clear albumDetailsView.detailsData")
            compare(playlistDetailsView.detailsData, null, "clearActiveSession must clear playlistDetailsView.detailsData")
            compare(artistDetailsView.historyStack.length, 0, "clearActiveSession must clear artistDetailsView.historyStack")
            compare(albumDetailsView.historyStack.length, 0, "clearActiveSession must clear albumDetailsView.historyStack")
            compare(playlistDetailsView.historyStack.length, 0, "clearActiveSession must clear playlistDetailsView.historyStack")
            compare(albumQueue.playlistModel.count, 0, "clearActiveSession must clear album track queue tokenized URLs")
            compare(playlistQueue.playlistModel.count, 0, "clearActiveSession must clear playlist track queue tokenized URLs")
        } finally {
            failSpy.destroy()
            loadSpy.destroy()
        }
    }

    function test_filter_chips_use_bounded_cache_buffer() {
        var vfc = Qt.createQmlObject('import "../src"; ValueFilterChip { filterType: "genre"; isAdded: true }', this)
        var afc = Qt.createQmlObject('import "../src"; AdvancedFilterChip {}', this)
        try {
            var vList = findChild(vfc, "filterListView")
            var aList = findChild(afc, "advValueListView")
            verify(vList !== null, "ValueFilterChip filterListView should exist")
            verify(aList !== null, "AdvancedFilterChip advValueListView should exist")
            verify(vList.cacheBuffer > 0 && vList.cacheBuffer <= 1000, "ValueFilterChip cacheBuffer must be bounded (>0, <=1000), got " + vList.cacheBuffer)
            verify(aList.cacheBuffer > 0 && aList.cacheBuffer <= 1000, "AdvancedFilterChip advValueListView cacheBuffer must be bounded (>0, <=1000), got " + aList.cacheBuffer)
        } finally {
            vfc.destroy()
            afc.destroy()
        }
    }

    function test_details_view_open_fetches_children_once() {
        var fakeRoot = null
        var albumView = null
        try {
            fakeRoot = Qt.createQmlObject(
                'import QtQuick; Item { property int fetchCount: 0; property string serverUrl: "https://127.0.0.1:32400"; property string token: "mocktoken"; property var appSettings: QtObject { property string serverUrl: "https://127.0.0.1:32400"; property string token: "mocktoken"; property int albumLayoutMode: 0 } property var controller: QtObject { property var apiClient: null; property var connectionManager: QtObject { property string activeUrl: "https://127.0.0.1:32400"; property string token: "mocktoken"; function requestJson(method, url, token, cb) { rootObj.fetchCount++; if (cb) cb(JSON.stringify({ MediaContainer: { Metadata: [] } }), 200, ""); } } } id: rootObj }',
                this
            )
            albumView = Qt.createQmlObject('import "../src"; AlbumDetailsView { visible: false }', this)
            albumView.rootApp = fakeRoot
            albumView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "al1", type: "album", title: "Test Album", parentTitle: "Artist" }] } })
            compare(fakeRoot.fetchCount, 1, "Setting rawJson should fetch album tracks once")
            albumView.visible = true
            compare(fakeRoot.fetchCount, 1, "Showing AlbumDetailsView after setting rawJson must not double-fetch tracks")

            // Re-opening the same item with unchanged rawJson through Main must still refresh child tracks
            var liveAlbumView = findChild(app, "albumDetailsView")
            verify(liveAlbumView !== null, "albumDetailsView should exist on Main")
            app.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            app.appSettings.serverUrl = "https://127.0.0.1:32400"
            app.appSettings.token = "mocktoken"
            app.controller.connectionManager.token = "mocktoken"
            app.controller.connectionManager.startExhaustiveProbe([{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }])
            var al1Json = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "al1", type: "album", title: "Mock Album", parentTitle: "Mock Artist" }] } })
            app.controller.apiClient.itemDetailsLoaded(al1Json)
            tryVerify(function() { return liveAlbumView.tracksData !== null && liveAlbumView.tracksData.length > 0 }, 5000, "Initial album open should load tracks")
            liveAlbumView.tracksData = null
            app.currentTab = 0
            app.controller.apiClient.itemDetailsLoaded(al1Json)
            tryVerify(function() { return liveAlbumView.tracksData !== null && liveAlbumView.tracksData.length > 0 }, 5000, "Re-opening same album with unchanged rawJson must refresh child tracks")
        } finally {
            if (albumView) albumView.destroy()
            if (fakeRoot) fakeRoot.destroy()
        }
    }

    function test_logout_scrubs_persisted_tokens_and_music_collection_state() {
        var musicView = findChild(app, "musicBrowserView")
        verify(musicView !== null, "musicBrowserView should exist")
        var musicQueue = findChild(musicView, "playlistQueueView")
        verify(musicQueue !== null, "musicQueue should exist")

        app.appSettings.enabledLibraries = JSON.stringify({
            "sec_1": { id: "1", type: "movie", title: "M", serverName: "Sec", serverUrl: "https://sec:32400", serverToken: "secret-lib-tok" }
        })
        app.appSettings.defaultPlaylist = JSON.stringify([
            { title: "Q1", album: "A", artist: "R", mediaUrl: "https://sec:32400/track?X-Plex-Token=secret-queue-tok", duration: 1000, ratingKey: "q1" }
        ])
        app.currentCollectionId = "col1"
        app.currentCollectionServerUrl = "https://sec:32400"
        app.currentCollectionServerToken = "secret-col-tok"

        musicQueue.playlistModel.append({ title: "Q1", album: "A", artist: "R", mediaUrl: "https://sec:32400/track?X-Plex-Token=secret-queue-tok", duration: 1000, isSelected: false, ratingKey: "q1" })
        musicQueue.currentlyPlayingMediaUrl = "https://sec:32400/track?X-Plex-Token=secret-queue-tok"
        musicQueue._pendingPlaylistMutationIds["999"] = true
        musicQueue._hasLoadedPlaylist = true
        musicView._pathToExpand = ["123", "456"]

        // Non-logout reset clears in-memory state and load flag so defaultPlaylist reloads on reconnect
        app.controller.clearActiveSession(false)
        compare(musicQueue._hasLoadedPlaylist, false, "Non-logout reset must clear _hasLoadedPlaylist")
        compare(musicQueue.playlistModel.count, 0, "Non-logout reset must clear music queue model")
        verify(app.appSettings.defaultPlaylist.indexOf("secret-queue-tok") !== -1, "Non-logout reset must preserve defaultPlaylist on disk")

        // Album-mode queues must not load personal defaultPlaylist after resetSession()
        var albumDetailsView = findChild(app, "albumDetailsView")
        verify(albumDetailsView !== null, "albumDetailsView should exist")
        var albumQueue = findChild(albumDetailsView, "playlistQueueView")
        verify(albumQueue !== null && albumQueue.isAlbumMode === true, "albumQueue should exist in album mode")
        albumQueue.resetSession()
        albumQueue.loadPlaylist()
        compare(albumQueue.playlistModel.count, 0, "Album-mode queue must not load defaultPlaylist after resetSession()")

        // Re-seed in-memory state without overwriting defaultPlaylist on disk and perform full logout
        musicQueue._isLoadingPlaylist = true
        try {
            musicQueue.playlistModel.append({ title: "Q1", album: "A", artist: "R", mediaUrl: "https://sec:32400/track?X-Plex-Token=secret-queue-tok", duration: 1000, isSelected: false, ratingKey: "q1" })
        } finally {
            musicQueue._isLoadingPlaylist = false
        }
        musicQueue.currentlyPlayingMediaUrl = "https://sec:32400/track?X-Plex-Token=secret-queue-tok"
        musicQueue._pendingPlaylistMutationIds["999"] = true
        musicQueue._hasLoadedPlaylist = true
        musicView._pathToExpand = ["123", "456"]
        var treeListView = findChild(musicView, "musicTreeView")
        verify(treeListView !== null && treeListView.model !== null, "musicTreeView model should exist")
        treeListView.model.append({ nodeId: "n1", title: "Root", depth: 0, nodeType: "folder", expanded: false, mediaUrl: "", duration: 0, album: "", artist: "" })

        app.controller.clearActiveSession(true)

        compare(app.appSettings.defaultPlaylist, "[]", "Logout must clear persisted defaultPlaylist tokenized URLs")
        compare(app.appSettings.enabledLibraries.indexOf("secret-lib-tok"), -1, "Logout must strip serverToken from enabledLibraries")
        var cleanedLibs = JSON.parse(app.appSettings.enabledLibraries)
        compare(cleanedLibs["sec_1"].serverToken, undefined, "enabledLibraries entry must not retain serverToken")
        compare(app.currentCollectionId, "", "Logout must clear currentCollectionId")
        compare(app.currentCollectionServerUrl, "", "Logout must clear currentCollectionServerUrl")
        compare(app.currentCollectionServerToken, "", "Logout must clear currentCollectionServerToken")
        compare(musicQueue.playlistModel.count, 0, "Logout must clear music queue model")
        compare(Object.keys(musicQueue._pendingPlaylistMutationIds).length, 0, "Logout must clear pending playlist mutation IDs")
        compare(musicQueue.currentlyPlayingMediaUrl, "", "Logout must clear currentlyPlayingMediaUrl")
        compare(musicQueue._hasLoadedPlaylist, false, "Logout must reset _hasLoadedPlaylist")
        compare(treeListView.model.count, 0, "Logout must clear music treeModel")
        compare(musicView._pathToExpand.length, 0, "Logout must clear pending _pathToExpand")
    }

    function test_playlist_queue_shortcuts_scoped_against_overlays_and_album_mode() {
        var musicView = findChild(app, "musicBrowserView")
        var settingsWindow = findChild(app, "settingsWindow")
        var albumDetailsView = findChild(app, "albumDetailsView")
        verify(musicView !== null && settingsWindow !== null && albumDetailsView !== null)
        var musicQueue = findChild(musicView, "playlistQueueView")
        var albumQueue = findChild(albumDetailsView, "playlistQueueView")
        verify(musicQueue !== null && albumQueue !== null)

        app.currentTab = 7
        musicView.libraryTab = 0
        tryCompare(musicQueue, "visible", true, 5000, "Music queue should be visible on Music tab")
        compare(musicQueue.shortcutsActive, true, "Queue shortcuts should be active with no overlay open")

        settingsWindow.visible = true
        compare(musicQueue.shortcutsActive, false, "Queue shortcuts must disable while SettingsWindow is open")
        settingsWindow.visible = false
        compare(musicQueue.shortcutsActive, true, "Queue shortcuts should re-enable after SettingsWindow closes")

        musicQueue.saveQueueDialog.open()
        tryCompare(musicQueue.saveQueueDialog, "opened", true, 2000, "saveQueueDialog should open")
        compare(musicQueue.shortcutsActive, false, "Queue shortcuts must disable while saveQueueDialog is open")
        musicQueue.saveQueueDialog.close()
        tryCompare(musicQueue.saveQueueDialog, "opened", false, 2000, "saveQueueDialog should close")
        compare(musicQueue.shortcutsActive, true, "Queue shortcuts should re-enable after saveQueueDialog closes")

        verify(albumQueue.isAlbumMode === true, "Album details queue must be in read-only album mode")
        albumQueue.playlistModel.append({ title: "T1", album: "A", artist: "R", mediaUrl: "", duration: 1000, isSelected: true, ratingKey: "t1" })
        albumQueue.playlistModel.append({ title: "T2", album: "A", artist: "R", mediaUrl: "", duration: 1000, isSelected: false, ratingKey: "t2" })
        albumQueue.deleteSelectedItems()
        compare(albumQueue.playlistModel.count, 2, "deleteSelectedItems must be a no-op in read-only album mode")
    }

    function test_account_switch_clears_previous_session_and_tokens() {
        var settingsWindow = findChild(app, "settingsWindow")
        var musicView = findChild(app, "musicBrowserView")
        verify(settingsWindow !== null && musicView !== null)
        var musicQueue = findChild(musicView, "playlistQueueView")
        verify(musicQueue !== null)

        var tokenField = findChild(settingsWindow, "tokenField")
        var saveSettingsButton = findChild(settingsWindow, "saveSettingsButton")
        verify(tokenField !== null && saveSettingsButton !== null)

        // Seed Account A persisted and in-memory session state
        app.appSettings.token = "account-a-tok"
        app.appSettings.serverUrl = "https://account-a.example:32400"
        app.appSettings.localServerUrl = "http://192.168.1.50:32400"
        app.appSettings.remoteServerUrl = "https://account-a.example:32400"
        app.appSettings.serverList = JSON.stringify([{ name: "AccountAServer", enabled: true, connections: [] }])
        app.appSettings.enabledLibraries = JSON.stringify({
            "sec_a": { id: "1", type: "movie", title: "A", serverName: "AccountAServer", serverUrl: "https://account-a.example:32400", serverToken: "account-a-lib-tok" }
        })
        app.appSettings.defaultPlaylist = JSON.stringify([
            { title: "A1", album: "A", artist: "R", mediaUrl: "https://account-a.example:32400/track?X-Plex-Token=account-a-q-tok", duration: 1000, ratingKey: "a1" }
        ])
        musicQueue._isLoadingPlaylist = true
        try {
            musicQueue.playlistModel.clear()
            musicQueue.playlistModel.append({ title: "A1", album: "A", artist: "R", mediaUrl: "https://account-a.example:32400/track?X-Plex-Token=account-a-q-tok", duration: 1000, isSelected: false, ratingKey: "a1" })
        } finally {
            musicQueue._isLoadingPlaylist = false
        }

        settingsWindow.visible = true
        tryCompare(settingsWindow, "visible", true, 2000)
        tokenField.text = "account-b-tok"
        saveSettingsButton.clicked()
        tryCompare(settingsWindow, "visible", false, 2000, "Settings window should close after saving new token")

        compare(app.appSettings.token, "account-b-tok", "New non-empty token must be saved")
        compare(app.appSettings.serverList, "[]", "Account switch must clear previous account serverList")
        compare(app.appSettings.serverUrl, "", "Account switch must clear previous account serverUrl")
        compare(app.appSettings.localServerUrl, "", "Account switch must clear previous account localServerUrl")
        compare(app.appSettings.remoteServerUrl, "", "Account switch must clear previous account remoteServerUrl")
        compare(app.appSettings.defaultPlaylist, "[]", "Account switch must scrub previous account defaultPlaylist")
        compare(app.appSettings.enabledLibraries.indexOf("account-a-lib-tok"), -1, "Account switch must strip previous account serverToken from enabledLibraries")
        compare(musicQueue.playlistModel.count, 0, "Account switch must clear musicQueue playlistModel")

        // OAuth account switch (plexAuth.tokenReceived) must run the same session scrubbing
        var plexAuth = findChild(settingsWindow, "plexAuth")
        verify(plexAuth !== null, "plexAuth should exist")
        app.appSettings.serverUrl = "https://account-b.example:32400"
        app.appSettings.localServerUrl = "http://192.168.1.51:32400"
        app.appSettings.remoteServerUrl = "https://account-b.example:32400"
        app.appSettings.serverList = JSON.stringify([{ name: "AccountBServer", enabled: true, connections: [] }])
        app.appSettings.enabledLibraries = JSON.stringify({
            "sec_b": { id: "2", type: "movie", title: "B", serverName: "AccountBServer", serverUrl: "https://account-b.example:32400", serverToken: "account-b-lib-tok" }
        })
        app.appSettings.defaultPlaylist = JSON.stringify([
            { title: "B1", album: "B", artist: "R", mediaUrl: "https://account-b.example:32400/track?X-Plex-Token=account-b-q-tok", duration: 1000, ratingKey: "b1" }
        ])
        musicQueue._isLoadingPlaylist = true
        try {
            musicQueue.playlistModel.append({ title: "B1", album: "B", artist: "R", mediaUrl: "https://account-b.example:32400/track?X-Plex-Token=account-b-q-tok", duration: 1000, isSelected: false, ratingKey: "b1" })
        } finally {
            musicQueue._isLoadingPlaylist = false
        }

        plexAuth.tokenReceived("  account-c-oauth-tok  ")
        compare(app.appSettings.token, "account-c-oauth-tok", "OAuth switch must trim and save new token")
        compare(tokenField.text, "account-c-oauth-tok", "OAuth switch must update tokenField")
        compare(app.appSettings.serverList, "[]", "OAuth switch must clear previous account serverList")
        compare(app.appSettings.serverUrl, "", "OAuth switch must clear previous account serverUrl")
        compare(app.appSettings.localServerUrl, "", "OAuth switch must clear previous account localServerUrl")
        compare(app.appSettings.remoteServerUrl, "", "OAuth switch must clear previous account remoteServerUrl")
        compare(app.appSettings.defaultPlaylist, "[]", "OAuth switch must scrub previous account defaultPlaylist")
        compare(app.appSettings.enabledLibraries.indexOf("account-b-lib-tok"), -1, "OAuth switch must strip previous account serverToken from enabledLibraries")
        compare(musicQueue.playlistModel.count, 0, "OAuth switch must clear musicQueue playlistModel")
    }

    function test_logout_scrubs_match_dialog_and_player_and_surfaces_fetch_errors() {
        var matchDialog = findChild(app, "matchMovieDialog")
        var playerView = findChild(app, "playerView")
        var toast = findChild(app, "actionErrorToast")
        var musicView = findChild(app, "musicBrowserView")
        verify(matchDialog !== null && playerView !== null && toast !== null && musicView !== null)

        // 1. Seed matchMovieDialog and playerView, then verify clearActiveSession(true) scrubs both without emitting playbackStopped
        var stoppedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "playbackStopped" }', this)
        var mutErrSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "mutationError" }', this)
        stoppedSpy.target = playerView
        mutErrSpy.target = app.controller
        try {
            matchDialog.openForMovie("https://127.0.0.1:32400", "secret-match-tok", "102", "Title", "2024", "https://127.0.0.1:32400/thumb")
            tryCompare(matchDialog, "opened", true, 2000)

            playerView.currentMediaUrl = "https://127.0.0.1:32400/library/parts/1/file.mkv?X-Plex-Token=secret-player-tok"
            playerView.currentServerUrl = "https://127.0.0.1:32400"
            playerView.currentServerToken = "secret-player-tok"
            playerView.currentRatingKey = "102"
            playerView.currentDuration = 60000
            playerView.visible = true

            app.controller.clearActiveSession(true)

            compare(matchDialog.opened, false, "Logout must close matchMovieDialog")
            compare(matchDialog.serverUrl, "", "Logout must clear matchMovieDialog.serverUrl")
            compare(matchDialog.serverToken, "", "Logout must clear matchMovieDialog.serverToken")
            compare(matchDialog.ratingKey, "", "Logout must clear matchMovieDialog.ratingKey")
            compare(matchDialog.results.length, 0, "Logout must clear matchMovieDialog.results")

            compare(playerView.visible, false, "Logout must hide playerView")
            compare(playerView.currentMediaUrl, "", "Logout must clear playerView.currentMediaUrl")
            compare(playerView.currentServerUrl, "", "Logout must clear playerView.currentServerUrl")
            compare(playerView.currentServerToken, "", "Logout must clear playerView.currentServerToken")
            compare(playerView.currentRatingKey, "", "Logout must clear playerView.currentRatingKey")
            compare(stoppedSpy.count, 0, "Logout resetSession must not emit playbackStopped")

            // 2. MatchMovieDialog surfaces HTTP 500 error details
            matchDialog.openForMovie("https://127.0.0.1:32400", "mocktoken", "fail_500", "", "", "")
            tryVerify(function() { return !matchDialog.isSearching && matchDialog.errorMessage.indexOf("500") !== -1 }, 5000, "MatchMovieDialog must surface HTTP 500 error")
            matchDialog.close()
            compare(matchDialog.serverToken, "", "Closing matchMovieDialog must scrub serverToken")

            // 3. PlexDetailsHelper.fetchMetadataList emits mutationError on HTTP 500
            mutErrSpy.clear()
            app.appSettings.serverUrl = "https://127.0.0.1:32400"
            app.appSettings.token = "mocktoken"
            var fakeDetailsRoot = {
                serverUrl: "https://127.0.0.1:32400",
                appSettings: app.appSettings,
                controller: {
                    apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                    connectionManager: app.controller.connectionManager,
                    mutationError: function(msg) { app.controller.mutationError(msg) }
                }
            }
            PlexDetailsHelper.fetchMetadataList(fakeDetailsRoot, "/tests/http_500", "Tracks", function() {}, null)
            tryVerify(function() { return mutErrSpy.count >= 1 && app.actionErrorToastMessage.indexOf("Failed to load Tracks") !== -1 && app.actionErrorToastMessage.indexOf("500") !== -1 }, 5000, "fetchMetadataList must surface HTTP 500 via mutationError")

            // 4. GlobalController.performSearch emits mutationError on failed target
            mutErrSpy.clear()
            app.appSettings.serverList = JSON.stringify([
                { name: "DeadSrv", enabled: true, owned: true, accessToken: "tok", connections: [{ protocol: "http", address: "127.0.0.1", port: 1, local: true }] }
            ])
            app.appSettings.enabledLibraries = JSON.stringify({
                "DeadSrv_1": { id: "1", type: "movie", title: "M", serverName: "DeadSrv", serverUrl: "http://127.0.0.1:1", serverToken: "tok" }
            })
            app.controller.activeServersList = [
                { serverName: "DeadSrv", serverUrl: "http://127.0.0.1:1", serverToken: "tok" }
            ]
            app.controller.performSearch("matrix")
            tryVerify(function() {
                for (var i = 0; i < mutErrSpy.count; i++) {
                    if (mutErrSpy.signalArguments[i][0].indexOf("Search failed:") === 0) return true
                }
                return false
            }, 5000, "performSearch must emit mutationError when all targets fail")

            // 5. PlaylistQueueView surfaces load error via mutationError
            var musicQueue = findChild(musicView, "playlistQueueView")
            verify(musicQueue !== null)
            mutErrSpy.clear()
            app.controller.currentServerUrl = "http://127.0.0.1:1"
            app.controller.currentServerToken = "tok"
            musicQueue.loadPlexPlaylists()
            tryVerify(function() {
                for (var i = 0; i < mutErrSpy.count; i++) {
                    if (mutErrSpy.signalArguments[i][0].indexOf("Failed to load playlists:") === 0) return true
                }
                return false
            }, 5000, "PlaylistQueueView.loadPlexPlaylists must surface fetch error via mutationError")

            // 6. MusicBrowserView.loadFolder surfaces HTTP error via mutationError
            mutErrSpy.clear()
            app.controller.currentServerUrl = "http://127.0.0.1:1"
            app.controller.currentServerToken = "tok"
            app.controller.currentLibraryId = "1"
            musicView.loadFolder("1", "", 0, -1, "")
            tryVerify(function() {
                for (var i = 0; i < mutErrSpy.count; i++) {
                    if (mutErrSpy.signalArguments[i][0].indexOf("Failed to load music folder:") === 0) return true
                }
                return false
            }, 5000, "MusicBrowserView.loadFolder must surface fetch error via mutationError")
        } finally {
            stoppedSpy.destroy()
            mutErrSpy.destroy()
        }
    }

    function test_music_details_views_and_rate_item_surface_errors_and_guard_session_gen() {
        var capturedCallbacks = []
        var mutationErrors = []
        var fakeRoot = {
            serverUrl: "https://127.0.0.1:32400",
            appSettings: {
                serverUrl: "https://127.0.0.1:32400",
                token: "mocktoken",
                albumLayoutMode: 0
            },
            controller: {
                sessionGen: 1,
                apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                connectionManager: {
                    activeUrl: "https://127.0.0.1:32400",
                    token: "mocktoken",
                    requestJson: function(method, url, token, cb) {
                        capturedCallbacks.push({ method: method, url: url, token: token, cb: cb })
                    }
                },
                mutationError: function(msg) { mutationErrors.push(msg) }
            }
        }

        var playlistView = Qt.createQmlObject('import "../src"; PlaylistDetailsView { visible: false }', this)
        var albumView = Qt.createQmlObject('import "../src"; AlbumDetailsView { visible: false }', this)
        var artistView = Qt.createQmlObject('import "../src"; ArtistDetailsView { visible: false }', this)
        var mutErrSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "mutationError" }', this)
        mutErrSpy.target = app.controller
        try {
            playlistView.rootApp = fakeRoot
            albumView.rootApp = fakeRoot
            artistView.rootApp = fakeRoot

            var playlistJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "42", type: "playlist", title: "My Playlist" }] } })
            var albumJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "42", type: "album", title: "My Album", parentTitle: "My Artist" }] } })
            var artistJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "42", type: "artist", title: "My Artist" }] } })

            // 1. HTTP 500 surfaces mutationError and clears models in all 3 music details views
            capturedCallbacks = []
            mutationErrors = []
            playlistView.rawJson = playlistJson
            albumView.rawJson = albumJson
            artistView.rawJson = artistJson
            compare(capturedCallbacks.length, 4, "Playlist (1) + Album (1) + Artist (2) should issue 4 GET requests")
            for (var i = 0; i < capturedCallbacks.length; i++) {
                capturedCallbacks[i].cb("", 500, "HTTP 500")
            }
            verify(mutationErrors.indexOf("Failed to load playlist tracks: HTTP 500") !== -1, "PlaylistDetailsView must surface HTTP 500")
            verify(mutationErrors.indexOf("Failed to load album tracks: HTTP 500") !== -1, "AlbumDetailsView must surface HTTP 500")
            verify(mutationErrors.indexOf("Failed to load albums: HTTP 500") !== -1, "ArtistDetailsView must surface albums HTTP 500")
            verify(mutationErrors.indexOf("Failed to load similar artists: HTTP 500") !== -1, "ArtistDetailsView must surface similar artists HTTP 500")
            compare(playlistView.tracksData.length, 0)
            compare(albumView.tracksData.length, 0)
            compare(artistView.albumsData.length, 0)
            compare(artistView.similarArtistsData.length, 0)

            // 2. Cross-session race on identical numeric ratingKey "42" must drop stale 200 payload and stale 500 error
            capturedCallbacks = []
            mutationErrors = []
            playlistView.tracksData = null
            albumView.tracksData = null
            artistView.albumsData = null
            artistView.similarArtistsData = null
            playlistView.fetchTracks()
            albumView.fetchTracks()
            artistView.fetchAlbums()
            artistView.fetchSimilarArtists()
            compare(capturedCallbacks.length, 4)

            fakeRoot.controller.sessionGen++
            var stalePayload = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "stale1", title: "Stale Item", type: "track" }] } })
            capturedCallbacks[0].cb(stalePayload, 200, "")
            capturedCallbacks[1].cb("", 500, "HTTP 500")
            capturedCallbacks[2].cb(stalePayload, 200, "")
            capturedCallbacks[3].cb("", 500, "HTTP 500")
            compare(playlistView.tracksData, null, "Stale session playlist response must be discarded")
            compare(albumView.tracksData, null, "Stale session album error must be discarded")
            compare(artistView.albumsData, null, "Stale session artist albums response must be discarded")
            compare(artistView.similarArtistsData, null, "Stale session similar artists error must be discarded")
            compare(mutationErrors.length, 0, "Stale session failures must not emit mutationError")

            // 3. PlexDetailsHelper.rateItem emits mutationError on live HTTP 500 and drops stale session failures
            var staleRateCallbacks = []
            var staleRateErrors = []
            var staleRateRoot = {
                serverUrl: "https://127.0.0.1:32400",
                appSettings: app.appSettings,
                controller: {
                    sessionGen: 10,
                    apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                    connectionManager: {
                        activeUrl: "https://127.0.0.1:32400",
                        token: "mocktoken",
                        requestJson: function(method, url, token, cb) { staleRateCallbacks.push(cb) }
                    },
                    mutationError: function(msg) { staleRateErrors.push(msg) }
                }
            }
            PlexDetailsHelper.rateItem(staleRateRoot, "42", 8, "ArtistDetailsView")
            staleRateRoot.controller.sessionGen++
            staleRateCallbacks[0]("", 500, "HTTP 500")
            compare(staleRateErrors.length, 0, "Stale rateItem failure after sessionGen change must not emit mutationError")

            mutErrSpy.clear()
            var liveRateRoot = {
                serverUrl: "https://127.0.0.1:32400",
                appSettings: app.appSettings,
                controller: {
                    sessionGen: app.controller.sessionGen,
                    apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                    connectionManager: app.controller.connectionManager,
                    mutationError: function(msg) { app.controller.mutationError(msg) }
                }
            }
            PlexDetailsHelper.rateItem(liveRateRoot, "fail_500", 8, "AlbumDetailsView")
            tryVerify(function() {
                for (var j = 0; j < mutErrSpy.count; j++) {
                    var m = mutErrSpy.signalArguments[j][0]
                    if (m.indexOf("Failed to save rating") !== -1 && m.indexOf("500") !== -1) return true
                }
                return false
            }, 5000, "rateItem must surface HTTP 500 via mutationError")
        } finally {
            mutErrSpy.destroy()
            playlistView.destroy()
            albumView.destroy()
            artistView.destroy()
        }
    }

    function test_unsaved_preview_isolated_from_libraries_tab_and_fetch_endpoint_errors_surfaced() {
        var settingsWindow = findChild(app, "settingsWindow")
        var plexAuth = findChild(settingsWindow, "plexAuth")
        verify(settingsWindow !== null && plexAuth !== null)
        var mutErrSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "mutationError" }', this)
        mutErrSpy.target = app.controller
        try {
            // Part A: Unsaved preview refresh must NOT leak Account B servers/tokens into Manage Libraries tab
            app.appSettings.token = "acct-a-tok"
            app.appSettings.serverList = JSON.stringify([
                {
                    name: "AcctAServer",
                    enabled: true,
                    owned: true,
                    accessToken: "acct-a-srv-tok",
                    connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
                }
            ])
            settingsWindow.openTab(0, "", "")
            compare(settingsWindow.librariesTabCol.localServersList.length, 1)
            compare(settingsWindow.librariesTabCol.localServersList[0].name, "AcctAServer")
            compare(settingsWindow.librariesTabCol.localServersList[0].accessToken, "acct-a-srv-tok")

            settingsWindow.requestServers("acct-b-preview-tok", true, false)
            plexAuth.serversReceived([
                {
                    name: "AcctBServer",
                    product: "Plex Media Server",
                    accessToken: "acct-b-secret-tok",
                    owned: true,
                    sourceTitle: "",
                    connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
                }
            ])
            compare(settingsWindow.localServersList[0].name, "AcctBServer", "Tab 0 preview still shows Account B servers")
            compare(settingsWindow.librariesTabCol.localServersList.length, 1, "Tab 1 must stay pinned to saved servers during preview")
            compare(settingsWindow.librariesTabCol.localServersList[0].name, "AcctAServer", "Tab 1 must never expose preview server")
            compare(settingsWindow.librariesTabCol.localServersList[0].accessToken, "acct-a-srv-tok", "Tab 1 must never expose preview accessToken")

            // Consecutive preview refresh (Account C) must keep Tab 1 pinned to Account A
            settingsWindow.requestServers("acct-c-preview-tok", true, false)
            plexAuth.serversReceived([
                {
                    name: "AcctCServer",
                    product: "Plex Media Server",
                    accessToken: "acct-c-secret-tok",
                    owned: true,
                    sourceTitle: "",
                    connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
                }
            ])
            compare(settingsWindow.librariesTabCol.localServersList[0].name, "AcctAServer", "Consecutive previews must stay isolated from Tab 1")

            // Re-opening Settings clears preview flag and restores saved server list
            settingsWindow.openTab(0, "", "")
            compare(settingsWindow.localServersList[0].name, "AcctAServer")
            settingsWindow.closeSettings()

            // Part B: fetchEndpoint HTTP 500 & 302 surface via mutationError; statusCode 0 & immediate dup suppressed
            mutErrSpy.clear()
            app.controller.libraryAllModel.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/http_500")
            tryVerify(function() {
                return mutErrSpy.count >= 1
                    && mutErrSpy.signalArguments[0][0].indexOf("Failed to load library data:") === 0
                    && mutErrSpy.signalArguments[0][0].indexOf("HTTP 500") !== -1
                    && app.actionErrorToastMessage.indexOf("HTTP 500") !== -1
            }, 5000, "fetchEndpoint HTTP 500 must surface via mutationError and toast")

            var countAfter500 = mutErrSpy.count
            var firstErrDetail = mutErrSpy.signalArguments[0][0].replace(/^Failed to load library data:\s*(HTTP 500:\s*)?/, "")
            app.controller.handleModelRequestFailed("fetchEndpoint", 500, firstErrDetail)
            compare(mutErrSpy.count, countAfter500, "Duplicate fetchEndpoint HTTP 500 within 3s must be deduplicated")

            app.controller.handleModelRequestFailed("fetchEndpoint", 0, "Connection refused")
            compare(mutErrSpy.count, countAfter500, "Transport connectivity error (statusCode 0) must be deferred to ServerOfflineOverlay")

            app.controller.allLibrariesModel.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/redirect_302")
            tryVerify(function() {
                for (var i = countAfter500; i < mutErrSpy.count; i++) {
                    if (mutErrSpy.signalArguments[i][0].indexOf("HTTP 302") !== -1) return true
                }
                return false
            }, 5000, "allLibrariesModel fetchEndpoint HTTP 302 must surface via mutationError")
        } finally {
            mutErrSpy.destroy()
            settingsWindow.closeSettings()
        }
    }

    function test_preview_exit_paths_never_transiently_expose_preview_tokens() {
        var settingsWindow = findChild(app, "settingsWindow")
        var plexAuth = findChild(settingsWindow, "plexAuth")
        verify(settingsWindow !== null && plexAuth !== null)
        var origToken = app.appSettings.token
        var origServerList = app.appSettings.serverList
        var sawPreviewLeak = false
        var leakedToken = ""
        function recordTab1List() {
            var list = settingsWindow.librariesTabCol.localServersList || []
            for (var i = 0; i < list.length; i++) {
                var tok = list[i] ? (list[i].accessToken || "") : ""
                var name = list[i] ? (list[i].name || "") : ""
                if (tok === "acct-b-secret-tok" || name === "AcctBServer") {
                    sawPreviewLeak = true
                    leakedToken = name + ":" + tok
                }
            }
        }
        settingsWindow.librariesTabCol.onLocalServersListChanged.connect(recordTab1List)
        try {
            app.appSettings.token = "acct-a-tok"
            var savedAcctAList = JSON.stringify([
                { name: "AcctAServer", enabled: true, owned: true, accessToken: "acct-a-srv-tok", connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }] }
            ])
            app.appSettings.serverList = savedAcctAList
            settingsWindow.openTab(0, "", "")

            // Enter preview and exit via openTab(1)
            settingsWindow.requestServers("acct-b-preview-tok", true, false)
            plexAuth.serversReceived([{ name: "AcctBServer", product: "Plex Media Server", accessToken: "acct-b-secret-tok", owned: true, sourceTitle: "", connections: [] }])
            compare(app.appSettings.serverList, savedAcctAList, "Preview must not modify persisted serverList")
            settingsWindow.openTab(1, "", "")
            compare(settingsWindow.localServersList[0].name, "AcctAServer")

            // Enter preview and exit via saving unchanged token
            settingsWindow.requestServers("acct-b-preview-tok", true, false)
            plexAuth.serversReceived([{ name: "AcctBServer", product: "Plex Media Server", accessToken: "acct-b-secret-tok", owned: true, sourceTitle: "", connections: [] }])
            settingsWindow.applyAccountToken("acct-a-tok")
            compare(settingsWindow.localServersList[0].name, "AcctAServer", "Saving unchanged token must exit preview")

            // Enter preview and exit via non-preview onServersReceived
            settingsWindow.requestServers("acct-b-preview-tok", true, false)
            plexAuth.serversReceived([{ name: "AcctBServer", product: "Plex Media Server", accessToken: "acct-b-secret-tok", owned: true, sourceTitle: "", connections: [] }])
            settingsWindow.requestServers("acct-a-tok", false, false)
            plexAuth.serversReceived([{ name: "AcctAServer", product: "Plex Media Server", accessToken: "acct-a-srv-tok", owned: true, sourceTitle: "", connections: [] }])
            compare(settingsWindow.localServersList[0].name, "AcctAServer")

            // Enter preview and exit via applyAccountToken switch
            settingsWindow.requestServers("acct-b-preview-tok", true, false)
            plexAuth.serversReceived([{ name: "AcctBServer", product: "Plex Media Server", accessToken: "acct-b-secret-tok", owned: true, sourceTitle: "", connections: [] }])
            settingsWindow.applyAccountToken("acct-d-new-tok")
            compare(settingsWindow.localServersList.length, 0)

            compare(sawPreviewLeak, false, "Tab 1 must NEVER transiently observe preview server/token on enter or exit, saw: " + leakedToken)
        } finally {
            settingsWindow.librariesTabCol.onLocalServersListChanged.disconnect(recordTab1List)
            app.appSettings.token = origToken
            app.appSettings.serverList = origServerList
            settingsWindow.closeSettings()
        }
    }

    function test_secondary_plex_models_surface_http_500_errors() {
        var reported = []
        var fakeSet = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://127.0.0.1:32400"; property string token: "fail_500_token"; property string enabledLibraries: "{}" }', this)
        var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentServerUrl: "https://127.0.0.1:32400"; property string currentServerToken: "fail_500_token"; property string currentLibraryId: "1"; property string currentLibraryType: "movie"; property var connectionManager: null; property var libraryAllModel: null; property var libraryCollectionsModel: null; property var onFail: null; function handleModelRequestFailed(op, status, err) { if (onFail) onFail(op, status, err) } }', this)
        fakeCtrl.onFail = function(op, status, err) { reported.push({ op: op, status: status, err: err }) }

        var tabComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsLibrariesTab.qml")
        compare(tabComp.status, Component.Ready, "SettingsLibrariesTab must load")
        var libTab = tabComp.createObject(Window.contentItem, {
            width: 800,
            height: 600,
            visible: true,
            appSettings: fakeSet,
            localServersList: [{
                name: "ErrSrv",
                enabled: true,
                owned: true,
                accessToken: "fail_500_token",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
            }]
        })
        var colDlg = Qt.createQmlObject('import "../src"; AddToCollectionDialog {}', Window.contentItem)
        var vfc = Qt.createQmlObject('import "../src"; ValueFilterChip { filterType: "genre"; isAdded: true }', Window.contentItem)
        var afc = Qt.createQmlObject('import "../src"; AdvancedFilterChip { currentField: "genre" }', Window.contentItem)
        try {
            // 1. SettingsLibrariesTab shows inline error on HTTP 500 and clears it when token succeeds
            var srvList = findChild(libTab, "serverLibrariesList")
            verify(srvList !== null)
            srvList.forceLayout()
            var errText = null
            var del = null
            tryVerify(function() {
                del = srvList.itemAtIndex(0)
                errText = del ? findChild(del, "serverLibrariesErrorText") : findChild(libTab, "serverLibrariesErrorText")
                return errText !== null && errText.visible && errText.text.indexOf("500") !== -1
            }, 5000, "SettingsLibrariesTab must display inline HTTP 500 error (del=" + del + " fetchError=" + (del ? del.fetchError : "n/a") + " errText=" + errText + " vis=" + (errText ? errText.visible : "n/a") + " text=" + (errText ? errText.text : "n/a") + ")")
            libTab.localServersList = [{
                name: "ErrSrv",
                enabled: true,
                owned: true,
                accessToken: "mocktoken",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
            }]
            srvList.forceLayout()
            tryVerify(function() {
                del = srvList.itemAtIndex(0)
                errText = del ? findChild(del, "serverLibrariesErrorText") : findChild(libTab, "serverLibrariesErrorText")
                return errText !== null && !errText.visible
            }, 5000, "SettingsLibrariesTab must clear inline error on successful reload")

            // 2. AddToCollectionDialog surfaces HTTP 500 inline and forwards to handleModelRequestFailed
            reported = []
            colDlg.appSet = fakeSet
            colDlg.appCtrl = fakeCtrl
            colDlg.open()
            var colErr = findChild(colDlg, "collectionsLoadErrorText")
            verify(colErr !== null)
            tryVerify(function() {
                return colErr.visible && colErr.text.indexOf("500") !== -1 && reported.length >= 1 && reported[0].status === 500
            }, 5000, "AddToCollectionDialog must surface HTTP 500 inline and forward to controller")
            colDlg.close()

            // 3. ValueFilterChip surfaces HTTP 500 inline and forwards to handleModelRequestFailed
            reported = []
            vfc.appSet = fakeSet
            vfc.appCtrl = fakeCtrl
            var vfcClick = findChild(vfc, "chipClickArea")
            verify(vfcClick !== null)
            vfcClick.clicked(null)
            var vfcErr = findChild(vfc, "filterOptionsErrorText")
            verify(vfcErr !== null)
            tryVerify(function() {
                return vfcErr.visible && vfcErr.text.indexOf("500") !== -1 && reported.length >= 1 && reported[0].status === 500
            }, 5000, "ValueFilterChip must surface HTTP 500 inline and forward to controller")

            // 4. AdvancedFilterChip surfaces HTTP 500 inline and forwards to handleModelRequestFailed
            reported = []
            afc.appSet = fakeSet
            afc.appCtrl = fakeCtrl
            var afcClick = findChild(afc, "advValueClickArea")
            verify(afcClick !== null)
            afcClick.clicked(null)
            var afcErr = findChild(afc, "advFilterOptionsErrorText")
            verify(afcErr !== null)
            tryVerify(function() {
                return afcErr.visible && afcErr.text.indexOf("500") !== -1 && reported.length >= 1 && reported[0].status === 500
            }, 5000, "AdvancedFilterChip must surface HTTP 500 inline and forward to controller")

            // 5. GlobalController surfaces TLS/SSL fetchEndpoint error even when statusCode === 0
            var tlsSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "mutationError" }', this)
            tlsSpy.target = app.controller
            try {
                app.controller.handleModelRequestFailed("fetchEndpoint", 0, "SSL handshake failed")
                verify(tlsSpy.count === 1 && tlsSpy.signalArguments[0][0].indexOf("SSL handshake failed") !== -1, "TLS error with statusCode 0 must surface via mutationError")
            } finally {
                tlsSpy.destroy()
            }
        } finally {
            libTab.destroy()
            colDlg.destroy()
            vfc.destroy()
            afc.destroy()
            fakeCtrl.destroy()
            fakeSet.destroy()
        }
    }

    function test_revoked_or_removed_server_scrubs_enabled_libraries_token_and_startup_ignores_stale_lib_token() {
        var settingsWindow = findChild(app, "settingsWindow")
        var plexAuth = findChild(settingsWindow, "plexAuth")
        verify(settingsWindow !== null && plexAuth !== null)
        var origToken = app.appSettings.token
        var origServerList = app.appSettings.serverList
        var origEnabledLibs = app.appSettings.enabledLibraries
        var tabComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsLibrariesTab.qml")
        compare(tabComp.status, Component.Ready)
        var fakeLibSet = Qt.createQmlObject('import QtQuick; QtObject { property string token: "mocktoken"; property string enabledLibraries: "{}" }', this)
        var libTab = tabComp.createObject(Window.contentItem, {
            width: 800,
            height: 600,
            visible: true,
            appSettings: fakeLibSet,
            localServersList: [{
                name: "CleanSrv",
                enabled: true,
                owned: true,
                accessToken: "srv-secret-tok",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
            }]
        })
        try {
            // Case A: startupLogic ignores stale enabledLibraries.serverToken on revoked shared server
            app.appSettings.token = "acct-tok"
            app.appSettings.serverList = JSON.stringify([
                { name: "SharedRevoked", enabled: true, owned: false, sourceTitle: "Bob", accessToken: "", connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }] }
            ])
            app.appSettings.enabledLibraries = JSON.stringify({
                "SharedRevoked_1": { id: "1", type: "movie", title: "Bob Movies", serverName: "SharedRevoked", serverUrl: "https://127.0.0.1:32400", serverToken: "revoked-stale-tok" }
            })
            app.controller.startupLogic()
            compare(app.controller.homeLibrariesList.length, 1)
            compare(app.controller.homeLibrariesList[0].serverToken, "", "startupLogic must never fall back to stale enabledLibraries.serverToken")
            compare(app.controller.activeServersList[0].serverToken, "", "activeServersList must never reuse stale enabledLibraries.serverToken")

            // Case B1: serversReceived with empty accessToken strips stale serverToken
            plexAuth.serversReceived([{ name: "SharedRevoked", product: "Plex Media Server", accessToken: "", owned: false, sourceTitle: "Bob", connections: [] }])
            var afterRevoke = JSON.parse(app.appSettings.enabledLibraries)
            compare(afterRevoke["SharedRevoked_1"].serverToken, undefined, "Empty server accessToken must strip stale enabledLibraries.serverToken")

            // Case B2: server disappearing from account strips stale serverToken
            app.appSettings.enabledLibraries = JSON.stringify({
                "RemovedSrv_1": { id: "1", type: "movie", title: "Old Movies", serverName: "RemovedSrv", serverUrl: "https://127.0.0.1:32400", serverToken: "stale-removed-tok" }
            })
            plexAuth.serversReceived([{ name: "OtherSrv", product: "Plex Media Server", accessToken: "other-tok", owned: true, sourceTitle: "", connections: [] }])
            var afterRemove = JSON.parse(app.appSettings.enabledLibraries)
            compare(afterRemove["RemovedSrv_1"].serverToken, undefined, "Removed server must strip stale enabledLibraries.serverToken")

            // Case B3: servers.length === 0 strips stale serverToken
            app.appSettings.enabledLibraries = JSON.stringify({
                "RemovedSrv_1": { id: "1", type: "movie", title: "Old Movies", serverName: "RemovedSrv", serverUrl: "https://127.0.0.1:32400", serverToken: "stale-empty-tok" }
            })
            plexAuth.serversReceived([])
            var afterEmpty = JSON.parse(app.appSettings.enabledLibraries)
            compare(afterEmpty["RemovedSrv_1"].serverToken, undefined, "Empty server list must strip stale enabledLibraries.serverToken")

            // Case C: SettingsLibrariesTab save never writes serverToken into enabledLibraries
            var srvList = findChild(libTab, "serverLibrariesList")
            verify(srvList !== null)
            srvList.forceLayout()
            var cb = null
            tryVerify(function() {
                cb = findChild(libTab, "libraryCheckbox")
                return cb !== null && cb.enabled
            }, 5000, "Library checkbox should load from mock server")
            cb.toggle()
            cb.toggled()
            var saveBtn = findChild(libTab, "saveLibrariesButton")
            verify(saveBtn !== null)
            saveBtn.clicked()
            var savedLibs = JSON.parse(fakeLibSet.enabledLibraries)
            var savedKeys = Object.keys(savedLibs)
            verify(savedKeys.length >= 1, "Saving checked library must persist an entry")
            compare(savedLibs[savedKeys[0]].serverToken, undefined, "SettingsLibrariesTab must not persist serverToken into enabledLibraries")
            compare(savedLibs[savedKeys[0]].serverName, "CleanSrv")
            verify(savedLibs[savedKeys[0]].id !== undefined && savedLibs[savedKeys[0]].serverUrl !== "")
        } finally {
            libTab.destroy()
            fakeLibSet.destroy()
            app.appSettings.token = origToken
            app.appSettings.serverList = origServerList
            app.appSettings.enabledLibraries = origEnabledLibs
        }
    }

    function test_default_playlist_refresh_never_leaks_account_token_to_shared_primary_server() {
        var settingsWindow = findChild(app, "settingsWindow")
        var plexAuth = findChild(settingsWindow, "plexAuth")
        verify(settingsWindow !== null && plexAuth !== null)
        var origToken = app.appSettings.token
        var origServerUrl = app.appSettings.serverUrl
        var origServerList = app.appSettings.serverList
        var origDefaultPlaylist = app.appSettings.defaultPlaylist
        try {
            app.appSettings.token = "primary-account-secret"
            app.appSettings.serverUrl = "https://127.0.0.1:32400"
            app.appSettings.defaultPlaylist = JSON.stringify([
                {
                    title: "Shared Track",
                    album: "A",
                    artist: "R",
                    mediaUrl: "https://127.0.0.1:32400/library/parts/1/file.mp3?X-Plex-Token=old-shared-tok",
                    duration: 60000,
                    ratingKey: "1"
                }
            ])

            plexAuth.serversReceived([
                {
                    name: "SharedPrimary",
                    product: "Plex Media Server",
                    accessToken: "",
                    owned: false,
                    sourceTitle: "Friend",
                    connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
                }
            ])

            compare(app.appSettings.defaultPlaylist.indexOf("primary-account-secret"), -1, "serversReceived must never leak account token into defaultPlaylist for unowned primary server")
            compare(JSON.parse(app.appSettings.defaultPlaylist)[0].mediaUrl, "https://127.0.0.1:32400/library/parts/1/file.mp3?X-Plex-Token=old-shared-tok")

            var sharedListJson = JSON.stringify([
                {
                    name: "SharedPrimary",
                    enabled: true,
                    owned: false,
                    sourceTitle: "Friend",
                    accessToken: "",
                    connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
                }
            ])
            compare(
                PlexUrlHelper.refreshMediaUrlToken(
                    "https://127.0.0.1:32400/library/parts/1/file.mp3?X-Plex-Token=old-shared-tok",
                    sharedListJson,
                    "https://127.0.0.1:32400",
                    "primary-account-secret",
                    null
                ),
                "https://127.0.0.1:32400/library/parts/1/file.mp3?X-Plex-Token=old-shared-tok",
                "refreshMediaUrlToken must fail closed on matched unowned server with empty accessToken"
            )

            var ownedListJson = JSON.stringify([
                {
                    name: "OwnedPrimary",
                    enabled: true,
                    owned: true,
                    accessToken: "",
                    connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
                }
            ])
            compare(
                PlexUrlHelper.refreshMediaUrlToken(
                    "https://127.0.0.1:32400/library/parts/1/file.mp3?X-Plex-Token=old-owned-tok",
                    ownedListJson,
                    "https://127.0.0.1:32400",
                    "primary-account-secret",
                    null
                ),
                "https://127.0.0.1:32400/library/parts/1/file.mp3?X-Plex-Token=primary-account-secret",
                "refreshMediaUrlToken should refresh matched owned server via fallbackToken"
            )
        } finally {
            app.appSettings.token = origToken
            app.appSettings.serverUrl = origServerUrl
            app.appSettings.serverList = origServerList
            app.appSettings.defaultPlaylist = origDefaultPlaylist
        }
    }

    function test_plex_model_sanitizes_invalid_utf8_json_and_still_rejects_corrupt_json() {
        var model = app.controller.libraryAllModel
        verify(model !== null, "libraryAllModel should exist")
        var loadedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "endpointLoaded" }', this)
        var failedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "requestFailed" }', this)
        loadedSpy.target = model
        failedSpy.target = model
        try {
            model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/invalid_utf8_json")
            tryVerify(function() {
                return loadedSpy.count >= 1
            }, 5000, "endpointLoaded should fire for /tests/invalid_utf8_json")
            compare(loadedSpy.signalArguments[0][0], true, "endpointLoaded should report isLatest=true")
            compare(failedSpy.count, 0, "Invalid UTF-8 bytes in valid JSON should be sanitized without emitting requestFailed")
            compare(model.rowCount(), 1, "Sanitized response should populate 1 movie item")
            compare(model.get(0).ratingKey, "901")
            compare(model.get(0).title, "Caf\uFFFD Movie")
            compare(model.get(0).mediaUrl, "https://127.0.0.1:32400/library/parts/901/file.mkv?X-Plex-Token=mocktoken")

            loadedSpy.clear()
            failedSpy.clear()
            model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/invalid_utf8_corrupt_json")
            tryVerify(function() {
                return failedSpy.count >= 1
            }, 5000, "Structurally corrupt JSON with invalid UTF-8 must still emit requestFailed")
            compare(failedSpy.signalArguments[0][0], "fetchEndpoint")
            compare(failedSpy.signalArguments[0][1], 200)
        } finally {
            loadedSpy.destroy()
            failedSpy.destroy()
        }
    }

    function test_plex_model_reset_session_aborts_inflight_fetch() {
        var model = app.controller.libraryAllModel
        verify(model !== null, "libraryAllModel should exist")
        var loadedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "endpointLoaded" }', this)
        var failedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "requestFailed" }', this)
        loadedSpy.target = model
        failedSpy.target = model
        try {
            model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/slow_json")
            model.resetSession()
            model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/library/sections/1/all")
            tryVerify(function() {
                return loadedSpy.count >= 1
            }, 5000, "Subsequent fetch after resetSession should still load cleanly")
            // Allow /tests/slow_json (350ms) time to finish if it had not been aborted.
            wait(500)
            compare(loadedSpy.count, 1, "Aborted slow fetch must not emit a second endpointLoaded after resetSession")
            compare(loadedSpy.signalArguments[0][0], true, "Only the post-reset fetch should emit endpointLoaded(true)")
            compare(failedSpy.count, 0, "Aborted slow fetch must not emit requestFailed after resetSession")
        } finally {
            loadedSpy.destroy()
            failedSpy.destroy()
        }
    }
}
