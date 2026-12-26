import QtQuick
import QtQuick.Controls
import QtTest
import "../../src"

TestCase {
    name: "UxScreenshotCapture"
    when: windowShown
    width: 1280
    height: 720

    Main {
        id: app
        isTestMode: true
        width: 1280
        height: 720
    }

    // Paint ApplicationWindow.color inside contentItem so grabToImage captures dark backgrounds
    // on views (HomeView, MovieDetailsView) that rely on the window fill rather than their own Rectangle.
    Rectangle {
        parent: app.contentItem
        anchors.fill: parent
        color: app.color
        z: -1000
    }

    function captureItem(waitTarget, grabTarget, filename) {
        verify(waitTarget !== null, "waitTarget must not be null for " + filename)
        verify(grabTarget !== null, "grabTarget must not be null for " + filename)
        waitForRendering(waitTarget)
        wait(150)

        var done = false
        var saved = false
        var targetPath = "/out/" + filename
        var fallbackPath = "/app/tests/results/" + filename
        var req = grabTarget.grabToImage(function(result) {
            if (result) {
                saved = result.saveToFile(targetPath)
                if (!saved) {
                    targetPath = fallbackPath
                    saved = result.saveToFile(fallbackPath)
                }
            }
            done = true
        })
        verify(req !== null && req !== undefined, "grabToImage failed to start for " + filename)
        tryVerify(function() { return done }, 5000, "grabToImage timed out for " + filename)
        verify(saved, "Failed to save screenshot to " + targetPath)
        console.log("[ux-capture] saved " + targetPath)
    }

    function captureMain(filename) {
        var rootItem = app.contentItem.parent ? app.contentItem.parent : app.contentItem
        captureItem(app.contentItem, rootItem, filename)
    }

    function buildSampleMovieJson(isUnmatched, isWatched) {
        var meta = isUnmatched ? {
            ratingKey: "102",
            type: "movie",
            guid: "local://102",
            title: "Resident.Evil.2026.2160p.MA.WEB-DL.DV.HDR.HEVC.ATMOS.TYMBLER",
            duration: 6360000,
            viewOffset: 1200000,
            Media: [{
                Part: [{
                    key: "/library/parts/102/1/file.mkv",
                    Stream: [
                        { streamType: 1, displayTitle: "4K DoVi/HDR10 (HEVC Main 10)" },
                        { streamType: 2, displayTitle: "English TrueHD 7.1" },
                        { streamType: 3, displayTitle: "English SRT" }
                    ]
                }]
            }]
        } : {
            ratingKey: "102",
            type: "movie",
            guid: "plex://movie/5d776b59ad5437001f78c102",
            title: "By Any Means",
            year: 2026,
            contentRating: "R",
            duration: 6360000,
            rating: 4.8,
            audienceRating: 8.8,
            summary: "In Mississippi in 1966, an FBI agent teams up with a New York hitman to investigate the murders of civil rights activists.",
            Genre: [{ tag: "Action" }, { tag: "Crime" }, { tag: "Thriller" }, { tag: "History" }],
            Media: [{
                Part: [{
                    key: "/library/parts/102/1/file.mkv",
                    Stream: [
                        { streamType: 1, displayTitle: "4K DoVi/HDR10 (HEVC Main 10)" },
                        { streamType: 2, displayTitle: "DUB [RStudio 18+] (Russian AC3 5.1)" },
                        { streamType: 3, displayTitle: "English SRT" }
                    ]
                }]
            }]
        }
        if (isWatched) {
            meta.viewCount = 1
        }
        return JSON.stringify({ MediaContainer: { Metadata: [meta] } })
    }

    function test_capture_ux_screens() {
        var settingsWin = findChild(app, "settingsWindow")
        var settingsSidebar = findChild(settingsWin, "settingsSidebarColumn")
        var movieView = findChild(app, "movieDetailsView")
        var matchDialog = findChild(app, "matchMovieDialog")
        var musicView = findChild(app, "musicBrowserView")
        var playlistDetails = findChild(app, "playlistDetailsView")
        var playerView = findChild(app, "playerView")

        // 1. Home empty state
        app.appSettings.enabledLibraries = "{}"
        app.currentTab = 0
        captureMain("01_home_empty.png")

        // 2. Movie details (matched)
        movieView.rawJson = buildSampleMovieJson(false)
        app.currentTab = 3
        mouseMove(app.contentItem, 10, 10)
        captureMain("02_movie_details_matched.png")

        // 3. Movie details (hovering secondary button)
        var unmatchBtn = findChild(movieView, "detailsUnmatchButton")
        verify(unmatchBtn !== null, "detailsUnmatchButton should exist")
        mouseMove(unmatchBtn)
        tryCompare(unmatchBtn, "hovered", true, 5000)
        captureMain("03_movie_details_hover_secondary.png")
        mouseMove(app.contentItem, 10, 10)

        // 4. Movie details (unmatched + long raw filename + resume offset)
        movieView.rawJson = buildSampleMovieJson(true)
        captureMain("04_movie_details_unmatched.png")

        // 5. Match movie dialog
        matchDialog.serverUrl = ""
        matchDialog.serverToken = ""
        matchDialog.ratingKey = "102"
        matchDialog.isSearching = false
        matchDialog.errorMessage = ""
        matchDialog.results = [
            { guid: "plex://movie/a", name: "Resident Evil", year: "2026", summary: "A reboot inspired by the survival horror series.", thumb: "" },
            { guid: "plex://movie/b", name: "Resident Evil: Welcome to Raccoon City", year: "2021", summary: "Survivors uncover the truth behind Umbrella Corporation.", thumb: "" }
        ]
        matchDialog.open()
        tryVerify(function() { return matchDialog.opened }, 5000)
        captureMain("05_match_movie_dialog.png")
        matchDialog.close()
        tryVerify(function() { return !matchDialog.opened }, 5000)

        // 6-8. Settings overlay tabs (SettingsWindow is an in-window Rectangle overlay)
        settingsWin.visible = true
        settingsWin.localServersList = [
            { name: "Living Room NAS", enabled: true, connections: [] },
            { name: "Backup Server", enabled: false, connections: [] }
        ]
        settingsSidebar.settingsTab = 0
        captureMain("06_settings_login.png")

        settingsSidebar.settingsTab = 2
        captureMain("07_settings_hotkeys.png")

        settingsSidebar.settingsTab = 3
        captureMain("08_settings_playback.png")
        settingsWin.visible = false

        // 9. Music queue
        app.currentTab = 7
        var musicPlaylist = findChild(musicView, "musicPlaylistView")
        if (musicPlaylist && musicPlaylist.model) {
            musicPlaylist.model.clear()
            musicPlaylist.model.append({ title: "Track One", artist: "Artist A", album: "Album X", duration: 215000, mediaUrl: "", isSelected: false, ratingKey: "t1" })
            musicPlaylist.model.append({ title: "Track Two (Extended Mix)", artist: "Artist B", album: "Album Y", duration: 304000, mediaUrl: "", isSelected: false, ratingKey: "t2" })
        }
        captureMain("09_music_queue.png")

        // 10. Video player controls
        playerView.visible = true
        playerView.fullScreenControlsVisible = true
        captureMain("10_video_player_controls.png")
        playerView.visible = false

        // 11. Playlist details
        playlistDetails.detailsData = {
            ratingKey: "pl1",
            title: "Road Trip Favorites",
            leafCount: 12,
            duration: 2880000
        }
        app.currentTab = 10
        captureMain("11_playlist_details.png")

        // 12. Movie details (watched state: Mark Unwatched button + top-right checkmark badge)
        movieView.rawJson = buildSampleMovieJson(false, true)
        app.currentTab = 3
        mouseMove(app.contentItem, 10, 10)
        captureMain("12_movie_details_watched.png")
    }
}
