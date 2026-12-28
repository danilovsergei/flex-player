import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexDetailsHelper.js" as PlexDetailsHelper

Item {
    implicitWidth: 1280
    implicitHeight: 720
    id: root
    objectName: "playlistDetailsView"

    property var rootApp: null
    property var appSettings: rootApp ? rootApp.appSettings : null
    
    property string rawJson: "{}"
    property var detailsData: null
    property var tracksData: null
    property var historyStack: []
    readonly property bool isPlayingAudio: playlistQueue.currentlyPlayingMediaUrl !== "" &&
        rootApp !== null &&
        rootApp.playerView !== null &&
        rootApp.playerView.currentMediaUrl === playlistQueue.currentlyPlayingMediaUrl &&
        rootApp.playerView.mpvObject !== null &&
        !rootApp.playerView.mpvObject.idleActive

    signal backRequested()

    onRawJsonChanged: {
        if (rawJson !== "{}" && rawJson !== "undefined" && rawJson !== "") {
            try {
                var parsed = JSON.parse(rawJson)
                if (parsed && parsed.MediaContainer && Array.isArray(parsed.MediaContainer.Metadata) && parsed.MediaContainer.Metadata.length > 0) {
                    detailsData = parsed.MediaContainer.Metadata[0]
                    fetchTracks()
                } else {
                    detailsData = null
                    tracksData = null
                    playlistQueue.playlistModel.clear()
                }
            } catch(e) {
                detailsData = null
                tracksData = null
                playlistQueue.playlistModel.clear()
            }
        } else {
            detailsData = null
            tracksData = null
            historyStack = []
            playlistQueue.playlistModel.clear()
        }
    }

    onVisibleChanged: {
        if (visible && detailsData === null && rawJson !== "{}" && rawJson !== "undefined" && rawJson !== "") rawJsonChanged()
    }

    function fetchTracks() {
        if (!detailsData || !detailsData.ratingKey || !rootApp) return;
        var requestedKey = detailsData.ratingKey;
        var ep = PlexDetailsHelper.resolveDetailsEndpoint(rootApp);
        if (!ep || !rootApp.controller || !rootApp.controller.connectionManager) {
            playlistQueue.playlistModel.clear();
            tracksData = [];
            return;
        }
        var url = ep.url + "/playlists/" + encodeURIComponent(requestedKey) + "/items";
        rootApp.controller.connectionManager.requestJson("GET", url, ep.token, function(responseText, statusCode, errorString) {
            if (!detailsData || detailsData.ratingKey !== requestedKey) return;
            if (statusCode === 200 && errorString === "" && responseText !== "") {
                try {
                    var parsed = JSON.parse(responseText);
                    if (parsed.MediaContainer && parsed.MediaContainer.Metadata) {
                        tracksData = parsed.MediaContainer.Metadata;
                        PlexDetailsHelper.populateTrackQueue(tracksData, playlistQueue, ep.url, ep.token);
                    } else {
                        playlistQueue.playlistModel.clear();
                        tracksData = [];
                    }
                } catch (e) {
                    console.error("Failed to parse playlist tracks:", e);
                    playlistQueue.playlistModel.clear();
                    tracksData = [];
                }
            } else {
                console.warn("PlaylistDetailsView failed to fetch tracks: HTTP " + statusCode + " " + errorString);
                playlistQueue.playlistModel.clear();
                tracksData = [];
            }
        });
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bgBase
    }

    Rectangle {
        id: topBar
        height: 60
        color: "#1A1A1A"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        z: 10

        Button {
            id: backButton
            objectName: "backButton"
            text: "← Back"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 20
            background: Rectangle { color: "transparent" }
            contentItem: Text {
                text: parent.text
                color: parent.hovered ? Theme.accent : "white"
                font.pixelSize: 18
                font.bold: true
            }
            onClicked: {
                if (historyStack.length > 0) {
                    var newStack = historyStack.slice();
                    var prevJson = newStack.pop();
                    historyStack = newStack;
                    rawJson = prevJson;
                } else {
                    root.backRequested();
                }
            }
        }
    }

    ColumnLayout {
        anchors.top: topBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 40
        spacing: 20

        CopyableHeading {
            Layout.fillWidth: true
            fontPixelSize: 48
            titleObjectName: "playlistDetailsTitle"
            buttonObjectName: "playlistDetailsCopyTitleButton"
            function formatDuration(ms) {
                if (!ms) return "";
                var totalMinutes = Math.floor(ms / 60000);
                var hours = Math.floor(totalMinutes / 60);
                var minutes = totalMinutes % 60;
                if (hours > 0) {
                    return " - " + hours + "h " + minutes + " minutes";
                } else {
                    return " - " + minutes + " minutes";
                }
            }
            text: detailsData ? (detailsData.title + (detailsData.leafCount ? " (" + detailsData.leafCount + ")" : "") + formatDuration(detailsData.duration)) : "Unknown Playlist"
            copyText: detailsData && detailsData.title ? detailsData.title : ""
            copyEnabled: Boolean(detailsData && detailsData.title)
            tooltipText: "Copy playlist title"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 20
            
            FlexButton {
                id: playlistPlayAllBtn
                objectName: "playlistPlayAllButton"
                variant: "primary"
                text: "Play All"
                iconSource: "../assets/play.svg"
                iconObjectName: "playlistPlayAllIcon"
                iconEffectObjectName: "playlistPlayAllIconEffect"
                minWidth: 150
                onClicked: {
                    if (playlistQueue.playlistModel.count > 0) {
                        playlistQueue.playTrackAtIndex(0);
                    }
                }
            }

            
            Item { Layout.fillWidth: true }
        }

        PlaylistQueueView {
            id: playlistQueue
            objectName: "playlistQueueView"
            rootApp: root.rootApp
            Layout.fillWidth: true
            Layout.fillHeight: true
            isAlbumMode: true
            hideHeader: true
            appCtrl: root.rootApp ? root.rootApp.controller : null
            appSettings: root.rootApp ? root.rootApp.appSettings : null
        }
    }
}
