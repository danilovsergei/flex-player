import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: fieldRoot
    Layout.preferredHeight: 40
    implicitHeight: 40
    color: Theme.bgElevated
    radius: 4
    border.color: input.activeFocus ? Theme.accent : Theme.borderStrong

    property alias text: input.text
    property alias inputObjectName: input.objectName
    property string placeholderText: ""

    signal accepted()

    TextInput {
        id: input
        anchors.fill: parent
        anchors.margins: 10
        color: Theme.textPrimary
        verticalAlignment: TextInput.AlignVCenter
        font.pixelSize: 14
        clip: true

        onAccepted: fieldRoot.accepted()

        Text {
            text: fieldRoot.placeholderText
            color: Theme.textSecondary
            font.pixelSize: 14
            visible: input.text === ""
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
