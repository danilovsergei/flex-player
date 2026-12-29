import QtQuick
import QtCore
import QtQuick.Layouts
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "HomeRefreshAndSseTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    SignalSpy {
        id: refreshNeededSpy
        signalName: "libraryRefreshNeeded"
    }

    SignalSpy {
        id: cwRefreshSpy
        signalName: "continueWatchingRefreshRequested"
    }

    SignalSpy {
        id: homeRefreshSpy
        signalName: "homeContentRefreshRequested"
    }

    SignalSpy {
        id: notifSpy
        signalName: "notificationReceived"
    }

    SignalSpy {
        id: connectedSpy
        signalName: "connectedChanged"
    }

    property var app

    function setOnDeckMode(mode, expectedHasOverride, expectedCount) {
        var endpoint = mode === "reset" ? "/tests/reset_ondeck" : ("/tests/set_ondeck?mode=" + mode)
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", endpoint)

        var confirmed = false
        var checkInFlight = false
        var checks = 0
        tryVerify(function() {
            if (confirmed) return true
            if (!checkInFlight) {
                checkInFlight = true
                app.controller.connectionManager.fetchJson("https://127.0.0.1:32400/tests/ondeck_state", "mocktoken", function(resp) {
                    checkInFlight = false
                    if (!resp) return
                    try {
                        var s = JSON.parse(resp)
                        if (s.hasOverride === expectedHasOverride && s.overrideCount === expectedCount) {
                            confirmed = true
                        } else {
                            checks++
                            if (checks === 5) {
                                app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", endpoint)
                            }
                        }
                    } catch (e) {
                        console.warn("ondeck_state parse error:", e)
                    }
                })
            }
            return confirmed
        }, 5000, "Mock server onDeck mode '" + mode + "' should apply cleanly")
    }

    function pushSseEvent(queryString) {
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_event?" + queryString)
    }

    function waitForSseConnected() {
        var listener = findChild(app, "plexNotificationListener")
        verify(listener !== null, "plexNotificationListener should exist")
        tryVerify(function() { return listener.connected === true }, 5000, "SSE listener should connect")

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
        return listener
    }

    function init() {
        app = createTemporaryObject(appComponent, null)
        verify(app !== null)
        app.width = 1280
        app.height = 720

        app.appSettings.connectionVersion = 5
        app.appSettings.token = "mocktoken"
        app.appSettings.serverUrl = "https://127.0.0.1:32400"
        app.appSettings.serverList = JSON.stringify([{
            name: "omv",
            enabled: true,
            connections: [{ address: "127.0.0.1", port: 32400, local: true, protocol: "https", uri: "https://127.0.0.1:32400" }]
        }])
        app.appSettings.enabledLibraries = JSON.stringify({
            "omv_1": {
                id: "1",
                title: "Test Movies",
                type: "movie",
                serverName: "omv",
                serverUrl: "https://127.0.0.1:32400"
            }
        })

        var cm = findChild(app, "connectionManager")
        verify(cm !== null)
        cm.setIsTestMode(true)
        cm.setMockResponse("https://127.0.0.1:32400", true)

        setOnDeckMode("empty", true, 0)
        app.controller.startupLogic()
        tryVerify(function() {
            var homeView = findChild(app, "homeView")
            var cwRail = homeView ? findChild(homeView, "continueWatchingRail_omv") : null
            return cwRail !== null
        }, 5000, "ContinueWatchingRail should instantiate on Home")
        waitForRendering(app.contentItem)
    }

    function cleanup() {
        refreshNeededSpy.target = null
        refreshNeededSpy.clear()
        cwRefreshSpy.target = null
        cwRefreshSpy.clear()
        homeRefreshSpy.target = null
        homeRefreshSpy.clear()
        notifSpy.target = null
        notifSpy.clear()
        connectedSpy.target = null
        connectedSpy.clear()
        if (app && app.controller && app.controller.notificationListener) {
            app.controller.notificationListener.disconnectFromServer()
        }
        if (app && app.controller && app.controller.apiClient && app.controller.connectionManager) {
            setOnDeckMode("reset", false, -1)
        }
    }

    function getCwRail() {
        var homeView = findChild(app, "homeView")
        verify(homeView !== null, "homeView should exist")
        var cwRail = findChild(homeView, "continueWatchingRail_omv")
        verify(cwRail !== null, "continueWatchingRail_omv should exist")
        return cwRail
    }

    function test_refresh_button_and_f5_shows_externally_watched_movie_in_continue_watching() {
        var cwRail = getCwRail()
        var cwModel = findChild(cwRail, "delegateCwModel")
        var cwList = findChild(cwRail, "continueWatchingList")
        verify(cwModel !== null && cwList !== null)
        tryVerify(function() { return cwModel.rowCount() === 0 && !cwRail.visible }, 5000, "Continue Watching should start empty and hidden")

        // Another player watches half a movie
        setOnDeckMode("external_movie", true, 1)

        // Click toolbar Refresh button on Home
        var refreshBtn = findChild(findChild(app, "topToolbar"), "refreshButton")
        verify(refreshBtn !== null, "refreshButton should exist")
        mouseClick(refreshBtn)

        tryVerify(function() {
            return cwModel.rowCount() === 1 &&
                   cwModel.get(0).title === "External Player Movie" &&
                   cwModel.get(0).viewOffset === 3600000 &&
                   cwRail.visible &&
                   cwRail.height > 0 &&
                   cwList.count === 1
        }, 5000, "Refresh button should populate and reveal Home Continue Watching rail (0 -> 1)")

        // Clear onDeck and press F5 (Refresh shortcut) -> rail hides again (1 -> 0)
        setOnDeckMode("empty", true, 0)
        app.triggerShortcut("Refresh")

        tryVerify(function() {
            return cwModel.rowCount() === 0 && !cwRail.visible && !cwRail.hasItems && cwRail.Layout.preferredHeight === 0
        }, 5000, "F5 Refresh should clear and hide Continue Watching rail (1 -> 0)")
    }

    function test_reopening_home_from_another_tab_refreshes_continue_watching() {
        var cwRail = getCwRail()
        var cwModel = findChild(cwRail, "delegateCwModel")
        verify(cwModel !== null)
        tryVerify(function() { return cwModel.rowCount() === 0 && !cwRail.visible }, 5000, "Continue Watching should start empty")

        // Navigate away to Library tab
        app.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "omv_1", "mocktoken", "omv")
        app.currentTab = 1
        tryCompare(app, "currentTab", 1, 2000)

        // External player watches half a movie while user is on another tab
        setOnDeckMode("external_movie", true, 1)

        // Click Home tab in sidebar without pressing Refresh
        var homeBtn = findChild(findChild(app, "sidebarView"), "homeTabButton")
        verify(homeBtn !== null, "homeTabButton should exist")
        mouseClick(homeBtn)

        tryVerify(function() {
            return app.currentTab === 0 &&
                   cwModel.rowCount() === 1 &&
                   cwModel.get(0).title === "External Player Movie" &&
                   cwRail.visible &&
                   cwRail.height > 0
        }, 5000, "Re-opening Home via sidebar should automatically refresh Continue Watching")

        // Clicking Home while already on Home should also refresh and show toast feedback
        setOnDeckMode("empty", true, 0)
        compare(homeBtn.Accessible.name, "Home")
        verify(homeBtn.hoverEnabled, "homeTabButton should enable hover affordance")
        mouseClick(homeBtn)

        var toast = findChild(app, "refreshToast")
        verify(toast !== null, "refreshToast should exist")
        tryVerify(function() {
            return cwModel.rowCount() === 0 && !cwRail.visible && toast.yOffset > 0
        }, 5000, "Clicking Home while already on Home should refresh Continue Watching and show toast")
    }

    function test_plex_sse_playing_and_timeline_events_auto_refresh_continue_watching() {
        var listener = waitForSseConnected()
        listener.debounceMs = 50

        var cwRail = getCwRail()
        var cwModel = findChild(cwRail, "delegateCwModel")
        verify(cwModel !== null)
        tryVerify(function() { return cwModel.rowCount() === 0 && !cwRail.visible }, 5000, "Continue Watching should start empty")

        // External player updates progress and Plex emits SSE playing(paused)
        setOnDeckMode("external_movie", true, 1)
        pushSseEvent("event=playing&state=paused&ratingKey=777&viewOffset=3600000")

        tryVerify(function() {
            return cwModel.rowCount() === 1 &&
                   cwModel.get(0).title === "External Player Movie" &&
                   cwRail.visible &&
                   cwRail.height > 0
        }, 5000, "SSE playing(paused) event should auto-populate Home Continue Watching with no manual refresh")

        // External player finishes / removes item and Plex emits timeline(state=5)
        setOnDeckMode("empty", true, 0)
        pushSseEvent("event=timeline&itemID=777&sectionID=1&state=5")

        tryVerify(function() {
            return cwModel.rowCount() === 0 && !cwRail.visible
        }, 5000, "SSE timeline(state=5) event should auto-hide Home Continue Watching")

        // Library tab Continue Watching should also auto-populate on SSE playing(paused)
        app.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "omv_1", "mocktoken", "omv")
        app.currentTab = 1
        tryVerify(function() { return app.controller.libraryDeckModel.rowCount() === 0 }, 5000, "Library deck should start empty")

        setOnDeckMode("external_movie", true, 1)
        pushSseEvent("event=playing&state=paused&ratingKey=777&viewOffset=3600000")

        tryVerify(function() {
            return app.controller.libraryDeckModel.rowCount() === 1 &&
                   app.controller.libraryDeckModel.get(0).title === "External Player Movie"
        }, 5000, "SSE playing(paused) event should auto-populate Library Continue Watching")
    }

    function test_plex_sse_ignores_noisy_events_skips_during_playback_and_reconnects() {
        var listener = waitForSseConnected()
        listener.debounceMs = 50
        refreshNeededSpy.target = listener
        refreshNeededSpy.clear()

        var cwRail = getCwRail()
        var cwModel = findChild(cwRail, "delegateCwModel")
        verify(cwModel !== null)
        tryVerify(function() { return cwModel.rowCount() === 0 }, 5000, "Continue Watching should start empty")

        // Noisy event must not trigger refresh
        pushSseEvent("event=activity&message=scanning")
        wait(200)
        compare(refreshNeededSpy.count, 0, "Noisy activity SSE event must not emit libraryRefreshNeeded")

        // While Flex's own player is open, Home refresh is skipped
        setOnDeckMode("external_movie", true, 1)
        app.playerView.visible = true
        pushSseEvent("event=playing&state=paused&ratingKey=777&viewOffset=3600000")
        tryVerify(function() { return refreshNeededSpy.count >= 1 }, 5000, "SSE listener should still emit signal")
        wait(200)
        compare(cwModel.rowCount(), 0, "Home refresh must be skipped while Flex playerView is visible")
        app.playerView.visible = false

        // Disconnect and reconnect cleanly (and confirm mock server sees reconnected client)
        listener.disconnectFromServer()
        verify(!listener.connected, "Listener should report disconnected immediately after disconnectFromServer()")
        listener.connectToServer("https://127.0.0.1:32400", "mocktoken")
        waitForSseConnected()
    }

    function test_plex_sse_scopes_playing_to_cw_and_auto_reconnects() {
        var listener = waitForSseConnected()
        listener.debounceMs = 50
        listener.reconnectBaseDelayMs = 80
        refreshNeededSpy.target = listener
        refreshNeededSpy.clear()
        cwRefreshSpy.target = app.controller
        cwRefreshSpy.clear()
        homeRefreshSpy.target = app.controller
        homeRefreshSpy.clear()

        // SSE playing event on Home refreshes Continue Watching only (must not reset Recently Added rails)
        pushSseEvent("event=playing&state=paused&ratingKey=777&viewOffset=3600000")
        tryVerify(function() { return cwRefreshSpy.count === 1 }, 5000, "playing event should trigger continueWatchingRefreshRequested")
        wait(150)
        compare(homeRefreshSpy.count, 0, "playing event must not reset unrelated Recently Added rails on Home")

        // Server-side stream close triggers disconnect and automatic reconnect without manual connectToServer()
        connectedSpy.target = listener
        connectedSpy.clear()
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/close_sse_clients")
        tryVerify(function() { return connectedSpy.count >= 2 && listener.connected === true }, 5000, "Listener should disconnect and auto-reconnect after server-side close")
        waitForSseConnected()
    }

    function test_plex_sse_parser_throttling_precedence_and_frame_cap() {
        var listener = waitForSseConnected()
        listener.debounceMs = 120
        refreshNeededSpy.target = listener
        refreshNeededSpy.clear()
        notifSpy.target = listener
        notifSpy.clear()

        // Multi-line NotificationContainer with CRLF and missing event: header (type inferred from JSON)
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=multiline_container")
        tryVerify(function() { return refreshNeededSpy.count === 1 }, 5000, "Multi-line NotificationContainer should trigger playing refresh")
        compare(refreshNeededSpy.signalArguments[0][0], "playing")

        // Playing tick throttle: first fires, immediate repeat for same key is suppressed
        refreshNeededSpy.clear()
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=playing_tick")
        tryVerify(function() { return refreshNeededSpy.count === 1 }, 5000, "First playing tick should trigger refresh")
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=playing_tick")
        wait(250)
        compare(refreshNeededSpy.count, 1, "Repeated playing tick within 30s must be throttled")

        // Timeline filtering: non-library identifier and intermediate state=0 ignored
        refreshNeededSpy.clear()
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=timeline_other_id")
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=timeline_intermediate")
        wait(250)
        compare(refreshNeededSpy.count, 0, "Non-library or intermediate timeline events must be ignored")

        // Timeline state=9 followed by playing within debounce window preserves 'timeline' reason
        refreshNeededSpy.clear()
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=timeline_then_playing")
        tryVerify(function() { return refreshNeededSpy.count === 1 }, 5000, "Debounced batch should emit once")
        compare(refreshNeededSpy.signalArguments[0][0], "timeline")

        // Oversized newline-delimited data: lines (>1 MiB without blank line) are dropped without crashing/emitting
        notifSpy.clear()
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=oversized_data_lines")
        wait(300)
        compare(notifSpy.count, 0, "Oversized frame across newline-delimited data: lines must be dropped")
        verify(listener.connected, "Listener should remain connected after dropping oversized frame")
    }

    function test_plex_sse_library_timeline_preserves_all_model_and_skips_secondary_server() {
        var listener = waitForSseConnected()
        listener.debounceMs = 50

        app.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "omv_1", "mocktoken", "omv")
        app.currentTab = 1
        app.controller.libraryAllModel.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/library/sections/1/all?type=1&sort=addedAt:desc")
        tryVerify(function() { return app.controller.libraryAllModel.rowCount() > 0 }, 5000, "libraryAllModel should populate")
        var allCountBefore = app.controller.libraryAllModel.rowCount()

        // Primary library timeline refresh refetches recent model without clearing libraryAllModel
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/push_sse_scenario?name=timeline_missing_state")
        wait(250)
        compare(app.controller.libraryAllModel.rowCount(), allCountBefore, "SSE timeline refresh must not clear libraryAllModel")

        // Secondary server library on tab 1 must not be refetched by primary server SSE events
        app.controller.currentServerUrl = "https://secondary.example:32400"
        app.controller.libraryDeckModel.clear()
        setOnDeckMode("external_movie", true, 1)
        pushSseEvent("event=playing&state=paused&ratingKey=777&viewOffset=3600000")
        wait(250)
        compare(app.controller.libraryDeckModel.rowCount(), 0, "Primary SSE must not refetch a secondary-server library on tab 1")
    }
}
