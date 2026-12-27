import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    objectName: "detailsDialog"

    property string trackPath: ""
    property string trackSize: ""
    property string trackBitrate: ""
    property real clickX: 0
    property real clickY: 0

    component DetailField : Column {
        property string label: ""
        property string value: ""
        property string editObjectName: ""
        property bool wrapText: false

        spacing: 4
        width: parent.width

        Text {
            text: label
            color: "#B0B5D3"
            font.pixelSize: 13
            font.bold: true
        }

        Rectangle {
            width: parent.width
            height: wrapText ? Math.max(36, fieldEdit.contentHeight + 16) : 36
            color: "#15161E"
            radius: 6
            border.color: "#4C566A"
            border.width: 1

            TextEdit {
                id: fieldEdit
                objectName: editObjectName
                text: value
                color: "#E2E8F0"
                font.pixelSize: 14
                wrapMode: wrapText ? Text.WrapAnywhere : Text.NoWrap
                readOnly: true
                selectByMouse: true
                selectionColor: "#81A1C1"
                selectedTextColor: "#2E3440"
                anchors.fill: parent
                anchors.margins: 8
                verticalAlignment: TextEdit.AlignVCenter

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) {
                            copyMenu.popup();
                        }
                    }
                }

                Menu {
                    id: copyMenu
                    background: Rectangle {
                        color: "#222"
                        radius: 4
                        border.color: "#444"
                        border.width: 1
                    }
                    FlexMenuItem {
                        text: "Copy"
                        onTriggered: {
                            if (fieldEdit.selectedText !== "") {
                                fieldEdit.copy();
                            } else {
                                fieldEdit.selectAll();
                                fieldEdit.copy();
                                fieldEdit.deselect();
                            }
                        }
                    }
                }
            }
        }
    }

    width: 600
    height: 400

    parent: Overlay.overlay
    x: Math.min(Math.max(0, root.clickX), parent ? parent.width - width : 0)
    y: Math.min(Math.max(0, root.clickY), parent ? parent.height - height : 0)
    modal: true
    dim: true

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 200 }
        NumberAnimation { property: "scale"; from: 0.95; to: 1.0; duration: 200; easing.type: Easing.OutBack }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 150 }
        NumberAnimation { property: "scale"; from: 1.0; to: 0.95; duration: 150; easing.type: Easing.InBack }
    }

    background: Rectangle {
        color: "#1A1B26"
        radius: 12
        border.color: "#33354D"
        border.width: 1

        MouseArea {
            width: 20
            height: 20
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            cursorShape: Qt.SizeFDiagCursor

            property real startX
            property real startY
            property real startW
            property real startH

            onPressed: function(mouse) {
                startX = mouse.x
                startY = mouse.y
                startW = root.width
                startH = root.height
            }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    root.width = Math.max(400, startW + (mouse.x - startX))
                    root.height = Math.max(300, startH + (mouse.y - startY))
                }
            }
        }

        Text {
            text: "↘"
            color: "#4C566A"
            font.pixelSize: 14
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 4
        }
    }

    contentItem: ColumnLayout {
        spacing: 16
        anchors.fill: parent
        anchors.margins: 20

        Text {
            text: "Track Details"
            color: "#FFFFFF"
            font.pixelSize: 20
            font.bold: true
            Layout.fillWidth: true
        }
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: "#33354D"
        }
        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            Column {
                width: parent.width
                spacing: 16

                DetailField {
                    label: "File Path"
                    value: root.trackPath
                    editObjectName: "pathEdit"
                    wrapText: true
                }
                DetailField {
                    label: "File Size"
                    value: root.trackSize
                    editObjectName: "sizeEdit"
                }
                DetailField {
                    label: "Bitrate"
                    value: root.trackBitrate
                    editObjectName: "bitrateEdit"
                }
            }
        }
        Item { Layout.fillHeight: true }
        FlexButton {
            objectName: "trackDetailsCloseButton"
            variant: "secondary"
            text: "Close"
            Layout.alignment: Qt.AlignRight
            minWidth: 90
            implicitHeight: 36
            font.pixelSize: 14
            buttonRadius: 6
            onClicked: root.close()
        }
    }
}
