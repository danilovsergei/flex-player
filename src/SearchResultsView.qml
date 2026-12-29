import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Item {
    implicitWidth: 1280
    implicitHeight: 720
    id: root
    objectName: "searchResultsView"
    
    property var rootApp
    property Component movieDelegate
    property alias scrollGrid: searchResultsGrid
    readonly property var _ctrl: rootApp ? rootApp.controller : null
    signal backRequested()

    FlexWheelHandler {
        objectName: "searchResultsWheelHandler"
        parent: searchResultsGrid
        appSettings: root.rootApp ? root.rootApp.appSettings : null
    }
    property string currentFilter: "Top results"

    ListModel {
        id: filteredModel
    }

    function updateFilteredModel() {
        filteredModel.clear();
        var sourceModel = root._ctrl ? root._ctrl.searchResultsModel : null;
        if (!sourceModel) return;
        
        var filterType = "";
        if (currentFilter === "Movies") filterType = "movie";
        else if (currentFilter === "Shows") filterType = "show";
        else if (currentFilter === "Episodes") filterType = "episode";
        else if (currentFilter === "Artists") filterType = "artist";
        else if (currentFilter === "Albums") filterType = "album";
        else if (currentFilter === "Tracks") filterType = "track";
        else if (currentFilter === "People") filterType = "person";
        else if (currentFilter === "Photos") filterType = "photo";

        for (var i = 0; i < sourceModel.count; i++) {
            var item = sourceModel.get(i);
            if (currentFilter === "Top results" || item.type === filterType) {
                filteredModel.append({
                    title: item.title,
                    type: item.type,
                    year: item.year,
                    ratingKey: item.ratingKey,
                    thumbUrl: item.thumbUrl,
                    serverName: item.serverName,
                    serverUrl: item.serverUrl,
                    serverToken: item.serverToken || "",
                    guid: item.guid || "",
                    leafCount: item.leafCount !== undefined ? item.leafCount : 0,
                    viewedLeafCount: item.viewedLeafCount !== undefined ? item.viewedLeafCount : 0,
                    isWatched: item.isWatched !== undefined ? item.isWatched : false
                });
            }
        }
    }

    Connections {
        target: root._ctrl
        function onIsSearchingChanged() {
            if (root._ctrl && !root._ctrl.isSearching) {
                updateFilteredModel();
            }
        }
    }

    onCurrentFilterChanged: updateFilteredModel()

    ColumnLayout {
        anchors.fill: parent
        spacing: 20

        // Header
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 80
            color: Theme.bgSurface

            RowLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 20

                Button {
                    id: searchBackBtn
                    text: "❮ Back"
                    font.pixelSize: 18
                    background: Rectangle { color: "transparent" }
                    contentItem: Text {
                        text: searchBackBtn.text
                        color: searchBackBtn.hovered ? Theme.accent : Theme.textPrimary
                        font: searchBackBtn.font
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: root.backRequested()
                }

                Text {
                    text: "Search Results"
                    color: Theme.textPrimary
                    font.pixelSize: 28
                    font.bold: true
                    Layout.fillWidth: true
                }
            }
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            Layout.leftMargin: 20
            Layout.rightMargin: 20
            contentWidth: filterRow.width
            clip: true

            RowLayout {
                id: filterRow
                spacing: 10
                
                Repeater {
                    model: ["Top results", "Movies", "Shows", "Episodes", "Artists", "Albums", "Tracks", "People", "Photos"]
                    delegate: Button {
                        id: filterChipBtn
                        required property string modelData
                        text: modelData
                        objectName: "filterBtn_" + modelData.replace(" ", "")
                        background: Rectangle {
                            color: root.currentFilter === filterChipBtn.modelData ? Theme.accent : (filterChipBtn.hovered ? Theme.bgSelected : Theme.bgElevated)
                            radius: 15
                        }
                        contentItem: Text {
                            text: filterChipBtn.text
                            color: root.currentFilter === filterChipBtn.modelData ? Theme.textOnAccent : Theme.textPrimary
                            font.bold: root.currentFilter === filterChipBtn.modelData
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: root.currentFilter = filterChipBtn.modelData
                    }
                }
            }
        }

        Text {
            text: (root._ctrl && root._ctrl.isSearching) ? "Searching..." : ""
            color: Theme.textSecondary
            font.pixelSize: 18
            visible: text !== ""
            Layout.leftMargin: 20
        }

        GridView {
            id: searchResultsGrid
            objectName: "searchResultsGrid"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: 20
            Layout.rightMargin: 20
            
            cellWidth: 220
            cellHeight: 330
            
            model: filteredModel
            delegate: movieDelegate
            clip: true
            keyNavigationEnabled: false
            
            ScrollBar.vertical: FlexScrollBar {
                targetActive: searchResultsGrid.moving
            }
        }
        
        Text {
            text: "No results found."
            color: Theme.textSecondary
            font.pixelSize: 24
            Layout.alignment: Qt.AlignCenter
            visible: filteredModel.count === 0 && root._ctrl && !root._ctrl.isSearching
        }
    }
}
