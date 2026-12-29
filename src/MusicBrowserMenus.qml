import QtQuick
import "PlexDetailsHelper.js" as PlexDetailsHelper

Item {
    id: menusRoot
    visible: false

    required property var playlistQueue
    required property var rootApp
    required property var appCtrl
    required property var appSettings

    signal loadPlexPlaylistsRequested()
    signal recursivelyAddFolderRequested(string folderId, int insertIndex)
    signal addPlexPlaylistRequested(string playlistId, int insertIndex)

    function openTrackMenu(trackNode) {
        trackContextMenu.trackId = trackNode.nodeId;
        trackContextMenu.trackTitle = trackNode.title;
        trackContextMenu.trackAlbum = trackNode.album;
        trackContextMenu.trackArtist = trackNode.artist;
        trackContextMenu.trackMediaUrl = trackNode.mediaUrl;
        trackContextMenu.trackDuration = trackNode.duration;
        trackContextMenu.popup();
    }

    function openFolderMenu(folderId, folderTitle) {
        contextMenu.folderId = folderId;
        contextMenu.folderTitle = folderTitle;
        contextMenu.popup();
    }

    function openPlaylistMenu(playlistId, playlistTitle) {
        plContextMenu.playlistId = playlistId;
        plContextMenu.playlistTitle = playlistTitle;
        plContextMenu.popup();
    }

    FlexMenu {
        id: trackContextMenu
        objectName: "trackContextMenu"
        menuMinWidth: 220
        property string trackId: ""
        property string trackTitle: ""
        property string trackAlbum: ""
        property string trackArtist: ""
        property string trackMediaUrl: ""
        property int trackDuration: 0
        onAboutToShow: {
            if (menusRoot.playlistQueue.plexPlaylistsModel.count === 0) {
                menusRoot.loadPlexPlaylistsRequested();
            }
            menusRoot.playlistQueue.fetchLatestPlaylist();
        }
        FlexMenuItem {
            text: "Add to Queue"
            onTriggered: {
                menusRoot.playlistQueue.playlistModel.append({
                    "title": trackContextMenu.trackTitle,
                    "album": trackContextMenu.trackAlbum,
                    "artist": trackContextMenu.trackArtist,
                    "mediaUrl": trackContextMenu.trackMediaUrl,
                    "duration": trackContextMenu.trackDuration,
                    "isSelected": false,
                    "ratingKey": trackContextMenu.trackId
                });
            }
        }
        FlexMenuItem {
            objectName: "trackAppendLatestContextMenuBtn"
            visible: menusRoot.playlistQueue.latestPlaylistId !== ""
            text: "Add to \"" + menusRoot.playlistQueue.latestPlaylistTitle + "\" Playlist"
            onTriggered: {
                menusRoot.playlistQueue.appendQueueToPlaylist(menusRoot.playlistQueue.latestPlaylistId, trackContextMenu.trackId);
            }
        }
        FlexMenuItem {
            objectName: "trackAppendContextMenuBtn"
            text: "Add to Playlist"
            onTriggered: {
                menusRoot.playlistQueue.openSaveQueueDialogForItems(trackContextMenu.trackId);
            }
        }
        FlexMenuItem {
            objectName: "trackDetailsContextMenuBtn"
            text: "Details"
            onTriggered: {
                menusRoot.playlistQueue.openTrackDetails(trackContextMenu.trackId, trackContextMenu.x, trackContextMenu.y);
            }
        }
        FlexMenuItem {
            objectName: "trackCopyTitleMenuItem"
            text: "Copy Title"
            onTriggered: {
                if (menusRoot.rootApp && menusRoot.rootApp.copyToClipboard) {
                    menusRoot.rootApp.copyToClipboard(trackContextMenu.trackTitle);
                }
            }
        }
    }

    FlexMenu {
        id: contextMenu
        objectName: "contextMenu"
        menuMinWidth: 220
        property string folderId: ""
        property string folderTitle: ""
        onAboutToShow: {
            if (menusRoot.playlistQueue.plexPlaylistsModel.count === 0) {
                menusRoot.loadPlexPlaylistsRequested();
            }
            menusRoot.playlistQueue.fetchLatestPlaylist();
        }
        FlexMenuItem {
            text: "Add to Queue"
            onTriggered: {
                menusRoot.recursivelyAddFolderRequested(contextMenu.folderId, menusRoot.playlistQueue.playlistModel.count);
            }
        }
        FlexMenuItem {
            objectName: "folderAppendLatestContextMenuBtn"
            visible: menusRoot.playlistQueue.latestPlaylistId !== ""
            text: "Add to \"" + menusRoot.playlistQueue.latestPlaylistTitle + "\" Playlist"
            onTriggered: {
                menusRoot.playlistQueue.appendFolderToPlaylist(menusRoot.playlistQueue.latestPlaylistId, contextMenu.folderId);
            }
        }
        FlexMenuItem {
            objectName: "folderAppendContextMenuBtn"
            text: "Add to Playlist"
            onTriggered: {
                menusRoot.playlistQueue.openSaveQueueDialogForFolder(contextMenu.folderId);
            }
        }
        FlexMenuItem {
            objectName: "folderCopyTitleMenuItem"
            text: "Copy Title"
            onTriggered: {
                if (menusRoot.rootApp && menusRoot.rootApp.copyToClipboard) {
                    menusRoot.rootApp.copyToClipboard(contextMenu.folderTitle);
                }
            }
        }
    }

    FlexMenu {
        id: plContextMenu
        objectName: "plContextMenu"
        menuMinWidth: 220
        property string playlistId: ""
        property string playlistTitle: ""
        FlexMenuItem {
            objectName: "plContextMenuAdd"
            text: "Add to Queue"
            onTriggered: {
                menusRoot.addPlexPlaylistRequested(plContextMenu.playlistId, menusRoot.playlistQueue.playlistModel.count);
            }
        }
        FlexMenuItem {
            objectName: "plContextMenuDetails"
            text: "Details"
            onTriggered: {
                var ep = PlexDetailsHelper.resolveLibraryEndpoint(menusRoot.appCtrl, menusRoot.appSettings);
                if (ep && menusRoot.rootApp) {
                    menusRoot.rootApp.openPlaylist(plContextMenu.playlistId, ep.url, ep.token);
                }
            }
        }
        FlexMenuItem {
            objectName: "plContextMenuCopyTitle"
            text: "Copy Title"
            onTriggered: {
                if (menusRoot.rootApp && menusRoot.rootApp.copyToClipboard) {
                    menusRoot.rootApp.copyToClipboard(plContextMenu.playlistTitle);
                }
            }
        }
        FlexMenuItem {
            objectName: "plContextMenuDelete"
            text: "Delete Playlist"
            danger: true
            onTriggered: {
                menusRoot.playlistQueue.deletePlexPlaylist(plContextMenu.playlistId);
            }
        }
    }
}
