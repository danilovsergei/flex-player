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

        app.startupLogic()
        wait(200)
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
        verify(unmatchBtn.x > watchedBtn.x, "detailsUnmatchButton should be positioned to the right of detailsWatchedButton")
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
        wait(50)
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
        wait(50)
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
        wait(50)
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
        wait(50)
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
        wait(50)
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
        wait(100)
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
        wait(200)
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
        wait(50)
        app.currentTab = 3
        wait(50)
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

    function test_match_button_opens_dialog_searches_and_matches_movie_and_refreshes_parent_view() {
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
            return unmatchBtn.visible &&
                   unmatchBtn.text === "Match" &&
                   detailsSummary !== null &&
                   detailsSummary.text === "Movie is not matched" &&
                   detailsPoster !== null &&
                   detailsPoster.source.toString().indexOf("/library/metadata/102/thumb/1798262632") !== -1
        }, 5000, "Movie 102 should become unmatched with Match button and generated poster")

        // Click Match to open candidate selection dialog
        mouseClick(unmatchBtn)
        var dialog = findChild(app, "matchMovieDialog")
        verify(dialog !== null, "matchMovieDialog should exist")
        tryVerify(function() {
            return dialog.opened
        }, 5000, "Match dialog should open")

        tryVerify(function() {
            var item = findChild(dialog.contentItem, "matchCandidateTitle_0")
            return item !== null && item.text === "Vengeance (2026)"
        }, 5000, "Initial candidate list should show Vengeance (2026)")

        // Search specifically for Revenge
        var titleInput = findChild(dialog.contentItem, "matchTitleInput")
        var searchBtn = findChild(dialog.contentItem, "matchSearchButton")
        verify(titleInput !== null, "matchTitleInput should exist")
        verify(searchBtn !== null, "matchSearchButton should exist")
        titleInput.text = "Revenge"
        mouseClick(searchBtn)

        tryVerify(function() {
            var item0 = findChild(dialog.contentItem, "matchCandidateTitle_0")
            return dialog.results.length === 1 && item0 !== null && item0.text === "Revenge (2024)"
        }, 5000, "Filtered search should return Revenge (2024)")

        var candidate0 = findChild(dialog.contentItem, "matchCandidate_0")
        verify(candidate0 !== null, "matchCandidate_0 should exist")
        mouseClick(candidate0)

        tryVerify(function() {
            return !dialog.opened
        }, 5000, "Match dialog should close after selecting a candidate")
        compare(app.currentTab, 3, "Must remain on Movie Details without reopening")

        tryVerify(function() {
            return app.currentTab === 3 &&
                   detailsTitle.text === "Revenge" &&
                   detailsSummary.text === "Matched description for Revenge" &&
                   detailsPoster.source.toString().indexOf("/library/metadata/102/thumb/matched-poster-1") !== -1 &&
                   movieDetailsView.mediaRefreshNonce > 0 &&
                   unmatchBtn.text === "Unmatch"
        }, 5000, "Details view should update title, description, poster, and refresh nonce in-place")
        compare(app.currentTab, 3, "Must never leave Movie Details while updating matched metadata")
        verify(!pollTimer.running, "Match poll timer should stop once metadata and poster appear")
        compare(pollTimer.pendingRatingKey, "")

        var backBtn = findChild(movieDetailsView, "detailsBackButton")
        mouseClick(backBtn)
        tryVerify(function() {
            return app.currentTab === 2 &&
                   app.controller.collectionMoviesModel.rowCount() > 0 &&
                   app.controller.collectionMoviesModel.get(0).title === "Revenge" &&
                   app.controller.collectionMoviesModel.get(0).thumbUrl.indexOf("/library/metadata/102/thumb/matched-poster-1") !== -1
        }, 5000, "Collection parent view should refresh with matched title and poster")
    }

    function test_match_error_displays_inline_message_and_reenables_button() {
        app.openDetails("998", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        app.currentTab = 3
        tryVerify(function() {
            return movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "998"
        }, 5000, "Movie 998 details should load")

        // Simulate movie 998 already being unmatched so the Match button is shown
        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "998",
                    type: "movie",
                    title: "Unmatched File 998",
                    guid: "tv.plex.agents.none://998"
                }]
            }
        })
        wait(50)

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null && unmatchBtn.visible)
        compare(unmatchBtn.text, "Match")
        mouseClick(unmatchBtn)

        var dialog = findChild(app, "matchMovieDialog")
        verify(dialog !== null, "matchMovieDialog should exist")
        tryVerify(function() {
            var item0 = findChild(dialog.contentItem, "matchCandidate_0")
            return dialog.opened && item0 !== null
        }, 5000, "Match dialog should open with candidates for 998")

        var candidate0 = findChild(dialog.contentItem, "matchCandidate_0")
        mouseClick(candidate0)

        var errText = findChild(movieDetailsView, "detailsUnmatchError")
        verify(errText !== null, "detailsUnmatchError should exist")
        tryVerify(function() {
            return errText.visible && errText.text.indexOf("500") !== -1
        }, 5000, "Inline error should display HTTP 500 match failure")
        verify(unmatchBtn.enabled, "Match button should be re-enabled after failure")
        compare(unmatchBtn.text, "Match")
    }

    function test_match_poster_only_ready_when_previous_thumb_empty() {
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        verify(pollTimer !== null, "unmatchThumbPollTimer should exist")

        // When pre-thumb was empty: unmatched guid and empty thumb stay false; poster-only resolves true.
        pollTimer.startPolling("https://127.0.0.1:32400", "mocktoken", "102", "match", "")
        verify(!pollTimer.observeMetadata({
            guid: "tv.plex.agents.none://102",
            thumb: "/library/metadata/102/thumb/new-poster"
        }), "Unmatched guid must not satisfy match readiness")
        verify(!pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: ""
        }), "Missing thumb must not satisfy match readiness")
        verify(pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: "/library/metadata/102/thumb/new-poster"
        }), "Matched poster arriving after empty thumb must satisfy match readiness even without summary")
        pollTimer.stopPolling()

        // When pre-thumb was empty and poster arrives on the very first post-match response.
        pollTimer.startPolling("https://127.0.0.1:32400", "mocktoken", "102", "match", "")
        verify(pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: "/library/metadata/102/thumb/immediate-poster"
        }), "Immediate matched poster when pre-thumb was empty must satisfy match readiness")
        pollTimer.stopPolling()

        // Real Plex flow: pre-thumb existed (1798262632), PUT /match synchronously bumps thumb (1798265522)
        // with empty summary; polling must continue until rich metadata OR a second thumb change arrives.
        pollTimer.startPolling("https://127.0.0.1:32400", "mocktoken", "102", "match", "/library/metadata/102/thumb/1798262632")
        verify(!pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: "/library/metadata/102/thumb/1798265522"
        }), "First bumped post-match thumb without summary/tags must keep polling")
        compare(pollTimer.baselineThumb, "/library/metadata/102/thumb/1798265522")
        verify(!pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: "/library/metadata/102/thumb/1798265522"
        }), "Repeated intermediate thumb without summary/tags must keep polling")
        verify(pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: "/library/metadata/102/thumb/matched-poster-1"
        }), "Second thumb change after baseline must complete polling")
        pollTimer.stopPolling()

        // Rich metadata (summary / Genre / Role) completes polling immediately even on first post-match response.
        pollTimer.startPolling("https://127.0.0.1:32400", "mocktoken", "102", "match", "/library/metadata/102/thumb/1798262632")
        verify(pollTimer.observeMetadata({
            guid: "plex://movie/matched-102",
            thumb: "/library/metadata/102/thumb/1798265522",
            summary: "A thrilling tale."
        }), "Rich metadata with summary must complete polling immediately")
        pollTimer.stopPolling()
    }

    function test_match_dialog_year_search_empty_results_and_cancel() {
        app.openDetails("102", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "102"
        }, 5000, "Movie 102 details should load")

        movieDetailsView.rawJson = JSON.stringify({
            MediaContainer: {
                Metadata: [{
                    ratingKey: "102",
                    type: "movie",
                    title: "Unmatched File 102",
                    guid: "tv.plex.agents.none://102"
                }]
            }
        })
        wait(50)

        var unmatchBtn = findChild(movieDetailsView, "detailsUnmatchButton")
        verify(unmatchBtn !== null && unmatchBtn.visible && unmatchBtn.text === "Match")
        mouseClick(unmatchBtn)

        var dialog = findChild(app, "matchMovieDialog")
        verify(dialog !== null)
        tryVerify(function() {
            return dialog.opened && dialog.results.length === 2
        }, 5000, "Dialog should open with 2 candidates")

        // Verify absolute URLs do not get X-Plex-Token appended and existing query params use '&'
        compare(dialog.resolveThumbUrl("https://images.plex.tv/poster.jpg"), "https://images.plex.tv/poster.jpg")
        compare(
            dialog.resolveThumbUrl("/library/metadata/102/thumb/1?size=large"),
            "https://127.0.0.1:32400/library/metadata/102/thumb/1?size=large&X-Plex-Token=mocktoken"
        )

        var titleInput = findChild(dialog.contentItem, "matchTitleInput")
        var yearInput = findChild(dialog.contentItem, "matchYearInput")
        var searchBtn = findChild(dialog.contentItem, "matchSearchButton")
        var statusText = findChild(dialog.contentItem, "matchStatusText")
        var closeBtn = findChild(dialog.contentItem, "matchDialogCloseButton")
        verify(titleInput !== null && yearInput !== null && searchBtn !== null && statusText !== null && closeBtn !== null)

        // Filter by year only
        titleInput.text = ""
        yearInput.text = "2024"
        mouseClick(searchBtn)
        tryVerify(function() {
            var item0 = findChild(dialog.contentItem, "matchCandidateTitle_0")
            return dialog.results.length === 1 && item0 !== null && item0.text === "Revenge (2024)"
        }, 5000, "Year filter 2024 should return only Revenge (2024)")

        // Empty search result displays explicit message
        yearInput.text = "1999"
        mouseClick(searchBtn)
        tryVerify(function() {
            return !dialog.isSearching && dialog.results.length === 0 && statusText.visible && statusText.text === "No matches found."
        }, 5000, "No matches message should appear for empty search")

        // Cancel leaves Match button enabled without matching
        mouseClick(closeBtn)
        tryVerify(function() {
            return !dialog.opened && !dialog.isSearching
        }, 5000, "Dialog should close on cancel")
        verify(unmatchBtn.enabled && unmatchBtn.text === "Match")
        verify(!movieDetailsView.isMatching)
    }

    function test_match_ignores_stale_callbacks_and_isolates_pending_prethumbs() {
        app.openDetails("101", "https://127.0.0.1:32400", "mocktoken")
        var movieDetailsView = findChild(app, "movieDetailsView")
        tryVerify(function() {
            return app.currentTab === 3 && movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey === "101"
        }, 5000, "Movie 101 details should load")

        // Leaving tab 3 before itemMatched succeeds must not yank user back to details
        app.currentTab = 0
        app.controller.apiClient.itemMatched("https://127.0.0.1:32400", "mocktoken", "101", true, "")
        wait(200)
        compare(app.currentTab, 0, "Stale itemMatched success must not pull user back to tab 3")

        // Wrong-server match error must not show on current movie
        app.currentTab = 3
        var errText = findChild(movieDetailsView, "detailsUnmatchError")
        app.controller.apiClient.itemMatched("https://other-server.example:32400", "other-token", "101", false, "HTTP 500: wrong server")
        wait(100)
        verify(!errText.visible)
        compare(movieDetailsView.unmatchError, "")

        // Concurrent pending pre-thumbs must be keyed per server|ratingKey
        var pollTimer = findChild(app, "unmatchThumbPollTimer")
        verify(pollTimer !== null)
        app._pendingMatchPreThumbs["https://127.0.0.1:32400|101"] = "/thumb/a"
        app._pendingMatchPreThumbs["https://127.0.0.1:32400|102"] = "/thumb/b"
        app.controller.apiClient.itemMatched("https://127.0.0.1:32400", "mocktoken", "102", true, "")
        compare(pollTimer.baselineThumb, "/thumb/b", "Completing 102 should consume 102's pre-thumb")
        compare(app._pendingMatchPreThumbs["https://127.0.0.1:32400|101"], "/thumb/a", "101's pre-thumb must remain intact")
        pollTimer.stopPolling()
    }
}
