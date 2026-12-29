import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "AppTabs.js" as AppTabs
import "Theme.js" as Theme

Rectangle {
    id: sidebarRoot
    Layout.preferredWidth: collapsed ? 60 : 260
    Layout.fillHeight: true
    color: Theme.bgBase
    objectName: "sidebar"

    property bool collapsed: false
    property int currentTab: AppTabs.Home
    property var librariesModel: []
    property string currentLibraryUniqueId: ""
    property var connectionManager: null
    property var iconForTypeFn: null

    signal homeRequested()
    signal librarySelected(string id, string title, string type, string serverUrl, string uniqueId, string serverToken, string serverName)

    function iconFor(type) {
        if (sidebarRoot.iconForTypeFn) return sidebarRoot.iconForTypeFn(type);
        if (type === "movie") return "🎬";
        if (type === "show") return "📺";
        if (type === "artist") return "🎵";
        return "📁";
    }

    Behavior on Layout.preferredWidth {
        NumberAnimation { duration: 150 }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: sidebarRoot.collapsed ? 10 : 20
        spacing: 15

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 30
            spacing: 10

            Image {
                source: "../assets/flex_icon.svg"
                sourceSize.width: sidebarRoot.collapsed ? 48 : 64
                sourceSize.height: sidebarRoot.collapsed ? 48 : 64
                fillMode: Image.PreserveAspectFit
            }

            Text {
                text: "FLEX"
                color: Theme.accent
                font.pixelSize: 28
                font.bold: true
                visible: !sidebarRoot.collapsed
            }
        }

        Button {
            id: homeTabButton
            text: sidebarRoot.collapsed ? "🏠" : "🏠 Home"
            objectName: "homeTabButton"
            Accessible.name: "Home"
            Layout.fillWidth: true
            hoverEnabled: true
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            contentItem: Text {
                text: homeTabButton.text
                color: sidebarRoot.currentTab === AppTabs.Home ? Theme.accent : "white"
                font.pixelSize: 18
                font.bold: sidebarRoot.currentTab === AppTabs.Home
                horizontalAlignment: sidebarRoot.collapsed ? Text.AlignHCenter : Text.AlignLeft
            }
            background: Rectangle {
                color: homeTabButton.hovered || homeTabButton.pressed ? Theme.bgElevated : "transparent"
                border.width: homeTabButton.visualFocus ? 1.5 : 0
                border.color: Theme.accent
                radius: 4
            }
            onClicked: sidebarRoot.homeRequested()
        }

        Repeater {
            id: sidebarLibraryRepeater
            objectName: "sidebarLibraryRepeater"
            model: sidebarRoot.librariesModel
            delegate: Button {
                id: libBtn
                visible: true
                Layout.preferredHeight: 40
                Layout.fillWidth: true

                function itemProp(name, fallback) {
                    if (typeof modelData !== "undefined" && modelData !== null && modelData[name] !== undefined && modelData[name] !== null && modelData[name] !== "") {
                        return modelData[name];
                    }
                    if (typeof model !== "undefined" && model !== null && model[name] !== undefined && model[name] !== null && model[name] !== "") {
                        return model[name];
                    }
                    return fallback;
                }

                property string mUniqueId: String(itemProp("uniqueId", itemProp("id", itemProp("ratingKey", ""))))
                property string mId: String(itemProp("id", itemProp("ratingKey", "")))
                property string mType: String(itemProp("type", ""))
                property string mTitle: String(itemProp("title", ""))
                property string mServerUrl: String(itemProp("serverUrl", ""))
                property string mServerToken: String(itemProp("serverToken", ""))
                property string mServerName: String(itemProp("serverName", ""))

                property var serverNode: null
                property bool isOffline: serverNode ? !serverNode.isOnline : false

                text: {
                    var suffix = mServerName ? " (" + mServerName + ")" : "";
                    return sidebarRoot.collapsed ? sidebarRoot.iconFor(mType) : sidebarRoot.iconFor(mType) + " " + mTitle + suffix;
                }

                function updateServerNode() {
                    serverNode = (sidebarRoot.connectionManager && mServerName !== "")
                        ? sidebarRoot.connectionManager.getServer(mServerName)
                        : null;
                }

                onMServerNameChanged: updateServerNode()
                Component.onCompleted: updateServerNode()

                Connections {
                    target: sidebarRoot.connectionManager
                    function onServersChanged() {
                        libBtn.updateServerNode();
                    }
                }

                objectName: "libTabButton_" + mUniqueId
                contentItem: Text {
                    readonly property bool isActiveSection: AppTabs.isLibrarySectionTab(sidebarRoot.currentTab) && sidebarRoot.currentLibraryUniqueId !== "" && sidebarRoot.currentLibraryUniqueId.toString() === libBtn.mUniqueId.toString()
                    text: {
                        var sName = libBtn.mServerName ? " (" + libBtn.mServerName + ")" : "";
                        var offlineStr = libBtn.isOffline ? " ❌" : "";
                        return sidebarRoot.collapsed ? sidebarRoot.iconFor(libBtn.mType) : sidebarRoot.iconFor(libBtn.mType) + " " + libBtn.mTitle + sName + offlineStr;
                    }
                    color: libBtn.isOffline ? Theme.textMuted : (isActiveSection ? Theme.accent : Theme.textPrimary)
                    font.pixelSize: 18
                    font.bold: isActiveSection
                    horizontalAlignment: sidebarRoot.collapsed ? Text.AlignHCenter : Text.AlignLeft
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    color: libBtn.hovered ? Theme.bgElevated : "transparent"
                    radius: 4
                    border.color: libBtn.visualFocus ? Theme.accent : "transparent"
                    border.width: libBtn.visualFocus ? 2 : 0
                }
                onClicked: {
                    if (libBtn.isOffline) {
                        if (libBtn.serverNode) libBtn.serverNode.forceProbe();
                        return;
                    }
                    sidebarRoot.librarySelected(libBtn.mId, libBtn.mTitle, libBtn.mType, libBtn.mServerUrl, libBtn.mUniqueId, libBtn.mServerToken, libBtn.mServerName);
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
