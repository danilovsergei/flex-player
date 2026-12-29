import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

ScrollBar {
    id: scrollBar
    property bool targetActive: false
    active: hovered || targetActive
    policy: ScrollBar.AsNeeded
    background: Rectangle {
        implicitWidth: 6
        color: "transparent"
    }
    contentItem: Rectangle {
        implicitWidth: 6
        radius: 3
        visible: scrollBar.size < 1.0
        color: scrollBar.active ? Theme.overlayMedium : Theme.overlaySubtle
    }
}
