import QtQuick
import QtCore
import QtQuick.Controls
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

    TextEdit {
        id: clipboardReader
        parent: app.contentItem
        visible: false
    }

    Item {
        id: unitSandbox
        parent: app.contentItem
        anchors.fill: parent
        visible: false
        z: 5000

        Rectangle {
            anchors.fill: parent
            color: "#1e1e1e"
        }

        CopyableText {
            id: sampleCopyText
            x: 40
            y: 40
            width: 500
            text: "Resident.Evil.2026.2160p.MA.WEB-DL"
            color: "white"
            font.pixelSize: 20
        }

        CopyIconButton {
            id: sampleCopyBtn
            x: 40
            y: 120
            copyText: "Blade Runner 2049"
            tooltipText: "Copy title"
            feedbackDurationMs: 120
        }
    }

    ListModel {
        id: testPosterModel
        ListElement {
            ratingKey: "mv1"
            title: "Inception"
            type: "movie"
            thumbUrl: ""
            isWatched: false
            duration: 8880000
            viewOffset: 0
            smart: false
            parentTitle: ""
            grandparentTitle: ""
            parentIndex: 0
            index: 0
        }
        ListElement {
            ratingKey: "al1"
            title: "Random Access Memories"
            type: "album"
            thumbUrl: ""
            isWatched: false
            duration: 0
            viewOffset: 0
            smart: false
            parentTitle: "Daft Punk"
            grandparentTitle: ""
            parentIndex: 0
            index: 0
        }
        ListElement {
            ratingKey: "pl1"
            title: "Road Trip Mix"
            type: "playlist"
            thumbUrl: ""
            isWatched: false
            duration: 2880000
            viewOffset: 0
            smart: false
            parentTitle: ""
            grandparentTitle: ""
            parentIndex: 0
            index: 0
        }
        ListElement {
            ratingKey: "se1"
            title: "Season 1"
            type: "season"
            thumbUrl: ""
            isWatched: false
            duration: 0
            viewOffset: 0
            smart: false
            parentTitle: "Severance"
            grandparentTitle: ""
            parentIndex: 0
            index: 0
        }
        ListElement {
            ratingKey: "ep1"
            title: "Good News About Hell"
            type: "episode"
            thumbUrl: ""
            isWatched: false
            duration: 0
            viewOffset: 0
            smart: false
            parentTitle: "Season 1"
            grandparentTitle: "Severance"
            parentIndex: 1
            index: 1
        }
    }

    TestCase {
        parent: app.contentItem
        name: "CopyableTextTest"
        when: windowShown

        property bool hasPlatformClipboard: false

        function initTestCase() {
            clipboardReader.text = "__CLIP_PROBE__"
            clipboardReader.selectAll()
            clipboardReader.copy()
            clipboardReader.text = ""
            clipboardReader.paste()
            hasPlatformClipboard = (clipboardReader.text === "__CLIP_PROBE__")
            if (!hasPlatformClipboard) {
                console.log("CopyableTextTest: platform clipboard round-trip unavailable in this compositor; verifying signal payloads")
            }
        }

        function clearClipboard() {
            clipboardReader.text = "__EMPTY__"
            clipboardReader.selectAll()
            clipboardReader.copy()
            clipboardReader.text = ""
        }

        function readClipboard() {
            clipboardReader.text = ""
            clipboardReader.paste()
            return clipboardReader.text
        }

        function expectCopy(target, signalName, expected, actionFn, msg) {
            clearClipboard()
            var captured = null
            var handler = function(text) { captured = text }
            var sig = target[signalName]
            sig.connect(handler)
            try {
                actionFn()
            } finally {
                sig.disconnect(handler)
            }
            compare(captured, expected, msg + " (signal payload)")
            if (hasPlatformClipboard) {
                compare(readClipboard(), expected, msg + " (real QClipboard)")
            }
        }

        function clickMenuItem(menu, item) {
            tryVerify(function() { return menu.opened && item.visible && item.width > 0 && item.height > 0 }, 2000,
                      "Menu and item should be opened and sized before clicking (opened=" + menu.opened + ", vis=" + item.visible + ", w=" + item.width + ", h=" + item.height + ")")
            waitForRendering(item)
            mouseClick(item, item.width / 2, item.height / 2)
            tryVerify(function() { return !menu.opened }, 2000, "Clicking menu item should close menu")
        }

        function init() {
            app.requestActivate()
            unitSandbox.visible = false
            sampleCopyText.text = "Resident.Evil.2026.2160p.MA.WEB-DL"
            sampleCopyText.deselect()
            sampleCopyBtn.copyText = "Blade Runner 2049"
            app.playerView.visible = false
            app.rootLayout.visible = true
            var settingsWin = findChild(app, "settingsWindow")
            if (settingsWin) settingsWin.visible = false
            var matchDialog = findChild(app, "matchMovieDialog")
            if (matchDialog && matchDialog.opened) matchDialog.close()
            app.currentTab = 0
            clearClipboard()
            waitForRendering(app.rootLayout)
        }

        function cleanup() {
            unitSandbox.visible = false
            var settingsWin = findChild(app, "settingsWindow")
            if (settingsWin) settingsWin.visible = false
            var matchDialog = findChild(app, "matchMovieDialog")
            if (matchDialog && matchDialog.opened) matchDialog.close()
        }

        function test_copyable_text_selection_ctrl_c_right_click_copy_and_escape() {
            unitSandbox.visible = true
            waitForRendering(unitSandbox)

            // Substring selection copy
            sampleCopyText.forceActiveFocus()
            tryVerify(function() { return sampleCopyText.activeFocus }, 2000)
            sampleCopyText.select(0, 8)
            compare(sampleCopyText.selectedText, "Resident")
            expectCopy(sampleCopyText, "textCopied", "Resident", function() {
                verify(sampleCopyText.copySelectionOrAll(), "copySelectionOrAll should succeed with selection")
            }, "copySelectionOrAll should copy only the selected substring")

            // Empty selection copies full text, leaves selectedText empty, and emits app.clipboardCopied
            sampleCopyText.deselect()
            expectCopy(app, "clipboardCopied", "Resident.Evil.2026.2160p.MA.WEB-DL", function() {
                expectCopy(sampleCopyText, "textCopied", "Resident.Evil.2026.2160p.MA.WEB-DL", function() {
                    verify(sampleCopyText.copySelectionOrAll(), "copySelectionOrAll should succeed with empty selection")
                }, "Empty selection should copy full text")
            }, "CopyableText should emit app.clipboardCopied consistently")
            compare(sampleCopyText.selectedText, "", "Full-text fallback copy should not leave text selected")

            // Real Ctrl+C with selection
            clearClipboard()
            sampleCopyText.forceActiveFocus()
            sampleCopyText.select(9, 13)
            compare(sampleCopyText.selectedText, "Evil")
            keyClick(Qt.Key_C, Qt.ControlModifier)
            compare(sampleCopyText.selectedText, "Evil")
            if (hasPlatformClipboard) {
                tryVerify(function() { return readClipboard() === "Evil" }, 2000, "Ctrl+C should copy selected text")
            }

            // Right-click with an active substring selection preserves selection and copies ONLY the substring
            var toast = findChild(app, "copyToast")
            verify(toast !== null, "copyToast should exist")
            sampleCopyText.forceActiveFocus()
            tryVerify(function() { return sampleCopyText.activeFocus }, 2000)
            sampleCopyText.select(9, 13)
            compare(sampleCopyText.selectedText, "Evil")
            mouseClick(sampleCopyText, 20, sampleCopyText.height / 2, Qt.RightButton)
            var selMenu = findChild(sampleCopyText, "copyContextMenu")
            verify(selMenu !== null, "copyContextMenu should exist")
            tryVerify(function() { return selMenu.opened }, 2000, "Right-click should open copyContextMenu")
            compare(sampleCopyText.selectedText, "Evil", "Opening context menu must preserve selected substring")
            var selCopyItem = findChild(selMenu, "copyTextMenuItem")
            verify(selCopyItem !== null && selCopyItem.text === "Copy")
            expectCopy(sampleCopyText, "textCopied", "Evil", function() {
                clickMenuItem(selMenu, selCopyItem)
            }, "Context menu Copy with active selection should copy only the substring")
            tryVerify(function() { return toast.visible }, 1000, "copyToast should appear after CopyableText copy")

            // Right-click with empty selection copies full text
            sampleCopyText.deselect()
            mouseClick(sampleCopyText, 20, sampleCopyText.height / 2, Qt.RightButton)
            var menu = findChild(sampleCopyText, "copyContextMenu")
            verify(menu !== null, "copyContextMenu should exist")
            tryVerify(function() { return menu.opened }, 2000, "Right-click should open copyContextMenu")
            var copyItem = findChild(menu, "copyTextMenuItem")
            verify(copyItem !== null && copyItem.text === "Copy", "Copy menu item should exist")
            expectCopy(sampleCopyText, "textCopied", "Resident.Evil.2026.2160p.MA.WEB-DL", function() {
                clickMenuItem(menu, copyItem)
            }, "Context menu Copy should copy full text")

            // Escape clears selection and focus
            sampleCopyText.forceActiveFocus()
            sampleCopyText.select(0, 8)
            verify(sampleCopyText.selectedText !== "")
            keyClick(Qt.Key_Escape)
            compare(sampleCopyText.selectedText, "", "Escape should clear selection")
            verify(!sampleCopyText.activeFocus, "Escape should release focus")

            // Ctrl+C with empty selection on focused CopyableText copies full text and shows toast
            clearClipboard()
            sampleCopyText.forceActiveFocus()
            sampleCopyText.deselect()
            expectCopy(sampleCopyText, "textCopied", "Resident.Evil.2026.2160p.MA.WEB-DL", function() {
                keyClick(Qt.Key_C, Qt.ControlModifier)
            }, "Ctrl+C with empty selection should copy full text")
            tryVerify(function() { return toast.visible }, 1000, "copyToast should appear after Ctrl+C")

            // PlainText mode preserves HTML-like tags and entities verbatim
            sampleCopyText.text = "<b>Raw &amp; Literal</b>"
            expectCopy(sampleCopyText, "textCopied", "<b>Raw &amp; Literal</b>", function() {
                verify(sampleCopyText.copySelectionOrAll())
            }, "PlainText mode must copy HTML tags verbatim (full text)")
            sampleCopyText.select(0, 8)
            expectCopy(sampleCopyText, "textCopied", "<b>Raw &", function() {
                verify(sampleCopyText.copySelectionOrAll())
            }, "PlainText mode must preserve raw HTML characters in substring selection")

            // Text change while context menu is open resets menu and selection (no stale offsets)
            sampleCopyText.forceActiveFocus()
            sampleCopyText.select(0, 8)
            mouseClick(sampleCopyText, 20, sampleCopyText.height / 2, Qt.RightButton)
            tryVerify(function() { return menu.opened }, 2000, "Menu should open before text change")
            sampleCopyText.text = "Updated title after SSE refresh"
            tryVerify(function() { return !menu.opened }, 2000, "Changing text must close open copyContextMenu")
            compare(sampleCopyText.selectedText, "", "Changing text must clear stale selection")
        }

        function test_copy_icon_button_copies_text_shows_feedback_and_disables_when_empty() {
            unitSandbox.visible = true
            waitForRendering(unitSandbox)

            sampleCopyBtn.copyText = ""
            verify(!sampleCopyBtn.enabled, "CopyIconButton must disable when copyText is empty")

            sampleCopyBtn.copyText = "Blade Runner 2049"
            verify(sampleCopyBtn.enabled, "CopyIconButton must enable when copyText is non-empty")
            verify(!sampleCopyBtn.copied)

            var btnIcon = findChild(sampleCopyBtn, "copyButtonIcon")
            verify(btnIcon !== null && btnIcon.visible && btnIcon.width === 18 && btnIcon.height === 18, "copyButtonIcon Image must be directly visible at 18x18")
            tryVerify(function() { return btnIcon.status === Image.Ready }, 2000, "Copy SVG data URI must load cleanly")

            expectCopy(sampleCopyBtn, "textCopied", "Blade Runner 2049", function() {
                mouseClick(sampleCopyBtn)
            }, "Clicking CopyIconButton should copy copyText")
            verify(sampleCopyBtn.copied, "CopyIconButton should enter copied feedback state")
            tryVerify(function() { return btnIcon.status === Image.Ready }, 2000, "Check SVG data URI must load cleanly in copied state")
            compare(sampleCopyBtn.Accessible.name, "Copied", "Accessible.name should announce Copied")
            sampleCopyBtn.copyText = "Dune: Part Two"
            verify(!sampleCopyBtn.copied, "Changing copyText must immediately reset copied feedback state")
            compare(sampleCopyBtn.Accessible.name, "Copy title")
            sampleCopyBtn.copyText = "Blade Runner 2049"
            mouseClick(sampleCopyBtn)
            verify(sampleCopyBtn.copied, "CopyIconButton should re-enter copied state after clicking new title")
            tryVerify(function() { return !sampleCopyBtn.copied }, 2000, "Copied state should reset after feedbackDurationMs")
            compare(sampleCopyBtn.Accessible.name, "Copy title")
        }

        function test_details_views_titles_descriptions_and_copy_buttons() {
            var longTitle = "Resident.Evil.2026.2160p.MA.WEB-DL.DV.HDR.HEVC.ATMOS.TYMBLER"

            // 1. MovieDetailsView (tab 3)
            var movieView = findChild(app, "movieDetailsView")
            verify(movieView !== null)
            movieView.detailsData = { ratingKey: "m1", type: "movie", title: longTitle, summary: "Movie description text" }
            app.currentTab = 3
            waitForRendering(movieView)
            var mTitle = findChild(movieView, "detailsTitle")
            var mCopyBtn = findChild(movieView, "detailsCopyTitleButton")
            var mEditor = findChild(movieView, "detailsTitleEditor")
            var mSummary = findChild(movieView, "detailsSummary")
            verify(mTitle !== null && mCopyBtn !== null && mEditor !== null && mSummary !== null, "MovieDetailsView copy controls must exist")
            compare(mTitle.lineCount, 2, "Long movie filename should wrap onto 2 lines")
            var mTitlePos = mTitle.mapToItem(movieView, 0, 0)
            var mBtnPos = mCopyBtn.mapToItem(movieView, 0, 0)
            var mExpectedLeft = Math.min(mTitle.contentWidth, mTitle.width) + 12
            verify(Math.abs((mBtnPos.x - mTitlePos.x) - mExpectedLeft) <= 4,
                   "Wrapped title copy button must hug rendered contentWidth (expected " + mExpectedLeft + ", got " + (mBtnPos.x - mTitlePos.x) + ")")
            verify(mBtnPos.x + mCopyBtn.width <= movieView.width, "Wrapped title copy button must stay inside movieView")
            var mTitleCenterY = mTitlePos.y + mTitle.height / 2
            var mBtnCenterY = mBtnPos.y + mCopyBtn.height / 2
            verify(Math.abs(mBtnCenterY - mTitleCenterY) <= 2,
                   "Copy button must align vertically with wrapped title block (delta " + (mBtnCenterY - mTitleCenterY) + ")")
            expectCopy(mCopyBtn, "textCopied", longTitle, function() { mouseClick(mCopyBtn) }, "Movie copy button must copy full untruncated filename")
            mEditor.select(0, 8)
            expectCopy(mEditor, "textCopied", "Resident", function() { verify(mEditor.copySelectionOrAll()) }, "Movie title editor must copy substring")
            mEditor.deselect()
            expectCopy(mSummary, "textCopied", "Movie description text", function() { verify(mSummary.copySelectionOrAll()) }, "Movie summary must be copyable")
            verify(mSummary.activeFocusOnTab, "Matched summary CopyableText must be keyboard-reachable via Tab")
            verify(!mEditor.activeFocusOnTab, "Heading editor must skip Tab stop (CopyIconButton handles keyboard copy)")

            // 1b. 3+ line elided title keeps ellipsis visible until actual selection, then floats unclipped without reflow
            var veryLongTitle = longTitle + "." + longTitle
            movieView.detailsData = { ratingKey: "m1b", type: "movie", title: veryLongTitle, summary: "Movie description text" }
            waitForRendering(movieView)
            verify(mTitle.truncated, "3+ line title must be elided/truncated")
            var headingBeforeSelectHeight = mTitle.parent.implicitHeight
            mouseClick(mEditor, 20, mEditor.height / 2, Qt.RightButton)
            var mTitleMenu = findChild(mEditor, "copyContextMenu")
            verify(mTitleMenu !== null)
            tryVerify(function() { return mTitleMenu.opened }, 2000, "Right-clicking elided title should open copyContextMenu")
            compare(mTitle.color, Qt.color("white"), "Opening menu without selection must keep elided Text visible")
            compare(mEditor.opacity, 0, "Opening menu without selection must keep editor hidden")
            var mTitleCopyItem = findChild(mTitleMenu, "copyTextMenuItem")
            expectCopy(mEditor, "textCopied", veryLongTitle, function() {
                clickMenuItem(mTitleMenu, mTitleCopyItem)
            }, "Elided title right-click Copy must copy full untruncated title")
            mEditor.select(0, 10)
            waitForRendering(movieView)
            compare(mEditor.opacity, 1, "Selecting text must reveal copy editor")
            compare(mEditor.clip, false, "Active selection editor must not hard-clip overflowing lines")
            verify(mEditor.height >= mEditor.contentHeight - 1, "Active selection editor must expand to contentHeight")
            compare(mTitle.parent.implicitHeight, headingBeforeSelectHeight, "Expanded selection overlay must not reflow heading implicitHeight")
            var expandedBtnPos = mCopyBtn.mapToItem(movieView, 0, 0)
            var expandedTitlePos = mTitle.mapToItem(movieView, 0, 0)
            verify(expandedBtnPos.x >= expandedTitlePos.x + mTitle.width + 10,
                   "Copy button must stay clear of expanded overlay border (btnX " + expandedBtnPos.x + ", titleRight " + (expandedTitlePos.x + mTitle.width) + ")")
            verify(expandedBtnPos.x + mCopyBtn.width <= movieView.width,
                   "Copy button must remain inside movieView during expanded overlay")
            mEditor.deselect()
            waitForRendering(movieView)
            compare(mTitle.color, Qt.color("white"), "Deselecting must restore elided Text")
            compare(mEditor.opacity, 0, "Deselecting must hide copy editor")

            // 1c. Unmatched movie notice must not be copyable
            movieView.detailsData = { ratingKey: "m_unmatched", type: "movie", title: "Unmatched.mkv", guid: "local://999", summary: "" }
            waitForRendering(movieView)
            verify(!mSummary.copyEnabled, "Unmatched movie notice must disable copyEnabled")

            // 2. SeriesDetailsView (tab 4)
            var seriesView = findChild(app, "seriesDetailsView")
            verify(seriesView !== null)
            seriesView.detailsData = { ratingKey: "s1", type: "show", title: "Severance", summary: "Series summary text" }
            app.currentTab = 4
            waitForRendering(seriesView)
            var sCopyBtn = findChild(seriesView, "seriesDetailsCopyTitleButton")
            var sEditor = findChild(seriesView, "seriesDetailsTitleEditor")
            var sSummary = findChild(seriesView, "seriesDetailsSummary")
            verify(sCopyBtn !== null && sEditor !== null && sSummary !== null, "SeriesDetailsView copy controls must exist")
            var sTitle = findChild(seriesView, "seriesDetailsTitle")
            verify(sTitle.contentWidth > 0 && sTitle.contentWidth < seriesView.width / 2,
                   "Short series title contentWidth should be compact, got " + sTitle.contentWidth)
            var sOffset = sCopyBtn.mapToItem(seriesView, 0, 0).x - sTitle.mapToItem(seriesView, 0, 0).x
            verify(sOffset >= sTitle.contentWidth + 8 && sOffset <= sTitle.contentWidth + 16,
                   "Copy button must hug short series title contentWidth (offset " + sOffset + ", contentWidth " + sTitle.contentWidth + ")")
            expectCopy(sCopyBtn, "textCopied", "Severance", function() { mouseClick(sCopyBtn) }, "Series copy button")
            expectCopy(sSummary, "textCopied", "Series summary text", function() { verify(sSummary.copySelectionOrAll()) }, "Series summary")

            // 3. SeasonDetailsView (tab 5) — also confirm passive tooltip doesn't block overlay checks
            var seasonView = findChild(app, "seasonDetailsView")
            verify(seasonView !== null)
            seasonView.detailsData = { ratingKey: "se1", type: "season", parentTitle: "Severance", title: "Season 1", summary: "Season summary text" }
            app.currentTab = 5
            waitForRendering(seasonView)
            var seCopyBtn = findChild(seasonView, "seasonDetailsCopyTitleButton")
            var seEditor = findChild(seasonView, "seasonDetailsTitleEditor")
            var seSummary = findChild(seasonView, "seasonDetailsSummary")
            verify(seCopyBtn !== null && seEditor !== null && seSummary !== null, "SeasonDetailsView copy controls must exist")
            expectCopy(seCopyBtn, "textCopied", "Severance - Season 1", function() { mouseClick(seCopyBtn) }, "Season copy button")
            verify(seCopyBtn.copied)
            verify(!app.hasActivePopupOrOverlay(), "Passive CopyIconButton tooltip must not block overlay/scroll checks")
            expectCopy(seSummary, "textCopied", "Season summary text", function() { verify(seSummary.copySelectionOrAll()) }, "Season summary")

            // 4. AlbumDetailsView (tab 9)
            var albumView = findChild(app, "albumDetailsView")
            verify(albumView !== null)
            albumView.detailsData = { ratingKey: "al1", type: "album", title: "Random Access Memories", parentTitle: "Daft Punk", summary: "Album summary text" }
            app.currentTab = 9
            waitForRendering(albumView)
            var alCopyBtn = findChild(albumView, "albumDetailsCopyTitleButton")
            var alTitle = findChild(albumView, "albumDetailsTitle")
            var alSummary = findChild(albumView, "albumDetailsSummary")
            verify(alCopyBtn !== null && alTitle !== null && alSummary !== null, "AlbumDetailsView copy controls must exist")
            expectCopy(alCopyBtn, "textCopied", "Random Access Memories", function() { mouseClick(alCopyBtn) }, "Album copy button")
            expectCopy(alSummary, "textCopied", "Album summary text", function() { verify(alSummary.copySelectionOrAll()) }, "Album summary")

            // 5. ArtistDetailsView (tab 8) — verify long-to-short title shrink hugs contentWidth
            var artistView = findChild(app, "artistDetailsView")
            verify(artistView !== null)
            artistView.detailsData = { ratingKey: "ar1", type: "artist", title: longTitle, summary: "Artist bio text" }
            app.currentTab = 8
            waitForRendering(artistView)
            var arCopyBtn = findChild(artistView, "artistDetailsCopyTitleButton")
            var arTitle = findChild(artistView, "artistDetailsTitle")
            var arSummary = findChild(artistView, "artistDetailsSummary")
            verify(arCopyBtn !== null && arTitle !== null && arSummary !== null, "ArtistDetailsView copy controls must exist")
            var arLongBtnX = arCopyBtn.mapToItem(artistView, 0, 0).x
            artistView.detailsData = { ratingKey: "ar1", type: "artist", title: "Daft Punk", summary: "Artist bio text" }
            waitForRendering(artistView)
            verify(arTitle.contentWidth > 0 && arTitle.contentWidth < artistView.width / 2,
                   "Short artist title contentWidth should be compact, got " + arTitle.contentWidth)
            var arShortBtnX = arCopyBtn.mapToItem(artistView, 0, 0).x
            verify(arShortBtnX < arLongBtnX - 100,
                   "Copy button must move left when title shrinks (long " + arLongBtnX + ", short " + arShortBtnX + ")")
            var arOffset = arShortBtnX - arTitle.mapToItem(artistView, 0, 0).x
            verify(arOffset >= arTitle.contentWidth + 8 && arOffset <= arTitle.contentWidth + 16,
                   "Copy button must hug short artist title contentWidth (offset " + arOffset + ", contentWidth " + arTitle.contentWidth + ")")
            // Verify short -> long growth expands non-elided heading cleanly
            artistView.detailsData = { ratingKey: "ar1", type: "artist", title: longTitle, summary: "Artist bio text" }
            waitForRendering(artistView)
            var arGrownBtnX = arCopyBtn.mapToItem(artistView, 0, 0).x
            verify(arGrownBtnX > arShortBtnX + 100,
                   "Copy button must move right when title grows (short " + arShortBtnX + ", grown " + arGrownBtnX + ")")
            artistView.detailsData = { ratingKey: "ar1", type: "artist", title: "Daft Punk", summary: "Artist bio text" }
            waitForRendering(artistView)
            expectCopy(arCopyBtn, "textCopied", "Daft Punk", function() { mouseClick(arCopyBtn) }, "Artist copy button")
            expectCopy(arSummary, "textCopied", "Artist bio text", function() { verify(arSummary.copySelectionOrAll()) }, "Artist summary")

            // 6. PlaylistDetailsView (tab 10) — button copies clean title without count/duration suffix
            var playlistView = findChild(app, "playlistDetailsView")
            verify(playlistView !== null)
            playlistView.detailsData = { ratingKey: "pl1", title: "Road Trip Mix", leafCount: 12, duration: 2700000 }
            app.currentTab = 10
            waitForRendering(playlistView)
            var plCopyBtn = findChild(playlistView, "playlistDetailsCopyTitleButton")
            var plTitle = findChild(playlistView, "playlistDetailsTitle")
            verify(plCopyBtn !== null && plTitle !== null, "PlaylistDetailsView copy controls must exist")
            expectCopy(plCopyBtn, "textCopied", "Road Trip Mix", function() { mouseClick(plCopyBtn) }, "Playlist copy button must copy clean title without count/duration")
            expectCopy(plTitle, "textCopied", "Road Trip Mix", function() { verify(plTitle.copySelectionOrAll()) }, "Playlist heading unselected copy should copy clean title")
            plTitle.select(0, 9)
            expectCopy(plTitle, "textCopied", "Road Trip", function() { verify(plTitle.copySelectionOrAll()) }, "Playlist heading substring copy should copy selected substring")
            plTitle.deselect()
            verify(plTitle.text.indexOf("Road Trip Mix") === 0 && plTitle.text.indexOf("(12)") !== -1)

            // Null detailsData disables CopyIconButton and CopyableText rather than copying "Unknown ..." placeholders
            albumView.detailsData = null
            verify(!alCopyBtn.enabled, "Album copy button must disable when detailsData is null")
            verify(!alTitle.copyEnabled, "Album title copyEnabled must be false when detailsData is null")
            artistView.detailsData = null
            verify(!arCopyBtn.enabled, "Artist copy button must disable when detailsData is null")
            verify(!arTitle.copyEnabled, "Artist title copyEnabled must be false when detailsData is null")
            playlistView.detailsData = null
            verify(!plCopyBtn.enabled, "Playlist copy button must disable when detailsData is null")
            verify(!plTitle.copyEnabled, "Playlist title copyEnabled must be false when detailsData is null")
        }

        function test_context_menus_copy_title_across_posters_music_and_queue() {
            var toast = findChild(app, "copyToast")
            verify(toast !== null, "copyToast should exist")

            // 1. MoviePosterDelegate contextMenu (all 5 poster types + preserving existing indices)
            var collectionView = findChild(app, "collectionMoviesView")
            var grid = findChild(collectionView, "collectionMoviesGrid")
            verify(collectionView !== null && grid !== null)
            var origModel = collectionView.collectionMoviesModel
            collectionView.collectionMoviesModel = testPosterModel
            try {
                app.currentTab = 2
                grid.forceLayout()
                waitForRendering(grid)
                var expectedPosterTitles = [
                    "Inception",
                    "Random Access Memories",
                    "Road Trip Mix",
                    "Severance - Season 1",
                    "Severance - S1 E1 - Good News About Hell"
                ]
                for (var pi = 0; pi < expectedPosterTitles.length; pi++) {
                    var poster = grid.itemAtIndex(pi)
                    verify(poster !== null, "Poster delegate " + pi + " should exist")
                    var posterMenu = findChild(poster, "contextMenu")
                    verify(posterMenu !== null, "Poster contextMenu should exist")
                    if (pi === 0) {
                        compare(posterMenu.itemAt(0).objectName, "detailsMenuItem")
                        var posterCopyIdx = -1
                        var posterDeleteIdx = -1
                        for (var pmi = 0; pmi < posterMenu.count; pmi++) {
                            var pmItem = posterMenu.itemAt(pmi)
                            if (pmItem && pmItem.objectName === "copyTitleMenuItem") posterCopyIdx = pmi
                            if (pmItem && pmItem.objectName === "deleteCollectionMenuItem") posterDeleteIdx = pmi
                        }
                        verify(posterCopyIdx !== -1 && posterDeleteIdx !== -1 && posterCopyIdx < posterDeleteIdx, "copyTitleMenuItem must appear before deleteCollectionMenuItem")
                        var posterDeleteItem = findChild(posterMenu, "deleteCollectionMenuItem")
                        var posterCopyColorItem = findChild(posterMenu, "copyTitleMenuItem")
                        verify(posterDeleteItem !== null && posterCopyColorItem !== null && posterDeleteItem.contentItem.color.toString() !== posterCopyColorItem.contentItem.color.toString(), "deleteCollectionMenuItem color must be distinct from Copy Title")
                    }
                    var copyPosterItem = findChild(posterMenu, "copyTitleMenuItem")
                    verify(copyPosterItem !== null && copyPosterItem.text === "Copy Title")
                    mouseClick(poster, poster.width / 2, poster.height / 2, Qt.RightButton)
                    expectCopy(app, "clipboardCopied", expectedPosterTitles[pi], function() {
                        clickMenuItem(posterMenu, copyPosterItem)
                    }, "Poster " + pi + " Copy Title")
                    verify(toast.visible, "copyToast should be visible after poster Copy Title")
                    verify(!app.hasActivePopupOrOverlay(), "copyToast must not block overlay/scroll checks")
                }
            } finally {
                collectionView.collectionMoviesModel = origModel
            }

            // 2. MusicBrowserView menus (track, folder, playlist) via real right-clicks — preserve index 0 ("Add to Queue")
            var musicView = findChild(app, "musicBrowserView")
            verify(musicView !== null)
            var trackMenu = findChild(musicView, "trackContextMenu")
            var folderMenu = findChild(musicView, "contextMenu")
            var plMenu = findChild(musicView, "plContextMenu")
            var treeList = findChild(musicView, "musicTreeView")
            var plList = findChild(musicView, "plexPlaylistsListView")
            verify(trackMenu !== null && folderMenu !== null && plMenu !== null && treeList !== null && plList !== null)

            var queueView = findChild(musicView, "playlistQueueView")
            var origTreeModelCount = treeList.model.count
            var origPlModelCount = plList.model.count
            app.currentTab = 7
            musicView.libraryTab = 0
            musicView.leftViewMode = 0
            if (queueView) queueView._playlistsGen++
            treeList.model.clear()
            treeList.model.append({
                title: "TranceNova Mixes",
                isFolder: true,
                parentId: "f1",
                nodeId: "n_f1",
                depth: 0,
                expanded: false,
                album: "",
                artist: "",
                mediaUrl: "",
                duration: 0
            })
            treeList.model.append({
                title: "Starboy",
                isFolder: false,
                parentId: "f1",
                nodeId: "t1",
                depth: 1,
                expanded: false,
                album: "Starboy",
                artist: "The Weeknd",
                mediaUrl: "http://127.0.0.1:0/starboy.mp3",
                duration: 230000
            })
            plList.model.clear()
            plList.model.append({
                ratingKey: "pl1",
                title: "Late Night Vibes"
            })
            try {
                waitForRendering(musicView)
                treeList.forceLayout()

                var folderDel = treeList.itemAtIndex(0)
                var trackDel = treeList.itemAtIndex(1)
                verify(folderDel !== null && trackDel !== null, "Tree folder and track delegates should exist")

                compare(folderMenu.itemAt(0).text, "Add to Queue")
                mouseClick(folderDel, 40, folderDel.height / 2, Qt.RightButton)
                tryVerify(function() { return folderMenu.opened }, 2000, "Right-clicking folder should open contextMenu")
                var folderCopyItem = findChild(folderMenu, "folderCopyTitleMenuItem")
                verify(folderCopyItem !== null && folderCopyItem.text === "Copy Title")
                expectCopy(app, "clipboardCopied", "TranceNova Mixes", function() {
                    clickMenuItem(folderMenu, folderCopyItem)
                }, "Folder context menu Copy Title")

                compare(trackMenu.itemAt(0).text, "Add to Queue")
                mouseClick(trackDel, 40, trackDel.height / 2, Qt.RightButton)
                tryVerify(function() { return trackMenu.opened }, 2000, "Right-clicking track should open trackContextMenu")
                var trackCopyItem = findChild(trackMenu, "trackCopyTitleMenuItem")
                verify(trackCopyItem !== null && trackCopyItem.text === "Copy Title")
                expectCopy(app, "clipboardCopied", "Starboy", function() {
                    clickMenuItem(trackMenu, trackCopyItem)
                }, "Track context menu Copy Title")

                musicView.leftViewMode = 1
                waitForRendering(musicView)
                plList.forceLayout()
                var plDel = plList.itemAtIndex(0)
                verify(plDel !== null, "Playlist delegate should exist")
                compare(plMenu.itemAt(0).text, "Add to Queue")
                mouseClick(plDel, 40, plDel.height / 2, Qt.RightButton)
                tryVerify(function() { return plMenu.opened }, 2000, "Right-clicking playlist should open plContextMenu")
                var plCopyIdx = -1
                var plDeleteIdx = -1
                for (var pli = 0; pli < plMenu.count; pli++) {
                    var pItem = plMenu.itemAt(pli)
                    if (pItem && pItem.objectName === "plContextMenuCopyTitle") plCopyIdx = pli
                    if (pItem && pItem.objectName === "plContextMenuDelete") plDeleteIdx = pli
                }
                verify(plCopyIdx !== -1 && plDeleteIdx !== -1 && plCopyIdx < plDeleteIdx, "plContextMenuCopyTitle must appear before plContextMenuDelete")
                var plDeleteItem = findChild(plMenu, "plContextMenuDelete")
                var plCopyItem = findChild(plMenu, "plContextMenuCopyTitle")
                verify(plCopyItem !== null && plCopyItem.text === "Copy Title")
                verify(plDeleteItem !== null && plDeleteItem.contentItem.color.toString() !== plCopyItem.contentItem.color.toString(), "plContextMenuDelete color must be distinct from Copy Title")
                expectCopy(app, "clipboardCopied", "Late Night Vibes", function() {
                    clickMenuItem(plMenu, plCopyItem)
                }, "Playlist context menu Copy Title")
            } finally {
                if (origTreeModelCount === 0) treeList.model.clear()
                if (origPlModelCount === 0) plList.model.clear()
            }

            // 3. PlaylistQueueView context menu via real right-click on first track
            var queueList = findChild(musicView, "musicPlaylistView")
            verify(queueView !== null && queueList !== null)
            queueView.playlistModel.clear()
            queueView.playlistModel.append({
                ratingKey: "tr1",
                title: "Midnight City",
                artist: "M83",
                album: "Hurry Up, We're Dreaming",
                mediaUrl: "http://127.0.0.1:0/midnight.mp3",
                duration: 243000,
                isSelected: false
            })
            try {
                app.currentTab = 7
                waitForRendering(musicView)
                queueList.forceLayout()
                var queueTrackDel = queueList.itemAtIndex(0)
                verify(queueTrackDel !== null, "Queue delegate should exist")
                mouseClick(queueTrackDel, 40, queueTrackDel.height / 2, Qt.RightButton)
                var queueMenu = findChild(queueTrackDel, "playlistItemContextMenu")
                verify(queueMenu !== null, "playlistItemContextMenu should exist")
                tryVerify(function() { return queueMenu.opened }, 2000, "Right-clicking queue track should open menu")
                var queueCopyIdx = -1
                var queueDeleteIdx = -1
                for (var qi = 0; qi < queueMenu.count; qi++) {
                    var qItem = queueMenu.itemAt(qi)
                    if (qItem && qItem.objectName === "queueCopyTitleMenuItem") queueCopyIdx = qi
                    if (qItem && qItem.text === "Delete") queueDeleteIdx = qi
                }
                verify(queueCopyIdx !== -1 && queueDeleteIdx !== -1 && queueCopyIdx < queueDeleteIdx, "queueCopyTitleMenuItem must appear before Delete")
                var queueDeleteItem = queueMenu.itemAt(queueDeleteIdx)
                var queueCopyItem = findChild(queueMenu, "queueCopyTitleMenuItem")
                verify(queueCopyItem !== null && queueCopyItem.text === "Copy Title")
                verify(queueDeleteItem !== null && queueDeleteItem.contentItem.color.toString() !== queueCopyItem.contentItem.color.toString(), "Queue Delete item color must be distinct from Copy Title")
                expectCopy(app, "clipboardCopied", "Midnight City", function() {
                    clickMenuItem(queueMenu, queueCopyItem)
                }, "Queue context menu Copy Title")
            } finally {
                queueView.playlistModel.clear()
            }
        }
    }
}
