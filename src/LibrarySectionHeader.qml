import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: headerRoot
    Layout.fillWidth: true
    Layout.preferredHeight: 60
    color: Theme.bgSurface

    property string title: ""
    property string titleObjectName: ""
    property var tabs: []
    property int currentTab: 0
    property color accentColor: Theme.accent
    signal tabSelected(int index)

    component HeaderTab: Text {
        required property int tabIndex
        readonly property var tabData: (headerRoot.tabs && tabIndex < headerRoot.tabs.length) ? headerRoot.tabs[tabIndex] : null
        objectName: (tabData && tabData.objectName) ? tabData.objectName : ""
        visible: tabData !== null && tabData.visible !== false
        text: (tabData && tabData.label) ? tabData.label : ""
        color: headerRoot.currentTab === tabIndex ? headerRoot.accentColor : Theme.textSecondary
        font.pixelSize: 18
        font.bold: headerRoot.currentTab === tabIndex
        renderType: Text.NativeRendering
        anchors.verticalCenter: parent.verticalCenter

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: headerRoot.tabSelected(tabIndex)
        }
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 20
        spacing: 30

        Text {
            objectName: headerRoot.titleObjectName
            text: headerRoot.title
            color: Theme.textPrimary
            font.pixelSize: 24
            font.bold: true
            renderType: Text.NativeRendering
            anchors.verticalCenter: parent.verticalCenter
        }

        HeaderTab { tabIndex: 0 }
        HeaderTab { tabIndex: 1 }
        HeaderTab { tabIndex: 2 }
    }
}
