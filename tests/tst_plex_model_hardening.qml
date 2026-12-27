import QtQuick
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "PlexModelHardeningTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            isTestMode: true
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
        verify(model !== null, "libraryAllModel should exist")
        model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/library/sections/1/all")
        compare(model.currentServerUrl, "https://127.0.0.1:32400")
        compare(model.currentServerToken, "mocktoken")

        model.putEndpoint("https://other.invalid:32400", "other-token", "/noop")
        model.postEndpoint("https://other.invalid:32400", "other-token", "/noop")
        model.deleteEndpoint("https://other.invalid:32400", "other-token", "/noop")
        model.addToCollection("https://other.invalid:32400", "other-token", "900", "100")
        model.createSmartCollection("https://other.invalid:32400", "other-token", "Temp", "1", "1", "type=1")
        model.updateSmartCollection("https://other.invalid:32400", "other-token", "900", "1", "type=1")

        compare(model.currentServerUrl, "https://127.0.0.1:32400", "Fire-and-forget mutations must not overwrite model currentServerUrl")
        compare(model.currentServerToken, "mocktoken", "Fire-and-forget mutations must not overwrite model currentServerToken")

        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "smartCollectionUpdated" }', this)
        spy.target = model
        try {
            model.updateSmartCollection("https://127.0.0.1:32400", "mocktoken", "900", "1", "type=1")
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

    function test_dead_deploy_hdr_script_removed() {
        compare(typeof app.controller.deployHdrScript, "undefined", "Dead deployHdrScript helper should be removed")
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
            app.controller.detailsModel.postEndpoint(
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
}
