import flex.plex 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "PlexUrlHelper.js" as PlexUrlHelper

Popup {
    id: root
    objectName: "addToCollectionDialog"

    property var appCtrl: null
    property var appSet: null
    property var getFilteredIdsFn: null

    function resolveEndpoint() {
        if (!root.appCtrl) return null;
        var cmUrl = root.appCtrl.connectionManager ? root.appCtrl.connectionManager.activeUrl : "";
        var primaryUrl = cmUrl !== "" ? cmUrl : (root.appSet ? root.appSet.serverUrl : "");
        var primaryToken = root.appSet ? root.appSet.token : "";
        return PlexUrlHelper.resolveServerEndpoint(
            root.appCtrl.currentServerUrl,
            root.appCtrl.currentServerToken,
            primaryUrl,
            primaryToken
        );
    }

    function reloadCollections() {
        var ep = resolveEndpoint();
        if (!ep || !root.appCtrl || !root.appCtrl.libraryCollectionsModel) return;
        root.appCtrl.libraryCollectionsModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections");
    }

    anchors.centerIn: parent
    width: 400
    height: 500
    modal: true
    focus: true
    padding: 0
    background: Rectangle {
        color: "#111"
        border.color: "#444"
        radius: 8
    }

    PlexModel {
        id: collectionsBaseModel
        connectionManager: root.appCtrl ? root.appCtrl.connectionManager : null
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 15

        Text {
            text: "Add to Collection"
            color: "white"
            font.pixelSize: 18
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            height: 40
            color: "#222"
            radius: 4
            border.color: "#444"

            TextInput {
                id: collectionSearchInput
                objectName: "collectionSearchInput"
                anchors.fill: parent
                anchors.margins: 10
                color: "white"
                verticalAlignment: TextInput.AlignVCenter
                font.pixelSize: 14
                clip: true

                Text {
                    text: "Search or create new..."
                    color: "#888"
                    font.pixelSize: 14
                    visible: parent.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        ListView {
            id: addToCollectionListView
            objectName: "addToCollectionListView"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: collectionsBaseModel

            delegate: ItemDelegate {
                objectName: "colOption_" + model.ratingKey
                property bool match: !model.smart && (collectionSearchInput.text === "" || (model.title !== undefined && model.title.toLowerCase().indexOf(collectionSearchInput.text.toLowerCase()) !== -1))
                width: ListView.view.width
                height: match ? 50 : 0
                visible: match
                text: model.title !== undefined ? model.title : ""

                contentItem: Text {
                    text: parent.text
                    color: "white"
                    font.pixelSize: 14
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 10
                }
                background: Rectangle {
                    color: parent.hovered ? "#333" : "transparent"
                    radius: 4
                }
                onClicked: {
                    var ep = root.resolveEndpoint();
                    if (!ep || !root.appCtrl || !root.appCtrl.libraryAllModel) return;
                    var ids = root.getFilteredIdsFn ? root.getFilteredIdsFn() : "";
                    root.appCtrl.libraryAllModel.addToCollection(ep.url, ep.token, model.ratingKey, ids);
                    root.close();
                    reloadTimer.start();
                }
            }
        }

        FlexButton {
            id: createCollectionBtn
            objectName: "createCollectionBtn"
            variant: "primary"
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            font.pixelSize: 14
            buttonRadius: 6
            visible: collectionSearchInput.text !== ""
            text: "Create Collection: " + collectionSearchInput.text
            onClicked: {
                var ep = root.resolveEndpoint();
                if (!ep || !root.appCtrl || !root.appCtrl.libraryAllModel) return;
                var ids = root.getFilteredIdsFn ? root.getFilteredIdsFn() : "";
                root.appCtrl.libraryAllModel.putEndpoint(
                    ep.url,
                    ep.token,
                    "/library/sections/" + root.appCtrl.currentLibraryId + "/all?type=" + (root.appCtrl.currentLibraryType === "show" ? "2" : "1") + "&id=" + ids + "&collection[0].tag.tag=" + encodeURIComponent(collectionSearchInput.text)
                );
                root.close();
                reloadTimer.start();
            }
        }
    }

    Timer {
        id: reloadTimer
        interval: 1500
        onTriggered: root.reloadCollections()
    }

    Connections {
        target: root.appCtrl ? root.appCtrl.libraryAllModel : null
        function onSmartCollectionCreated() {
            console.log("Smart collection created! Triggering immediate reload...")
            root.reloadCollections()
        }
        function onSmartCollectionUpdated() {
            console.log("Smart collection updated! Triggering immediate reload...")
            root.reloadCollections()
        }
    }

    onOpened: {
        collectionSearchInput.text = "";
        var ep = root.resolveEndpoint();
        if (!ep || !root.appCtrl) return;
        collectionsBaseModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections");
    }
}
