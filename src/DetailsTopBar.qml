import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

Rectangle {
    id: barRoot
    height: 60
    color: Theme.bgSurface
    z: 10

    signal backRequested()

    Button {
        id: backButton
        objectName: "backButton"
        text: "← Back"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: 20
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle { color: "transparent" }
        contentItem: Text {
            text: backButton.text
            color: backButton.hovered ? Theme.accent : Theme.textPrimary
            font.pixelSize: 18
            font.bold: true
        }
        onClicked: barRoot.backRequested()
    }
}
