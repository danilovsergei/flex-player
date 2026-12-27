import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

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
                if (parsed.MediaContainer && parsed.MediaContainer.Metadata) {
                    detailsData = parsed.MediaContainer.Metadata[0]
                    fetchTracks()
                } else {
                    detailsData = null
                }
            } catch(e) {
                detailsData = null
            }
        }
    }

    onVisibleChanged: {
        if (visible) rawJsonChanged()
    }

    function fetchTracks() {
        if (!detailsData || !rootApp) return;
        var req = new XMLHttpRequest();
        var mServerUrl = rootApp && rootApp.controller && rootApp.controller.detailsModel && rootApp.controller.detailsModel.currentServerUrl !== "" ? rootApp.controller.detailsModel.currentServerUrl : (rootApp ? rootApp.serverUrl : "");
        var mServerToken = rootApp && rootApp.controller && rootApp.controller.detailsModel && rootApp.controller.detailsModel.currentServerToken !== "" ? rootApp.controller.detailsModel.currentServerToken : rootApp.token;
        var url = mServerUrl + "/playlists/" + detailsData.ratingKey + "/items?X-Plex-Token=" + mServerToken;
        req.open("GET", url, true);
        req.setRequestHeader("Accept", "application/json");
        req.onreadystatechange = function() {
            if (req.readyState === XMLHttpRequest.DONE) {
                if (req.status === 200) {
                    try {
                        var parsed = JSON.parse(req.responseText);
                        playlistQueue.playlistModel.clear();
                        if (parsed.MediaContainer && parsed.MediaContainer.Metadata) {
                            tracksData = parsed.MediaContainer.Metadata;
                            for (var i = 0; i < tracksData.length; i++) {
                                var track = tracksData[i];
                                var trackUrl = "";
                                if (track.Media && track.Media.length > 0 && track.Media[0].Part && track.Media[0].Part.length > 0) {
                                    var part = track.Media[0].Part[0];
                                    var partKey = part.key || part.file || "";
                                    if (partKey) trackUrl = mServerUrl + partKey + "?X-Plex-Token=" + mServerToken;
                                }
                                var meta = playlistQueue.parseTrackMetadata(track);
                                var trackData = {
                                    "title": meta.title,
                                    "album": meta.album,
                                    "artist": meta.artist,
                                    "mediaUrl": trackUrl,
                                    "duration": track.duration || 0,
                                    "isSelected": false,
                                    "ratingKey": track.ratingKey || track.key || ""
                                };
                                playlistQueue.playlistModel.append(trackData);
                            }
                        } else {
                            tracksData = [];
                        }
                    } catch (e) {
                        console.error("Failed to parse playlist tracks:", e);
                        playlistQueue.playlistModel.clear();
                        tracksData = [];
                    }
                } else {
                    console.log("Failed to fetch tracks: " + req.status);
                    playlistQueue.playlistModel.clear();
                    tracksData = [];
                }
            }
        }
        req.send();
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bgBase
    }

    Rectangle {
        id: topBar
        Layout.fillWidth: true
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
            Layout.fillWidth: true
            Layout.fillHeight: true
            isAlbumMode: true
            hideHeader: true
            appCtrl: root.rootApp ? root.rootApp.controller : null
            appSettings: root.rootApp ? root.rootApp.appSettings : null
        }
    }
}
