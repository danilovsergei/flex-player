import flex.plex 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "PlexUrlHelper.js" as PlexUrlHelper
import "Theme.js" as Theme

Popup {
    id: root
    objectName: "addToCollectionDialog"

    property var appCtrl: null
    property var appSet: null
    property var getFilteredIdsFn: null
    property string loadError: ""

    function resolveEndpoint() {
        if (!root.appCtrl) return null;
        var cm = root.appCtrl.connectionManager || null;
        var cmUrl = cm ? cm.activeUrl : "";
        var primaryUrl = cmUrl !== "" ? cmUrl : (root.appSet ? root.appSet.serverUrl : "");
        var primaryToken = PlexUrlHelper.resolvePrimaryToken(cm, root.appSet);
        return PlexUrlHelper.resolveServerEndpoint(
            root.appCtrl.currentServerUrl,
            root.appCtrl.currentServerToken,
            primaryUrl,
            primaryToken
        );
    }

    function reloadCollections() {
        var ep = resolveEndpoint();
        if (!ep || !root.appCtrl || !root.appCtrl.libraryCollectionsModel || !root.appCtrl.currentLibraryId || root.appCtrl.currentLibraryId === "") return;
        root.appCtrl.libraryCollectionsModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections");
    }

    anchors.centerIn: parent
    width: 400
    height: 500
    modal: true
    focus: true
    padding: 0
    background: Rectangle {
        color: Theme.bgBase
        border.color: Theme.border
        radius: 8
    }

    PlexModel {
        id: collectionsBaseModel
        connectionManager: root.appCtrl ? root.appCtrl.connectionManager : null
        onModelReset: root.loadError = ""
        onRequestFailed: function(op, status, err) {
            var detail = (err && err !== "") ? err : "Request failed";
            if (status > 0 && detail.indexOf("HTTP " + status) !== 0) {
                detail = "HTTP " + status + ": " + detail;
            }
            root.loadError = "Failed to load collections (" + detail + ").";
            if (root.appCtrl && typeof root.appCtrl.handleModelRequestFailed === "function") {
                root.appCtrl.handleModelRequestFailed(op, status, err);
            }
        }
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
            color: Theme.bgElevated
            radius: 4
            border.color: Theme.border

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
                    color: Theme.textMuted
                    font.pixelSize: 14
                    visible: parent.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        Text {
            objectName: "collectionsLoadErrorText"
            visible: root.loadError !== ""
            text: root.loadError
            color: Theme.danger
            font.pixelSize: 13
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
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
                    color: parent.hovered ? Theme.bgHover : "transparent"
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
        target: root.appCtrl ? root.appCtrl : null
        function onSessionCleared() {
            reloadTimer.stop()
            root.loadError = ""
            if (root.opened) root.close()
        }
    }

    Connections {
        target: root.appCtrl ? root.appCtrl.libraryAllModel : null
        function onSmartCollectionCreated() {
            root.reloadCollections()
        }
        function onSmartCollectionUpdated() {
            root.reloadCollections()
        }
    }

    onOpened: {
        collectionSearchInput.text = "";
        root.loadError = "";
        var ep = root.resolveEndpoint();
        if (!ep || !root.appCtrl || !root.appCtrl.currentLibraryId || root.appCtrl.currentLibraryId === "") return;
        collectionsBaseModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections");
    }
}
