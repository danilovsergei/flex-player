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
                color: "#151515"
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
                            color: homeTabButton.hovered || homeTabButton.pressed ? "#2e2e2e" : "transparent"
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
                            
                            text: {
                                var sName = (typeof modelData !== 'undefined' && modelData.serverName) ? " (" + modelData.serverName + ")" : ((typeof model !== 'undefined' && model.serverName) ? " (" + model.serverName + ")" : "");
                                var mType = (typeof modelData !== 'undefined' && modelData.type) ? modelData.type : model.type;
                                var mTitle = (typeof modelData !== 'undefined' && modelData.title) ? modelData.title : model.title;
                                return mainWindow.sidebarCollapsed ? mainWindow.getLibraryIcon(mType) : mainWindow.getLibraryIcon(mType) + " " + mTitle + sName;
                            }
                            
                            property string mUniqueId: (typeof modelData !== 'undefined' && modelData.uniqueId) ? modelData.uniqueId : ((typeof modelData !== 'undefined' && modelData.id) ? modelData.id : model.ratingKey)
                            property string mId: (typeof modelData !== 'undefined' && modelData.id) ? modelData.id : model.ratingKey
                            property string mType: (typeof modelData !== 'undefined' && modelData.type) ? modelData.type : model.type
                            property string mTitle: (typeof modelData !== 'undefined' && modelData.title) ? modelData.title : model.title
                            property string mServerUrl: (typeof modelData !== 'undefined' && modelData.serverUrl) ? modelData.serverUrl : ((typeof model !== 'undefined' && model.serverUrl) ? model.serverUrl : "")
                            property string mServerToken: (typeof modelData !== 'undefined' && modelData.serverToken) ? modelData.serverToken : ((typeof model !== 'undefined' && model.serverToken) ? model.serverToken : "")
                            property string mServerName: (typeof modelData !== 'undefined' && modelData.serverName) ? modelData.serverName : ((typeof model !== 'undefined' && model.serverName) ? model.serverName : "")
                            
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
