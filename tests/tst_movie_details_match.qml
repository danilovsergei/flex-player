import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "MovieDetailsMatchTest"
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
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.guid === "tv.plex.agents.none://998"; }, 2000)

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
        tryVerify(function() { return movieDetailsView.detailsData && movieDetailsView.detailsData.guid === "tv.plex.agents.none://102"; }, 2000)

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
        // Negative guard: wait briefly to confirm stale match success does not switch tabs.
        wait(100)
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
        app.posterMutationTracker._pendingMatchPreThumbs["https://127.0.0.1:32400|101"] = "/thumb/a"
        app.posterMutationTracker._pendingMatchPreThumbs["https://127.0.0.1:32400|102"] = "/thumb/b"
        app.controller.apiClient.itemMatched("https://127.0.0.1:32400", "mocktoken", "102", true, "")
        compare(pollTimer.baselineThumb, "/thumb/b", "Completing 102 should consume 102's pre-thumb")
        compare(app.posterMutationTracker._pendingMatchPreThumbs["https://127.0.0.1:32400|101"], "/thumb/a", "101's pre-thumb must remain intact")
        pollTimer.stopPolling()
    }
}
