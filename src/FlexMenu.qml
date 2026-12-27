import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

Menu {
    id: control

    property int menuMinWidth: 200
    property color borderColor: Theme.borderStrong
    padding: 1

    background: Rectangle {
        implicitWidth: control.menuMinWidth > 0 ? control.menuMinWidth : 0
        color: Theme.bgElevated
        radius: 4
        border.color: control.borderColor
        border.width: 1
    }
}
