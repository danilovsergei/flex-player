import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme
import "PlexDetailsHelper.js" as PlexDetailsHelper

Rectangle {
    id: root
    
    property string text: "Filter"
    property string filterType: ""
    property string selectedValue: ""
    property string selectedLabel: ""
    property var appCtrl: null
    property var appSet: null
    
    property bool isAdded: false
    visible: isAdded
    
    property bool active: selectedValue !== ""
    property color activeColor: Theme.accent
    property int maxPopupWidth: 250
    property string loadError: ""
    
    signal valueSelected(string value)
    signal removeClicked()
    
    height: 32
    width: rowLayout.width + 30
    radius: 16
    color: active ? activeColor : "transparent"
    border.color: active ? "transparent" : Theme.borderStrong
    border.width: 1

    PlexModel {
        id: filterOptionsModel
        objectName: "filterOptionsModel"
        connectionManager: appCtrl ? appCtrl.connectionManager : null
        onModelReset: root.loadError = ""
        onRequestFailed: function(op, status, err) {
            var detail = (err && err !== "") ? err : "Request failed";
            if (status > 0 && detail.indexOf("HTTP " + status) !== 0) {
                detail = "HTTP " + status + ": " + detail;
            }
            root.loadError = "Failed to load filter options (" + detail + ").";
            if (root.appCtrl && typeof root.appCtrl.handleModelRequestFailed === "function") {
                root.appCtrl.handleModelRequestFailed(op, status, err);
            }
        }
    }

    Row {
        id: rowLayout
        anchors.centerIn: parent
        spacing: 8
        
        Item {
            width: innerRow.width
            height: innerRow.height
            
            Row {
                id: innerRow
                spacing: 8
                Text {
                    text: root.active ? (root.text + ": " + root.selectedLabel) : root.text
                    color: root.active ? Theme.textOnAccent : Theme.textPrimary
                    font.pixelSize: 14
                    font.bold: true
                }
                Text {
                    text: "▾"
                    color: root.active ? Theme.textOnAccent : Theme.textPrimary
                    font.pixelSize: 14
                }
            }
            
            MouseArea {
                objectName: "chipClickArea"
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    filterPopup.open()
                    if (appCtrl && appCtrl.currentLibraryId !== "") {
                        var endpoint = "/library/sections/" + appCtrl.currentLibraryId + "/" + root.filterType
                        var params = []
                        if (appCtrl.currentLibraryType === "show") {
                            params.push("type=2")
                        } else {
                            params.push("type=1")
                        }
                        if (params.length > 0) {
                            endpoint += "?" + params.join("&")
                        }
                        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSet);
                        if (ep) {
                            root.loadError = "";
                            filterOptionsModel.fetchEndpoint(ep.url, ep.token, endpoint)
                        }
                    }
                }
            }
        }
        
        Text {
            text: "✕"
            color: root.active ? Theme.textOnAccent : Theme.textPrimary
            font.pixelSize: 14
            font.bold: true
            MouseArea {
                objectName: "chipRemoveArea"
                anchors.fill: parent
                anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                onClicked: root.removeClicked()
            }
        }
    }

    Popup {
        id: filterPopup
        y: root.height + 5
        width: root.maxPopupWidth
        height: Math.min(420, contentLayout.implicitHeight + 20)
        padding: 0
        background: Rectangle {
            color: Theme.bgElevated
            border.color: Theme.borderStrong
            radius: 8
        }
        
        ColumnLayout {
            id: contentLayout
            anchors.fill: parent
            anchors.margins: 10
            spacing: 0
            
            Text {
                objectName: "filterOptionsErrorText"
                visible: root.loadError !== ""
                text: root.loadError
                color: Theme.danger
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.bottomMargin: 4
            }

            ListView {
                id: filterListView
                objectName: "filterListView"
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight > 0 ? Math.min(contentHeight, 400) : 0
                clip: true
                model: filterOptionsModel
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 320
                ScrollBar.vertical: FlexScrollBar {
                    targetActive: filterListView.moving
                }
                
                delegate: ItemDelegate {
                    id: filterOptDel
                    objectName: "filterOption_" + index
                    width: ListView.view ? ListView.view.width : implicitWidth
                    height: 40
                    Component.onCompleted: {
                        var desired = Math.min(480, Math.ceil(implicitWidth + 20))
                        if (desired > root.maxPopupWidth) {
                            root.maxPopupWidth = desired
                        }
                    }
                    onImplicitWidthChanged: {
                        var desired = Math.min(480, Math.ceil(implicitWidth + 20))
                        if (desired > root.maxPopupWidth) {
                            root.maxPopupWidth = desired
                        }
                    }
                    text: model.title !== undefined ? model.title : "" 
                    contentItem: Text {
                        text: filterOptDel.text
                        color: Theme.textPrimary
                        verticalAlignment: Text.AlignVCenter
                        rightPadding: 10
                        elide: Text.ElideRight
                    }
                    background: Rectangle {
                        width: ListView.view ? ListView.view.width : 0
                        height: 40
                        color: filterOptDel.hovered ? Theme.bgSelected : "transparent"
                    }
                    onClicked: {
                        var val = model.ratingKey !== undefined ? model.ratingKey : ""
                        var lbl = model.title !== undefined ? model.title : ""
                        
                        root.selectedValue = val
                        root.selectedLabel = lbl
                        root.valueSelected(val)
                        filterPopup.close()
                    }
                }
            }
        }
    }
}
