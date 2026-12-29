import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexDetailsHelper.js" as PlexDetailsHelper

Popup {
    id: dialogRoot
    objectName: "saveSmartCollectionDialog"

    property var appCtrl: null
    property var appSet: null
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
            color: Theme.textPrimary
            font.pixelSize: 18
            font.bold: true
        }

        DialogTextInput {
            id: smartCollectionNameInput
            Layout.fillWidth: true
            inputObjectName: "smartCollectionNameInput"
            placeholderText: "Smart Collection Name..."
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
                var ep = PlexDetailsHelper.resolveLibraryEndpoint(dialogRoot.appCtrl, dialogRoot.appSet);
                if (!ep) return;

                var params = dialogRoot.buildFilterParamsFn ? dialogRoot.buildFilterParamsFn() : [];
                params.push("sort=addedAt:desc");

                var typeStr = dialogRoot.appCtrl.currentLibraryType === "show" ? "2" : "1";
                var queryString = params.join("&");

                dialogRoot.appCtrl.apiClient.createSmartCollection(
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
