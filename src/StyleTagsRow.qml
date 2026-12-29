import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

RowLayout {
    id: rowRoot
    property var detailsData: null

    spacing: 10
    visible: Boolean(rowRoot.detailsData && rowRoot.detailsData.Style && rowRoot.detailsData.Style.length > 0)

    Text {
        text: "Style:"
        color: Theme.textMuted
        font.pixelSize: 16
        font.bold: true
        Layout.alignment: Qt.AlignTop
    }

    Text {
        text: (rowRoot.detailsData && rowRoot.detailsData.Style)
            ? rowRoot.detailsData.Style.map(function(s) { return s.tag; }).join(" • ")
            : ""
        color: Theme.textSecondary
        font.pixelSize: 16
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }
}
