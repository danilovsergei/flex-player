import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

Popup {
    id: dialogRoot
    objectName: "saveSmartCollectionDialog"

    property var appCtrl: null
    property var appSet: null
    property bool advancedMatchAny: false
    property var buildFilterParamsFn: null

    width: 400
    height: 200
    modal: true
    focus: true
    padding: 0
    background: Rectangle {
        color: Theme.bgBase
        border.color: Theme.border
        radius: 8
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 15

        Text {
            text: "Save as Smart Collection"
            color: "white"
            font.pixelSize: 18
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            height: 40
            color: Theme.bgElevated
            radius: 4
            border.color: Theme.border

            TextInput {
                id: smartCollectionNameInput
                objectName: "smartCollectionNameInput"
                anchors.fill: parent
                anchors.margins: 10
                color: "white"
                verticalAlignment: TextInput.AlignVCenter
                font.pixelSize: 14
                clip: true

                Text {
                    text: "Smart Collection Name..."
                    color: Theme.textMuted
                    font.pixelSize: 14
                    visible: parent.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        FlexButton {
            id: saveSmartBtn
            objectName: "saveSmartBtn"
            variant: "primary"
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            font.pixelSize: 14
            buttonRadius: 6
            visible: smartCollectionNameInput.text !== ""
            text: "Save"
            onClicked: {
                if (!dialogRoot.appCtrl) return;
                var cmUrl = dialogRoot.appCtrl.connectionManager ? dialogRoot.appCtrl.connectionManager.activeUrl : "";
                var primaryUrl = cmUrl !== "" ? cmUrl : (dialogRoot.appSet ? dialogRoot.appSet.serverUrl : "");
                var primaryToken = dialogRoot.appSet ? dialogRoot.appSet.token : "";
                var ep = PlexUrlHelper.resolveServerEndpoint(
                    dialogRoot.appCtrl.currentServerUrl,
                    dialogRoot.appCtrl.currentServerToken,
                    primaryUrl,
                    primaryToken
                );
                if (!ep) return;

                var params = dialogRoot.buildFilterParamsFn ? dialogRoot.buildFilterParamsFn() : [];
                params.push("sort=addedAt:desc");
                if (dialogRoot.advancedMatchAny) {
                    params.push("or=1");
                }

                var typeStr = dialogRoot.appCtrl.currentLibraryType === "show" ? "2" : "1";
                var queryString = params.join("&");

                dialogRoot.appCtrl.libraryAllModel.createSmartCollection(
                    ep.url,
                    ep.token,
                    smartCollectionNameInput.text,
                    typeStr,
                    dialogRoot.appCtrl.currentLibraryId,
                    queryString
                );
                dialogRoot.close();
            }
        }
    }

    onOpened: {
        smartCollectionNameInput.text = "";
    }
}
