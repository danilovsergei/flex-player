import QtQuick
import "Theme.js" as Theme

Item {
    id: railListRoot

    property var model: null
    property Component delegate: null
    property string listObjectName: "recentlyAddedList"
    property color accentColor: Theme.accent
    property bool forceLayoutOnWidthChange: false
    readonly property alias count: listView.count

    function forceLayout() {
        listView.forceLayout();
    }

    ListView {
        id: listView
        objectName: railListRoot.listObjectName
        anchors.fill: parent
        orientation: ListView.Horizontal
        spacing: 20
        model: railListRoot.model
        delegate: railListRoot.delegate
        clip: true
        interactive: false

        onWidthChanged: {
            if (railListRoot.forceLayoutOnWidthChange && width > 0 && count > 0) {
                forceLayout();
            }
        }

        Behavior on contentX {
            NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
        }
    }

    HoverHandler { id: railHover }

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 50
        color: leftHover.hovered ? Theme.scrimDark : Theme.scrimMedium
        visible: listView.contentX > 0
        opacity: railHover.hovered ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 200 } }

        Text {
            anchors.centerIn: parent
            text: "❮"
            color: leftHover.hovered ? railListRoot.accentColor : Theme.textPrimary
            font.pixelSize: 32
            font.bold: true
        }

        HoverHandler { id: leftHover }
        MouseArea {
            anchors.fill: parent
            onClicked: listView.contentX = Math.max(0, listView.contentX - 880)
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 50
        color: rightHover.hovered ? Theme.scrimDark : Theme.scrimMedium
        visible: listView.contentWidth > listView.width && listView.contentX < (listView.contentWidth - listView.width)
        opacity: railHover.hovered ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 200 } }

        Text {
            anchors.centerIn: parent
            text: "❯"
            color: rightHover.hovered ? railListRoot.accentColor : Theme.textPrimary
            font.pixelSize: 32
            font.bold: true
        }

        HoverHandler { id: rightHover }
        MouseArea {
            anchors.fill: parent
            onClicked: listView.contentX = Math.min(listView.contentWidth - listView.width, listView.contentX + 880)
        }
    }
}
