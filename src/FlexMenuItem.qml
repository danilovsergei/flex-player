import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

MenuItem {
    id: control

    property bool danger: false
    property bool isDimmed: false
    property color textColor: danger ? Theme.danger : Theme.accent
    property color highlightColor: "#333333"

    leftPadding: 12
    rightPadding: 12
    height: visible ? implicitHeight : 0
    font.pixelSize: 16
    Accessible.name: text

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    contentItem: Text {
        text: control.text
        color: control.isDimmed ? "#777777" : control.textColor
        font: control.font
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        color: (control.enabled && control.down) ? "#111111"
             : ((control.enabled && control.highlighted) ? control.highlightColor : "transparent")
        radius: 4
    }
}
