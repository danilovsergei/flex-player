import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: sidebarRoot
    color: Theme.bgSurface

    property var treeDataModel: null
    property var playlistsDataModel: null
    property var appSettings: null
    property var globalOverlay: null
    property int leftViewMode: 0

    property alias treeListView: treeListView
    property alias plexPlaylistsListView: plexPlaylistsListView

    signal folderToggled(int rowIndex, bool expanded, string parentId, int depth, string nodeId)
    signal trackDoubleClicked(var trackNode)
    signal trackSingleClicked(var trackNode)
    signal folderContextMenuRequested(string folderId, string folderTitle)
    signal trackContextMenuRequested(var trackNode)
    signal playlistContextMenuRequested(string playlistId, string playlistTitle)
    signal leftViewModeRequested(int mode)

    FlexWheelHandler {
        objectName: "musicTreeWheelHandler"
        parent: treeListView
        appSettings: sidebarRoot.appSettings
    }

    FlexWheelHandler {
        objectName: "plexPlaylistsWheelHandler"
        parent: plexPlaylistsListView
        appSettings: sidebarRoot.appSettings
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            Layout.margins: 10

            Button {
                objectName: "foldersTabButton"
                Accessible.name: "Folders"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                hoverEnabled: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    color: sidebarRoot.leftViewMode === 0 ? Theme.bgSelected : (parent.hovered ? Theme.bgHover : "transparent")
                    radius: 4
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Image {
                            source: Qt.resolvedUrl("../assets/folder.svg")
                            width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "Folders"
                            color: Theme.textPrimary
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
                onClicked: sidebarRoot.leftViewModeRequested(0)
            }

            Button {
                objectName: "playlistsTabButton"
                Accessible.name: "Playlists"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                hoverEnabled: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    color: sidebarRoot.leftViewMode === 1 ? Theme.bgSelected : (parent.hovered ? Theme.bgHover : "transparent")
                    radius: 4
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Image {
                            source: Qt.resolvedUrl("../assets/list-ul.svg")
                            width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "Playlists"
                            color: Theme.textPrimary
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
                onClicked: sidebarRoot.leftViewModeRequested(1)
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: sidebarRoot.leftViewMode

            ListView {
                id: treeListView
                objectName: "musicTreeView"
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: sidebarRoot.treeDataModel
                clip: true
                Layout.margins: 10

                ScrollBar.vertical: ScrollBar {
                    active: hovered || treeListView.moving
                    policy: ScrollBar.AsNeeded
                    background: Rectangle { color: "transparent" }
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.active ? Theme.overlayMedium : Theme.overlaySubtle
                    }
                }

                delegate: Item {
                    width: treeListView.width
                    height: 40

                    Rectangle {
                        anchors.fill: parent
                        color: treeListView.currentIndex === index ? Theme.bgSelected : (mouseArea.containsMouse ? Theme.bgHover : "transparent")
                        radius: 4

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: model.depth * 20
                            spacing: 10

                            Text {
                                objectName: "treeNodeIcon"
                                text: model.isFolder ? (model.expanded ? "-" : "+") : "🎵"
                                color: Theme.textPrimary
                                font.pixelSize: 16
                            }

                            Text {
                                text: model.title
                                color: Theme.textPrimary
                                font.pixelSize: 16
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: mouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton

                            drag.target: dragProxyItem

                            function snapshotNode() {
                                return {
                                    nodeId: model.nodeId || "",
                                    title: model.title || "",
                                    album: model.album !== undefined ? model.album : "",
                                    artist: model.artist !== undefined ? model.artist : "",
                                    mediaUrl: model.mediaUrl || "",
                                    duration: model.duration || 0
                                };
                            }

                            onPressed: function(mouse) {
                                treeListView.currentIndex = index;
                                treeListView.forceActiveFocus();
                                if (sidebarRoot.globalOverlay) {
                                    sidebarRoot.globalOverlay.activeDragItem = dragProxyItem;
                                }
                            }

                            onReleased: function(mouse) {
                                if (sidebarRoot.globalOverlay) {
                                    sidebarRoot.globalOverlay.activeDragItem = null;
                                }
                                if (dragProxyItem.Drag.active) {
                                    dragProxyItem.Drag.drop();
                                }
                                dragProxyItem.x = 0; dragProxyItem.y = 0;
                            }

                            onDoubleClicked: function(mouse) {
                                if (mouse.button !== Qt.RightButton && !model.isFolder) {
                                    sidebarRoot.trackDoubleClicked(snapshotNode());
                                }
                            }

                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    if (model.isFolder) {
                                        sidebarRoot.folderContextMenuRequested(model.parentId || "", model.title || "");
                                    } else {
                                        sidebarRoot.trackContextMenuRequested(snapshotNode());
                                    }
                                } else {
                                    if (model.isFolder) {
                                        sidebarRoot.folderToggled(index, !!model.expanded, model.parentId || "", model.depth, model.nodeId || "");
                                    } else if (sidebarRoot.appSettings && sidebarRoot.appSettings.singleClickToPlaylist) {
                                        sidebarRoot.trackSingleClicked(snapshotNode());
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        id: dragProxyItem
                        width: parent.width; height: parent.height
                        visible: false
                        Drag.active: mouseArea.drag.active
                        Drag.dragType: Drag.Internal
                        Drag.supportedActions: Qt.CopyAction
                        Drag.keys: ["text/plain"]
                        Drag.hotSpot.x: width / 2
                        Drag.hotSpot.y: height / 2
                        property var dragData: ({
                            "title": model.title,
                            "album": model.album !== undefined ? model.album : "",
                            "artist": model.artist !== undefined ? model.artist : "",
                            "mediaUrl": model.mediaUrl,
                            "duration": model.duration,
                            "isFolder": model.isFolder,
                            "parentId": model.parentId,
                            "ratingKey": model.nodeId || ""
                        })
                    }
                }
            }

            ListView {
                id: plexPlaylistsListView
                objectName: "plexPlaylistsListView"
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: sidebarRoot.playlistsDataModel
                clip: true
                Layout.margins: 10

                ScrollBar.vertical: ScrollBar {
                    active: hovered || plexPlaylistsListView.moving
                    policy: ScrollBar.AsNeeded
                    background: Rectangle { color: "transparent" }
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.active ? Theme.overlayMedium : Theme.overlaySubtle
                    }
                }

                delegate: Item {
                    width: plexPlaylistsListView.width
                    height: 40

                    Rectangle {
                        anchors.fill: parent
                        color: plMouseArea.containsMouse ? Theme.bgHover : "transparent"
                        radius: 4

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            spacing: 10

                            Image {
                                source: Qt.resolvedUrl("../assets/list-ul.svg")
                                width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
                            }

                            Text {
                                text: model.title
                                color: Theme.textPrimary
                                font.pixelSize: 16
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: model.leafCount + " tracks"
                                color: Theme.textSecondary
                                font.pixelSize: 12
                                Layout.rightMargin: 10
                            }
                        }

                        MouseArea {
                            id: plMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton

                            drag.target: plDragProxyItem

                            onPressed: function(mouse) {
                                if (sidebarRoot.globalOverlay) {
                                    sidebarRoot.globalOverlay.activeDragItem = plDragProxyItem;
                                }
                            }

                            onReleased: function(mouse) {
                                if (sidebarRoot.globalOverlay) {
                                    sidebarRoot.globalOverlay.activeDragItem = null;
                                }
                                if (plDragProxyItem.Drag.active) {
                                    plDragProxyItem.Drag.drop();
                                }
                                plDragProxyItem.x = 0; plDragProxyItem.y = 0;
                            }

                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    sidebarRoot.playlistContextMenuRequested(model.ratingKey || "", model.title || "");
                                }
                            }
                        }
                    }

                    Item {
                        id: plDragProxyItem
                        width: parent.width; height: parent.height
                        visible: false
                        Drag.active: plMouseArea.drag.active
                        Drag.dragType: Drag.Internal
                        Drag.supportedActions: Qt.CopyAction
                        Drag.keys: ["text/plain"]
                        Drag.hotSpot.x: width / 2
                        Drag.hotSpot.y: height / 2
                        property var dragData: ({
                            "title": model.title,
                            "isPlexPlaylist": true,
                            "ratingKey": model.ratingKey || ""
                        })
                    }
                }
            }
        }
    }
}
