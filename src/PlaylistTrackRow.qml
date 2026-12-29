import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexDetailsHelper.js" as PlexDetailsHelper

Item {
    id: rowRoot

    property var queueView: null
    property var queueModel: null
    property var listView: null
    property var columnContainer: null
    property var rootApp: null
    property int rowIndex: -1
    property var rowModel: null

    signal locateTrackInTreeRequested(string ratingKey)

    width: listView ? listView.width : 0
    height: 50 + ((listView && listView.hoveredDropIndex === rowIndex) ? 40 : 0)

    Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }

    property bool isContextMenuOpen: false
    readonly property bool isRowHighlighted: isContextMenuOpen || !!(rowModel && rowModel.isSelected) || !!(listView && listView.currentIndex === rowIndex)

    property bool isPlayingTrack: {
        var pw = queueView ? queueView.resolvedPlayerView : null;
        if (!pw || !rowModel) return false;
        return pw.currentMediaUrl === rowModel.mediaUrl && rowIndex === queueView.currentlyPlayingIndex;
    }

    Rectangle {
        width: parent.width
        height: 40
        y: 0
        visible: !!(listView && listView.hoveredDropIndex === rowIndex)
        color: "transparent"
        Rectangle {
            width: parent.width - 20
            height: 2
            anchors.centerIn: parent
            color: rootApp ? rootApp.plexOrange : Theme.accent
        }
    }

    Rectangle {
        objectName: "trackRowBackground"
        width: parent.width
        height: 50
        y: (listView && listView.hoveredDropIndex === rowIndex) ? 40 : 0
        color: rowRoot.isRowHighlighted
            ? Theme.bgSelected
            : (isPlayingTrack ? Theme.accentBg : (rowIndex % 2 === 0 ? Theme.bgElevated : Theme.bgSurface))
        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
    }

    RowLayout {
        height: 50
        y: (listView && listView.hoveredDropIndex === rowIndex) ? 40 : 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }

        Text {
            text: (isPlayingTrack ? "🔊 " : "🎵 ") + (rowModel ? rowModel.title : "")
            color: isPlayingTrack ? (rootApp ? rootApp.plexOrange : Theme.accent) : Theme.textPrimary
            Layout.fillWidth: true
            Layout.preferredWidth: columnContainer ? columnContainer.width * columnContainer.colTitleWidth : 200
            font.pixelSize: 16
            font.bold: isPlayingTrack
            elide: Text.ElideRight
        }
        Text {
            text: (rowModel && rowModel.album) ? rowModel.album : ""
            color: rowRoot.isRowHighlighted ? Theme.textPrimary : Theme.textSecondary
            Layout.preferredWidth: columnContainer ? columnContainer.width * columnContainer.colAlbumWidth : 120
            font.pixelSize: 14
            elide: Text.ElideRight
        }
        Text {
            text: (rowModel && rowModel.artist) ? rowModel.artist : ""
            color: rowRoot.isRowHighlighted ? Theme.textPrimary : Theme.textSecondary
            Layout.preferredWidth: columnContainer ? columnContainer.width * columnContainer.colArtistWidth : 100
            font.pixelSize: 14
            elide: Text.ElideRight
        }
        Text {
            text: (rowModel && rowModel.duration) ? PlexDetailsHelper.formatTime(rowModel.duration / 1000) : "00:00"
            color: rowRoot.isRowHighlighted ? Theme.textPrimary : Theme.textSecondary
            Layout.preferredWidth: columnContainer ? columnContainer.width * columnContainer.colTimeWidth : 60
            font.pixelSize: 14
        }
    }

    MouseArea {
        objectName: "itemMouseArea"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function(mouse) {
            if (!queueView || !queueModel || !listView) return;
            queueView.forceActiveFocus();
            if (mouse.button === Qt.LeftButton) {
                if (mouse.modifiers & Qt.ControlModifier) {
                    var curSel = (rowModel && rowModel.isSelected) || false;
                    queueModel.setProperty(rowIndex, "isSelected", !curSel);
                    queueView.selectionAnchor = -1;
                    listView.currentIndex = rowIndex;
                } else if (mouse.modifiers & Qt.ShiftModifier) {
                    queueView.selectRangeTo(rowIndex);
                } else {
                    queueView.selectionAnchor = -1;
                    for (var k = 0; k < queueModel.count; k++) {
                        queueModel.setProperty(k, "isSelected", false);
                    }
                    listView.currentIndex = rowIndex;
                }
            }
            if (mouse.button === Qt.RightButton) {
                if (!rowModel || !rowModel.isSelected) {
                    queueView.selectionAnchor = -1;
                    for (var k2 = 0; k2 < queueModel.count; k2++) {
                        queueModel.setProperty(k2, "isSelected", false);
                    }
                    queueModel.setProperty(rowIndex, "isSelected", true);
                    listView.currentIndex = rowIndex;
                }
                isContextMenuOpen = true;
                var pt = mapToItem(null, mouse.x, mouse.y);
                var clickedItem = queueModel.get(rowIndex);
                playlistItemContextMenu.trackRatingKey = clickedItem ? (clickedItem.ratingKey || "") : "";
                playlistItemContextMenu.trackTitle = (clickedItem && clickedItem.title) ? clickedItem.title : "";
                playlistItemContextMenu.clickX = pt.x;
                playlistItemContextMenu.clickY = pt.y;
                queueView.fetchLatestPlaylist();
                playlistItemContextMenu.popup();
            }
        }
        onDoubleClicked: function(mouse) {
            if (mouse.button === Qt.LeftButton && queueView) {
                queueView.playTrackAtIndex(rowIndex);
            }
        }
    }

    FlexMenu {
        id: playlistItemContextMenu
        objectName: "playlistItemContextMenu"
        menuMinWidth: 220
        property string trackRatingKey: ""
        property string trackTitle: ""
        property real clickX: 0
        property real clickY: 0
        onClosed: {
            isContextMenuOpen = false;
        }
        FlexMenuItem {
            objectName: "showInTreeMenuItem"
            text: "Show in TreeView"
            visible: !!(queueView && !queueView.isAlbumMode)
            enabled: visible
            onTriggered: {
                rowRoot.locateTrackInTreeRequested(playlistItemContextMenu.trackRatingKey);
            }
        }
        FlexMenuItem {
            objectName: "detailsMenuItem"
            text: "Details"
            onTriggered: {
                if (queueView) {
                    queueView.openTrackDetails(playlistItemContextMenu.trackRatingKey, playlistItemContextMenu.clickX, playlistItemContextMenu.clickY);
                }
            }
        }
        FlexMenuItem {
            objectName: "appendLatestContextMenuBtn"
            visible: !!(queueView && queueView.latestPlaylistId !== "")
            text: queueView ? ("Append to \"" + queueView.latestPlaylistTitle + "\" Playlist") : ""
            onTriggered: {
                if (queueView) {
                    var keysStr = queueView.getSelectedOrCurrentRatingKeys();
                    queueView.appendQueueToPlaylist(queueView.latestPlaylistId, keysStr);
                }
            }
        }
        FlexMenuItem {
            objectName: "appendContextMenuBtn"
            text: "Append to Playlist"
            onTriggered: {
                if (queueView) {
                    queueView.openSaveQueueDialogForItems(queueView.getSelectedOrCurrentRatingKeys());
                }
            }
        }
        FlexMenuItem {
            objectName: "queueCopyTitleMenuItem"
            text: "Copy Title"
            onTriggered: {
                if (rootApp && rootApp.copyToClipboard) {
                    rootApp.copyToClipboard(playlistItemContextMenu.trackTitle);
                }
            }
        }
        FlexMenuItem {
            text: "Delete"
            danger: true
            visible: !!(queueView && !queueView.isAlbumMode)
            enabled: visible
            onTriggered: {
                if (queueView) {
                    queueView.deleteSelectedItems();
                }
            }
        }
    }
}
