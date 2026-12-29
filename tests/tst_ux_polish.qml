import QtQuick
import QtCore
import QtTest
import "../src"

TestCase {
    name: "UxPolishTest"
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
        height: 80
        z: 1000
        visible: false

        FlexCheckBox {
            id: testCheckBox
            x: 16
            y: 20
            text: "Enable feature"
        }

        FlexCheckBox {
            id: textlessCheckBox
            x: 240
            y: 20
            text: ""
        }
    }

    function init() {
        sandbox.visible = false
        testCheckBox.enabled = true
        testCheckBox.checked = false
        textlessCheckBox.enabled = true
        textlessCheckBox.checked = false
        var settingsWin = findChild(app, "settingsWindow")
        if (settingsWin) settingsWin.visible = false
        var matchDialog = findChild(app, "matchMovieDialog")
        if (matchDialog && matchDialog.opened) matchDialog.close()
        app.currentTab = 0
        mouseMove(app.contentItem, app.width / 2, app.height / 2)
    }

    function cleanup() {
        sandbox.visible = false
        var settingsWin = findChild(app, "settingsWindow")
        if (settingsWin) settingsWin.visible = false
        var matchDialog = findChild(app, "matchMovieDialog")
        if (matchDialog && matchDialog.opened) matchDialog.close()
    }

    function relativeLuminance(c) {
        function channel(v) {
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    function contrastRatio(c1, c2) {
        var l1 = relativeLuminance(c1)
        var l2 = relativeLuminance(c2)
        var lighter = Math.max(l1, l2)
        var darker = Math.min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    function test_details_titles_wrap_and_stay_within_bounds() {
        var longName = "Resident.Evil.2026.2160p.MA.WEB-DL.DV.HDR.HEVC.ATMOS.TYMBLER"

        var movieView = findChild(app, "movieDetailsView")
        var seriesView = findChild(app, "seriesDetailsView")
        var seasonView = findChild(app, "seasonDetailsView")
        verify(movieView !== null && seriesView !== null && seasonView !== null)

        var cases = [
            { tab: 3, view: movieView, titleName: "detailsTitle", data: { ratingKey: "1", type: "movie", title: longName } },
            { tab: 4, view: seriesView, titleName: "seriesDetailsTitle", data: { ratingKey: "2", type: "show", title: longName } },
            { tab: 5, view: seasonView, titleName: "seasonDetailsTitle", data: { ratingKey: "3", type: "season", parentTitle: longName, title: "Season 1" } }
        ]

        for (var i = 0; i < cases.length; i++) {
            var c = cases[i]
            c.view.detailsData = c.data
            app.currentTab = c.tab
            waitForRendering(c.view)

            var titleItem = findChild(c.view, c.titleName)
            verify(titleItem !== null, c.titleName + " should exist")
            compare(titleItem.wrapMode, Text.WrapAtWordBoundaryOrAnywhere, c.titleName + " must wrap long dot-separated filenames")
            compare(titleItem.maximumLineCount, 2, c.titleName + " should cap wrapped lines at 2")
            compare(titleItem.elide, Text.ElideRight, c.titleName + " should elide overflow")
            compare(titleItem.lineCount, 2, c.titleName + " should wrap long filename onto 2 lines")
            var rightEdge = titleItem.mapToItem(c.view, titleItem.width, 0).x
            verify(titleItem.width > 0 && rightEdge <= c.view.width,
                   c.titleName + " right edge (" + rightEdge + ") must stay inside view width (" + c.view.width + ")")
        }
    }

    function test_flex_checkbox_states_and_settings_wiring() {
        sandbox.visible = true
        waitForRendering(sandbox)

        mouseMove(sandbox, 380, 60)
        tryCompare(testCheckBox, "hovered", false, 5000)
        var restBorder = testCheckBox.indicator.border.color.toString()

        // Hover updates border
        mouseMove(testCheckBox.indicator)
        tryCompare(testCheckBox, "hovered", true, 5000)
        verify(testCheckBox.indicator.border.color.toString() !== restBorder, "Hover should highlight checkbox border")

        // Click toggles checked state and fills with accent color
        mouseClick(testCheckBox.indicator)
        compare(testCheckBox.checked, true)
        compare(testCheckBox.indicator.color, testCheckBox.checkedHoverFillColor)

        // Disabled blocks click and switches to disabled colors
        testCheckBox.enabled = false
        compare(testCheckBox.indicator.color, testCheckBox.disabledCheckedFillColor)
        compare(testCheckBox.indicator.border.color, testCheckBox.disabledBorderColor)
        mouseClick(testCheckBox.indicator)
        compare(testCheckBox.checked, true, "Disabled checkbox must not toggle on click")

        // Textless FlexCheckBox must reserve indicator width so RowLayout & hit-testing work
        verify(textlessCheckBox.implicitWidth >= textlessCheckBox.indicator.width,
               "Textless FlexCheckBox implicitWidth must be >= indicator width (got " + textlessCheckBox.implicitWidth + ")")
        verify(textlessCheckBox.width >= textlessCheckBox.indicator.width,
               "Textless FlexCheckBox width must be >= indicator width")
        mouseMove(textlessCheckBox, 16, textlessCheckBox.height / 2)
        tryCompare(textlessCheckBox, "hovered", true, 5000)
        mouseClick(textlessCheckBox, 16, textlessCheckBox.height / 2)
        compare(textlessCheckBox.checked, true, "Clicking right side of textless indicator must toggle checked")

        // Settings checkboxes use FlexCheckBox with crisp >=20px indicator
        var settingsWin = findChild(app, "settingsWindow")
        var names = ["hdrEnableCheckbox", "singleClickPlaylistCheckbox", "minimizeSidebarCheckbox"]
        for (var i = 0; i < names.length; i++) {
            var cb = findChild(settingsWin, names[i])
            verify(cb !== null, names[i] + " should exist")
            verify(cb.indicator.width >= 20 && cb.indicator.height >= 20, names[i] + " indicator should be >= 20px")
            verify(contrastRatio(cb.indicator.border.color, Qt.color("#1e1e1e")) >= 3.0 || !cb.enabled,
                   names[i] + " enabled border should meet 3:1 non-text contrast")
        }
    }

    function test_hdr_command_fields_expand_without_truncation() {
        var settingsWin = findChild(app, "settingsWindow")
        var sidebar = findChild(settingsWin, "settingsSidebarColumn")
        verify(settingsWin !== null && sidebar !== null)

        settingsWin.visible = true
        sidebar.settingsTab = 3
        waitForRendering(settingsWin)

        var enableField = findChild(settingsWin, "hdrEnableCommand")
        var disableField = findChild(settingsWin, "hdrDisableCommand")
        verify(enableField !== null && disableField !== null)
        verify(enableField.width > 450, "hdrEnableCommand should expand beyond 400px (got " + enableField.width + ")")
        verify(disableField.width > 450, "hdrDisableCommand should expand beyond 400px (got " + disableField.width + ")")
        verify(enableField.width >= enableField.contentWidth,
               "hdrEnableCommand width should fit its text content")
        verify(disableField.width >= disableField.contentWidth,
               "hdrDisableCommand width should fit its text content")
    }

    function test_placeholder_contrast_meets_wcag_aa() {
        var topToolbar = findChild(app, "topToolbar")
        var searchField = findChild(topToolbar, "searchField")
        var settingsWin = findChild(app, "settingsWindow")
        var tokenField = findChild(settingsWin, "tokenField")

        verify(searchField !== null && tokenField !== null)
        verify(contrastRatio(searchField.placeholderTextColor, searchField.background.color) >= 4.5,
               "searchField placeholder contrast must be >= 4.5:1")
        verify(contrastRatio(tokenField.placeholderTextColor, tokenField.background.color) >= 4.5,
               "tokenField placeholder contrast must be >= 4.5:1")

        // Hamburger menu button must use vector Canvas rather than raw Unicode glyph
        var hamburgerBtn = findChild(topToolbar, "hamburgerButton")
        verify(hamburgerBtn !== null, "hamburgerButton should exist")
        compare(hamburgerBtn.text, "", "hamburgerButton should not rely on Unicode glyph")
        compare(hamburgerBtn.Accessible.name, "Toggle sidebar")
        var hamburgerIcon = findChild(hamburgerBtn, "hamburgerIcon")
        verify(hamburgerIcon !== null && hamburgerIcon.visible && hamburgerIcon.width > 0 && hamburgerIcon.height > 0,
               "hamburgerIcon should exist and be visible")
    }

    function test_match_dialog_close_button_uses_vector_icon_and_closes() {
        var dialog = findChild(app, "matchMovieDialog")
        verify(dialog !== null, "matchMovieDialog should exist")
        dialog.open()
        tryVerify(function() { return dialog.opened }, 5000)

        var closeBtn = findChild(dialog.contentItem, "matchDialogCloseButton")
        verify(closeBtn !== null, "matchDialogCloseButton should exist")
        compare(closeBtn.text, "", "Close button should use vector Canvas instead of Unicode glyph")
        compare(closeBtn.Accessible.name, "Close")

        var closeIcon = findChild(closeBtn, "matchDialogCloseIcon")
        verify(closeIcon !== null && closeIcon.visible && closeIcon.width > 0 && closeIcon.height > 0,
               "matchDialogCloseIcon should exist and be visible")

        mouseClick(closeBtn)
        tryVerify(function() { return !dialog.opened }, 5000, "Clicking close button should close dialog")
    }
}
