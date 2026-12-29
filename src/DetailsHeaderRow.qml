import QtQuick
import QtQuick.Layouts

RowLayout {
    id: headerRow
    Layout.fillWidth: true
    spacing: 20
    z: 10

    property string text: ""
    property string backObjectName: "detailsBackButton"
    property string titleObjectName: "detailsTitle"
    property string editorObjectName: "detailsTitleEditor"
    property string buttonObjectName: "detailsCopyTitleButton"

    signal backRequested()

    DetailsBackButton {
        id: backBtn
        objectName: headerRow.backObjectName
        onClicked: headerRow.backRequested()
    }

    CopyableHeading {
        Layout.fillWidth: true
        elided: true
        titleObjectName: headerRow.titleObjectName
        editorObjectName: headerRow.editorObjectName
        buttonObjectName: headerRow.buttonObjectName
        text: headerRow.text
    }
}
