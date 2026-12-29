import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

Button {
    id: btn
    text: "←"
    font.pixelSize: 24
    Accessible.name: "Back"
    ToolTip.visible: btn.hovered
    ToolTip.text: "Back"
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    contentItem: Text {
        text: btn.text
        font: btn.font
        color: btn.hovered ? Theme.accent : Theme.textPrimary
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle { color: "transparent" }
}
