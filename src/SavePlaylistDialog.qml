import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Popup {
    id: root
    objectName: "saveQueueDialog"

    property var playlistsModel: null
    property string selectedPlaylistId: ""
    property string selectedPlaylistTitle: ""
    property bool isSelectionMode: false
    property string targetKeys: ""

    signal createPlaylistRequested(string title, string targetKeys)
    signal replacePlaylistRequested(string playlistId, string targetKeys)
    signal appendPlaylistRequested(string playlistId, string targetKeys)

    onOpened: {
        playlistNameInput.text = "";
        selectedPlaylistId = "";
        selectedPlaylistTitle = "";
        existingPlaylistsView.forceLayout();
    }

    anchors.centerIn: parent
    width: 400
    height: 550
    modal: true
    focus: true
    padding: 0
    background: Rectangle {
        color: Theme.bgBase
        border.color: Theme.border
        radius: 8
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 15

        Text {
            text: root.isSelectionMode ? "Append or Create playlist" : "Save Queue to Playlist"
            color: "white"
            font.pixelSize: 18
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            height: 40
            color: Theme.bgElevated
            radius: 4
            border.color: Theme.border

            TextInput {
                id: playlistNameInput
                objectName: "playlistNameInput"
                anchors.fill: parent
                anchors.margins: 10
                color: "white"
                verticalAlignment: TextInput.AlignVCenter
                font.pixelSize: 14
                clip: true

                onTextChanged: {
                    if (text !== root.selectedPlaylistTitle) {
                        root.selectedPlaylistId = "";
                        root.selectedPlaylistTitle = "";
                    }
                }

                Text {
                    text: "Search or enter playlist name..."
                    color: Theme.textMuted
                    font.pixelSize: 14
                    visible: parent.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        ListView {
            id: existingPlaylistsView
            objectName: "existingPlaylistsView"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.playlistsModel

            ScrollBar.vertical: ScrollBar {
                active: hovered || existingPlaylistsView.moving
                policy: ScrollBar.AsNeeded
                background: Rectangle { color: "transparent" }
                contentItem: Rectangle {
                    implicitWidth: 6
                    radius: 3
                    color: parent.active ? Theme.overlayMedium : Theme.overlaySubtle
                }
            }

            delegate: ItemDelegate {
                objectName: "plOpt_" + model.ratingKey
                property string searchText: playlistNameInput.text
                property string myTitle: model.title !== undefined ? model.title : ""
                property bool match: searchText === "" || (myTitle !== "" && myTitle.toLowerCase().indexOf(searchText.toLowerCase()) !== -1)
                width: ListView.view.width
                height: match ? 50 : 0
                visible: match
                text: myTitle !== "" ? myTitle : "Unnamed Playlist"

                contentItem: Text {
                    text: parent.text
                    color: "white"
                    font.pixelSize: 14
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 10
                    elide: Text.ElideRight
                    font.bold: root.selectedPlaylistId === model.ratingKey
                }

                background: Rectangle {
                    color: root.selectedPlaylistId === model.ratingKey ? Theme.bgSelected : (parent.hovered ? Theme.bgHover : "transparent")
                    radius: 4
                }

                onClicked: {
                    root.selectedPlaylistId = model.ratingKey;
                    root.selectedPlaylistTitle = model.title;
                    playlistNameInput.text = model.title;
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            visible: playlistNameInput.text !== "" || root.selectedPlaylistId !== ""

            RowLayout {
                anchors.fill: parent
                spacing: 10

                FlexButton {
                    id: createPlaylistBtn
                    objectName: "createPlaylistBtn"
                    variant: "primary"
                    text: "Save as New Playlist"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    font.pixelSize: 14
                    buttonRadius: 6
                    visible: root.selectedPlaylistId === "" && playlistNameInput.text !== ""
                    onClicked: {
                        if (playlistNameInput.text !== "") {
                            root.createPlaylistRequested(playlistNameInput.text, root.targetKeys);
                            root.close();
                        }
                    }
                }

                FlexButton {
                    id: replacePlaylistBtn
                    objectName: "replacePlaylistBtn"
                    variant: "primary"
                    text: "Update Playlist"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    font.pixelSize: 14
                    buttonRadius: 6
                    visible: root.selectedPlaylistId !== "" && !root.isSelectionMode
                    onClicked: {
                        root.replacePlaylistRequested(root.selectedPlaylistId, root.targetKeys);
                        root.close();
                    }
                }

                FlexButton {
                    id: appendPlaylistBtn
                    objectName: "appendPlaylistBtn"
                    variant: "secondary"
                    text: "Append to Playlist"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    font.pixelSize: 14
                    buttonRadius: 6
                    visible: root.selectedPlaylistId !== ""
                    onClicked: {
                        root.appendPlaylistRequested(root.selectedPlaylistId, root.targetKeys);
                        root.close();
                    }
                }
            }
        }
    }
}
