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

        LibrarySectionHeader {
            title: root.currentLibraryTitle
            titleObjectName: "libraryTitleText"
            currentTab: root.libraryTab
            accentColor: root.plexOrange
            tabs: [
                { label: "Recommended", objectName: "recommendedTab", visible: true },
                { label: "Collections", objectName: "collectionsTab", visible: root.currentLibraryType === "movie" },
                { label: "Library", objectName: "libraryTab", visible: true }
            ]
            onTabSelected: function(idx) { root.libraryTab = idx; }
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
                        color: Theme.textPrimary
                        font.pixelSize: 22
                        font.bold: true
                        Layout.topMargin: 20
                        Layout.leftMargin: 20
                        visible: continueWatchingListLib.count > 0
                    }

                    PosterRailList {
                        id: continueWatchingListLib
                        Layout.fillWidth: true
                        Layout.preferredHeight: 330
                        Layout.leftMargin: 20
                        visible: count > 0
                        listObjectName: "continueWatchingListLib"
                        model: root.continueWatchingModel
                        delegate: root.movieDelegate
                        accentColor: root.plexOrange
                        forceLayoutOnWidthChange: true
                    }

                    Text {
                        text: "Recently Added"
                        color: Theme.textPrimary
                        font.pixelSize: 22
                        font.bold: true
                        Layout.leftMargin: 20
                        visible: recentlyAddedListLib.count > 0
                    }

                    PosterRailList {
                        id: recentlyAddedListLib
                        Layout.fillWidth: true
                        Layout.preferredHeight: 330
                        Layout.leftMargin: 20
                        visible: count > 0
                        listObjectName: "recentlyAddedListLib"
                        model: root.recentlyAddedModel
                        delegate: root.movieDelegate
                        accentColor: root.plexOrange
                        forceLayoutOnWidthChange: true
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
                
                ScrollBar.vertical: FlexScrollBar {
                    targetActive: collectionsGrid.moving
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
