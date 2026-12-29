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

    objectName: "collectionMoviesView"
    
    property color plexOrange: Theme.accent
    property var collectionMoviesModel
    property Component movieDelegate
    property var appSettings: null
    property alias scrollGrid: collectionMoviesGrid

    FlexWheelHandler {
        objectName: "collectionMoviesWheelHandler"
        parent: collectionMoviesGrid
        appSettings: root.appSettings
    }

    signal backToCollections()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: Theme.bgSurface
            
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                
                Button {
                    text: "< Back to Collections"
                    objectName: "backToCollectionsButton"
                    contentItem: Text {
                        text: parent.text
                        color: root.plexOrange
                        font.pixelSize: 16
                        font.bold: true
                    }
                    background: Rectangle { color: "transparent" }
                    onClicked: root.backToCollections()
                }
            }
        }

        GridView {
            id: collectionMoviesGrid
            objectName: "collectionMoviesGrid"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            cellWidth: 220
            cellHeight: 330
            model: root.collectionMoviesModel
            delegate: root.movieDelegate
            clip: true
            keyNavigationEnabled: false
            
            ScrollBar.vertical: ScrollBar {
                active: hovered || collectionMoviesGrid.moving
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
    }
}
