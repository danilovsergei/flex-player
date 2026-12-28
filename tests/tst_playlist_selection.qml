import QtQuick
import QtTest
import "../src"

Item {
    width: 900
    height: 600

    PlaylistQueueView {
        id: queue
        anchors.fill: parent
        isAlbumMode: false
    }

    TestCase {
        name: "PlaylistSelectionTest"
        when: windowShown

        readonly property color selectedColor: "#444444"

        function playlistView() {
            var view = findChild(queue, "musicPlaylistView")
            verify(view !== null, "musicPlaylistView should exist")
            return view
        }

        function delegateAt(idx) {
            var view = playlistView()
            view.forceLayout()
            var del = view.itemAtIndex(idx)
            verify(del !== null, "Delegate should exist at index " + idx)
            return del
        }

        function rowColor(idx) {
            var bg = findChild(delegateAt(idx), "trackRowBackground")
            verify(bg !== null, "trackRowBackground should exist at index " + idx)
            return bg.color
        }

        function verifySelectionState(selectedIndices, currentIdx, label) {
            var view = playlistView()
            waitForRendering(queue)
            compare(view.currentIndex, currentIdx, label + ": currentIndex mismatch")
            for (var i = 0; i < queue.playlistModel.count; i++) {
                var expected = selectedIndices.indexOf(i) !== -1
                compare(queue.playlistModel.get(i).isSelected, expected, label + ": isSelected mismatch at row " + i)
                var isHighlighted = rowColor(i).toString() === selectedColor.toString()
                compare(isHighlighted, expected || i === currentIdx, label + ": visual highlight mismatch at row " + i)
            }
        }

        function init() {
            queue._isLoadingPlaylist = true
            queue.playlistModel.clear()
            for (var i = 0; i < 5; i++) {
                queue.playlistModel.append({
                    "title": "Track " + i,
                    "album": "Album",
                    "artist": "Artist",
                    "mediaUrl": "file:///track" + i + ".mp3",
                    "duration": 180000,
                    "isSelected": false,
                    "ratingKey": "t" + i
                })
            }
            queue._isLoadingPlaylist = false
            var view = playlistView()
            view.currentIndex = 0
            view.forceLayout()
            waitForRendering(queue)
        }

        function test_shift_down_then_shift_up_unselects_model_and_visuals() {
            var view = playlistView()
            view.currentIndex = 1
            waitForRendering(queue)

            queue.triggerShortcut("Shift+Down")
            queue.triggerShortcut("Shift+Down")
            verifySelectionState([1, 2, 3], 3, "after Shift+Down x2")

            queue.triggerShortcut("Shift+Up")
            verifySelectionState([1, 2], 2, "after Shift+Up once")

            queue.triggerShortcut("Shift+Up")
            verifySelectionState([1], 1, "after Shift+Up back to anchor")

            queue.triggerShortcut("Shift+Up")
            verifySelectionState([0, 1], 0, "after Shift+Up crossing above anchor")

            queue.triggerShortcut("Shift+Down")
            verifySelectionState([1], 1, "after Shift+Down returning to anchor")
        }

        function test_shift_click_expands_and_shrinks_around_anchor_and_delete() {
            var area1 = findChild(delegateAt(1), "itemMouseArea")
            var area4 = findChild(delegateAt(4), "itemMouseArea")
            var area2 = findChild(delegateAt(2), "itemMouseArea")
            verify(area1 !== null && area4 !== null && area2 !== null, "itemMouseArea should exist")

            mouseClick(area1, area1.width / 2, area1.height / 2, Qt.LeftButton, Qt.NoModifier)
            verifySelectionState([], 1, "after plain click on row 1")

            mouseClick(area4, area4.width / 2, area4.height / 2, Qt.LeftButton, Qt.ShiftModifier)
            verifySelectionState([1, 2, 3, 4], 4, "after Shift+Click row 4")

            mouseClick(area2, area2.width / 2, area2.height / 2, Qt.LeftButton, Qt.ShiftModifier)
            verifySelectionState([1, 2], 2, "after Shift+Click row 2")

            queue.triggerShortcut("Delete")
            compare(queue.playlistModel.count, 3, "Delete should remove only the 2 selected tracks")
            compare(queue.playlistModel.get(0).title, "Track 0")
            compare(queue.playlistModel.get(1).title, "Track 3")
            compare(queue.playlistModel.get(2).title, "Track 4")
            compare(queue.selectionAnchor, -1, "Delete should reset selectionAnchor")
        }

        function test_anchor_resets_on_navigation_ctrl_click_ctrl_a_and_model_change() {
            var area1 = findChild(delegateAt(1), "itemMouseArea")
            var area2 = findChild(delegateAt(2), "itemMouseArea")
            var area4 = findChild(delegateAt(4), "itemMouseArea")
            verify(area1 !== null && area2 !== null && area4 !== null, "itemMouseArea should exist")

            mouseClick(area1, area1.width / 2, area1.height / 2, Qt.LeftButton, Qt.NoModifier)
            queue.triggerShortcut("Shift+Down")
            queue.triggerShortcut("Shift+Down")
            queue.triggerShortcut("Shift+Up")
            verifySelectionState([1, 2], 2, "after Shift+Down x2 then Shift+Up")

            queue.triggerShortcut("Up")
            verifySelectionState([], 1, "after plain Up reset")
            compare(queue.selectionAnchor, -1, "Plain Up should reset selectionAnchor")

            queue.triggerShortcut("Shift+Down")
            verifySelectionState([1, 2], 2, "after Shift+Down from new anchor")

            queue.triggerShortcut("Down")
            verifySelectionState([], 3, "after plain Down reset")
            compare(queue.selectionAnchor, -1, "Plain Down should reset selectionAnchor")

            mouseClick(area2, area2.width / 2, area2.height / 2, Qt.LeftButton, Qt.ControlModifier)
            compare(queue.selectionAnchor, -1, "Ctrl+Click should reset selectionAnchor")
            mouseClick(area4, area4.width / 2, area4.height / 2, Qt.LeftButton, Qt.ShiftModifier)
            verifySelectionState([2, 3, 4], 4, "after Shift+Click from Ctrl+Clicked row 2")

            queue.triggerShortcut("Ctrl+A")
            verifySelectionState([0, 1, 2, 3, 4], 4, "after Ctrl+A")
            compare(queue.selectionAnchor, -1, "Ctrl+A should reset selectionAnchor")

            playlistView().currentIndex = 1
            queue.triggerShortcut("Shift+Down")
            compare(queue.selectionAnchor, 1, "Shift+Down should set selectionAnchor to 1")
            queue.playlistModel.insert(0, {
                "title": "Inserted",
                "album": "Album",
                "artist": "Artist",
                "mediaUrl": "file:///ins.mp3",
                "duration": 180000,
                "isSelected": false,
                "ratingKey": "ins"
            })
            compare(queue.selectionAnchor, -1, "Model insertion above anchor should reset selectionAnchor")
        }

        function test_external_index_negative_shift_and_right_click_anchor_behavior() {
            var view = playlistView()
            view.currentIndex = 1
            queue.triggerShortcut("Shift+Down")
            compare(queue.selectionAnchor, 1, "Shift+Down should set selectionAnchor to 1")
            view.currentIndex = 4
            compare(queue.selectionAnchor, -1, "External currentIndex change should reset active selectionAnchor")

            view.currentIndex = -1
            queue.triggerShortcut("Shift+Down")
            compare(queue.selectionAnchor, 0, "Shift+Down from -1 should anchor at 0")
            verifySelectionState([0], 0, "Shift+Down from currentIndex -1")

            view.currentIndex = 1
            queue.triggerShortcut("Shift+Down")
            compare(queue.selectionAnchor, 1, "Shift+Down should set selectionAnchor to 1 before right-click checks")

            var area2 = findChild(delegateAt(2), "itemMouseArea")
            var area4 = findChild(delegateAt(4), "itemMouseArea")
            verify(area2 !== null && area4 !== null, "itemMouseArea should exist at rows 2 and 4")

            mouseClick(area2, area2.width / 2, area2.height / 2, Qt.RightButton, Qt.NoModifier)
            var menu2 = findChild(delegateAt(2), "playlistItemContextMenu")
            verify(menu2 !== null, "playlistItemContextMenu should exist at row 2")
            menu2.close()
            compare(queue.selectionAnchor, 1, "Right-click on selected row should preserve selectionAnchor")
            verifySelectionState([1, 2], 2, "after right-click on already-selected row 2")

            mouseClick(area4, area4.width / 2, area4.height / 2, Qt.RightButton, Qt.NoModifier)
            var menu4 = findChild(delegateAt(4), "playlistItemContextMenu")
            verify(menu4 !== null, "playlistItemContextMenu should exist at row 4")
            menu4.close()
            compare(queue.selectionAnchor, -1, "Right-click on unselected row should reset selectionAnchor")
            verifySelectionState([4], 4, "after right-click on unselected row 4")
        }
    }
}
