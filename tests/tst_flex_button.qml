import QtQuick
import QtCore
import QtTest
import "../src"

TestCase {
    name: "FlexButtonTest"
    when: windowShown
    width: 1280
    height: 720

    Main {
        id: app
        configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        width: 1280
        height: 720
    }

    Item {
        id: sandbox
        parent: app.contentItem
        width: 400
        height: 120
        z: 1000
        visible: false

        property int primaryClicks: 0
        property int secondaryClicks: 0

        FlexButton {
            id: primaryBtn
            x: 16
            y: 20
            variant: "primary"
            text: "Play"
            minWidth: 120
            iconSource: "../assets/play.svg"
            iconObjectName: "testPrimaryIcon"
            iconEffectObjectName: "testPrimaryEffect"
            onClicked: sandbox.primaryClicks++
        }

        FlexButton {
            id: secondaryBtn
            x: 160
            y: 20
            variant: "secondary"
            text: "Mark Watched"
            minWidth: 140
            iconObjectName: "testSecondaryIcon"
            onClicked: sandbox.secondaryClicks++
        }
    }

    function init() {
        sandbox.visible = false
        sandbox.primaryClicks = 0
        sandbox.secondaryClicks = 0
        primaryBtn.enabled = true
        secondaryBtn.enabled = true
        mouseMove(app.contentItem, app.width / 2, app.height / 2)
    }

    function cleanup() {
        sandbox.visible = false
        mouseMove(app.contentItem, app.width / 2, app.height / 2)
    }

    function findInPopup(popup, objectName) {
        if (!popup) return null
        if (popup.contentItem) {
            var inner = findChild(popup.contentItem, objectName)
            if (inner !== null) return inner
        }
        return findChild(popup, objectName)
    }

    function test_primary_and_secondary_states_and_interactions() {
        sandbox.visible = true
        waitForRendering(sandbox)

        // Move away from both buttons to verify rest state
        mouseMove(sandbox, 380, 100)
        tryCompare(primaryBtn, "hovered", false, 5000)
        tryCompare(secondaryBtn, "hovered", false, 5000)

        var primaryRestFill = primaryBtn.background.color.toString()
        var secondaryRestFill = secondaryBtn.background.color.toString()
        var secondaryRestBorder = secondaryBtn.background.border.color.toString()

        // Primary button with iconSource loads the SVG and tints it via MultiEffect
        var primaryIcon = findChild(primaryBtn, "testPrimaryIcon")
        var primaryEffect = findChild(primaryBtn, "testPrimaryEffect")
        verify(primaryIcon !== null, "Primary button with iconSource should instantiate icon Image")
        verify(primaryEffect !== null, "Primary button with iconSource should instantiate MultiEffect")
        tryVerify(function() { return primaryIcon.status === Image.Ready }, 5000, "Primary icon should load")
        compare(primaryEffect.colorization, 1.0)
        compare(primaryEffect.colorizationColor, primaryBtn.resolvedTextColor)

        // Text-only secondary button should not instantiate an icon Image
        verify(!secondaryBtn.hasIcon, "Text-only secondary button should have hasIcon === false")
        verify(findChild(secondaryBtn, "testSecondaryIcon") === null, "Text-only secondary button should not instantiate icon Image")

        // Hover state updates fill (both) and border (secondary)
        mouseMove(primaryBtn)
        tryCompare(primaryBtn, "hovered", true, 5000)
        tryVerify(function() { return primaryBtn.background.color.toString() !== primaryRestFill }, 5000, "Primary hover should change fill color")
        compare(primaryBtn.background.color, primaryBtn.primaryHoverColor)

        // Pressed state updates fill for primary
        mousePress(primaryBtn)
        tryCompare(primaryBtn, "pressed", true, 5000)
        compare(primaryBtn.background.color, primaryBtn.primaryPressedColor)
        mouseRelease(primaryBtn)
        compare(sandbox.primaryClicks, 1)

        mouseMove(secondaryBtn)
        tryCompare(secondaryBtn, "hovered", true, 5000)
        tryVerify(function() { return secondaryBtn.background.color.toString() !== secondaryRestFill }, 5000, "Secondary hover should change fill color")
        compare(secondaryBtn.background.color, secondaryBtn.secondaryHoverColor)
        compare(secondaryBtn.background.border.color, secondaryBtn.secondaryHoverBorderColor)
        verify(secondaryBtn.background.border.color.toString() !== secondaryRestBorder, "Secondary hover should change border color")

        // Pressed state updates fill for secondary
        mousePress(secondaryBtn)
        tryCompare(secondaryBtn, "pressed", true, 5000)
        compare(secondaryBtn.background.color, secondaryBtn.secondaryPressedColor)
        mouseRelease(secondaryBtn)
        compare(sandbox.secondaryClicks, 1)

        // Unhover restores rest state
        mouseMove(sandbox, 380, 100)
        tryCompare(secondaryBtn, "hovered", false, 5000)
        compare(primaryBtn.background.color.toString(), primaryRestFill)
        compare(secondaryBtn.background.color.toString(), secondaryRestFill)
        compare(secondaryBtn.background.border.color.toString(), secondaryRestBorder)

        // Disabled state uses disabled tokens, overrides hover, and blocks clicks
        primaryBtn.enabled = false
        secondaryBtn.enabled = false

        mouseMove(primaryBtn)
        compare(primaryBtn.background.color, primaryBtn.primaryDisabledColor)
        compare(primaryBtn.resolvedTextColor, primaryBtn.disabledTextColor)
        mouseClick(primaryBtn)
        compare(sandbox.primaryClicks, 1, "Disabled primary should not emit clicked")

        mouseMove(secondaryBtn)
        compare(secondaryBtn.background.color, secondaryBtn.secondaryDisabledColor)
        compare(secondaryBtn.background.border.color, secondaryBtn.secondaryDisabledBorderColor)
        compare(secondaryBtn.resolvedTextColor, secondaryBtn.disabledTextColor)
        mouseClick(secondaryBtn)
        compare(sandbox.secondaryClicks, 1, "Disabled secondary should not emit clicked")
    }

    function test_audited_views_use_flex_button() {
        var movieView = findChild(app, "movieDetailsView")
        var seriesView = findChild(app, "seriesDetailsView")
        var seasonView = findChild(app, "seasonDetailsView")
        var playlistView = findChild(app, "playlistDetailsView")
        var homeView = findChild(app, "homeView")
        var settingsWin = findChild(app, "settingsWindow")
        var matchDialog = findChild(app, "matchMovieDialog")
        var browserView = findChild(app, "libraryBrowserView")
        var musicView = findChild(app, "musicBrowserView")

        var checks = [
            { root: movieView, name: "detailsPlayButton", variant: "primary" },
            { root: movieView, name: "detailsWatchedButton", variant: "secondary" },
            { root: movieView, name: "detailsUnmatchButton", variant: "secondary" },
            { root: seriesView, name: "seriesDetailsPlayButton", variant: "primary" },
            { root: seasonView, name: "seasonDetailsPlayButton", variant: "primary" },
            { root: playlistView, name: "playlistPlayAllButton", variant: "primary" },
            { root: homeView, name: "emptyStateOpenSettingsButton", variant: "primary" },
            { root: settingsWin, name: "getFromPlexButton", variant: "primary" },
            { root: settingsWin, name: "saveSettingsButton", variant: "primary" },
            { root: settingsWin, name: "saveLibrariesButton", variant: "primary" },
            { root: settingsWin, name: "setRefreshHotkeyBtn", variant: "secondary" },
            { root: settingsWin, name: "setFsHotkeyBtn", variant: "secondary" },
            { root: settingsWin, name: "setPpHotkeyBtn", variant: "secondary" },
            { root: settingsWin, name: "setVolUpHotkeyBtn", variant: "secondary" },
            { root: settingsWin, name: "setVolDownHotkeyBtn", variant: "secondary" },
            { root: settingsWin, name: "testHdrEnableButton", variant: "secondary" },
            { root: settingsWin, name: "testHdrDisableButton", variant: "secondary" },
            { root: settingsWin, name: "cancelHotkeyBtn", variant: "secondary" },
            { root: browserView, name: "cancelEditBtn", variant: "secondary" },
            { root: musicView, name: "saveQueueBtn", variant: "primary" }
        ]

        for (var i = 0; i < checks.length; i++) {
            var c = checks[i]
            verify(c.root !== null, "Root view should exist for " + c.name)
            var btn = findChild(c.root, c.name)
            verify(btn !== null, c.name + " should exist")
            compare(btn.variant, c.variant, c.name + " should use FlexButton variant '" + c.variant + "'")
        }

        // Popup/Dialog-hosted buttons
        var matchSearchBtn = findInPopup(matchDialog, "matchSearchButton")
        verify(matchSearchBtn !== null, "matchSearchButton should exist")
        compare(matchSearchBtn.variant, "primary")

        var addToColDialog = findChild(browserView, "addToCollectionDialog")
        var createColBtn = findInPopup(addToColDialog, "createCollectionBtn")
        verify(createColBtn !== null, "createCollectionBtn should exist")
        compare(createColBtn.variant, "primary")

        var saveAsBtn = findChild(browserView, "saveAsBtn")
        verify(saveAsBtn !== null, "saveAsBtn should exist")
        compare(saveAsBtn.variant, "primary", "saveAsBtn should be a primary FlexButton")

        var saveSmartDialog = findChild(browserView, "saveSmartCollectionDialog")
        var saveSmartBtn = findInPopup(saveSmartDialog, "saveSmartBtn")
        verify(saveSmartBtn !== null, "saveSmartBtn should exist")
        compare(saveSmartBtn.variant, "primary")

        var saveQueueDialog = findChild(musicView, "saveQueueDialog")
        var createPlBtn = findInPopup(saveQueueDialog, "createPlaylistBtn")
        var replacePlBtn = findInPopup(saveQueueDialog, "replacePlaylistBtn")
        var appendPlBtn = findInPopup(saveQueueDialog, "appendPlaylistBtn")
        verify(createPlBtn !== null, "createPlaylistBtn should exist")
        verify(replacePlBtn !== null, "replacePlaylistBtn should exist")
        verify(appendPlBtn !== null, "appendPlaylistBtn should exist")
        compare(createPlBtn.variant, "primary")
        compare(replacePlBtn.variant, "primary")
        compare(appendPlBtn.variant, "secondary")

        var detailsDialog = findChild(musicView, "detailsDialog")
        var closeBtn = findInPopup(detailsDialog, "trackDetailsCloseButton")
        verify(closeBtn !== null, "trackDetailsCloseButton should exist")
        compare(closeBtn.variant, "secondary")
    }
}
