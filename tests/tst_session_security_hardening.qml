import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"
import "../src/PlexUrlHelper.js" as PlexUrlHelper
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper

TestCase {
    name: "SessionSecurityHardeningTest"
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
        app.posterMutationTracker.setMutationPending("https://127.0.0.1:32400", "100", "unmatch")
        tracker.recordMatchPreThumb("https://127.0.0.1:32400", "100", "/thumb/old")
        collectionsTimer.start()
        var prevPollGen = pollTimer.pollGeneration

        compare(pollTimer.running, true, "Polling timer should be running before clearActiveSession")
        compare(Object.keys(pollTimer.activePolls).length, 1, "activePolls should contain the seeded entry")
        compare(app.posterMutationTracker.isMutationPending("https://127.0.0.1:32400", "100"), true, "Pending mutation should be set before clearActiveSession")
        compare(collectionsTimer.running, true, "refreshCollectionsTimer should be running before clearActiveSession")

        app.controller.clearActiveSession(false)

        compare(pollTimer.running, false, "clearActiveSession must stop unmatchThumbPollTimer")
        compare(Object.keys(pollTimer.activePolls).length, 0, "clearActiveSession must clear activePolls")
        verify(pollTimer.pollGeneration > prevPollGen, "clearActiveSession must bump pollGeneration to ignore in-flight replies")
        compare(app.posterMutationTracker.isMutationPending("https://127.0.0.1:32400", "100"), false, "clearActiveSession must clear pendingPosterMutations")
        compare(Object.keys(app.posterMutationTracker._pendingMatchPreThumbs).length, 0, "clearActiveSession must clear _pendingMatchPreThumbs")
        compare(collectionsTimer.running, false, "clearActiveSession must stop refreshCollectionsTimer")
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
        app.appSettings.localServerUrl = "http://192.0.2.50:32400"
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
        app.appSettings.localServerUrl = "http://192.0.2.51:32400"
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

    function test_logout_resets_music_recommended_rails_and_search_toolbar() {
        var musicView = findChild(app, "musicBrowserView")
        var topToolbar = findChild(app, "topToolbar")
        verify(musicView !== null && topToolbar !== null)

        var recLayout = findChild(musicView, "recommendedContentLayout")
        verify(recLayout !== null, "recommendedContentLayout should exist")
        var playlistsRail = findChild(recLayout, "recentlyPlayedPlaylistsRail")
        verify(playlistsRail !== null, "recentlyPlayedPlaylistsRail should exist")
        var playlistsModel = findChild(playlistsRail, "delegateRecentModel")
        var playlistsRetry = findChild(playlistsRail, "retryTimer")
        verify(playlistsModel !== null && playlistsRetry !== null)

        var searchField = findChild(topToolbar, "searchField")
        var searchDebounce = findChild(topToolbar, "searchDebounce")
        var searchPopup = findChild(topToolbar, "searchPopup")
        verify(searchField !== null && searchDebounce !== null && searchPopup !== null)

        playlistsModel.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/playlists?playlistType=audio&sort=lastViewedAt:desc")
        tryVerify(function() { return playlistsModel.rowCount() > 0 }, 5000, "recentlyPlayedPlaylistsRail should load items before logout")
        playlistsRail.lastFetchedEndpoint = "/playlists?playlistType=audio&sort=lastViewedAt:desc"
        playlistsRetry.start()
        compare(playlistsRetry.running, true)

        searchField.text = "matrix"
        searchDebounce.restart()
        searchPopup.open()
        compare(searchDebounce.running, true)
        compare(searchPopup.opened, true)

        app.controller.clearActiveSession(true)

        var checkedRails = 0
        for (var i = 0; i < recLayout.children.length; i++) {
            var child = recLayout.children[i]
            if (child && typeof child.resetSession === "function") {
                checkedRails++
                var model = findChild(child, "delegateRecentModel")
                var timer = findChild(child, "retryTimer")
                verify(model !== null && timer !== null)
                compare(model.rowCount(), 0, "Logout must clear LibraryRail model rows")
                compare(model.currentServerUrl, "", "Logout must clear LibraryRail currentServerUrl")
                compare(model.currentServerToken, "", "Logout must clear LibraryRail currentServerToken")
                compare(timer.running, false, "Logout must stop LibraryRail retryTimer")
            }
        }
        compare(checkedRails, 3, "All 3 static LibraryRail children in MusicRecommendedTab must be reset")
        compare(playlistsRail.lastFetchedEndpoint, "", "Logout must clear lastFetchedEndpoint")

        compare(searchField.text, "", "Logout must clear searchField text")
        compare(searchDebounce.running, false, "Logout must stop searchDebounce timer")
        compare(searchPopup.opened, false, "Logout must close searchPopup")
    }
}
