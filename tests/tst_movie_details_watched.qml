import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "MovieDetailsWatchedTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    property var app

    function resetMockWatchedState() {
        if (!app || !app.controller || !app.controller.apiClient || !app.controller.connectionManager) {
            return
        }
        var resetConfirmed = false
        var checkInFlight = false
        var nonZeroChecks = 0
        app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/reset_watched")
        tryVerify(function() {
            if (resetConfirmed) return true
            if (!checkInFlight) {
                checkInFlight = true
                app.controller.connectionManager.fetchJson("https://127.0.0.1:32400/tests/watched_state", "mocktoken", function(resp) {
                    checkInFlight = false
                    if (!resp) return
                    try {
                        var s = JSON.parse(resp)
                        if (s.watchedOverrideCount === 0) {
                            resetConfirmed = true
                        } else {
                            nonZeroChecks++
                            if (nonZeroChecks === 5) {
                                app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/reset_watched")
                            }
                        }
                    } catch (e) {
                        console.warn("watched_state parse error:", e)
                    }
                })
            }
            return resetConfirmed
        }, 5000, "Mock server watched state should reset cleanly between tests")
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

        resetMockWatchedState()
        app.controller.startupLogic()
        tryVerify(function() { return app.controller.connectionManager.activeUrl !== ""; }, 5000, "Connection manager should resolve")
    }

    function cleanup() {
        resetMockWatchedState()
    }

    function findModelItemByKey(model, ratingKey) {
        if (!model) return null
        for (var i = 0; i < model.rowCount(); i++) {
            var item = model.get(i)
            if (item && item.ratingKey === ratingKey) return item
        }
        return null
    }

    function test_mark_watched_toggles_button_shows_checkmark_and_refreshes_parent_view() {
        app.openCollection("302", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 2 &&
                   app.controller.collectionMoviesModel.rowCount() > 0 &&
                   !app.controller.collectionMoviesModel.get(0).isWatched
        }, 5000, "Collection 302 should load unwatched movie 102")

        app.openDetails("102", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 &&
                   movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.ratingKey === "102"
        }, 5000, "Movie 102 details should load")

        var watchedBtn = findChild(movieDetailsView, "detailsWatchedButton")
        var checkmark = findChild(movieDetailsView, "detailsWatchedCheckmark")
        var checkmarkCanvas = findChild(movieDetailsView, "detailsWatchedCheckmarkCanvas")
        verify(watchedBtn !== null, "detailsWatchedButton should exist")
        verify(checkmark !== null, "detailsWatchedCheckmark should exist")
        verify(checkmarkCanvas !== null, "detailsWatchedCheckmarkCanvas should exist")
        compare(watchedBtn.text, "Mark Watched")
        verify(!checkmark.visible, "Watched checkmark should start hidden for unwatched movie")

        mouseClick(watchedBtn)

        tryVerify(function() {
            return watchedBtn.enabled &&
                   watchedBtn.text === "Mark Unwatched" &&
                   checkmark.visible
        }, 5000, "Button should switch to Mark Unwatched and show top-right checkmark after scrobble")

        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        verify(backBtn !== null)
        mouseClick(backBtn)

        tryVerify(function() {
            return app.currentTab === 2 &&
                   app.controller.collectionMoviesModel.rowCount() > 0 &&
                   app.controller.collectionMoviesModel.get(0).isWatched === true
        }, 5000, "Parent collection view should refresh movie 102 as watched")
    }

    function test_mark_unwatched_reverts_button_hides_checkmark_and_refreshes_parent_view() {
        var homeView = findChild(app, "homeView")
        verify(homeView !== null, "homeView should exist")
        var homeRail = null
        var homeModel = null
        tryVerify(function() {
            homeRail = findChild(homeView, "libraryRail_1")
            if (!homeRail) return false
            homeModel = findChild(homeRail, "delegateRecentModel")
            var item = findModelItemByKey(homeModel, "103")
            return item !== null && item.isWatched === true
        }, 5000, "Home library rail should load watched movie 103")

        app.openDetails("103", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 &&
                   movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.ratingKey === "103"
        }, 5000, "Movie 103 details should load")

        var watchedBtn = findChild(movieDetailsView, "detailsWatchedButton")
        var checkmark = findChild(movieDetailsView, "detailsWatchedCheckmark")
        verify(watchedBtn !== null && checkmark !== null)
        compare(watchedBtn.text, "Mark Unwatched")
        verify(checkmark.visible, "Watched checkmark should start visible for watched movie")

        mouseClick(watchedBtn)

        tryVerify(function() {
            return watchedBtn.enabled &&
                   watchedBtn.text === "Mark Watched" &&
                   !checkmark.visible
        }, 5000, "Button should revert to Mark Watched and hide checkmark after unscrobble")

        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        verify(backBtn !== null)
        mouseClick(backBtn)

        tryVerify(function() {
            if (app.currentTab !== 0) return false
            var item = findModelItemByKey(homeModel, "103")
            return item !== null && item.isWatched === false
        }, 5000, "Home library rail should refresh movie 103 as unwatched")
    }

    function test_watched_error_shows_inline_message_and_reenables_button() {
        app.openDetails("998", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 &&
                   movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.ratingKey === "998"
        }, 5000, "Movie 998 details should load")

        var watchedBtn = findChild(movieDetailsView, "detailsWatchedButton")
        var checkmark = findChild(movieDetailsView, "detailsWatchedCheckmark")
        var errText = findChild(movieDetailsView, "detailsUnmatchError")
        verify(watchedBtn !== null && checkmark !== null && errText !== null)
        compare(watchedBtn.text, "Mark Watched")
        verify(!checkmark.visible)

        mouseClick(watchedBtn)

        tryVerify(function() {
            return errText.visible && errText.text.indexOf("500") !== -1
        }, 5000, "Inline error should display HTTP 500 error on scrobble failure")
        verify(watchedBtn.enabled, "Watched button should be re-enabled after failure")
        compare(watchedBtn.text, "Mark Watched")
        verify(!checkmark.visible, "Checkmark should remain hidden after failed scrobble")
    }

    function test_watched_ignores_stale_callback_for_other_item_or_tab() {
        app.openDetails("101", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 &&
                   movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.ratingKey === "101"
        }, 5000, "Movie 101 details should load")

        // Leave Movie Details before a watched callback arrives: must not yank user back to tab 3
        app.currentTab = 0
        app.controller.apiClient.itemWatchedStateChanged("https://127.0.0.1:32400", "mocktoken", "101", true, true, "")
        // Negative guard: wait briefly to confirm stale watched success does not switch tabs.
        wait(100)
        compare(app.currentTab, 0, "Stale watched success after leaving details must not yank user back to tab 3")

        // Return to Movie Details and simulate error from another server with same ratingKey
        app.currentTab = 3
        var errText = findChild(movieDetailsView, "detailsUnmatchError")
        app.controller.apiClient.itemWatchedStateChanged("https://other-server.example:32400", "other-token", "101", true, false, "HTTP 500: wrong server")
        wait(100)
        verify(!errText.visible, "Watched error from a different server must not appear on current movie")
        compare(movieDetailsView.unmatchError, "")

        // Simulate error for a different ratingKey on the same server
        app.controller.apiClient.itemWatchedStateChanged("https://127.0.0.1:32400", "mocktoken", "999", true, false, "HTTP 500: wrong item")
        wait(100)
        verify(!errText.visible, "Watched error for a different ratingKey on the same server must not appear on current movie")
        compare(movieDetailsView.unmatchError, "")

        // Mutual exclusion: watched and match/unmatch buttons gate each other while mutating
        var watchedBtn = findChild(movieDetailsView, "detailsWatchedButton")
        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(watchedBtn !== null && unmatchBtn !== null)
        movieDetailsView.isUpdatingWatched = true
        verify(!watchedBtn.enabled, "watchedBtn must disable while updating watched state")
        verify(!unmatchBtn.enabled, "unmatchBtn must disable while updating watched state")
        movieDetailsView.isUpdatingWatched = false
        movieDetailsView.isUnmatching = true
        verify(!watchedBtn.enabled, "watchedBtn must disable while unmatching")
        verify(!unmatchBtn.enabled, "unmatchBtn must disable while unmatching")
        movieDetailsView.isUnmatching = false
        movieDetailsView.isMatching = true
        verify(!watchedBtn.enabled, "watchedBtn must disable while matching")
        verify(!unmatchBtn.enabled, "unmatchBtn must disable while matching")
        movieDetailsView.isMatching = false
        verify(watchedBtn.enabled && unmatchBtn.enabled, "Both buttons re-enable when no mutation is in flight")

        // Leaving and returning to details while updating/error is active must not reset state
        movieDetailsView.isUpdatingWatched = true
        movieDetailsView.unmatchError = "Failed to mark watched: HTTP 500"
        app.currentTab = 0
        tryCompare(app, "currentTab", 0, 2000)
        app.currentTab = 3
        tryCompare(app, "currentTab", 3, 2000)
        verify(movieDetailsView.isUpdatingWatched, "isUpdatingWatched must survive tab switch")
        compare(movieDetailsView.unmatchError, "Failed to mark watched: HTTP 500")
    }
}
