import QtQuick
import QtCore
import QtTest
import "../src"

TestCase {
    name: "PlayPauseIconsTest"
    when: windowShown
    width: 1280
    height: 720

    Main {
        id: app
        configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        width: 1280
        height: 720
    }

    function init() {
        resetPlayerState()
    }

    function cleanup() {
        resetPlayerState()
    }

    function resetPlayerState() {
        var pv = findChild(app, "playerView")
        if (pv) {
            var mpvObj = findChild(pv, "mpvObject")
            if (mpvObj) {
                mpvObj.command(["stop"])
                mpvObj.paused = false
                tryVerify(function() { return mpvObj.idleActive === true }, 5000, "mpv should return to idle state")
            }
            pv.visible = false
        }
        var musicView = findChild(app, "musicBrowserView")
        if (musicView) {
            var playlistView = findChild(musicView, "musicPlaylistView")
            if (playlistView && playlistView.model) {
                playlistView.model.clear()
            }
        }
        app.currentTab = 0
        mouseMove(app.contentItem, app.width / 2, app.height / 2)
    }

    function test_music_queue_play_pause_svg_icon() {
        var musicView = findChild(app, "musicBrowserView")
        verify(musicView !== null, "musicBrowserView should exist")
        app.currentTab = 7

        var pv = findChild(app, "playerView")
        verify(pv !== null, "playerView should exist")
        var mpvObj = findChild(pv, "mpvObject")
        verify(mpvObj !== null, "mpvObject should exist")

        var playPauseBtn = findChild(musicView, "musicPlayPauseButton")
        verify(playPauseBtn !== null, "musicPlayPauseButton should exist")
        compare(playPauseBtn.text, "", "musicPlayPauseButton should not use Unicode text")

        var icon = findChild(playPauseBtn, "musicPlayPauseIcon")
        verify(icon !== null, "musicPlayPauseIcon should exist")
        var effect = findChild(playPauseBtn, "musicPlayPauseIconEffect")
        verify(effect !== null, "musicPlayPauseIconEffect should exist")

        // Idle (not playing) must show Play icon at 32x32
        tryVerify(function() {
            return playPauseBtn.visible && playPauseBtn.width > 0 && playPauseBtn.height > 0 &&
                   mpvObj.idleActive === true &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Idle music queue should show assets/play.svg")
        compare(playPauseBtn.Accessible.name, "Play")
        compare(icon.width, 32)
        compare(icon.height, 32)

        // Hover tint check on Music queue play/pause icon
        mouseMove(musicView, musicView.width / 2, musicView.height / 2)
        tryCompare(effect, "colorization", 0.0, 5000, "Music icon should not be colorized when not hovered")
        compare(effect.colorizationColor, Qt.color(app.plexOrange))

        mouseMove(playPauseBtn)
        tryCompare(effect, "colorization", 1.0, 5000, "Music icon should tint yellow when hovered")

        // Clicking Play while idle with an empty queue must be a no-op
        var playlistView = findChild(musicView, "musicPlaylistView")
        verify(playlistView !== null && playlistView.model !== null, "musicPlaylistView and model should exist")
        playlistView.model.clear()
        mouseClick(playPauseBtn)
        waitForRendering(musicView)
        verify(mpvObj.idleActive === true, "Empty queue click should remain idle")
        verify(mpvObj.paused === false, "Empty queue click should not toggle paused")

        // Unhover -> white again
        mouseMove(musicView, musicView.width / 2, musicView.height / 2)
        tryCompare(effect, "colorization", 0.0, 5000, "Music icon should return to white when unhovered")

        // Start playback via musicPlayPauseButton when idle with a queued track
        playlistView.model.append({
            title: "Test Track",
            mediaUrl: "/app/tests/dummy1.mkv",
            duration: 60000,
            isSelected: false,
            ratingKey: "t1"
        })
        playlistView.currentIndex = 0
        waitForRendering(playPauseBtn)

        mouseClick(playPauseBtn)
        tryVerify(function() {
            return mpvObj.idleActive === false &&
                   mpvObj.paused === false &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/pause.svg") !== -1
        }, 5000, "Playing music queue should show assets/pause.svg")
        compare(playPauseBtn.Accessible.name, "Pause")

        // Pause -> Play icon
        mouseClick(playPauseBtn)
        tryVerify(function() {
            return mpvObj.paused === true &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Paused music queue should show assets/play.svg")
        compare(playPauseBtn.Accessible.name, "Play")

        // Resume -> Pause icon
        mouseClick(playPauseBtn)
        tryVerify(function() {
            return mpvObj.paused === false &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/pause.svg") !== -1
        }, 5000, "Resumed music queue should show assets/pause.svg")

        // Stop -> back to idle Play icon
        mpvObj.command(["stop"])
        tryVerify(function() {
            return mpvObj.idleActive === true &&
                   icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Stopped music queue should revert to assets/play.svg")
    }

    function test_player_view_play_pause_svg_icon() {
        var pv = findChild(app, "playerView")
        verify(pv !== null, "playerView should exist")
        var mpvObj = findChild(pv, "mpvObject")
        verify(mpvObj !== null, "mpvObject should exist")

        pv.visible = true
        pv.fullScreenControlsVisible = true

        var playPauseBtn = findChild(pv, "playPauseButton")
        verify(playPauseBtn !== null, "playPauseButton should exist")
        compare(playPauseBtn.text, "", "playPauseButton should not use Unicode text")

        var icon = findChild(playPauseBtn, "playerPlayPauseIcon")
        verify(icon !== null, "playerPlayPauseIcon should exist")
        var effect = findChild(playPauseBtn, "playerPlayPauseIconEffect")
        verify(effect !== null, "playerPlayPauseIconEffect should exist")

        // Idle (not playing) must show Play icon at 35x35
        tryVerify(function() {
            return playPauseBtn.visible && playPauseBtn.width > 0 && playPauseBtn.height > 0 &&
                   mpvObj.idleActive === true &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Idle video player should show assets/play.svg")
        compare(playPauseBtn.Accessible.name, "Play")
        compare(icon.width, 35)
        compare(icon.height, 35)
        waitForRendering(playPauseBtn)

        // Subtitles button should use assets/subtitles.svg at 26x26 with yellow hover tint
        var subBtn = findChild(pv, "playerSubtitleButton")
        verify(subBtn !== null, "playerSubtitleButton should exist")
        compare(subBtn.text, "", "playerSubtitleButton should not use Unicode emoji")
        compare(subBtn.Accessible.name, "Subtitles")
        var subIcon = findChild(subBtn, "playerSubtitleIcon")
        verify(subIcon !== null, "playerSubtitleIcon should exist")
        var subEffect = findChild(subBtn, "playerSubtitleIconEffect")
        verify(subEffect !== null, "playerSubtitleIconEffect should exist")
        tryVerify(function() {
            return subIcon.status === Image.Ready && subIcon.source.toString().indexOf("assets/subtitles.svg") !== -1
        }, 5000, "Subtitles button should load assets/subtitles.svg")
        compare(subIcon.width, 26)
        compare(subIcon.height, 26)
        mouseMove(pv, pv.width / 2, pv.height / 2)
        tryCompare(subEffect, "colorization", 0.0, 5000, "Subtitles icon should not be colorized when not hovered")
        compare(subEffect.colorizationColor, Qt.color(app.plexOrange))
        mouseMove(subBtn)
        tryCompare(subEffect, "colorization", 1.0, 5000, "Subtitles icon should tint yellow when hovered")
        mouseMove(pv, pv.width / 2, pv.height / 2)
        tryCompare(subEffect, "colorization", 0.0, 5000, "Subtitles icon should return to white when unhovered")

        // Start playback -> Pause icon
        pv.playMedia("/app/tests/dummy1.mkv", 0, "test_play_icon", 60000)
        tryVerify(function() {
            return mpvObj.idleActive === false &&
                   mpvObj.paused === false &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/pause.svg") !== -1
        }, 5000, "Playing video player should show assets/pause.svg")
        compare(playPauseBtn.Accessible.name, "Pause")

        // Hover tint check
        mouseMove(pv, pv.width / 2, pv.height / 2)
        tryCompare(effect, "colorization", 0.0, 5000, "Icon should not be colorized when not hovered")
        compare(effect.colorizationColor, Qt.color(app.plexOrange))

        mouseMove(playPauseBtn)
        tryCompare(effect, "colorization", 1.0, 5000, "Icon should tint orange when hovered")

        // Pause -> Play icon
        mouseClick(playPauseBtn)
        tryVerify(function() {
            return mpvObj.paused === true &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Paused video player should show assets/play.svg")
        compare(playPauseBtn.Accessible.name, "Play")

        // Resume -> Pause icon
        mouseClick(playPauseBtn)
        tryVerify(function() {
            return mpvObj.paused === false &&
                   icon.status === Image.Ready &&
                   icon.source.toString().indexOf("assets/pause.svg") !== -1
        }, 5000, "Resumed video player should show assets/pause.svg")

        // Unhover -> white again
        mouseMove(pv, pv.width / 2, pv.height / 2)
        tryCompare(effect, "colorization", 0.0, 5000, "Icon should return to white when unhovered")

        // Stop -> idle Play icon
        mpvObj.command(["stop"])
        tryVerify(function() {
            return mpvObj.idleActive === true &&
                   icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Stopped video player should revert to assets/play.svg")
    }

    function test_playlist_details_play_all_svg_icon() {
        var playlistView = findChild(app, "playlistDetailsView")
        verify(playlistView !== null, "playlistDetailsView should exist")
        app.currentTab = 10

        var playAllBtn = findChild(playlistView, "playlistPlayAllButton")
        verify(playAllBtn !== null, "playlistPlayAllButton should exist")
        compare(playAllBtn.text, "Play All", "Play All button should not contain Unicode play glyph")

        var icon = findChild(playAllBtn, "playlistPlayAllIcon")
        verify(icon !== null, "playlistPlayAllIcon should exist")
        var effect = findChild(playAllBtn, "playlistPlayAllIconEffect")
        verify(effect !== null, "playlistPlayAllIconEffect should exist")

        tryVerify(function() {
            return icon.status === Image.Ready && icon.source.toString().indexOf("assets/play.svg") !== -1
        }, 5000, "Play All button should load assets/play.svg")
        compare(icon.width, 20)
        compare(icon.height, 20)
        compare(effect.colorization, 1.0, "Play All icon should be tinted dark on accent")
        compare(effect.colorizationColor, playAllBtn.resolvedTextColor)
    }
}
