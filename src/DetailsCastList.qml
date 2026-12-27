import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "Theme.js" as Theme

Item {
    id: rootItem
    property var detailsData: null
    property var rootApp: null

    Layout.fillWidth: true
    Layout.preferredHeight: visible ? castRoot.implicitHeight : 0
    
    // Hide completely if there is no cast data
    visible: !!(detailsData && detailsData.Role && detailsData.Role.length > 0)

    ColumnLayout {
        id: castRoot
        anchors.fill: parent
        spacing: 20

        Text {
            text: "Cast & Crew"
            color: "white"
            font.pixelSize: 22
            font.bold: true
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 160

            ListView {
                id: detailsCastList
                objectName: "detailsCastList"
                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: 20
                clip: true
                interactive: false
                model: (detailsData && detailsData.Role && detailsData.Role.length > 0) ? detailsData.Role : []
                
                Behavior on contentX {
                    NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                }

                delegate: Item {
                    width: 100
                    height: 160

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 5

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 80
                            Layout.preferredHeight: 80

                            Image {
                                id: castImg
                                anchors.fill: parent
                                source: {
                                    if (!modelData.thumb) return "";
                                    if (modelData.thumb.startsWith("http") || modelData.thumb.startsWith("data:")) return modelData.thumb;
                                    return rootApp ? (rootApp && rootApp.controller && rootApp.controller.detailsModel && rootApp.controller.detailsModel.currentServerUrl !== "" ? rootApp.controller.detailsModel.currentServerUrl : (rootApp ? rootApp.serverUrl : "")) + modelData.thumb + "?X-Plex-Token=" + (rootApp.controller.detailsModel.currentServerToken !== "" ? rootApp.controller.detailsModel.currentServerToken : rootApp.token) : "";
                                }
                                fillMode: Image.PreserveAspectCrop
                                layer.enabled: true
                                visible: false
                            }

                            Rectangle {
                                id: maskRect
                                anchors.fill: parent
                                radius: 40
                                color: "black"
                                layer.enabled: true
                                visible: false
                            }

                            MultiEffect {
                                source: castImg
                                anchors.fill: parent
                                maskEnabled: true
                                maskSource: maskRect
                            }
                        }

                        Text {
                            text: modelData.tag || ""
                            color: "white"
                            font.pixelSize: 14
                            font.bold: true
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            text: modelData.role || ""
                            color: Theme.textSecondary
                            font.pixelSize: 12
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        
                        Item { Layout.fillHeight: true }
                    }
                }
            }
            
            HoverHandler { id: castHover }

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 40
                color: castLeftHover.hovered ? Theme.scrimDark : Theme.scrimMedium
                visible: detailsCastList.contentX > 0
                opacity: castHover.hovered ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                Text { anchors.centerIn: parent; text: "❮"; color: castLeftHover.hovered ? Theme.accent : "white"; font.pixelSize: 32; font.bold: true }
                HoverHandler { id: castLeftHover }
                MouseArea { anchors.fill: parent; onClicked: detailsCastList.contentX = Math.max(0, detailsCastList.contentX - 400) }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 40
                color: castRightHover.hovered ? Theme.scrimDark : Theme.scrimMedium
                visible: detailsCastList.contentWidth > detailsCastList.width && detailsCastList.contentX < (detailsCastList.contentWidth - detailsCastList.width)
                opacity: castHover.hovered ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                Text { anchors.centerIn: parent; text: "❯"; color: castRightHover.hovered ? Theme.accent : "white"; font.pixelSize: 32; font.bold: true }
                HoverHandler { id: castRightHover }
                MouseArea { anchors.fill: parent; onClicked: detailsCastList.contentX = Math.min(detailsCastList.contentWidth - detailsCastList.width, detailsCastList.contentX + 400) }
            }
        }
    }
}
