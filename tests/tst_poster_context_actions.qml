import QtQuick
import QtCore
import QtQuick.Controls
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "PosterContextActionsTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    ListModel {
        id: posterTypesModel
    }

    function populatePosterTypesModel() {
        posterTypesModel.clear()
        var base = {
            guid: "", year: 0, thumbUrl: "", mediaUrl: "", viewOffset: 0, duration: 0,
            isWatched: false, smart: false, parentTitle: "", grandparentTitle: "",
            parentIndex: 0, index: 0, childCount: 0, leafCount: 0, viewedLeafCount: 0,
            serverUrl: "https://127.0.0.1:32400", serverToken: "mocktoken", content: ""
        }
        var items = [
            { ratingKey: "m1",  type: "movie",      title: "Matched Unwatched Movie", guid: "plex://movie/m1",            year: 2024, duration: 60000 },
            { ratingKey: "m2",  type: "movie",      title: "Unmatched Watched Movie", guid: "tv.plex.agents.none://m2",   year: 2025, duration: 60000, isWatched: true },
            { ratingKey: "ep1", type: "episode",    title: "Pilot",                   guid: "plex://episode/ep1",         year: 2023, duration: 30000, parentTitle: "Season 1", grandparentTitle: "Severance", parentIndex: 1, index: 1 },
            { ratingKey: "sh1", type: "show",       title: "Watched Show",            guid: "plex://show/sh1",            year: 2022, isWatched: true, childCount: 1, leafCount: 10, viewedLeafCount: 10 },
            { ratingKey: "se1", type: "season",     title: "Season 1",                guid: "plex://season/se1",          year: 2022, parentTitle: "Severance", index: 1, leafCount: 9, viewedLeafCount: 3 },
            { ratingKey: "c1",  type: "collection", title: "Sci-Fi" },
            { ratingKey: "al1", type: "album",      title: "Discovery",               year: 2001, parentTitle: "Daft Punk" },
            { ratingKey: "pl1", type: "playlist",   title: "Road Trip",               duration: 1800000, leafCount: 12 }
        ]
        for (var i = 0; i < items.length; i++) {
            var entry = Object.assign({}, base, items[i])
            posterTypesModel.append(entry)
        }
    }

    function initTestCase() {
        populatePosterTypesModel()
    }

    property var app
    property bool usesMockServer: false

    function resetMockState(postPath, queryPath, checkFn, label) {
        if (!app || !app.controller || !app.controller.apiClient || !app.controller.connectionManager) {
            return
        }
        var resetConfirmed = false
        var checkInFlight = false
        var nonZeroChecks = 0
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", postPath)
        tryVerify(function() {
            if (resetConfirmed) return true
            if (!checkInFlight) {
                checkInFlight = true
                app.controller.connectionManager.fetchJson("https://127.0.0.1:32400" + queryPath, "mocktoken", function(resp) {
                    checkInFlight = false
                    if (!resp) return
                    try {
                        var s = JSON.parse(resp)
                        if (checkFn(s)) {
                            resetConfirmed = true
                        } else {
                            nonZeroChecks++
                            if (nonZeroChecks === 5) {
                                app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", postPath)
                            }
                        }
                    } catch (e) {
                        console.warn(label + " parse error:", e)
                    }
                })
            }
            return resetConfirmed
        }, 5000, label)
    }

    function clickMenuItem(menu, item) {
        tryVerify(function() {
            return menu.opened && item.visible && item.width > 0 && item.height > 0
        }, 2000, "Menu and item should be opened and sized before clicking (opened=" + menu.opened + ", vis=" + item.visible + ", w=" + item.width + ", h=" + item.height + ")")
        waitForRendering(item)
        mouseClick(item, item.width / 2, item.height / 2)
        tryVerify(function() { return !menu.opened }, 2000, "Clicking menu item should close menu")
    }

    function findPosterByKey(grid, ratingKey) {
        if (!grid || !grid.model) return null
        for (var i = 0; i < grid.model.rowCount(); i++) {
            var data = grid.model.get(i)
            if (data && data.ratingKey === ratingKey) {
                return grid.itemAtIndex(i)
            }
        }
        return null
    }

    function init() {
        usesMockServer = false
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
    }

    function cleanup() {
        var pollTimer = app ? findChild(app, "unmatchThumbPollTimer") : null
        if (pollTimer) pollTimer.stopPolling()
        var dialog = app ? findChild(app, "matchMovieDialog") : null
        if (dialog && dialog.opened) dialog.close()
        if (usesMockServer && app && app.controller && app.controller.connectionManager) {
            resetMockState("/tests/reset_watched", "/tests/watched_state", function(s) { return s.watchedOverrideCount === 0 }, "Reset watched state")
            resetMockState("/tests/reset_unmatched", "/tests/unmatch_state", function(s) { return s.unmatchedCount === 0 && s.matchedOverrideCount === 0 }, "Reset unmatched state")
        }
    }

    function test_poster_menu_visibility_and_labels_by_type_and_state() {
        var collectionView = findChild(app, "collectionMoviesView")
        var grid = findChild(collectionView, "collectionMoviesGrid")
        verify(collectionView !== null && grid !== null)
        var origModel = collectionView.collectionMoviesModel
        collectionView.collectionMoviesModel = posterTypesModel
        try {
            app.currentTab = 2
            grid.forceLayout()
            waitForRendering(grid)

            var cases = [
                { idx: 0, watchedVis: true,  watchedText: "Mark Watched",   matchVis: true,  matchText: "Unmatch" },
                { idx: 1, watchedVis: true,  watchedText: "Mark Unwatched", matchVis: true,  matchText: "Match" },
                { idx: 2, watchedVis: true,  watchedText: "Mark Watched",   matchVis: false, matchText: "" },
                { idx: 3, watchedVis: true,  watchedText: "Mark Unwatched", matchVis: false, matchText: "" },
                { idx: 4, watchedVis: true,  watchedText: "Mark Watched",   matchVis: false, matchText: "" },
                { idx: 5, watchedVis: false, watchedText: "",               matchVis: false, matchText: "" },
                { idx: 6, watchedVis: false, watchedText: "",               matchVis: false, matchText: "" },
                { idx: 7, watchedVis: false, watchedText: "",               matchVis: false, matchText: "" }
            ]

            for (var i = 0; i < cases.length; i++) {
                var c = cases[i]
                var poster = grid.itemAtIndex(c.idx)
                verify(poster !== null, "Poster " + c.idx + " should exist")
                var menu = findChild(poster, "contextMenu")
                verify(menu !== null, "contextMenu should exist for poster " + c.idx)
                compare(menu.itemAt(0).objectName, "detailsMenuItem", "detailsMenuItem must remain at index 0")

                mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
                tryVerify(function() { return menu.opened }, 2000, "Right-click should open menu on poster " + c.idx)

                var watchedItem = findChild(menu, "toggleWatchedMenuItem")
                var matchItem = findChild(menu, "toggleMatchMenuItem")
                var separator = findChild(menu, "destructiveMenuSeparator")
                verify(watchedItem !== null, "toggleWatchedMenuItem must exist on poster " + c.idx)
                verify(matchItem !== null, "toggleMatchMenuItem must exist on poster " + c.idx)
                verify(separator !== null, "destructiveMenuSeparator must exist on poster " + c.idx)

                compare(watchedItem.visible, c.watchedVis, "watchedItem.visible mismatch for poster " + c.idx)
                compare(watchedItem.enabled, c.watchedVis, "watchedItem.enabled must match visibility when idle on poster " + c.idx)
                compare(matchItem.visible, c.matchVis, "matchItem.visible mismatch for poster " + c.idx)
                compare(matchItem.enabled, c.matchVis, "matchItem.enabled must match visibility when idle on poster " + c.idx)

                if (c.watchedVis) {
                    compare(watchedItem.text, c.watchedText, "watchedItem.text mismatch for poster " + c.idx)
                } else {
                    compare(watchedItem.height, 0, "Hidden watchedItem must collapse height to 0 on poster " + c.idx)
                }

                if (c.matchVis) {
                    compare(matchItem.text, c.matchText, "matchItem.text mismatch for poster " + c.idx)
                    var expectedMatchColor = c.matchText === "Unmatch" ? "#ff6b6b" : "#e5a00d"
                    compare(matchItem.contentItem.color.toString().toLowerCase(), expectedMatchColor, "Match/Unmatch tint mismatch on poster " + c.idx)
                    verify(separator.visible, "destructiveMenuSeparator must be visible when Unmatch/Match is visible on poster " + c.idx)
                } else {
                    compare(matchItem.height, 0, "Hidden matchItem must collapse height to 0 on poster " + c.idx)
                    if (c.idx !== 5) {
                        verify(!separator.visible, "destructiveMenuSeparator must be hidden when no destructive action is visible on poster " + c.idx)
                    }
                }

                if (c.idx === 5) {
                    var copyIdx = -1
                    var deleteIdx = -1
                    for (var mi = 0; mi < menu.count; mi++) {
                        var item = menu.itemAt(mi)
                        if (item && item.objectName === "copyTitleMenuItem") copyIdx = mi
                        if (item && item.objectName === "deleteCollectionMenuItem") deleteIdx = mi
                    }
                    verify(copyIdx !== -1 && deleteIdx !== -1 && copyIdx < deleteIdx, "copyTitleMenuItem must remain above deleteCollectionMenuItem")
                }

                menu.close()
                tryVerify(function() { return !menu.opened }, 2000)
            }
        } finally {
            collectionView.collectionMoviesModel = origModel
        }
    }

    function test_poster_pending_state_and_overlay() {
        var collectionView = findChild(app, "collectionMoviesView")
        var grid = findChild(collectionView, "collectionMoviesGrid")
        verify(collectionView !== null && grid !== null)
        var origModel = collectionView.collectionMoviesModel
        collectionView.collectionMoviesModel = posterTypesModel
        try {
            app.currentTab = 2
            grid.forceLayout()
            waitForRendering(grid)

            var m0 = grid.itemAtIndex(0)
            var m0Menu = findChild(m0, "contextMenu")
            var m0Watched = findChild(m0Menu, "toggleWatchedMenuItem")
            var m0Match = findChild(m0Menu, "toggleMatchMenuItem")
            var overlay = findChild(m0, "posterMutatingOverlay")
            verify(overlay !== null, "posterMutatingOverlay must exist")
            verify(!overlay.visible, "posterMutatingOverlay must be hidden when idle")

            app.posterMutationTracker.setMutationPending("https://127.0.0.1:32400", "m1", "watched")
            verify(overlay.visible, "posterMutatingOverlay must show during watched mutation")
            compare(m0Watched.text, "Updating...")
            verify(!m0Watched.enabled)
            compare(m0Match.text, "Unmatch")
            verify(!m0Match.enabled)

            app.posterMutationTracker.setMutationPending("https://127.0.0.1:32400", "m1", "unmatch")
            verify(overlay.visible, "posterMutatingOverlay must show during unmatch mutation")
            waitForRendering(overlay)
            var spinner = findChild(m0, "posterMutatingSpinner")
            var label = findChild(m0, "posterMutatingLabel")
            verify(spinner !== null && label !== null)
            verify(overlay.width >= 100, "posterMutatingOverlay must not collapse from circular binding loop (actual=" + overlay.width + ")")
            verify(label.x >= spinner.x + spinner.width, "mutatingLabel must sit cleanly to the right of spinner (label.x=" + label.x + ", spinnerRight=" + (spinner.x + spinner.width) + ")")
            compare(m0Watched.text, "Mark Watched")
            verify(!m0Watched.enabled)
            compare(m0Match.text, "Unmatching...")
            verify(!m0Match.enabled)

            app.posterMutationTracker.setMutationPending("https://127.0.0.1:32400", "m1", "match")
            verify(overlay.visible, "posterMutatingOverlay must show during match mutation")
            compare(m0Watched.text, "Mark Watched")
            verify(!m0Watched.enabled)
            compare(m0Match.text, "Matching...")
            verify(!m0Match.enabled)

            app.posterMutationTracker.setMutationPending("https://127.0.0.1:32400", "m1", "")
            verify(!overlay.visible, "posterMutatingOverlay must hide once mutation clears")
            mouseClick(m0, m0.width / 2, m0.height / 2, Qt.RightButton)
            tryVerify(function() { return m0Menu.opened }, 2000)
            verify(m0Watched.enabled && m0Match.enabled, "Menu items must re-enable once mutation clears")
            m0Menu.close()
            tryVerify(function() { return !m0Menu.opened }, 2000)
        } finally {
            collectionView.collectionMoviesModel = origModel
        }
    }

    function test_unmatched_guid_prefixes_and_search_results_forwarding() {
        verify(app.posterMutationTracker.isUnmatchedGuid("local://123"))
        verify(app.posterMutationTracker.isUnmatchedGuid("tv.plex.agents.none://123"))
        verify(app.posterMutationTracker.isUnmatchedGuid("com.plexapp.agents.none://123"))
        verify(!app.posterMutationTracker.isUnmatchedGuid("plex://movie/123"))

        var searchView = findChild(app, "searchResultsView")
        var searchGrid = findChild(searchView, "searchResultsGrid")
        verify(searchView !== null && searchGrid !== null)
        app.controller.searchResultsModel.clear()
        app.controller.searchResultsModel.append({
            title: "Unmatched Search Movie",
            type: "movie",
            year: 2025,
            ratingKey: "s1",
            thumbUrl: "",
            serverName: "secondary",
            serverUrl: "https://secondary.local:32400",
            serverToken: "sec-token-123",
            guid: "tv.plex.agents.none://s1",
            leafCount: 0,
            viewedLeafCount: 0,
            isWatched: false
        })
        searchView.updateFilteredModel()
        compare(searchGrid.model.count, 1)
        compare(searchGrid.model.get(0).guid, "tv.plex.agents.none://s1")
        compare(searchGrid.model.get(0).serverToken, "sec-token-123")
        app.controller.searchResultsModel.clear()
    }

    function test_concurrent_unmatch_match_polling_isolated_per_item() {
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        verify(pollTimer !== null)
        pollTimer.pollIntervalMs = 60000

        pollTimer.startPolling("https://127.0.0.1:32400", "mocktoken", "101", "unmatch", "")
        pollTimer.startPolling("https://127.0.0.1:32400", "mocktoken", "102", "match", "/library/metadata/102/thumb/old")

        compare(Object.keys(pollTimer.activePolls).length, 2, "Both concurrent polls must remain tracked")
        verify(pollTimer.observeDetailsMetadata("https://127.0.0.1:32400", {
            ratingKey: "101",
            thumb: "/library/metadata/101/thumb/new"
        }), "Completing 101 must resolve 101")
        compare(Object.keys(pollTimer.activePolls).length, 1, "102 must remain active after 101 completes")
        compare(pollTimer.pendingRatingKey, "102")
        verify(pollTimer.running, "Timer must stay running while 102 is still active")

        pollTimer.stopPolling()
        compare(Object.keys(pollTimer.activePolls).length, 0)
        verify(!pollTimer.running)
    }

    function test_pending_state_survives_model_clear_and_clears_on_latest_endpoint_load() {
        var tracker = findChild(app, "posterMutationTracker")
        var libraryView = findChild(app, "libraryView")
        verify(tracker !== null && libraryView !== null)
        app.currentTab = 1
        libraryView.libraryTab = 2

        // Synchronous clear() inside loadLibraryContent must NOT clear awaiting-refresh pending state
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "watched")
        tracker.markMutationAwaitingRefresh("https://127.0.0.1:32400", "m1")
        app.controller.libraryAllModel.clear()
        verify(tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Synchronous model.clear() must not clear awaiting-refresh pending state")

        // Stale endpointLoaded(false) must NOT clear pending state
        app.controller.libraryAllModel.endpointLoaded(false)
        verify(tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Stale endpointLoaded(false) must not clear pending state")

        // Latest endpointLoaded(true) clears pending state
        app.controller.libraryAllModel.endpointLoaded(true)
        verify(!tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Latest endpointLoaded(true) must clear pending state")

        // Re-mutating a key clears its stale awaiting marker so an earlier refresh cannot clear the new mutation
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "watched")
        tracker.markMutationAwaitingRefresh("https://127.0.0.1:32400", "m1")
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "unmatch")
        app.controller.libraryAllModel.endpointLoaded(true)
        compare(tracker.pendingMutationKind("https://127.0.0.1:32400", "m1"), "unmatch", "Stale refresh must not clear newly started mutation")
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "")
    }

    function test_pending_state_waits_for_all_home_rails_and_recommended_models() {
        var tracker = findChild(app, "posterMutationTracker")
        var libraryView = findChild(app, "libraryView")
        var homeView = findChild(app, "homeView")
        var libRepeater = findChild(homeView, "libraryRepeater")
        verify(tracker !== null && libraryView !== null && homeView !== null && libRepeater !== null)

        // Zero triggered rails clears immediately
        app.currentTab = 0
        app.controller.activeServersList = []
        app.controller.homeLibrariesList = []
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "watched")
        tracker.markMutationAwaitingRefresh("https://127.0.0.1:32400", "m1")
        verify(tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Precondition: m1 must be pending before zero-rail refresh")
        app.controller.homeContentRefreshRequested()
        verify(!tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Zero-rail Home refresh must clear immediately")

        // Two rails: first finishing + duplicate signal stay pending; second clears
        app.controller.homeLibrariesList = [
            { id: "r1", title: "Movies", type: "movie", serverName: "omv", serverUrl: "https://127.0.0.1:32400", serverToken: "mocktoken" },
            { id: "r2", title: "Shows",  type: "show",  serverName: "omv", serverUrl: "https://127.0.0.1:32400", serverToken: "mocktoken" }
        ]
        tryVerify(function() { return libRepeater.count === 2 && libRepeater.itemAt(0) !== null && libRepeater.itemAt(1) !== null }, 2000)
        var rail0 = libRepeater.itemAt(0)
        var rail1 = libRepeater.itemAt(1)
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "watched")
        tracker.markMutationAwaitingRefresh("https://127.0.0.1:32400", "m1")
        app.controller.homeContentRefreshRequested()
        rail0.railLoaded(true)
        verify(tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "First of two Home rails finishing must not clear pending state")
        rail0.railLoaded(true)
        verify(tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Duplicate completion from the same Home rail must not clear pending state")
        rail1.railLoaded(true)
        verify(!tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Pending state must clear once all triggered Home rails finish")

        // Library Recommended (libraryTab === 0) waits for BOTH recent and deck models
        app.currentTab = 1
        libraryView.libraryTab = 0
        tracker.setMutationPending("https://127.0.0.1:32400", "m1", "watched")
        tracker.markMutationAwaitingRefresh("https://127.0.0.1:32400", "m1")
        app.controller.libraryRecentModel.endpointLoaded(true)
        verify(tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Recent model alone must not clear Recommended pending state")
        app.controller.libraryDeckModel.endpointLoaded(true)
        verify(!tracker.isMutationPending("https://127.0.0.1:32400", "m1"), "Both recent and deck models completing must clear Recommended pending state")
    }

    function test_movie_details_inherits_in_flight_poster_mutation_state() {
        var tracker = findChild(app, "posterMutationTracker")
        var movieDetailsView = findChild(app, "movieDetailsView")
        var watchedBtn = findChild(movieDetailsView, "detailsWatchedButton")
        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(tracker !== null && movieDetailsView !== null && watchedBtn !== null && unmatchBtn !== null)
        movieDetailsView.rawJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "m1", type: "movie", title: "Mid Mutation", guid: "plex://movie/m1" }] } })
        app.currentTab = 3
        tracker.setMutationPending(app.resolveDetailsServerUrl(), "m1", "watched")
        verify(!watchedBtn.enabled && !unmatchBtn.enabled, "MovieDetailsView buttons must disable when opened mid-mutation")
        compare(watchedBtn.text, "Updating...")
        tracker.setMutationPending(app.resolveDetailsServerUrl(), "m1", "")
        verify(watchedBtn.enabled && unmatchBtn.enabled, "MovieDetailsView buttons must re-enable once mutation clears")

        // Off-tab failure and success callbacks must clear local MovieDetailsView flags without populating inline unmatchError
        var detailsUrl = app.resolveDetailsServerUrl()
        movieDetailsView.isUpdatingWatched = true
        movieDetailsView.isUnmatching = true
        movieDetailsView.isMatching = true
        movieDetailsView.unmatchError = ""
        app.currentTab = 0
        app.posterMutationTracker.handleWatchedMutation(detailsUrl, "mocktoken", "m1", true, false, "HTTP 500")
        app.posterMutationTracker.handleMetadataMutation(detailsUrl, "mocktoken", "m1", false, "HTTP 500", "unmatch", "")
        app.posterMutationTracker.handleMetadataMutation(detailsUrl, "mocktoken", "m1", true, "", "match", "")
        verify(!movieDetailsView.isUpdatingWatched && !movieDetailsView.isUnmatching && !movieDetailsView.isMatching,
               "Off-tab watched/unmatch/match callbacks must clear local MovieDetailsView mutation flags")
        compare(movieDetailsView.unmatchError, "", "Off-tab errors must route to toast instead of inline unmatchError")
        app.currentTab = 3
        verify(watchedBtn.enabled && unmatchBtn.enabled, "MovieDetailsView buttons must be enabled when returning after off-tab callbacks")
        tracker.setMutationPending(detailsUrl, "m1", "")
        var dismissBtn = findChild(app, "actionErrorToastDismiss")
        if (dismissBtn && dismissBtn.visible) {
            mouseClick(dismissBtn)
        }
    }

    function test_toast_overlay_stacking_and_dismiss() {
        var toastStack = findChild(app, "toastStack")
        var refreshToast = findChild(app, "refreshToast")
        var errorToast = findChild(app, "actionErrorToast")
        var copyToast = findChild(app, "copyToast")
        var dismissBtn = findChild(app, "actionErrorToastDismiss")
        var matchDialog = findChild(app, "matchMovieDialog")
        verify(toastStack !== null && refreshToast !== null && errorToast !== null && copyToast !== null && dismissBtn !== null && matchDialog !== null)
        compare(toastStack.parent, app.Overlay.overlay, "toastStack must live on Overlay.overlay above popups")
        compare(refreshToast.parent, app.Overlay.overlay, "refreshToast must share Overlay.overlay layer above modal scrims")
        compare(dismissBtn.focusPolicy, Qt.StrongFocus, "Dismiss button must be keyboard-focusable")
        verify(dismissBtn.width >= 24 && dismissBtn.height >= 24, "Dismiss button must meet 24x24 minimum target size")

        app.showActionErrorToast("Failed to unmatch: HTTP 500 Internal Server Error — Plex server did not respond in time")
        app.showCopyToast()
        tryVerify(function() { return copyToast.visible && errorToast.visible }, 2000, "Both toasts should be visible")
        verify(errorToast.width <= 620, "actionErrorToast must stay capped at 620px readable measure inside MatchMovieDialog")
        verify(!app.hasActivePopupOrOverlay(), "Toasts on Overlay.overlay must not block overlay/scroll checks")
        waitForRendering(copyToast.parent)
        var copyPos = copyToast.mapToItem(app.contentItem, 0, 0)
        var errPos = errorToast.mapToItem(app.contentItem, 0, 0)
        verify(copyPos.y + copyToast.height <= errPos.y || errPos.y + errorToast.height <= copyPos.y,
               "copyToast and actionErrorToast must stack without overlap")

        // When modal MatchMovieDialog opens (including shorter 600px window), toastStack docks top-center above dialog and refreshToast hides
        app.height = 600
        matchDialog.open()
        tryVerify(function() { return matchDialog.opened }, 2000)
        waitForRendering(toastStack)
        verify(!refreshToast.visible, "refreshToast must hide while MatchMovieDialog is open")
        verify(toastStack.y + errorToast.height <= matchDialog.y, "errorToast must clear MatchMovieDialog even on shorter windows")

        // Clicking dismiss button while modal is open immediately hides errorToast
        mouseClick(dismissBtn, dismissBtn.width / 2, dismissBtn.height / 2)
        tryVerify(function() { return !errorToast.visible }, 2000, "Dismiss button should hide actionErrorToast while modal is open")
        if (matchDialog.opened) matchDialog.close()
        tryVerify(function() { return !matchDialog.opened }, 2000)
        app.height = 720
    }

    function test_poster_right_click_mark_watched_then_unwatched_updates_menu_and_badge() {
        usesMockServer = true
        resetMockState("/tests/reset_watched", "/tests/watched_state", function(s) { return s.watchedOverrideCount === 0 }, "Initial reset watched")
        resetMockState("/tests/reset_unmatched", "/tests/unmatch_state", function(s) { return s.unmatchedCount === 0 && s.matchedOverrideCount === 0 }, "Initial reset unmatched")
        app.controller.startupLogic()
        tryVerify(function() { return app.controller.connectionManager.activeUrl !== ""; }, 5000, "Connection manager should resolve")

        app.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "omv_1", "mocktoken", "omv")
        app.currentTab = 1
        var libraryView = findChild(app, "libraryView")
        verify(libraryView !== null, "libraryView should exist")
        libraryView.libraryTab = 2
        var browserGrid = findChild(libraryView, "browserGrid")
        verify(browserGrid !== null, "browserGrid should exist")
        tryVerify(function() {
            browserGrid.forceLayout()
            return app.currentTab === 1 && findPosterByKey(browserGrid, "100") !== null
        }, 5000, "Library browser should load movie 100")

        // Right-click unwatched movie 100 -> Mark Watched
        var poster = findPosterByKey(browserGrid, "100")
        var menu = findChild(poster, "contextMenu")
        var watchedItem = findChild(menu, "toggleWatchedMenuItem")
        verify(menu !== null && watchedItem !== null)
        mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
        tryVerify(function() { return menu.opened }, 2000, "Right-click should open poster menu")
        compare(watchedItem.text, "Mark Watched")
        clickMenuItem(menu, watchedItem)

        tryVerify(function() {
            var p = findPosterByKey(browserGrid, "100")
            if (!p) return false
            var badge = findChild(p, "watchedCheckmark")
            return badge !== null && badge.visible
        }, 5000, "Movie 100 poster badge should update to watched")

        // Re-open via three-dots button -> must say Mark Unwatched
        poster = findPosterByKey(browserGrid, "100")
        menu = findChild(poster, "contextMenu")
        watchedItem = findChild(menu, "toggleWatchedMenuItem")
        var dots = findChild(poster, "threeDotsMouseArea")
        var dotsBtn = findChild(poster, "threeDotsButton")
        verify(dotsBtn !== null && dots !== null, "threeDotsButton and threeDotsMouseArea should exist")
        mouseMove(poster, poster.width / 2, poster.height / 2)
        tryVerify(function() { return dotsBtn.visible }, 2000, "Hovering poster should reveal threeDotsButton")
        mouseClick(dots, dots.width / 2, dots.height / 2)
        tryVerify(function() { return menu.opened }, 2000, "Three-dots click should open poster menu")
        compare(watchedItem.text, "Mark Unwatched")
        clickMenuItem(menu, watchedItem)

        tryVerify(function() {
            var p = findPosterByKey(browserGrid, "100")
            if (!p) return false
            var badge = findChild(p, "watchedCheckmark")
            return badge !== null && !badge.visible
        }, 5000, "Movie 100 poster badge should update back to unwatched")

        // Right-click again -> must say Mark Watched
        poster = findPosterByKey(browserGrid, "100")
        menu = findChild(poster, "contextMenu")
        watchedItem = findChild(menu, "toggleWatchedMenuItem")
        mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
        tryVerify(function() { return menu.opened }, 2000)
        compare(watchedItem.text, "Mark Watched")
        menu.close()

        // Confirm Details action works from LibraryBrowserView's direct delegate wiring
        var detailsItem = findChild(menu, "detailsMenuItem")
        mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
        clickMenuItem(menu, detailsItem)
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "100"
        }, 5000, "Details menu item should open movie 100 from LibraryBrowserView")
    }

    function test_poster_right_click_unmatch_then_match_updates_menu_title_and_poster() {
        usesMockServer = true
        resetMockState("/tests/reset_watched", "/tests/watched_state", function(s) { return s.watchedOverrideCount === 0 }, "Initial reset watched")
        resetMockState("/tests/reset_unmatched", "/tests/unmatch_state", function(s) { return s.unmatchedCount === 0 && s.matchedOverrideCount === 0 }, "Initial reset unmatched")
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        verify(pollTimer !== null)
        pollTimer.pollIntervalMs = 50
        app.controller.startupLogic()
        tryVerify(function() { return app.controller.connectionManager.activeUrl !== ""; }, 5000, "Connection manager should resolve")

        app.openCollection("302", "https://127.0.0.1:32400", "mocktoken")
        var collectionView = findChild(app, "collectionMoviesView")
        var grid = findChild(collectionView, "collectionMoviesGrid")
        tryVerify(function() {
            return app.currentTab === 2 && findPosterByKey(grid, "102") !== null
        }, 5000, "Collection 302 should load movie 102")

        // Right-click matched movie 102 -> Unmatch
        var poster = findPosterByKey(grid, "102")
        var menu = findChild(poster, "contextMenu")
        var matchItem = findChild(menu, "toggleMatchMenuItem")
        mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
        tryVerify(function() { return menu.opened }, 2000)
        compare(matchItem.text, "Unmatch")
        clickMenuItem(menu, matchItem)

        tryVerify(function() {
            var p = findPosterByKey(grid, "102")
            if (!p) return false
            var t = findChild(p, "posterTitle")
            var itemData = app.controller.collectionMoviesModel.get(0)
            return t !== null && t.text === "Unmatched File 102" &&
                   itemData && itemData.thumbUrl.indexOf("/library/metadata/102/thumb/1798262632") !== -1
        }, 5000, "Collection poster title and unmatched thumbUrl should update after unmatching")

        // Re-open -> must say Match
        poster = findPosterByKey(grid, "102")
        menu = findChild(poster, "contextMenu")
        matchItem = findChild(menu, "toggleMatchMenuItem")
        mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
        tryVerify(function() { return menu.opened }, 2000)
        compare(matchItem.text, "Match")
        clickMenuItem(menu, matchItem)

        var dialog = findChild(app, "matchMovieDialog")
        verify(dialog !== null)
        tryVerify(function() {
            var c0 = findChild(dialog.contentItem, "matchCandidate_0")
            return dialog.opened && dialog.ratingKey === "102" && c0 !== null
        }, 5000, "Match dialog should open for poster 102 with candidates")
        compare(dialog.initialThumb, "/library/metadata/102/thumb/1798262632", "Match dialog should forward initialThumb from poster")

        var candidate0 = findChild(dialog.contentItem, "matchCandidate_0")
        mouseClick(candidate0)
        tryVerify(function() { return !dialog.opened }, 5000, "Match dialog should close after choosing candidate")

        tryVerify(function() {
            var p = findPosterByKey(grid, "102")
            if (!p) return false
            var t = findChild(p, "posterTitle")
            var itemData = app.controller.collectionMoviesModel.get(0)
            return t !== null && t.text === "Vengeance" &&
                   itemData && itemData.thumbUrl.indexOf("/library/metadata/102/thumb/matched-poster-1") !== -1
        }, 5000, "Collection poster title and thumbUrl should update after matching")

        poster = findPosterByKey(grid, "102")
        menu = findChild(poster, "contextMenu")
        matchItem = findChild(menu, "toggleMatchMenuItem")
        mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
        tryVerify(function() { return menu.opened }, 2000)
        compare(matchItem.text, "Unmatch")
        menu.close()
    }

    function test_poster_menu_mutation_failure_shows_error_toast_and_re_enables_item() {
        usesMockServer = true
        app.controller.startupLogic()
        tryVerify(function() { return app.controller.connectionManager.activeUrl !== ""; }, 5000, "Connection manager should resolve")

        var failModel = Qt.createQmlObject('import QtQuick; ListModel { ListElement { ratingKey: "998"; type: "movie"; title: "Failing Movie"; guid: "plex://movie/998"; year: 2026; thumbUrl: ""; mediaUrl: ""; viewOffset: 0; duration: 60000; isWatched: false; smart: false; parentTitle: ""; grandparentTitle: ""; parentIndex: 0; index: 0; childCount: 0; leafCount: 0; viewedLeafCount: 0; serverUrl: "https://127.0.0.1:32400"; serverToken: "mocktoken"; content: "" } }', app)
        var collectionView = findChild(app, "collectionMoviesView")
        var grid = findChild(collectionView, "collectionMoviesGrid")
        var origModel = collectionView.collectionMoviesModel
        collectionView.collectionMoviesModel = failModel
        try {
            app.currentTab = 2
            grid.forceLayout()
            waitForRendering(grid)

            var poster = grid.itemAtIndex(0)
            var menu = findChild(poster, "contextMenu")
            var watchedItem = findChild(menu, "toggleWatchedMenuItem")
            var matchItem = findChild(menu, "toggleMatchMenuItem")
            var errorToast = findChild(app, "actionErrorToast")
            verify(errorToast !== null, "actionErrorToast should exist")

            // 1. Mark Watched failure (HTTP 500 for key 998)
            mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
            clickMenuItem(menu, watchedItem)
            tryVerify(function() {
                return errorToast.visible &&
                       app.actionErrorToastMessage.indexOf("Failed to mark watched") === 0 &&
                       !app.posterMutationTracker.isMutationPending("https://127.0.0.1:32400", "998")
            }, 5000, "Error toast should show watched failure and pending state clear on HTTP 500")
            verify(!app.hasActivePopupOrOverlay(), "actionErrorToast must not block overlay/scroll checks")
            mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
            tryVerify(function() { return menu.opened }, 2000)
            verify(watchedItem.enabled, "toggleWatchedMenuItem must re-enable after failure")

            // 2. Unmatch failure (HTTP 500 for key 998) — verify message updates, not stale toast
            clickMenuItem(menu, matchItem)
            tryVerify(function() {
                return errorToast.visible &&
                       app.actionErrorToastMessage.indexOf("Failed to unmatch") === 0 &&
                       !app.posterMutationTracker.isMutationPending("https://127.0.0.1:32400", "998")
            }, 5000, "Error toast should update to unmatch failure and pending state clear on HTTP 500")
            mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
            tryVerify(function() { return menu.opened }, 2000)
            verify(matchItem.enabled, "toggleMatchMenuItem must re-enable after failure")
            menu.close()
            tryVerify(function() { return !menu.opened }, 2000)

            // 3. Match failure (HTTP 500 for key 998) via matchMovieDialog
            var dialog = findChild(app, "matchMovieDialog")
            verify(dialog !== null)
            dialog.serverUrl = "https://127.0.0.1:32400"
            dialog.serverToken = "mocktoken"
            dialog.ratingKey = "998"
            dialog.initialThumb = ""
            dialog.matchSelected("plex://movie/fail-998", "Fail Movie", "2026")
            tryVerify(function() {
                return errorToast.visible &&
                       app.actionErrorToastMessage.indexOf("Failed to match") === 0 &&
                       !app.posterMutationTracker.isMutationPending("https://127.0.0.1:32400", "998")
            }, 5000, "Error toast should update to match failure and pending state clear on HTTP 500")
            mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
            tryVerify(function() { return menu.opened }, 2000)
            verify(matchItem.enabled, "toggleMatchMenuItem must re-enable after match failure")
            menu.close()
            tryVerify(function() { return !menu.opened }, 2000)
        } finally {
            collectionView.collectionMoviesModel = origModel
            failModel.destroy()
        }
    }
}
