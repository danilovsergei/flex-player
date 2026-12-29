import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: root
    
    property string text: "Filter"
    property bool active: false
    property color activeColor: Theme.accent
    signal clicked()
    
    height: 32
    width: rowLayout.width + 30
    radius: 16
    color: active ? activeColor : "transparent"
    border.color: active ? "transparent" : Theme.borderStrong
    border.width: 1

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: 8
        Text {
            visible: root.active
            text: "✓"
            color: Theme.textOnAccent
            font.pixelSize: 14
        }
        Text {
            text: root.text
            color: root.active ? Theme.textOnAccent : Theme.textPrimary
            font.pixelSize: 14
            font.bold: true
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
