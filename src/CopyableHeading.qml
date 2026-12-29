import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

Item {
    id: root

    property string text: ""
    property string copyText: text
    property bool copyEnabled: true
    property bool elided: false
    property string tooltipText: "Copy title"
    property string titleObjectName: ""
    property string editorObjectName: ""
    property string buttonObjectName: ""
    property int fontPixelSize: 42

    TextMetrics {
        id: headingMetrics
        text: root.text
        font.pixelSize: root.fontPixelSize
        font.bold: true
    }

    readonly property real _naturalTextWidth: Math.ceil(Math.max(headingMetrics.advanceWidth, headingMetrics.boundingRect.width)) + 4
    readonly property bool _selecting: titleCopyEditor.selectedText !== ""
    readonly property bool _expandedOverlay: root.elided && root._selecting && titleCopyEditor.contentHeight > titleText.height

    implicitWidth: (root.elided ? titleText.implicitWidth : root._naturalTextWidth) + copyTitleBtn.implicitWidth + 12
    implicitHeight: Math.max(
        root.elided ? titleText.implicitHeight : titleCopyEditor.implicitHeight,
        copyTitleBtn.implicitHeight
    )

    Rectangle {
        z: 0
        visible: root._expandedOverlay
        x: titleCopyEditor.x - 6
        y: titleCopyEditor.y - 4
        width: titleCopyEditor.width + 12
        height: titleCopyEditor.height + 8
        radius: 6
        color: Theme.bgElevated
        border.color: Theme.borderStrong
        border.width: 1
    }

    Text {
        id: titleText
        visible: root.elided
        objectName: root.elided ? root.titleObjectName : ""
        width: Math.min(implicitWidth, Math.max(0, root.width - copyTitleBtn.implicitWidth - 12))
        text: root.elided ? root.text : ""
        textFormat: Text.PlainText
        color: root._selecting ? "transparent" : Theme.textPrimary
        font.pixelSize: root.fontPixelSize
        font.bold: true
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    CopyableText {
        id: titleCopyEditor
        objectName: root.elided ? root.editorObjectName : root.titleObjectName
        x: 0
        y: 0
        width: root.elided ? titleText.width : Math.min(root._naturalTextWidth, Math.max(0, root.width - copyTitleBtn.implicitWidth - 12))
        height: root.elided ? (root._selecting ? Math.max(titleText.height, contentHeight) : titleText.height) : implicitHeight
        text: root.text
        copyText: root.copyText
        copyEnabled: root.copyEnabled
        activeFocusOnTab: false
        color: Theme.textPrimary
        font.pixelSize: root.fontPixelSize
        font.bold: true
        wrapMode: root.elided ? TextEdit.WrapAtWordBoundaryOrAnywhere : TextEdit.Wrap
        clip: root.elided && !root._selecting
        opacity: (!root.elided || root._selecting) ? 1 : 0
        z: root._expandedOverlay ? 2 : 1
    }

    CopyIconButton {
        id: copyTitleBtn
        objectName: root.buttonObjectName
        z: 3
        anchors.left: root.elided ? titleText.left : titleCopyEditor.left
        anchors.leftMargin: root._expandedOverlay
            ? (titleText.width + 12)
            : ((root.elided ? Math.min(titleText.contentWidth, titleText.width) : Math.min(titleCopyEditor.contentWidth, titleCopyEditor.width)) + 12)
        anchors.verticalCenter: root.elided ? titleText.verticalCenter : titleCopyEditor.verticalCenter
        copyText: root.copyEnabled ? root.copyText : ""
        tooltipText: root.tooltipText
    }
}
