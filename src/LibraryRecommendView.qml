import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme

Item {
    implicitWidth: 1280
    implicitHeight: 720
    id: root

    property var rootApp: null

    ServerOfflineOverlay {
        connectionManager: root.rootApp && root.rootApp.controller ? root.rootApp.controller.connectionManager : null
        serverName: root.rootApp && root.rootApp.controller ? root.rootApp.controller.currentServerName : ""
    }

    objectName: "libraryView"
    
    property int libraryTab: 0
    property alias browserView: libraryBrowserView // 0: Recommend, 1: Collections
    readonly property var activeScrollFlickable: root.libraryTab === 0 ? recommendScrollView.contentItem : (root.libraryTab === 1 ? collectionsGrid : libraryBrowserView.scrollGrid)
    
    property string currentLibraryId: ""
    property string currentLibraryTitle: ""
    property string currentLibraryType: "movie"
    
    onCurrentLibraryIdChanged: {
        root.libraryTab = 0;
    }
    property color plexOrange: Theme.accent
    property var continueWatchingModel
    property var recentlyAddedModel
    property var collectionsModel
    property Component movieDelegate
    property var appSettings: null

    FlexWheelHandler {
        objectName: "recommendWheelHandler"
        parent: recommendScrollView.contentItem
        appSettings: root.appSettings
    }

    FlexWheelHandler {
        objectName: "collectionsWheelHandler"
        parent: collectionsGrid
        appSettings: root.appSettings
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: Theme.bgSurface
            
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 20
                spacing: 30
                
                Text {
                    id: libraryTitleText
                    objectName: "libraryTitleText"
                    text: root.currentLibraryTitle
                    color: "white"
                    font.pixelSize: 24
                    font.bold: true
                    renderType: Text.NativeRendering
                    anchors.baseline: collectionsTab.baseline
                }

                Text {
                    id: recommendedTab
                    objectName: "recommendedTab"
                    text: "Recommended"
                    color: root.libraryTab === 0 ? root.plexOrange : "gray"
                    font.pixelSize: 18
                    font.bold: root.libraryTab === 0
                    renderType: Text.NativeRendering
                    anchors.baseline: collectionsTab.baseline
                    
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.libraryTab = 0
                        cursorShape: Qt.PointingHandCursor
                    }
                }

                Text {
                    id: collectionsTab
                    objectName: "collectionsTab"
                    visible: root.currentLibraryType === "movie"
                    text: "Collections"
                    color: root.libraryTab === 1 ? root.plexOrange : "gray"
                    font.pixelSize: 18
                    font.bold: root.libraryTab === 1
                    renderType: Text.NativeRendering
                    anchors.baseline: recommendedTab.baseline
                    
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.libraryTab = 1
                        cursorShape: Qt.PointingHandCursor
                    }
                }

                Text {
                    id: libraryTab
                    objectName: "libraryTab"
                    text: "Library"
                    color: root.libraryTab === 2 ? root.plexOrange : "gray"
                    font.pixelSize: 18
                    font.bold: root.libraryTab === 2
                    renderType: Text.NativeRendering
                    anchors.baseline: recommendedTab.baseline
                    
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.libraryTab = 2
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.libraryTab

            // 0: Recommended
            ScrollView {
                id: recommendScrollView
                objectName: "recommendScrollView"
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: root.width
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    width: root.width
                    spacing: 20

                    Text {
                        text: "Continue Watching"
                        color: "white"
                        font.pixelSize: 22
                        font.bold: true
                        Layout.topMargin: 20
                        Layout.leftMargin: 20
                        visible: continueWatchingListLib.count > 0
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 330
                        Layout.leftMargin: 20
                        visible: continueWatchingListLib.count > 0

                        ListView {
                            id: continueWatchingListLib
                            objectName: "continueWatchingListLib"
                            anchors.fill: parent
                            orientation: ListView.Horizontal
                            spacing: 20
                            model: root.continueWatchingModel
                            delegate: root.movieDelegate
                            clip: true
                            interactive: false
                            Behavior on contentX { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }
                            onWidthChanged: {
                                if (width > 0 && model) {
                                    var m = model;
                                    model = null;
                                    model = m;
                                }
                            }
                        }
                        
                        HoverHandler { id: cwLibHover }
                        Rectangle {
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 50
                            color: cwLibLeftHover.hovered ? Theme.scrimDark : Theme.scrimMedium
                            visible: continueWatchingListLib.contentX > 0
                            opacity: cwLibHover.hovered ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            Text { anchors.centerIn: parent; text: "❮"; color: cwLibLeftHover.hovered ? root.plexOrange : "white"; font.pixelSize: 32; font.bold: true }
                            HoverHandler { id: cwLibLeftHover }
                            MouseArea { anchors.fill: parent; onClicked: continueWatchingListLib.contentX = Math.max(0, continueWatchingListLib.contentX - 880) }
                        }
                        Rectangle {
                            anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 50
                            color: cwLibRightHover.hovered ? Theme.scrimDark : Theme.scrimMedium
                            visible: continueWatchingListLib.contentWidth > continueWatchingListLib.width && continueWatchingListLib.contentX < (continueWatchingListLib.contentWidth - continueWatchingListLib.width)
                            opacity: cwLibHover.hovered ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            Text { anchors.centerIn: parent; text: "❯"; color: cwLibRightHover.hovered ? root.plexOrange : "white"; font.pixelSize: 32; font.bold: true }
                            HoverHandler { id: cwLibRightHover }
                            MouseArea { anchors.fill: parent; onClicked: continueWatchingListLib.contentX = Math.min(continueWatchingListLib.contentWidth - continueWatchingListLib.width, continueWatchingListLib.contentX + 880) }
                        }
                    }

                    Text {
                        text: "Recently Added"
                        color: "white"
                        font.pixelSize: 22
                        font.bold: true
                        Layout.leftMargin: 20
                        visible: recentlyAddedListLib.count > 0
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 330
                        Layout.leftMargin: 20
                        visible: recentlyAddedListLib.count > 0

                        ListView {
                            id: recentlyAddedListLib
                            objectName: "recentlyAddedListLib"
                            anchors.fill: parent
                            orientation: ListView.Horizontal
                            spacing: 20
                            model: root.recentlyAddedModel
                            delegate: root.movieDelegate
                            clip: true
                            interactive: false
                            Behavior on contentX { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }
                            onWidthChanged: {
                                if (width > 0 && model) {
                                    var m = model;
                                    model = null;
                                    model = m;
                                }
                            }
                        }
                        
                        HoverHandler { id: raLibHover }
                        Rectangle {
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 50
                            color: raLibLeftHover.hovered ? Theme.scrimDark : Theme.scrimMedium
                            visible: recentlyAddedListLib.contentX > 0
                            opacity: raLibHover.hovered ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            Text { anchors.centerIn: parent; text: "❮"; color: raLibLeftHover.hovered ? root.plexOrange : "white"; font.pixelSize: 32; font.bold: true }
                            HoverHandler { id: raLibLeftHover }
                            MouseArea { anchors.fill: parent; onClicked: recentlyAddedListLib.contentX = Math.max(0, recentlyAddedListLib.contentX - 880) }
                        }
                        Rectangle {
                            anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 50
                            color: raLibRightHover.hovered ? Theme.scrimDark : Theme.scrimMedium
                            visible: recentlyAddedListLib.contentWidth > recentlyAddedListLib.width && recentlyAddedListLib.contentX < (recentlyAddedListLib.contentWidth - recentlyAddedListLib.width)
                            opacity: raLibHover.hovered ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            Text { anchors.centerIn: parent; text: "❯"; color: raLibRightHover.hovered ? root.plexOrange : "white"; font.pixelSize: 32; font.bold: true }
                            HoverHandler { id: raLibRightHover }
                            MouseArea { anchors.fill: parent; onClicked: recentlyAddedListLib.contentX = Math.min(recentlyAddedListLib.contentWidth - recentlyAddedListLib.width, recentlyAddedListLib.contentX + 880) }
                        }
                    }
                    
                    Item { Layout.preferredHeight: 20 }
                }
            }

            // 1: Collections
            GridView {
                id: collectionsGrid
                objectName: "collectionsGrid"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 20
                cellWidth: 220
                cellHeight: 330
                model: root.collectionsModel
                delegate: root.movieDelegate
                clip: true
                keyNavigationEnabled: false
                
                ScrollBar.vertical: ScrollBar {
                    active: hovered || collectionsGrid.moving
                    policy: ScrollBar.AsNeeded
                    background: Rectangle {
                        color: "transparent"
                    }
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.active ? Theme.overlayMedium : Theme.overlaySubtle
                    }
                }
            }
            
            // 2: Library
            LibraryBrowserView {
                id: libraryBrowserView
                objectName: "libraryBrowserView"
                rootApp: root.rootApp
                Layout.fillWidth: true
                Layout.fillHeight: true
                movieDelegate: root.movieDelegate
            }
        }
    }
}
