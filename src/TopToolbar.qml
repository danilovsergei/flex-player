import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: root
    objectName: "topToolbar"
    Layout.fillWidth: true
    Layout.preferredHeight: 60
    color: Theme.bgSurface
    z: 2
    
    property var rootApp
    readonly property alias searchPopup: searchPopup
    property color plexOrange: Theme.accent

    signal settingsRequested()
    signal sidebarToggleRequested()

    function resetSession() {
        searchDebounce.stop();
        searchField.text = "";
        searchPopup.close();
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 20

        Button {
            id: hamburgerButton
            objectName: "hamburgerButton"
            text: ""
            Accessible.name: "Toggle sidebar"
            implicitWidth: 32
            implicitHeight: 32
            padding: 0
            hoverEnabled: true
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            background: Rectangle {
                color: hamburgerButton.hovered ? Theme.bgElevated : "transparent"
                border.width: hamburgerButton.visualFocus ? 1.5 : 0
                border.color: root.plexOrange
                radius: 4
            }
            contentItem: Item {
                Canvas {
                    id: hamburgerIcon
                    objectName: "hamburgerIcon"
                    width: 18
                    height: 14
                    anchors.centerIn: parent

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()
                        ctx.strokeStyle = (hamburgerButton.hovered || hamburgerButton.visualFocus) ? root.plexOrange : Theme.textPrimary
                        ctx.lineWidth = 2
                        ctx.lineCap = "round"
                        ctx.beginPath()
                        ctx.moveTo(1, 2)
                        ctx.lineTo(width - 1, 2)
                        ctx.moveTo(1, height / 2)
                        ctx.lineTo(width - 1, height / 2)
                        ctx.moveTo(1, height - 2)
                        ctx.lineTo(width - 1, height - 2)
                        ctx.stroke()
                    }

                    Connections {
                        target: hamburgerButton
                        function onHoveredChanged() { hamburgerIcon.requestPaint() }
                        function onVisualFocusChanged() { hamburgerIcon.requestPaint() }
                    }
                }
            }
            onClicked: root.sidebarToggleRequested()
        }

        TextField {
            id: searchField
            objectName: "searchField"
            placeholderText: "Search..."
            placeholderTextColor: Theme.textSecondary
            Layout.preferredWidth: 300
            color: Theme.textPrimary
            background: Rectangle {
                color: Theme.bgElevated
                radius: 15
                border.width: 1
                border.color: searchField.activeFocus ? Theme.accent : Theme.borderStrong
            }
            leftPadding: 15
            rightPadding: 15
            
            Timer {
                id: searchDebounce
                objectName: "searchDebounce"
                interval: 300
                repeat: false
                onTriggered: {
                    if (rootApp && rootApp.controller) {
                        rootApp.controller.performSearch(searchField.text);
                        if (searchField.text.trim() !== "") {
                            searchPopup.open();
                        } else {
                            searchPopup.close();
                        }
                    }
                }
            }
            
            onTextEdited: {
                searchDebounce.restart();
            }
            
            SearchPopup {
                id: searchPopup
                objectName: "searchPopup"
                y: searchField.height + 5
                rootApp: root.rootApp
                onResultClicked: function(ratingKey, serverUrl, serverToken, type, title) {
                    if (type === "collection") {
                        rootApp.openCollection(ratingKey, serverUrl, serverToken);
                    } else if (type === "show" || type === "season") {
                        rootApp.openShow(ratingKey, serverUrl, serverToken);
                    } else if (type === "artist") {
                        rootApp.openArtist(ratingKey, serverUrl, serverToken);
                    } else if (type === "album") {
                        rootApp.openAlbum(ratingKey, serverUrl, serverToken);
                    } else {
                        rootApp.openDetails(ratingKey, serverUrl, serverToken);
                    }
                }
                onMoreResultsClicked: function(query) {
                    rootApp.openSearchResults();
                }
            }
        }

        Item { Layout.fillWidth: true }

        RowLayout {
            spacing: 16

            Button {
                id: refreshButton
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                objectName: "refreshButton"
                Accessible.name: "Refresh"
                ToolTip.visible: hovered
                ToolTip.text: "Refresh"
                ToolTip.delay: 500
                padding: 0
                background: Rectangle { color: "transparent" }
                contentItem: Image {
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='22' height='22' viewBox='0 0 24 24' fill='none' stroke='" + encodeURIComponent(refreshButton.hovered ? Theme.accent : Theme.textPrimary) + "' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'><path d='M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'></path><path d='M3 3v5h5'></path></svg>"
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 22
                    sourceSize.height: 22
                    verticalAlignment: Image.AlignVCenter
                    horizontalAlignment: Image.AlignHCenter
                }
                onClicked: {
                    if (rootApp && typeof rootApp.refreshPage === "function") {
                        rootApp.refreshPage();
                    }
                }
            }

            Button {
                id: settingsButton
                objectName: "settingsButton"
                Accessible.name: "Settings"
                ToolTip.visible: hovered
                ToolTip.text: "Settings"
                ToolTip.delay: 500
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                padding: 0
                background: Rectangle { color: "transparent" }
                contentItem: Image {
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='22' height='22' viewBox='0 0 24 24' fill='none' stroke='" + encodeURIComponent(settingsButton.hovered ? Theme.accent : Theme.textPrimary) + "' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'><path d='M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z'></path><circle cx='12' cy='12' r='3'></circle></svg>"
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 22
                    sourceSize.height: 22
                    verticalAlignment: Image.AlignVCenter
                    horizontalAlignment: Image.AlignHCenter
                }
                onClicked: root.settingsRequested()
            }
        }
    }
}
