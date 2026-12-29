import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "SseAllViewsTest"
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

    function setRefreshMode(enabled) {
        var done = false
        var target = enabled ? "1" : "0"
        app.controller.connectionManager.fetchJson(
            "https://127.0.0.1:32400/tests/set_refresh_mode?enabled=" + target,
            "mocktoken",
            function() { done = true }
        )
        tryVerify(function() { return done }, 5000, "set_refresh_mode(" + target + ") should respond")
    }

    function pushSseEvent(queryString) {
        app.controller.apiClient.postEndpoint(
            "https://127.0.0.1:32400",
            "mocktoken",
            "/tests/push_sse_event?" + queryString
        )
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
        listener.debounceMs = 50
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
            },
            "omv_3": {
                id: "3",
                title: "Test Music",
                type: "artist",
                serverName: "omv",
                serverUrl: "https://127.0.0.1:32400"
            }
        })

        var cm = findChild(app, "connectionManager")
        verify(cm !== null)
        cm.setIsTestMode(true)
        cm.setMockResponse("https://127.0.0.1:32400", true)

        setRefreshMode(false)
        app.controller.startupLogic()
        waitForSseConnected()
    }

    function cleanup() {
        if (app && app.controller && app.controller.notificationListener) {
            app.controller.notificationListener.disconnectFromServer()
        }
        if (app && app.controller && app.controller.connectionManager) {
            setRefreshMode(false)
        }
    }

    function test_sse_refreshes_library_collections_and_filtered_library_grid_with_edit_guard() {
        app.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "omv_1", "mocktoken", "omv")
        app.currentTab = 1
        var libraryView = findChild(app, "libraryView")
        verify(libraryView !== null, "libraryView should exist")

        // Collections sub-tab refreshes on SSE timeline
        libraryView.libraryTab = 1
        tryVerify(function() {
            return app.controller.libraryCollectionsModel.rowCount() > 0
        }, 5000, "Collections grid should load initially")

        setRefreshMode(true)
        pushSseEvent("event=timeline&itemID=100&sectionID=1&state=5")
        tryVerify(function() {
            return app.controller.libraryCollectionsModel.rowCount() > 0 &&
                   String(app.controller.libraryCollectionsModel.get(0).title).indexOf("(v") !== -1
        }, 5000, "SSE timeline should refresh Collections grid")

        // Library grid sub-tab: unfiltered ignores playing, inProgress responds to playing
        setRefreshMode(false)
        libraryView.libraryTab = 2
        var browserView = libraryView.browserView
        verify(browserView !== null, "browserView should exist")
        tryVerify(function() {
            return app.controller.libraryAllModel.rowCount() > 0 &&
                   String(app.controller.libraryAllModel.get(0).title).indexOf("(v") === -1
        }, 5000, "Library grid should load unversioned items")

        setRefreshMode(true)
        pushSseEvent("event=playing&state=paused&ratingKey=100&viewOffset=15000")
        wait(250)
        verify(String(app.controller.libraryAllModel.get(0).title).indexOf("(v") === -1,
               "Unfiltered library grid must not refetch on SSE playing event")

        browserView.inProgressFilterActive = true
        browserView.applyFilters()
        tryVerify(function() {
            return app.controller.libraryAllModel.rowCount() > 0
        }, 5000, "Filtered library grid should load")
        var filteredTitleBefore = String(app.controller.libraryAllModel.get(0).title)

        pushSseEvent("event=playing&state=paused&ratingKey=100&viewOffset=20000")
        tryVerify(function() {
            return app.controller.libraryAllModel.rowCount() > 0 &&
                   String(app.controller.libraryAllModel.get(0).title) !== filteredTitleBefore
        }, 5000, "Filtered inProgress library grid should refetch on SSE playing event")

        // Smart collection edit guard skips SSE timeline refresh
        var editingTitle = String(app.controller.libraryAllModel.get(0).title)
        browserView.editingCollectionId = "301"
        pushSseEvent("event=timeline&itemID=100&sectionID=1&state=5")
        wait(250)
        compare(String(app.controller.libraryAllModel.get(0).title), editingTitle,
                "Library grid must not refetch while editing a smart collection")

        browserView.editingCollectionId = ""
        pushSseEvent("event=timeline&itemID=100&sectionID=1&state=5")
        tryVerify(function() {
            return app.controller.libraryAllModel.rowCount() > 0 &&
                   String(app.controller.libraryAllModel.get(0).title) !== editingTitle
        }, 5000, "Library grid should resume SSE timeline refresh after clearing editingCollectionId")
    }

    function test_sse_refreshes_collection_details_and_skips_secondary_server() {
        app.currentTab = 1
        app.openCollection("300", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 2 && app.controller.collectionMoviesModel.rowCount() > 0
        }, 5000, "Collection 300 should load")
        compare(app.previousTab, 1)
        var initialTitle = String(app.controller.collectionMoviesModel.get(0).title)

        // SSE playing refreshes collection details without clobbering previousTab
        setRefreshMode(true)
        pushSseEvent("event=playing&state=paused&ratingKey=102&viewOffset=15000")
        tryVerify(function() {
            return app.controller.collectionMoviesModel.rowCount() > 0 &&
                   String(app.controller.collectionMoviesModel.get(0).title) !== initialTitle
        }, 5000, "SSE playing should refresh Collection Details")
        compare(app.previousTab, 1, "SSE refresh must preserve previousTab")

        // Secondary server collection is ignored by primary SSE listener
        var titleBeforeSecondary = String(app.controller.collectionMoviesModel.get(0).title)
        app.currentCollectionServerUrl = "https://secondary.example:32400"
        pushSseEvent("event=timeline&itemID=102&sectionID=1&state=5")
        wait(250)
        compare(String(app.controller.collectionMoviesModel.get(0).title), titleBeforeSecondary,
                "Primary SSE must skip secondary-server collection details")
    }

    function test_sse_refreshes_movie_series_and_season_details_with_guards() {
        var movieView = findChild(app, "movieDetailsView")
        var matchDialog = findChild(app, "matchMovieDialog")
        verify(movieView !== null && matchDialog !== null)

        // Tab 3: MovieDetailsView guarded by isMutating and matchMovieDialog.opened
        app.openDetails("102", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 3 && movieView.detailsData && movieView.detailsData.ratingKey === "102"
        }, 5000, "Movie 102 details should load")
        var movieTitleBefore = String(movieView.detailsData.title)

        setRefreshMode(true)
        movieView.isUpdatingWatched = true
        pushSseEvent("event=playing&state=paused&ratingKey=102&viewOffset=15000")
        wait(250)
        compare(String(movieView.detailsData.title), movieTitleBefore, "Movie details must skip SSE while isMutating")
        movieView.isUpdatingWatched = false

        matchDialog.open()
        tryVerify(function() { return matchDialog.opened }, 5000)
        pushSseEvent("event=playing&state=paused&ratingKey=102&viewOffset=15000")
        wait(250)
        compare(String(movieView.detailsData.title), movieTitleBefore, "Movie details must skip SSE while matchMovieDialog is open")
        matchDialog.close()
        tryVerify(function() { return !matchDialog.opened }, 5000)

        // Error display guard: background SSE must not wipe visible unmatchError
        movieView.unmatchError = "Failed to unmatch: HTTP 500"
        pushSseEvent("event=playing&state=paused&ratingKey=102&viewOffset=15000")
        wait(250)
        compare(movieView.unmatchError, "Failed to unmatch: HTTP 500", "Movie details SSE must not clear displayed error")
        movieView.unmatchError = ""

        pushSseEvent("event=playing&state=paused&ratingKey=102&viewOffset=15000")
        tryVerify(function() {
            return movieView.detailsData && String(movieView.detailsData.title).indexOf("(v") !== -1
        }, 5000, "Movie details should refresh on SSE playing when unguarded")

        // Stale navigation guard: overlapping user navigation bumps _sseDetailsGen so in-flight SSE is ignored
        var genBefore = app.sseCoordinator._sseDetailsGen
        app.openDetails("101", "https://127.0.0.1:32400", "mocktoken")
        verify(app.sseCoordinator._sseDetailsGen > genBefore, "Manual openDetails should invalidate pending SSE details generation")
        tryVerify(function() {
            return app.currentTab === 3 && movieView.detailsData && movieView.detailsData.ratingKey === "101"
        }, 5000, "Manual navigation to movie 101 should succeed")

        // Tab 4: SeriesDetailsView refreshes on SSE playing
        var seriesView = findChild(app, "seriesDetailsView")
        verify(seriesView !== null)
        app.openShow("200", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 4 && seriesView.detailsData && seriesView.detailsData.ratingKey === "200"
        }, 5000, "Series 200 details should load")
        var seriesTitleBefore = String(seriesView.detailsData.title)
        pushSseEvent("event=playing&state=paused&ratingKey=200&viewOffset=10000")
        tryVerify(function() {
            return seriesView.detailsData && String(seriesView.detailsData.title) !== seriesTitleBefore
        }, 5000, "Series details should refresh on SSE playing")

        // Tab 5: SeasonDetailsView bumps _sseDetailsGen without pulling user off tab 5
        var seasonView = findChild(app, "seasonDetailsView")
        verify(seasonView !== null)
        seasonView.rawJson = JSON.stringify({
            MediaContainer: { Metadata: [{ ratingKey: "2001", type: "season", title: "Season 1", leafCount: 10, viewedLeafCount: 2 }] }
        })
        app.currentTab = 5
        var seasonGenBefore = app.sseCoordinator._sseDetailsGen
        app.sseCoordinator.handleRealtimeUpdate("playing")
        verify(app.sseCoordinator._sseDetailsGen > seasonGenBefore, "SeasonDetailsView SSE update should start a tracked fetchJson generation")
        wait(200)
        compare(app.currentTab, 5, "SeasonDetailsView SSE refresh must not yank user off tab 5")
    }

    function test_sse_refreshes_music_playlist_details_and_skips_search_artist_album() {
        // Tab 7: MusicBrowserView recommended rails + playlists list without clearing queue
        app.loadLibraryContent("3", "Test Music", "artist", "https://127.0.0.1:32400", "omv_3", "mocktoken", "omv")
        app.currentTab = 7
        var musicView = findChild(app, "musicBrowserView")
        verify(musicView !== null, "musicBrowserView should exist")
        var queueView = findChild(musicView, "playlistQueueView")
        verify(queueView !== null, "playlistQueueView should exist")
        var playlistsRail = findChild(musicView, "recentlyPlayedPlaylistsRail")
        verify(playlistsRail !== null, "recentlyPlayedPlaylistsRail should exist")
        var railModel = findChild(playlistsRail, "delegateRecentModel")
        verify(railModel !== null)

        tryVerify(function() { return railModel.rowCount() > 0 && musicView.playlistQueue.plexPlaylistsModel.count > 0 }, 5000, "Music recommended rail and playlists should load")
        queueView.playlistModel.append({ title: "Keep Me Queued", artist: "A", album: "B", duration: 120000, mediaUrl: "", isSelected: false, ratingKey: "q1" })

        setRefreshMode(true)
        pushSseEvent("event=playing&state=paused&ratingKey=t1&viewOffset=1000")
        tryVerify(function() {
            return railModel.rowCount() > 0 && String(railModel.get(0).title).indexOf("(v") !== -1
        }, 5000, "SSE playing should refresh Music recommended rail")
        compare(queueView.playlistModel.count, 1, "SSE playing must not clear active audio queue")
        compare(String(queueView.playlistModel.get(0).title), "Keep Me Queued")

        musicView.leftViewMode = 1
        var playlistsTitleBefore = String(musicView.playlistQueue.plexPlaylistsModel.get(0).title)
        pushSseEvent("event=timeline&itemID=p1&sectionID=3&state=5")
        tryVerify(function() {
            return musicView.playlistQueue.plexPlaylistsModel.count > 0 &&
                   String(musicView.playlistQueue.plexPlaylistsModel.get(0).title) !== playlistsTitleBefore &&
                   String(musicView.playlistQueue.plexPlaylistsModel.get(0).title).indexOf("(v") !== -1
        }, 5000, "SSE timeline should refresh Music playlists list")
        compare(queueView.playlistModel.count, 1, "SSE timeline must not clear active audio queue")

        // Tab 10: PlaylistDetailsView refreshes only on timeline, preserves defaultPlaylist, and checks live playerView state
        setRefreshMode(false)
        app.appSettings.defaultPlaylist = JSON.stringify([{ title: "Saved Music Queue", album: "", artist: "", mediaUrl: "", duration: 1000, ratingKey: "saved1" }])
        var savedQueueBefore = app.appSettings.defaultPlaylist
        var playlistView = findChild(app, "playlistDetailsView")
        verify(playlistView !== null)
        app.openPlaylist("p1", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 10 && playlistView.detailsData && playlistView.detailsData.ratingKey === "p1"
        }, 5000, "Playlist p1 details should load")
        var playlistTitleBefore = String(playlistView.detailsData.title)
        var plQueue = findChild(playlistView, "playlistQueueView")
        verify(plQueue !== null)

        // Sticky currentlyPlayingMediaUrl does not block refresh once playerView switched or is idle
        plQueue.currentlyPlayingMediaUrl = "https://127.0.0.1:32400/library/parts/old/file.mp3"
        app.playerView.currentMediaUrl = "https://127.0.0.1:32400/library/parts/other/file.mp3"
        verify(!playlistView.isPlayingAudio, "isPlayingAudio must be false when playerView is playing a different URL or idle")
        plQueue.currentlyPlayingMediaUrl = ""
        app.playerView.currentMediaUrl = ""

        setRefreshMode(true)
        pushSseEvent("event=playing&state=paused&ratingKey=t1&viewOffset=5000")
        wait(250)
        compare(String(playlistView.detailsData.title), playlistTitleBefore, "Playlist details must skip SSE playing events")

        pushSseEvent("event=timeline&itemID=p1&sectionID=3&state=5")
        tryVerify(function() {
            return playlistView.detailsData && String(playlistView.detailsData.title).indexOf("(v") !== -1
        }, 5000, "Playlist details should refresh on SSE timeline when idle")
        compare(app.appSettings.defaultPlaylist, savedQueueBefore, "Playlist details SSE refresh must not overwrite appSettings.defaultPlaylist")

        // Skipped tabs: Search (6), Artist (8), Album (9)
        app.currentTab = 6
        var searchCountBefore = app.controller.searchResultsModel.count
        pushSseEvent("event=timeline&itemID=100&sectionID=1&state=5")
        wait(200)
        compare(app.controller.searchResultsModel.count, searchCountBefore, "Search tab must be skipped by SSE")

        setRefreshMode(false)
        var artistView = findChild(app, "artistDetailsView")
        verify(artistView !== null)
        app.openArtist("ar1", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 8 && artistView.detailsData && artistView.detailsData.ratingKey === "ar1"
        }, 5000, "Artist ar1 details should load")
        var artistTitleBefore = String(artistView.detailsData.title)
        setRefreshMode(true)
        pushSseEvent("event=timeline&itemID=ar1&sectionID=3&state=5")
        wait(200)
        compare(String(artistView.detailsData.title), artistTitleBefore, "Artist details must be skipped by SSE")

        setRefreshMode(false)
        var albumView = findChild(app, "albumDetailsView")
        verify(albumView !== null)
        app.openAlbum("al1", "https://127.0.0.1:32400", "mocktoken")
        tryVerify(function() {
            return app.currentTab === 9 && albumView.detailsData && albumView.detailsData.ratingKey === "al1"
        }, 5000, "Album al1 details should load")
        var albumTitleBefore = String(albumView.detailsData.title)
        setRefreshMode(true)
        pushSseEvent("event=timeline&itemID=al1&sectionID=3&state=5")
        wait(200)
        compare(String(albumView.detailsData.title), albumTitleBefore, "Album details must be skipped by SSE")
    }
}
