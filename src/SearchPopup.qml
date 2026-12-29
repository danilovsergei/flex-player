import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Popup {
    id: root
    width: 600
    property real maxPopupHeight: rootApp ? rootApp.height * 0.9 : 800
    property real contentBasedHeight: resultsList.contentHeight + 100
    height: Math.min(maxPopupHeight, Math.max(150, contentBasedHeight))
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    enter: null
    exit: null

    property var rootApp
    signal resultClicked(string ratingKey, string serverUrl, string serverToken, string type, string title)
    signal moreResultsClicked(string query)

    background: Rectangle {
        color: Theme.bgElevated
        radius: 10
        border.color: Theme.border
        border.width: 1
    }

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        Text {
            text: rootApp && rootApp.controller && rootApp.controller.isSearching ? "Searching..." : "Search Results"
            color: Theme.textSecondary
            font.pixelSize: 14
            font.bold: true
            Layout.fillWidth: true
            Layout.leftMargin: 10
        }

        ListView {
            id: resultsList
            objectName: "searchPopupList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: rootApp && rootApp.controller ? rootApp.controller.searchResultsModel : null
            
            delegate: Rectangle {
                width: ListView.view.width
                height: 80
                color: searchDelegateMouse.containsMouse ? Theme.bgSelected : "transparent"
                radius: 5
                
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 15
                    
                    Rectangle {
                        Layout.preferredWidth: 48
                        Layout.preferredHeight: 70
                        color: Theme.bgSurface
                        radius: 4
                        clip: true
                        
                        Image {
                            anchors.fill: parent
                            source: model.thumbUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        
                        Text {
                            text: model.title
                            color: Theme.textPrimary
                            font.pixelSize: 18
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        
                        RowLayout {
                            spacing: 10
                            Text {
                                text: model.year > 0 ? model.year : ""
                                color: Theme.textSecondary
                                font.pixelSize: 14
                            }
                            Rectangle { Layout.preferredWidth: 4; Layout.preferredHeight: 4; radius: 2; color: Theme.textMuted; visible: model.year > 0 }
                            Text {
                                text: {
                                    if (model.type === "movie") return "Movie"
                                    if (model.type === "show") return "Show"
                                    return model.type
                                }
                                color: Theme.textSecondary
                                font.pixelSize: 14
                            }
                            Rectangle { Layout.preferredWidth: 4; Layout.preferredHeight: 4; radius: 2; color: Theme.textMuted }
                            Text {
                                text: model.serverName
                                color: Theme.accent
                                font.pixelSize: 14
                            }
                        }
                    }
                }
                
                MouseArea {
                    id: searchDelegateMouse
                    objectName: "searchDelegateMouse"
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        root.close()
                        root.resultClicked(model.ratingKey, model.serverUrl, model.serverToken || "", model.type, model.title)
                    }
                }
            }
            
            Text {
                text: "No results found."
                color: Theme.textSecondary
                font.pixelSize: 16
                anchors.centerIn: parent
                visible: resultsList.count === 0 && rootApp && rootApp.controller && !rootApp.controller.isSearching
            }
        }
        
        Button {
            id: moreBtn
            objectName: "moreResultsBtn"
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            visible: resultsList.count > 0
            background: Rectangle {
                color: moreBtn.hovered ? Theme.bgHover : "transparent"
                radius: 5
            }
            contentItem: Text {
                text: "More results"
                color: Theme.accent
                font.pixelSize: 16
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: {
                root.close()
                root.moreResultsClicked("")
            }
        }
    }
}
