import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "MovieDetailsUnmatchTest"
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

        app.controller.startupLogic()
        tryVerify(function() { return app.controller.connectionManager.activeUrl !== ""; }, 5000, "Connection manager should resolve")
    }

    function cleanup() {
        var pollTimer = app ? findChild(app, "unmatchThumbPollTimer") : null
        if (pollTimer) pollTimer.stopPolling()
        var dialog = app ? findChild(app, "matchMovieDialog") : null
        if (dialog && dialog.opened) dialog.close()
        if (app && app.controller && app.controller.apiClient && app.controller.connectionManager) {
            var resetConfirmed = false
            var checkInFlight = false
            var nonZeroChecks = 0
            app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/reset_unmatched")
            tryVerify(function() {
                if (resetConfirmed) return true
                if (!checkInFlight) {
                    checkInFlight = true
                    app.controller.connectionManager.fetchJson("https://127.0.0.1:32400/tests/unmatch_state", "mocktoken", function(resp) {
                        checkInFlight = false
                        if (!resp) return
                        try {
                            var s = JSON.parse(resp)
                            if (s.unmatchedCount === 0 && s.matchedOverrideCount === 0) {
                                resetConfirmed = true
                            } else {
                                nonZeroChecks++
                                if (nonZeroChecks === 5) {
                                    app.controller.apiClient.postEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/reset_unmatched")
                                }
                            }
                        } catch (e) {
                            console.warn("unmatch_state parse error:", e)
                        }
                    })
                }
                return resetConfirmed
            }, 5000, "Mock server unmatch/match state should reset cleanly between tests")
        }
    }

    function modelContainsTitle(model, expectedTitle) {
        if (!model) return false
        for (var i = 0; i < model.rowCount(); i++) {
            var item = model.get(i)
            if (item && item.title === expectedTitle) return true
        }
        return false
    }

    function test_unmatch_button_visible_next_to_watched_for_matched_movie() {
        app.openDetails("100", "https://127.0.0.1:32400", "mocktoken")

        var movieDetailsView = findChild(app, "movieDetailsView")
        verify(movieDetailsView !== null)
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "100"
        }, 5000, "Matched movie details should load")

        var watchedBtn = findChild(movieDetailsView, "detailsWatchedButton")
        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(watchedBtn !== null, "detailsWatchedButton should exist")
        verify(unmatchBtn !== null, "detailsUnmatchButton should exist")
        verify(watchedBtn.visible, "detailsWatchedButton should be visible")
        verify(unmatchBtn.visible, "detailsUnmatchButton should be visible for matched movie")
        verify(unmatchBtn.enabled, "detailsUnmatchButton should be enabled")
        compare(unmatchBtn.text, "Unmatch")
        waitForRendering(movieDetailsView)
        tryVerify(function() { return unmatchBtn.x > watchedBtn.x }, 2000, "detailsUnmatchButton should be positioned to the right of detailsWatchedButton")
    }

    function test_unmatch_button_hidden_for_episode_and_already_unmatched() {
        var movieDetailsView = findChild(app, "movieDetailsView")
        verify(movieDetailsView !== null)
        app.currentTab = 3

        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "501",
                    type: "episode",
                    title: "Pilot",
                    grandparentTitle: "Mock Show",
                    parentIndex: 1,
                    index: 1,
                    guid: "plex://episode/mock-501"
                }]
            }
        })
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "501"; }, 2000)
        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null, "detailsUnmatchButton should exist")
        verify(!unmatchBtn.visible, "Unmatch button should be hidden for TV episodes")

        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "100",
                    type: "movie",
                    title: "Local File Movie",
                    guid: "local://100"
                }]
            }
        })
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.guid === "local://100"; }, 2000)
        verify(unmatchBtn.visible, "Match button should be visible for local:// unmatched movies")
        compare(unmatchBtn.text, "Match")

        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "100",
                    type: "movie",
                    title: "Agents None Movie",
                    guid: "com.plexapp.agents.none://100"
                }]
            }
        })
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.guid === "com.plexapp.agents.none://100"; }, 2000)
        verify(unmatchBtn.visible, "Match button should be visible for com.plexapp.agents.none:// unmatched movies")
        compare(unmatchBtn.text, "Match")

        // Real modern Plex unmatched movie (e.g. Zemsta on omv)
        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "61781",
                    type: "movie",
                    title: "Zemsta.2026.1080p.NF.WEB-DL.H.264",
                    duration: 5846784,
                    guid: "tv.plex.agents.none://61781"
                }]
            }
        })
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "61781"; }, 2000)
        verify(unmatchBtn.visible, "Match button should be visible for tv.plex.agents.none:// unmatched movies")
        compare(unmatchBtn.text, "Match")

        var summaryText = findChild(movieDetailsView, "detailsSummary")
        var genresText = findChild(movieDetailsView, "detailsGenres")
        var yearText = findChild(movieDetailsView, "detailsYear")
        var durationText = findChild(movieDetailsView, "detailsDuration")
        var contentRatingText = findChild(movieDetailsView, "detailsContentRating")
        var streamsCol = findChild(movieDetailsView, "detailsStreamsColumn")
        verify(summaryText !== null, "detailsSummary should exist")
        verify(summaryText.visible, "detailsSummary should be visible with unmatched notice")
        compare(summaryText.text, "Movie is not matched")
        verify(genresText !== null && !genresText.visible, "Empty detailsGenres should collapse")
        verify(yearText !== null && !yearText.visible, "Empty detailsYear should collapse")
        verify(contentRatingText !== null && !contentRatingText.visible, "Empty detailsContentRating should collapse")
        verify(durationText !== null && durationText.visible, "Non-empty detailsDuration must remain visible even without ratings")
        compare(durationText.text, "97 mins")
        verify(streamsCol !== null, "detailsStreamsColumn should exist")
        var gap = streamsCol.y - (summaryText.y + summaryText.height)
        verify(gap <= 30, "Gap between unmatched notice and streams should be compact, got " + gap)

        // Ratingless matched movie after viewing null/empty item must still show year/duration
        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "102",
                    type: "movie",
                    title: "Ratingless Movie",
                    year: 2026,
                    duration: 5400000,
                    guid: "plex://movie/ratingless-102"
                }]
            }
        })
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "102"; }, 2000)
        verify(yearText.visible, "detailsYear must be visible for ratingless matched movie")
        compare(yearText.text, "2026")
        verify(durationText.visible, "detailsDuration must be visible for ratingless matched movie")
    }

    function test_unmatch_click_reloads_details_and_refreshes_home_and_collection() {
        // Wait for Home library rail to populate with ratingKey 100
        var homeView = findChild(app, "homeView")
        verify(homeView !== null, "homeView should exist")
        var homeRail = null
        var homeModel = null
        tryVerify(function() {
            homeRail = findChild(homeView, "libraryRail_1")
            if (!homeRail) return false
            homeModel = findChild(homeRail, "delegateRecentModel")
            return modelContainsTitle(homeModel, "Mock Movie Unwatched")
        }, 5000, "Home library rail should load initial matched movie")

        // Open Collection 302 containing ratingKey 102
        app.openCollection("302", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 2 && app.controller.collectionMoviesModel.rowCount() > 0
        }, 5000, "Collection 302 should load movie 102")

        // Open movie 102 details and click Unmatch
        app.openDetails("102", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "102"
        }, 5000, "Movie 102 details should load")

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null && unmatchBtn.visible, "Unmatch button should be visible for movie 102")
        mouseClick(unmatchBtn)

        var detailsTitle = findChild(movieDetailsView, "detailsTitle")
        verify(detailsTitle !== null, "detailsTitle should exist")
        tryVerify(function() {
            return movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.title === "Unmatched File 102" &&
                   movieDetailsView.detailsData.guid === "tv.plex.agents.none://102" &&
                   detailsTitle.text === "Unmatched File 102"
        }, 5000, "Movie 102 details should reload with unmatched metadata")
        compare(app.currentTab, 3)
        verify(unmatchBtn.visible, "Button should remain visible as Match after movie 102 becomes unmatched")
        compare(unmatchBtn.text, "Match")

        // Navigate back to Collection 302 and verify updated title
        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        verify(backBtn !== null)
        mouseClick(backBtn)
        tryVerify(function() {
            return app.currentTab === 2 &&
                   app.controller.collectionMoviesModel.rowCount() > 0 &&
                   app.controller.collectionMoviesModel.get(0).title === "Unmatched File 102"
        }, 5000, "Collection view should show unmatched title for movie 102")

        // Return Home, open movie 100, unmatch it, return Home and verify Home rail refreshed
        app.currentTab = 0
        tryCompare(app, "currentTab", 0, 2000)
        app.openDetails("100", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "100"
        }, 5000, "Movie 100 details should load")

        tryVerify(function() { return unmatchBtn.visible && unmatchBtn.enabled; }, 5000, "Unmatch button should be visible for movie 100")
        mouseClick(unmatchBtn)

        tryVerify(function() {
            return movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.title === "Unmatched File 100" &&
                   movieDetailsView.detailsData.guid === "tv.plex.agents.none://100" &&
                   detailsTitle.text === "Unmatched File 100"
        }, 5000, "Movie 100 details should reload with unmatched metadata")
        compare(app.currentTab, 3)

        mouseClick(backBtn)
        tryVerify(function() {
            return app.currentTab === 0 && modelContainsTitle(homeModel, "Unmatched File 100")
        }, 5000, "Home library rail should refresh with unmatched title for movie 100")
    }

    function test_unmatch_click_refreshes_library_browser_grid() {
        app.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "omv_1", "mocktoken", "omv")
        app.currentTab = 1
        var libraryView = findChild(app, "libraryView")
        verify(libraryView !== null)
        libraryView.libraryTab = 2

        tryVerify(function() {
            return modelContainsTitle(app.controller.libraryAllModel, "Mock Movie Watched")
        }, 5000, "Library browser grid should load movie 103")

        app.openDetails("103", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "103"
        }, 5000, "Movie 103 details should load")

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null && unmatchBtn.visible)
        mouseClick(unmatchBtn)

        var detailsTitle = findChild(movieDetailsView, "detailsTitle")
        verify(detailsTitle !== null, "detailsTitle should exist")
        tryVerify(function() {
            return movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.title === "Unmatched File 103" &&
                   movieDetailsView.detailsData.guid === "tv.plex.agents.none://103" &&
                   detailsTitle.text === "Unmatched File 103"
        }, 5000, "Movie 103 details should reload with unmatched metadata")

        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        mouseClick(backBtn)
        tryVerify(function() {
            return app.currentTab === 1 &&
                   app.controller.libraryAllModel.rowCount() > 0 &&
                   modelContainsTitle(app.controller.libraryAllModel, "Unmatched File 103")
        }, 5000, "Library browser grid should remain populated and show unmatched title for movie 103")
    }

    function test_unmatch_error_displays_inline_message_and_reenables_button() {
        app.openDetails("998", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "998"
        }, 5000, "Movie 998 details should load")

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null && unmatchBtn.visible)
        mouseClick(unmatchBtn)

        var errText = findChild(movieDetailsView, "detailsUnmatchError")
        verify(errText !== null, "detailsUnmatchError should exist")
        tryVerify(function() {
            return errText.visible && errText.text.indexOf("500") !== -1
        }, 5000, "Inline error should display HTTP 500 error")
        verify(unmatchBtn.enabled, "Unmatch button should be re-enabled after failure")
        verify(unmatchBtn.visible, "Unmatch button should stay visible after failure")
    }

    function test_unmatch_ignores_stale_tab_and_other_server_callbacks() {
        app.openDetails("101", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "101"
        }, 5000, "Movie 101 details should load")

        // Leave Movie Details before an unmatch callback arrives: must not pull user back to tab 3
        app.currentTab = 0
        app.controller.apiClient.itemUnmatched("https://127.0.0.1:32400", "mocktoken", "101", true, "")
        // Negative guard: wait briefly to confirm stale success does not switch tabs.
        wait(100)
        compare(app.currentTab, 0, "Stale unmatch success after leaving details must not yank user back to tab 3")

        // Return to Movie Details and simulate error from a different server with the same ratingKey
        app.currentTab = 3
        var errText = findChild(movieDetailsView, "detailsUnmatchError")
        app.controller.apiClient.itemUnmatched("https://other-server.example:32400", "other-token", "101", false, "HTTP 500: wrong server")
        wait(100)
        verify(!errText.visible, "Unmatch error from a different server must not appear on current movie")
        compare(movieDetailsView.unmatchError, "")

        // Leaving and returning to details while unmatching/error is active must not reset state
        movieDetailsView.isUnmatching = true
        movieDetailsView.unmatchError = "Failed to unmatch: HTTP 500"
        app.currentTab = 0
        tryCompare(app, "currentTab", 0, 2000)
        app.currentTab = 3
        tryCompare(app, "currentTab", 3, 2000)
        verify(movieDetailsView.isUnmatching, "isUnmatching must survive tab switch")
        compare(movieDetailsView.unmatchError, "Failed to unmatch: HTTP 500")
    }

    function test_unmatch_async_poster_polls_and_updates_details_and_parent_view() {
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        verify(pollTimer !== null, "unmatchThumbPollTimer should exist")
        pollTimer.pollIntervalMs = 50

        app.openCollection("302", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 2 && app.controller.collectionMoviesModel.rowCount() > 0
        }, 5000, "Collection 302 should load movie 102")

        app.openDetails("102", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "102"
        }, 5000, "Movie 102 details should load")

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null && unmatchBtn.visible)
        mouseClick(unmatchBtn)

        var detailsTitle = findChild(movieDetailsView, "detailsTitle")
        var detailsSummary = findChild(movieDetailsView, "detailsSummary")
        var detailsPoster = findChild(movieDetailsView, "detailsPoster")
        tryVerify(function() {
            return movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.guid === "tv.plex.agents.none://102" &&
                   detailsTitle.text === "Unmatched File 102"
        }, 5000, "Initial unmatched metadata should reload")
        verify(unmatchBtn.visible, "Button should stay visible as Match for tv.plex.agents.none://")
        compare(unmatchBtn.text, "Match")
        verify(detailsSummary !== null && detailsSummary.text === "Movie is not matched", "Summary should show unmatched notice")

        tryVerify(function() {
            return detailsPoster !== null &&
                   detailsPoster.source.toString().indexOf("/library/metadata/102/thumb/1798262632") !== -1
        }, 5000, "Async poster poll should populate detailsPoster automatically")
        verify(!pollTimer.running, "Poll timer should stop once thumbnail appears")
        compare(pollTimer.pendingRatingKey, "")
        compare(app.currentTab, 3)

        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        mouseClick(backBtn)
        tryVerify(function() {
            return app.currentTab === 2 &&
                   app.controller.collectionMoviesModel.rowCount() > 0 &&
                   app.controller.collectionMoviesModel.get(0).thumbUrl.indexOf("/library/metadata/102/thumb/1798262632") !== -1
        }, 5000, "Collection view should display generated unmatched poster")
    }

    function test_unmatch_async_poster_refreshes_parent_view_after_navigating_back_early() {
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        verify(pollTimer !== null, "unmatchThumbPollTimer should exist")
        pollTimer.pollIntervalMs = 150

        app.openCollection("302", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 2 && app.controller.collectionMoviesModel.rowCount() > 0
        }, 5000, "Collection 302 should load movie 102")

        app.openDetails("102", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "102"
        }, 5000, "Movie 102 details should load")

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        mouseClick(unmatchBtn)

        tryVerify(function() {
            return movieDetailsView.detailsData &&
                   movieDetailsView.detailsData.guid === "tv.plex.agents.none://102"
        }, 5000, "Initial unmatched reload should complete before navigating back")

        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        mouseClick(backBtn)
        tryVerify(function() {
            return app.currentTab === 2
        }, 5000, "Should navigate back to Collection view")

        tryVerify(function() {
            return app.controller.collectionMoviesModel.rowCount() > 0 &&
                   app.controller.collectionMoviesModel.get(0).thumbUrl.indexOf("/library/metadata/102/thumb/1798262632") !== -1
        }, 5000, "Background poll should refresh Collection poster after leaving details")
        verify(!pollTimer.running, "Poll timer should stop once thumbnail appears")
        compare(pollTimer.pendingRatingKey, "")
        compare(app.currentTab, 2, "Background poll must not pull user back to Movie Details")
    }
}
