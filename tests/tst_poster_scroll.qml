import QtQuick
import QtCore
import QtQuick.Controls
import QtQuick.Layouts
import QtTest
import "../src"

Item {
    width: 1280
    height: 720

    Main {
        id: app
        configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        width: 1280
        height: 720
    }

    Item {
        id: unitSandbox
        parent: app.contentItem
        anchors.fill: parent
        visible: false
        z: 5000

        GridView {
            id: standaloneGrid
            width: 880
            height: 660
            cellWidth: 220
            cellHeight: 330
            keyNavigationEnabled: false
            clip: true
            model: 60
            delegate: Item {
                width: 220
                height: 330
            }
        }

        FlexWheelHandler {
            id: wheelHandler
            objectName: "unitWheelHandler"
            parent: standaloneGrid
            speedPxPerSec: 1200
        }

        GridView {
            id: shortGrid
            width: 880
            height: 660
            cellWidth: 220
            cellHeight: 330
            clip: true
            model: 1
            delegate: Item {
                width: 220
                height: 330
            }
        }

        TextField {
            id: inputField
            width: 200
            height: 40
            y: 670
        }

        PosterScrollController {
            id: ctrl
            targetFlickable: standaloneGrid
            holdDelayMs: 60
            tickIntervalMs: 16
            speedPxPerSec: 1200
        }
    }

    ListModel {
        id: testPosterModel
        Component.onCompleted: {
            for (var i = 0; i < 60; i++) {
                append({
                    ratingKey: "mv" + i,
                    title: "Movie " + i,
                    type: "movie",
                    thumbUrl: "",
                    isWatched: false,
                    duration: 5400000,
                    viewOffset: 0,
                    smart: false
                })
            }
        }
    }

    ListModel {
        id: testTrackModel
        Component.onCompleted: {
            for (var i = 0; i < 40; i++) {
                append({
                    ratingKey: "tr" + i,
                    title: "Track " + i,
                    artist: "Artist " + i,
                    album: "Album " + i,
                    mediaUrl: "http://127.0.0.1:0/track_" + i + ".mp3",
                    duration: 180000,
                    isSelected: false
                })
            }
        }
    }

    Component {
        id: appConfigComponent
        AppConfig {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    TestCase {
        parent: app.contentItem
        name: "PosterScrollTest"
        when: windowShown

        function init() {
            app.requestActivate()
            ctrl.stop()
            ctrl.enabled = true
            ctrl.blockedCheck = null
            ctrl.targetFlickable = standaloneGrid
            ctrl.speedPxPerSec = 1200
            wheelHandler.targetFlickable = standaloneGrid
            wheelHandler.speedPxPerSec = 1200
            wheelHandler.enabled = true
            unitSandbox.visible = false
            standaloneGrid.forceLayout()
            standaloneGrid.contentY = standaloneGrid.originY
            shortGrid.forceLayout()
            shortGrid.contentY = shortGrid.originY
            app.appSettings.posterScrollSpeed = 1200
            app.playerView.visible = false
            app.rootLayout.visible = true
            var settingsWin = findChild(app, "settingsWindow")
            if (settingsWin) settingsWin.visible = false
            var matchDialog = findChild(app, "matchMovieDialog")
            if (matchDialog && matchDialog.opened) matchDialog.close()
            var searchPopup = findChild(app, "searchPopup")
            if (searchPopup && searchPopup.opened) searchPopup.close()
            app.currentTab = 0
            app.rootLayout.forceActiveFocus()
            waitForRendering(app.rootLayout)
        }

        function cleanup() {
            ctrl.stop()
            unitSandbox.visible = false
            app.appSettings.posterScrollSpeed = 1200
            app.playerView.visible = false
            app.rootLayout.visible = true
            var settingsWin = findChild(app, "settingsWindow")
            if (settingsWin) settingsWin.visible = false
            var matchDialog = findChild(app, "matchMovieDialog")
            if (matchDialog && matchDialog.opened) matchDialog.close()
            var searchPopup = findChild(app, "searchPopup")
            if (searchPopup && searchPopup.opened) searchPopup.close()
        }

        function makeKeyEvent(key, modifiers, isAutoRepeat) {
            return {
                key: key,
                modifiers: modifiers !== undefined ? modifiers : Qt.NoModifier,
                isAutoRepeat: isAutoRepeat === true,
                accepted: false
            }
        }

        function makeWheelEvent(angleY, pixelY, modifiers, angleX, pixelX) {
            return {
                angleDelta: Qt.point(angleX || 0, angleY || 0),
                pixelDelta: Qt.point(pixelX || 0, pixelY || 0),
                modifiers: modifiers !== undefined ? modifiers : Qt.NoModifier,
                accepted: false
            }
        }

        function maxScrollFor(flick) {
            return Math.max(flick.originY, flick.originY + flick.contentHeight - flick.height)
        }

        function test_single_tap_down_and_up_steps_one_row_and_clamps() {
            unitSandbox.visible = true
            var evDown = makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false)
            verify(ctrl.handleKeyPress(evDown), "Down press should be handled")
            verify(evDown.accepted, "Down press event should be accepted")
            compare(standaloneGrid.contentY, 330, "Single Down tap should step one row (330px)")
            var evDownRel = makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false)
            verify(ctrl.handleKeyRelease(evDownRel), "Down release should be handled")
            compare(ctrl.activeDirection, 0)
            verify(!ctrl.isHolding)

            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Up, Qt.NoModifier, false))
            ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Up, Qt.NoModifier, false))
            compare(standaloneGrid.contentY, 0, "Up tap should return to 0")

            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Up, Qt.NoModifier, false))
            ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Up, Qt.NoModifier, false))
            compare(standaloneGrid.contentY, 0, "Up tap should clamp at originY")

            var maxY = maxScrollFor(standaloneGrid)
            standaloneGrid.contentY = maxY - 50
            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false))
            ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false))
            compare(standaloneGrid.contentY, maxY, "Down tap should clamp at maxScroll")
        }

        function test_hold_scroll_speed_scales_with_configured_speed_and_ignores_autorepeat() {
            unitSandbox.visible = true
            ctrl.speedPxPerSec = 0
            compare(ctrl.effectiveSpeedPxPerSec, 1200, "Non-positive speed should fall back to 1200")
            ctrl.speedPxPerSec = 50
            compare(ctrl.effectiveSpeedPxPerSec, 300, "Speed below min should clamp to 300")
            ctrl.speedPxPerSec = 99999
            compare(ctrl.effectiveSpeedPxPerSec, 4000, "Speed above max should clamp to 4000")

            ctrl.speedPxPerSec = 600
            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false))
            compare(ctrl.activeDirection, 1)

            // OS auto-repeat release/press must not interrupt the hold
            verify(ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, true)))
            verify(ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, true)))
            compare(ctrl.activeDirection, 1, "Auto-repeat events must keep hold active")
            // Opposite-direction release must be ignored
            verify(!ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Up, Qt.NoModifier, true)))

            tryVerify(function() { return ctrl.isHolding }, 1000, "Hold should engage after holdDelayMs")

            // Verify real holdScrollTimer advances contentY without calling advanceTick manually
            var yAtHoldStart = standaloneGrid.contentY
            tryVerify(function() { return standaloneGrid.contentY > yAtHoldStart + 30 }, 1000, "Real holdScrollTimer must continuously advance contentY")

            // Use monotonic synthetic timestamps beyond Date.now() to verify 4x speed scaling, backward-dt guard & 100ms stall cap
            var baseMs = Date.now() + 100000
            ctrl.advanceTick(baseMs)
            ctrl.speedPxPerSec = 600
            standaloneGrid.contentY = 330
            ctrl.advanceTick(baseMs - 50) // backward timestamp must not scroll
            compare(standaloneGrid.contentY, 330, "Backward timestamp must not produce a scroll step")
            ctrl.advanceTick(baseMs - 50) // equal timestamp must not scroll
            var startSlow = standaloneGrid.contentY
            for (var i = 1; i <= 10; i++) {
                ctrl.advanceTick((baseMs - 50) + i * 50)
            }
            var slowDelta = standaloneGrid.contentY - startSlow
            verify(slowDelta > 290 && slowDelta < 310, "600 px/s over 500ms should move ~300px, got " + slowDelta)

            ctrl.speedPxPerSec = 2400
            standaloneGrid.contentY = 330
            var startFast = standaloneGrid.contentY
            for (var j = 1; j <= 10; j++) {
                ctrl.advanceTick((baseMs + 450) + j * 50)
            }
            var fastDelta = standaloneGrid.contentY - startFast
            verify(Math.abs(fastDelta - slowDelta * 4) < 2, "2400 px/s should scroll 4x faster than 600 px/s")

            // Large stall gap (1050ms from baseMs + 950) must cap dtMs at 100ms
            ctrl.speedPxPerSec = 1000
            standaloneGrid.contentY = 330
            ctrl.advanceTick(baseMs + 2000)
            compare(standaloneGrid.contentY, 430, "1000ms+ gap must clamp dtMs to 100ms (100px at 1000 px/s)")

            ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false))
            compare(ctrl.activeDirection, 0)
            verify(!ctrl.isHolding)
        }

        function test_hold_stops_on_disable_target_change_modifiers_and_text_input_focus() {
            unitSandbox.visible = true
            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false))
            compare(ctrl.activeDirection, 1)

            var modEv = makeKeyEvent(Qt.Key_Down, Qt.ControlModifier, false)
            verify(!ctrl.handleKeyPress(modEv), "Modified arrow press must not be handled")

            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Up, Qt.NoModifier, false))
            compare(ctrl.activeDirection, -1, "Switching directly to Up should reverse hold direction")
            verify(!ctrl.handleKeyRelease(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false)), "Releasing old Down key after reversing to Up must be ignored")
            compare(ctrl.activeDirection, -1, "Up hold must stay active after releasing old Down key")

            ctrl.enabled = false
            compare(ctrl.activeDirection, 0, "Disabling controller should stop active hold")
            verify(!ctrl.isHolding)

            ctrl.enabled = true
            ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false))
            compare(ctrl.activeDirection, 1)
            ctrl.targetFlickable = null
            compare(ctrl.activeDirection, 0, "Clearing targetFlickable should stop active hold")
            verify(!ctrl.isHolding)

            ctrl.targetFlickable = standaloneGrid
            inputField.forceActiveFocus()
            tryVerify(function() { return inputField.activeFocus }, 1000, "TextField should gain focus")
            verify(!ctrl.canHandleScroll(), "Scrolling should be blocked when a TextField has focus")
            var yBefore = standaloneGrid.contentY
            verify(!ctrl.handleKeyPress(makeKeyEvent(Qt.Key_Down, Qt.NoModifier, false)))
            compare(standaloneGrid.contentY, yBefore)
        }

        function test_settings_appearance_slider_updates_and_persists_poster_scroll_speed() {
            var settingsWin = findChild(app, "settingsWindow")
            var settingsSidebar = findChild(app, "settingsSidebarColumn")
            var scrollCtrl = findChild(app, "posterScrollController")
            verify(settingsWin !== null && settingsSidebar !== null && scrollCtrl !== null)

            app.controller.openSettings(4)
            tryVerify(function() { return settingsWin.visible && settingsSidebar.settingsTab === 4 }, 3000, "Appearance tab should open")

            var slider = findChild(settingsWin, "posterScrollSpeedSlider")
            var readout = findChild(settingsWin, "posterScrollSpeedValueText")
            var hint = findChild(settingsWin, "posterScrollSpeedHintText")
            verify(slider !== null && readout !== null && hint !== null, "Poster scroll slider, readout, and hint should exist")
            compare(slider.from, 300)
            compare(slider.to, 4000)
            compare(slider.stepSize, 100)
            compare(slider.value, 1200)
            compare(readout.text, "1200 px/s")
            verify(hint.text.indexOf("240 px/notch") !== -1, "Hint should show 240 px/notch at 1200 px/s, got: " + hint.text)

            slider.value = 2500
            slider.moved()
            compare(app.appSettings.posterScrollSpeed, 2500)
            compare(readout.text, "2500 px/s")
            compare(scrollCtrl.effectiveSpeedPxPerSec, 2500)
            verify(hint.text.indexOf("500 px/notch") !== -1, "Hint should show 500 px/notch at 2500 px/s, got: " + hint.text)

            // Verify a fresh AppConfig instance reloads 2500 from temp config.ini (Qt Settings flushes asynchronously)
            tryVerify(function() {
                var reloaded = createTemporaryObject(appConfigComponent, app)
                if (!reloaded) return false
                var ok = (reloaded.posterScrollSpeed === 2500)
                reloaded.destroy()
                return ok
            }, 3000, "Fresh AppConfig should reload persisted posterScrollSpeed")

            // External setting change stays synced to slider
            app.appSettings.posterScrollSpeed = 1800
            compare(Math.round(slider.value), 1800, "Slider should reflect external posterScrollSpeed updates")
        }

        function test_main_window_routes_poster_views_and_blocks_popups_and_music() {
            var libView = findChild(app, "libraryView")
            verify(libView !== null)

            app.currentTab = 0
            var homeTarget = app.activePosterScrollTarget()
            verify(homeTarget !== null && homeTarget.contentY !== undefined && homeTarget.contentHeight !== undefined, "HomeView should expose a scrollable Flickable target")
            var settingsWin = findChild(app, "settingsWindow")
            var emptyState = findChild(app, "emptyStateView")
            verify(settingsWin !== null && emptyState !== null)
            var prevSettingsVis = settingsWin.visible
            var origEmptyHeight = emptyState.Layout.preferredHeight
            settingsWin.visible = false
            emptyState.Layout.preferredHeight = 1600
            try {
                tryVerify(function() { return homeTarget.contentHeight > homeTarget.height }, 2000, "HomeView ScrollView should become scrollable")
                homeTarget.contentY = homeTarget.originY
                app.rootLayout.forceActiveFocus()
                tryVerify(function() { return app.rootLayout.activeFocus }, 2000)
                keyPress(Qt.Key_Down)
                keyRelease(Qt.Key_Down)
                compare(homeTarget.contentY, 330, "Real Key_Down should scroll HomeView ScrollView target")
            } finally {
                emptyState.Layout.preferredHeight = origEmptyHeight
                settingsWin.visible = prevSettingsVis
            }

            app.currentTab = 1
            libView.libraryTab = 0
            var recTarget = app.activePosterScrollTarget()
            verify(recTarget !== null && recTarget.contentY !== undefined && recTarget.contentHeight !== undefined, "Recommended view should expose a scrollable Flickable target")

            libView.libraryTab = 1
            var colTarget = app.activePosterScrollTarget()
            verify(colTarget !== null && colTarget.objectName === "collectionsGrid")
            verify(!colTarget.keyNavigationEnabled, "collectionsGrid must disable built-in keyNavigation")

            libView.libraryTab = 2
            var browserTarget = app.activePosterScrollTarget()
            verify(browserTarget !== null && browserTarget.objectName === "browserGrid")
            verify(!browserTarget.keyNavigationEnabled, "browserGrid must disable built-in keyNavigation")

            app.currentTab = 2
            var cmTarget = app.activePosterScrollTarget()
            verify(cmTarget !== null && cmTarget.objectName === "collectionMoviesGrid")
            verify(!cmTarget.keyNavigationEnabled, "collectionMoviesGrid must disable built-in keyNavigation")

            app.currentTab = 5
            var seasonTarget = app.activePosterScrollTarget()
            verify(seasonTarget !== null && seasonTarget.objectName === "seasonEpisodesGrid")
            verify(!seasonTarget.keyNavigationEnabled, "seasonEpisodesGrid must disable built-in keyNavigation")

            app.currentTab = 6
            var searchTarget = app.activePosterScrollTarget()
            verify(searchTarget !== null && searchTarget.objectName === "searchResultsGrid")
            verify(!searchTarget.keyNavigationEnabled, "searchResultsGrid must disable built-in keyNavigation")

            var nonPosterTabs = [3, 4, 7, 8, 9, 10]
            for (var ti = 0; ti < nonPosterTabs.length; ti++) {
                app.currentTab = nonPosterTabs[ti]
                verify(app.activePosterScrollTarget() === null, "Tab " + nonPosterTabs[ti] + " must not route to poster scroll controller")
            }

            app.currentTab = 0
            var matchDialog = findChild(app, "matchMovieDialog")
            var searchPopup = findChild(app, "searchPopup")
            settingsWin.visible = false
            verify(!app.hasActivePopupOrOverlay(), "hasActivePopupOrOverlay must be false at rest")

            app.playerView.visible = true
            verify(app.hasActivePopupOrOverlay(), "Player visibility must block poster scroll")
            app.playerView.visible = false

            settingsWin.visible = true
            verify(app.hasActivePopupOrOverlay(), "Settings window visibility must block poster scroll")
            settingsWin.visible = false

            matchDialog.open()
            tryVerify(function() { return matchDialog.opened }, 2000)
            verify(app.hasActivePopupOrOverlay(), "Open MatchMovieDialog must block poster scroll")
            matchDialog.close()
            tryVerify(function() { return !matchDialog.opened }, 2000)

            searchPopup.open()
            tryVerify(function() { return searchPopup.opened }, 2000)
            verify(app.hasActivePopupOrOverlay(), "Open SearchPopup must block poster scroll")
            searchPopup.close()
            tryVerify(function() { return !searchPopup.opened }, 2000)
        }

        function test_real_key_events_through_main_and_focus_restoration() {
            var collectionView = findChild(app, "collectionMoviesView")
            var grid = findChild(collectionView, "collectionMoviesGrid")
            var settingsWin = findChild(app, "settingsWindow")
            var searchPopup = findChild(app, "searchPopup")
            var hdrField = findChild(settingsWin, "hdrEnableCommand")
            verify(collectionView !== null && grid !== null && settingsWin !== null && searchPopup !== null && hdrField !== null)

            var origModel = collectionView.collectionMoviesModel
            collectionView.collectionMoviesModel = testPosterModel
            try {
                app.currentTab = 2
                grid.forceLayout()
                grid.contentY = grid.originY
                waitForRendering(grid)
                tryVerify(function() { return app.rootLayout.activeFocus }, 3000, "rootLayout should have focus on poster tab")

                keyPress(Qt.Key_Down)
                keyRelease(Qt.Key_Down)
                compare(grid.contentY, 330, "Real Key_Down through Main should step one row")

                // Focus an input inside Settings, then close Settings — focus must return to rootLayout
                app.controller.openSettings(3)
                tryVerify(function() { return settingsWin.visible }, 3000)
                hdrField.forceActiveFocus()
                tryVerify(function() { return hdrField.activeFocus }, 2000)
                settingsWin.visible = false
                tryVerify(function() { return app.rootLayout.activeFocus }, 3000, "Closing Settings must restore focus to rootLayout")

                keyPress(Qt.Key_Down)
                keyRelease(Qt.Key_Down)
                compare(grid.contentY, 660, "Real Key_Down must still scroll after closing Settings")

                // Simulate returning from full-screen player
                app.playerView.visible = true
                app.rootLayout.visible = false
                waitForRendering(app.contentItem)
                app.playerView.visible = false
                app.rootLayout.visible = true
                tryVerify(function() { return app.rootLayout.activeFocus }, 3000, "Exiting player must restore focus to rootLayout")

                keyPress(Qt.Key_Down)
                keyRelease(Qt.Key_Down)
                compare(grid.contentY, 990, "Real Key_Down must still scroll after exiting player")

                // Open SearchPopup — real Key_Down must be blocked
                searchPopup.open()
                tryVerify(function() { return searchPopup.opened }, 2000)
                keyPress(Qt.Key_Down)
                keyRelease(Qt.Key_Down)
                compare(grid.contentY, 990, "Open SearchPopup must block poster scrolling")
                searchPopup.close()
                tryVerify(function() { return !searchPopup.opened }, 2000)

                // Passive ToolTip in Overlay.overlay must NOT block scrolling
                var visibleIdx = grid.indexAt(10, grid.contentY + 10)
                var visiblePoster = grid.itemAtIndex(visibleIdx)
                verify(visiblePoster !== null, "Visible poster delegate should exist at index " + visibleIdx)
                var tip = findChild(visiblePoster, "posterToolTip")
                verify(tip !== null, "posterToolTip should exist on delegate")
                tip.open()
                tryVerify(function() { return tip.visible }, 2000, "posterToolTip should open in Overlay.overlay")
                verify(!app.hasActivePopupOrOverlay(), "Passive ToolTip must not block poster scrolling")
                keyPress(Qt.Key_Down)
                keyRelease(Qt.Key_Down)
                compare(grid.contentY, 1320, "Real Key_Down must still scroll while a ToolTip is visible")
                tip.close()

                // searchField retains focus while searching, but closing searchPopup + openSearchResults() / openCollection() releases it
                var searchField = findChild(app, "searchField")
                var searchView = findChild(app, "searchResultsView")
                var searchGrid = findChild(searchView, "searchResultsGrid")
                verify(searchField !== null && searchView !== null && searchGrid !== null)
                var origSearchModel = searchGrid.model
                searchGrid.model = testPosterModel
                try {
                    searchField.forceActiveFocus()
                    tryVerify(function() { return searchField.activeFocus }, 2000)
                    searchPopup.open()
                    tryVerify(function() { return searchPopup.opened }, 2000)
                    keyPress(Qt.Key_Down)
                    keyRelease(Qt.Key_Down)
                    compare(grid.contentY, 1320, "Typing in searchField with open searchPopup must block poster scrolling")

                    searchPopup.close()
                    app.openSearchResults()
                    searchGrid.forceLayout()
                    searchGrid.contentY = searchGrid.originY
                    waitForRendering(searchGrid)
                    tryVerify(function() { return app.rootLayout.activeFocus }, 3000, "openSearchResults after closing searchPopup must restore focus to rootLayout")
                    keyPress(Qt.Key_Down)
                    keyRelease(Qt.Key_Down)
                    compare(searchGrid.contentY, 330, "Real Key_Down must scroll searchResultsGrid after openSearchResults()")

                    // Closing searchPopup + openCollection() must also restore focus even when currentTab is already 2
                    app.currentTab = 2
                    grid.forceLayout()
                    grid.contentY = grid.originY
                    searchField.forceActiveFocus()
                    tryVerify(function() { return searchField.activeFocus }, 2000)
                    searchPopup.open()
                    tryVerify(function() { return searchPopup.opened }, 2000)
                    searchPopup.close()
                    app.openCollection("c1", "", "")
                    tryVerify(function() { return app.rootLayout.activeFocus }, 3000, "openCollection after closing searchPopup must restore focus to rootLayout")
                    keyPress(Qt.Key_Down)
                    keyRelease(Qt.Key_Down)
                    compare(grid.contentY, 330, "Real Key_Down must scroll collectionMoviesGrid after openCollection()")
                } finally {
                    searchGrid.model = origSearchModel
                }
            } finally {
                collectionView.collectionMoviesModel = origModel
            }
        }

        function test_wheel_handler_scales_clamps_and_ignores_horizontal_and_modifiers() {
            unitSandbox.visible = true

            wheelHandler.speedPxPerSec = 0
            compare(wheelHandler.effectiveSpeedPxPerSec, 1200, "Non-positive wheel speed should fall back to 1200")
            wheelHandler.speedPxPerSec = 50
            compare(wheelHandler.effectiveSpeedPxPerSec, 300, "Wheel speed below min should clamp to 300")
            wheelHandler.speedPxPerSec = 99999
            compare(wheelHandler.effectiveSpeedPxPerSec, 4000, "Wheel speed above max should clamp to 4000")

            // Discrete notch scaling (0.2s per 120-unit notch)
            var cases = [
                { speed: 300, expected: 60 },
                { speed: 1200, expected: 240 },
                { speed: 2400, expected: 480 },
                { speed: 4000, expected: 800 }
            ]
            for (var i = 0; i < cases.length; i++) {
                standaloneGrid.contentY = 0
                wheelHandler.speedPxPerSec = cases[i].speed
                verify(wheelHandler.handleWheel(makeWheelEvent(-120, 0, Qt.NoModifier, 0)), "Vertical wheel down should be handled at " + cases[i].speed)
                compare(standaloneGrid.contentY, cases[i].expected, "Wheel notch at " + cases[i].speed + " px/s should scroll " + cases[i].expected + "px")
            }

            // Up and bounds clamping
            wheelHandler.speedPxPerSec = 1200
            standaloneGrid.contentY = 100
            verify(wheelHandler.handleWheel(makeWheelEvent(120, 0, Qt.NoModifier, 0)))
            compare(standaloneGrid.contentY, 0, "Wheel up should clamp at originY")

            var maxY = maxScrollFor(standaloneGrid)
            standaloneGrid.contentY = maxY - 50
            verify(wheelHandler.handleWheel(makeWheelEvent(-120, 0, Qt.NoModifier, 0)))
            compare(standaloneGrid.contentY, maxY, "Wheel down should clamp at maxScroll")

            // Smooth touchpad pixelDelta scaling (baseline 1200 px/s -> 1:1 at default)
            standaloneGrid.contentY = 0
            wheelHandler.speedPxPerSec = 1200
            verify(wheelHandler.handleWheel(makeWheelEvent(0, -100, Qt.NoModifier, 0, 0)))
            compare(standaloneGrid.contentY, 100, "Touchpad pixelDelta=-100 at 1200 px/s should scroll 100px")
            standaloneGrid.contentY = 0
            wheelHandler.speedPxPerSec = 2400
            verify(wheelHandler.handleWheel(makeWheelEvent(0, -100, Qt.NoModifier, 0, 0)))
            compare(standaloneGrid.contentY, 200, "Touchpad pixelDelta=-100 at 2400 px/s should scroll 200px")

            // Ignore horizontal-only, horizontal-dominant diagonal, and modified wheel events
            wheelHandler.speedPxPerSec = 1200
            standaloneGrid.contentY = 300
            verify(!wheelHandler.handleWheel(makeWheelEvent(0, 0, Qt.NoModifier, -120, 0)), "Horizontal-only wheel must be ignored")
            compare(standaloneGrid.contentY, 300)
            verify(!wheelHandler.handleWheel(makeWheelEvent(0, -10, Qt.NoModifier, 0, -60)), "Horizontal-dominant diagonal touchpad swipe must be ignored")
            compare(standaloneGrid.contentY, 300)
            verify(!wheelHandler.handleWheel(makeWheelEvent(-30, 0, Qt.NoModifier, -120, 0)), "Horizontal-dominant diagonal wheel event must be ignored")
            compare(standaloneGrid.contentY, 300)
            verify(wheelHandler.handleWheel(makeWheelEvent(0, -60, Qt.NoModifier, 0, -10)), "Vertical-dominant diagonal touchpad swipe should scroll")
            compare(standaloneGrid.contentY, 360)
            standaloneGrid.contentY = 300
            verify(!wheelHandler.handleWheel(makeWheelEvent(-120, 0, Qt.ControlModifier, 0, 0)), "Ctrl+wheel must be ignored")
            compare(standaloneGrid.contentY, 300)
            verify(!wheelHandler.handleWheel(makeWheelEvent(-120, 0, Qt.ShiftModifier, 0, 0)), "Shift+wheel must be ignored")
            compare(standaloneGrid.contentY, 300)

            // Non-scrollable target returns false
            wheelHandler.targetFlickable = shortGrid
            try {
                verify(!wheelHandler.handleWheel(makeWheelEvent(-120, 0, Qt.NoModifier, 0)), "Non-scrollable target must return false")
                compare(shortGrid.contentY, 0)
            } finally {
                wheelHandler.targetFlickable = standaloneGrid
            }
        }

        function test_real_mouse_wheel_across_poster_scrollview_and_music_views() {
            // 1. Poster GridView (collectionMoviesGrid, tab 2)
            var collectionView = findChild(app, "collectionMoviesView")
            var grid = findChild(collectionView, "collectionMoviesGrid")
            verify(collectionView !== null && grid !== null)
            var origModel = collectionView.collectionMoviesModel
            collectionView.collectionMoviesModel = testPosterModel
            try {
                app.currentTab = 2
                grid.forceLayout()
                grid.contentY = grid.originY
                waitForRendering(grid)
                app.appSettings.posterScrollSpeed = 1200
                mouseWheel(grid, grid.width / 2, grid.height / 2, 0, -120)
                compare(grid.contentY, 240, "Real mouseWheel at 1200 px/s should move collectionMoviesGrid by 240px (no stacking)")
                app.appSettings.posterScrollSpeed = 2400
                mouseWheel(grid, grid.width / 2, grid.height / 2, 0, -120)
                compare(grid.contentY, 720, "Real mouseWheel at 2400 px/s should move collectionMoviesGrid by +480px")
            } finally {
                collectionView.collectionMoviesModel = origModel
            }

            // 2. ScrollView (HomeView, tab 0)
            var homeView = findChild(app, "homeView")
            var emptyState = findChild(app, "emptyStateView")
            verify(homeView !== null && emptyState !== null)
            var homeTarget = homeView.scrollFlickable
            var origEmptyHeight = emptyState.Layout.preferredHeight
            app.currentTab = 0
            emptyState.Layout.preferredHeight = 1600
            try {
                tryVerify(function() { return homeTarget.contentHeight > homeTarget.height }, 2000, "HomeView should become scrollable")
                homeTarget.contentY = homeTarget.originY
                waitForRendering(homeView)
                app.appSettings.posterScrollSpeed = 1200
                mouseWheel(homeView, homeView.width / 2, homeView.height / 2, 0, -120)
                compare(homeTarget.contentY, 240, "Real mouseWheel on HomeView ScrollView at 1200 px/s should move by 240px")
            } finally {
                emptyState.Layout.preferredHeight = origEmptyHeight
            }

            // 3. Music ListView (PlaylistQueueView musicPlaylistView, tab 7)
            var musicView = findChild(app, "musicBrowserView")
            var playlistView = findChild(musicView, "musicPlaylistView")
            verify(musicView !== null && playlistView !== null)
            var origPlaylistModel = playlistView.model
            playlistView.model = testTrackModel
            try {
                app.currentTab = 7
                waitForRendering(musicView)
                tryVerify(function() { return playlistView.visible && playlistView.contentHeight > playlistView.height }, 2000, "Music playlistView should become scrollable")
                playlistView.contentY = playlistView.originY
                app.appSettings.posterScrollSpeed = 1200
                mouseWheel(playlistView, playlistView.width / 2, playlistView.height / 2, 0, -120)
                compare(playlistView.contentY, 240, "Real mouseWheel on musicPlaylistView at 1200 px/s should move by 240px")
                app.appSettings.posterScrollSpeed = 2400
                mouseWheel(playlistView, playlistView.width / 2, playlistView.height / 2, 0, -120)
                compare(playlistView.contentY, 720, "Real mouseWheel on musicPlaylistView at 2400 px/s should move by +480px")
            } finally {
                playlistView.model = origPlaylistModel
            }

            // 4. Verify all 15 FlexWheelHandler instances (including all 3 PlaylistQueueView instances) are wired and track live speed
            var scopedHandlers = [
                { scope: "homeView", handler: "homeWheelHandler" },
                { scope: "libraryView", handler: "recommendWheelHandler" },
                { scope: "libraryView", handler: "collectionsWheelHandler" },
                { scope: "libraryBrowserView", handler: "browserWheelHandler" },
                { scope: "collectionMoviesView", handler: "collectionMoviesWheelHandler" },
                { scope: "searchResultsView", handler: "searchResultsWheelHandler" },
                { scope: "seasonDetailsView", handler: "seasonEpisodesWheelHandler" },
                { scope: "musicBrowserView", handler: "musicTreeWheelHandler" },
                { scope: "musicBrowserView", handler: "plexPlaylistsWheelHandler" },
                { scope: "musicBrowserView", handler: "musicRecommendedWheelHandler" },
                { scope: "musicBrowserView", handler: "playlistQueueWheelHandler" },
                { scope: "albumDetailsView", handler: "albumDetailsWheelHandler" },
                { scope: "albumDetailsView", handler: "playlistQueueWheelHandler" },
                { scope: "artistDetailsView", handler: "artistDetailsWheelHandler" },
                { scope: "playlistDetailsView", handler: "playlistQueueWheelHandler" }
            ]
            app.appSettings.posterScrollSpeed = 2800
            try {
                for (var hi = 0; hi < scopedHandlers.length; hi++) {
                    var entry = scopedHandlers[hi]
                    var scopeObj = findChild(app, entry.scope)
                    verify(scopeObj !== null, "Missing scope view: " + entry.scope)
                    var h = findChild(scopeObj, entry.handler)
                    verify(h !== null, "Missing FlexWheelHandler " + entry.handler + " in " + entry.scope)
                    verify(h.targetFlickable !== null && h.targetFlickable.contentY !== undefined, "Invalid targetFlickable for " + entry.scope + "." + entry.handler)
                    compare(h.appSettings, app.appSettings, "appSettings mismatch for " + entry.scope + "." + entry.handler)
                    compare(h.effectiveSpeedPxPerSec, 2800, "Live speed did not propagate to " + entry.scope + "." + entry.handler)
                }
            } finally {
                app.appSettings.posterScrollSpeed = 1200
            }
        }
    }
}
