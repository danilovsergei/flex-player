import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

Item {
    id: headerRoot
    implicitHeight: 30

    property var container: null

    component ColumnSplitter : Rectangle {
        property string leftKey: ""
        property string rightKey: ""
        property real minLeft: 0.1
        property real minRight: 0.1

        width: 12
        height: parent.height
        anchors.right: parent.right
        anchors.rightMargin: -6
        color: "transparent"

        Rectangle {
            width: 1
            height: 16
            anchors.centerIn: parent
            color: Theme.borderSubtle
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            cursorShape: Qt.SplitHCursor
            property real startX: 0
            property real startLeft: 0
            property real startRight: 0
            onPressed: function(mouse) {
                if (!headerRoot.container) return;
                headerRoot.container.userHasResizedColumns = true;
                startX = mapToItem(null, mouse.x, mouse.y).x;
                startLeft = headerRoot.container[leftKey];
                startRight = headerRoot.container[rightKey];
            }
            onPositionChanged: function(mouse) {
                if (!pressed || !headerRoot.container || headerRoot.container.width <= 0) return;
                var pt = dragArea.mapToItem(null, mouse.x, mouse.y);
                var delta = (pt.x - startX) / headerRoot.container.width;
                var total = startLeft + startRight;
                var maxLeft = Math.max(minLeft, total - minRight);
                var newLeft = Math.max(minLeft, Math.min(maxLeft, startLeft + delta));
                headerRoot.container[leftKey] = newLeft;
                headerRoot.container[rightKey] = total - newLeft;
            }
        }
    }

    RowLayout {
        anchors.fill: parent

        Item {
            Layout.fillWidth: true
            Layout.preferredWidth: headerRoot.container ? headerRoot.container.width * headerRoot.container.colTitleWidth : 100
            Layout.preferredHeight: 30
            Text { text: "TITLE"; color: Theme.textMuted; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
            ColumnSplitter { leftKey: "colTitleWidth"; rightKey: "colAlbumWidth"; minLeft: 0.1; minRight: 0.1 }
        }

        Item {
            Layout.preferredWidth: headerRoot.container ? headerRoot.container.width * headerRoot.container.colAlbumWidth : 100
            Layout.preferredHeight: 30
            Text { text: "ALBUM"; color: Theme.textMuted; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
            ColumnSplitter { leftKey: "colAlbumWidth"; rightKey: "colArtistWidth"; minLeft: 0.1; minRight: 0.1 }
        }

        Item {
            Layout.preferredWidth: headerRoot.container ? headerRoot.container.width * headerRoot.container.colArtistWidth : 100
            Layout.preferredHeight: 30
            Text { text: "ARTIST"; color: Theme.textMuted; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
            ColumnSplitter { leftKey: "colArtistWidth"; rightKey: "colTimeWidth"; minLeft: 0.1; minRight: 0.08 }
        }

        Item {
            Layout.preferredWidth: headerRoot.container ? headerRoot.container.width * headerRoot.container.colTimeWidth : 60
            Layout.preferredHeight: 30
            Text { text: "TIME"; color: Theme.textMuted; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
