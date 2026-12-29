import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "AppTabs.js" as AppTabs
import "Theme.js" as Theme

Rectangle {
                property var mainWindow
                                Layout.preferredWidth: mainWindow.sidebarCollapsed ? 60 : 260
                Layout.fillHeight: true
                color: Theme.bgBase
                objectName: "sidebar"
                
                Behavior on Layout.preferredWidth {
                    NumberAnimation { duration: 150 }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: mainWindow.sidebarCollapsed ? 10 : 20
                    spacing: 15

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: 30
                        spacing: 10
                        
                        Image {
                            source: "../assets/flex_icon.svg"
                            sourceSize.width: mainWindow.sidebarCollapsed ? 48 : 64
                            sourceSize.height: mainWindow.sidebarCollapsed ? 48 : 64
                            fillMode: Image.PreserveAspectFit
                        }
                        
                        Text {
                            text: "FLEX"
                            color: mainWindow.plexOrange
                            font.pixelSize: 28
                            font.bold: true
                            visible: !mainWindow.sidebarCollapsed
                        }
                    }

                    Button {
                        id: homeTabButton
                        text: mainWindow.sidebarCollapsed ? "🏠" : "🏠 Home"
                        objectName: "homeTabButton"
                        Accessible.name: "Home"
                        Layout.fillWidth: true
                        hoverEnabled: true
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        contentItem: Text {
                            text: homeTabButton.text
                            color: mainWindow.currentTab === AppTabs.Home ? mainWindow.plexOrange : "white"
                            font.pixelSize: 18
                            font.bold: mainWindow.currentTab === AppTabs.Home
                            horizontalAlignment: mainWindow.sidebarCollapsed ? Text.AlignHCenter : Text.AlignLeft
                        }
                        background: Rectangle {
                            color: homeTabButton.hovered || homeTabButton.pressed ? Theme.bgElevated : "transparent"
                            border.width: homeTabButton.visualFocus ? 1.5 : 0
                            border.color: mainWindow.plexOrange
                            radius: 4
                        }
                        onClicked: {
                            if (mainWindow.currentTab === AppTabs.Home) {
                                mainWindow.refreshPage()
                            } else {
                                mainWindow.currentTab = AppTabs.Home
                            }
                        }
                    }

                    Repeater {
                        id: sidebarLibraryRepeater
                        objectName: "sidebarLibraryRepeater"
                        model: mainWindow.controller ? mainWindow.controller.homeLibrariesList : []
                        delegate: Button {
                            visible: true
                            Layout.preferredHeight: 40
                            
                            function itemProp(name, fallback) {
                                if (typeof modelData !== "undefined" && modelData !== null && modelData[name] !== undefined && modelData[name] !== null && modelData[name] !== "") {
                                    return modelData[name];
                                }
                                if (typeof model !== "undefined" && model !== null && model[name] !== undefined && model[name] !== null && model[name] !== "") {
                                    return model[name];
                                }
                                return fallback;
                            }

                            text: {
                                var sName = itemProp("serverName", "");
                                var suffix = sName ? " (" + sName + ")" : "";
                                return mainWindow.sidebarCollapsed ? mainWindow.getLibraryIcon(mType) : mainWindow.getLibraryIcon(mType) + " " + mTitle + suffix;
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

                            function updateServerNode() {
                                serverNode = (mainWindow.controller && mainWindow.controller.connectionManager && mServerName !== "")
                                    ? mainWindow.controller.connectionManager.getServer(mServerName)
                                    : null;
                            }

                            onMServerNameChanged: updateServerNode()
                            Component.onCompleted: updateServerNode()

                            Connections {
                                target: mainWindow.controller ? mainWindow.controller.connectionManager : null
                                function onServersChanged() {
                                    updateServerNode();
                                }
                            }
                            
                            objectName: "libTabButton_" + mUniqueId
                            Layout.fillWidth: true
                            contentItem: Text {
                                text: {
                                    var sName = mServerName ? " (" + mServerName + ")" : "";
                                    var offlineStr = isOffline ? " ❌" : "";
                                    return mainWindow.sidebarCollapsed ? mainWindow.getLibraryIcon(mType) : mainWindow.getLibraryIcon(mType) + " " + mTitle + sName + offlineStr;
                                }
                                color: isOffline ? Theme.textMuted : (AppTabs.isLibrarySectionTab(mainWindow.currentTab) && mainWindow.controller && mainWindow.controller.currentLibraryUniqueId && mainWindow.controller.currentLibraryUniqueId.toString() === mUniqueId.toString() ? mainWindow.plexOrange : "white")
                                font.pixelSize: 18
                                font.bold: AppTabs.isLibrarySectionTab(mainWindow.currentTab) && mainWindow.controller && mainWindow.controller.currentLibraryUniqueId && mainWindow.controller.currentLibraryUniqueId.toString() === mUniqueId.toString()
                                horizontalAlignment: mainWindow.sidebarCollapsed ? Text.AlignHCenter : Text.AlignLeft
                            }
                            background: Rectangle { color: "transparent" }
                            onClicked: {
                                if (isOffline) { if (serverNode) serverNode.forceProbe(); return; }
                                mainWindow.loadLibraryContent(mId, mTitle, mType, mServerUrl, mUniqueId, mServerToken, mServerName)
                                if (mType === "artist") {
                                    mainWindow.currentTab = AppTabs.Music // Switch to Music Browser view
                                } else {
                                    mainWindow.currentTab = AppTabs.Library // Switch to library Recommend view
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true } // Spacer
                }
            }
