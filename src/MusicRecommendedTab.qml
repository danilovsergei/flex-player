import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    id: musicRecommendedTab

    property var rootApp: null
    property var appCtrl: null
    property alias flickable: musicRecommendedTab.contentItem

    function refreshRails() {
        for (var i = 0; i < recommendedContentLayout.children.length; i++) {
            var child = recommendedContentLayout.children[i];
            if (child && typeof child.refresh === "function") {
                child.refresh();
            }
        }
    }

    function resetSession() {
        for (var i = 0; i < recommendedContentLayout.children.length; i++) {
            var child = recommendedContentLayout.children[i];
            if (child && typeof child.resetSession === "function") {
                child.resetSession();
            }
        }
    }

    contentWidth: availableWidth
    contentHeight: recommendedContentLayout.implicitHeight
    clip: true

    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

    ColumnLayout {
        id: recommendedContentLayout
        objectName: "recommendedContentLayout"
        width: musicRecommendedTab.availableWidth
        spacing: 30

        Item { Layout.preferredHeight: 10 }

        LibraryRail {
            libraryTitle: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentLibraryTitle ? musicRecommendedTab.appCtrl.currentLibraryTitle : "Music"
            libraryId: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentLibraryId ? musicRecommendedTab.appCtrl.currentLibraryId : ""
            libraryType: "artist"
            serverName: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerName ? musicRecommendedTab.appCtrl.currentServerName : ""
            serverUrl: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerUrl ? musicRecommendedTab.appCtrl.currentServerUrl : ""
            serverToken: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerToken ? musicRecommendedTab.appCtrl.currentServerToken : ""
            rootApp: musicRecommendedTab.rootApp
            movieDelegate: musicRecommendedTab.rootApp ? musicRecommendedTab.rootApp.globalMovieDelegate : null
            customTitle: "Recently Played Artists"
            customEndpoint: libraryId !== "" ? "/library/sections/" + libraryId + "/all?type=8&sort=lastViewedAt:desc" : ""
            Layout.fillWidth: true
            Layout.preferredHeight: hasItems ? 400 : 0
            visible: hasItems
        }

        LibraryRail {
            libraryTitle: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentLibraryTitle ? musicRecommendedTab.appCtrl.currentLibraryTitle : "Music"
            libraryId: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentLibraryId ? musicRecommendedTab.appCtrl.currentLibraryId : ""
            libraryType: "artist"
            serverName: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerName ? musicRecommendedTab.appCtrl.currentServerName : ""
            serverUrl: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerUrl ? musicRecommendedTab.appCtrl.currentServerUrl : ""
            serverToken: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerToken ? musicRecommendedTab.appCtrl.currentServerToken : ""
            rootApp: musicRecommendedTab.rootApp
            movieDelegate: musicRecommendedTab.rootApp ? musicRecommendedTab.rootApp.globalMovieDelegate : null
            customTitle: "Recently Added in " + libraryTitle
            customEndpoint: libraryId !== "" ? "/library/sections/" + libraryId + "/all?type=9&sort=addedAt:desc" : ""
            Layout.fillWidth: true
            Layout.preferredHeight: hasItems ? 400 : 0
            visible: hasItems
        }

        LibraryRail {
            objectName: "recentlyPlayedPlaylistsRail"
            libraryTitle: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentLibraryTitle ? musicRecommendedTab.appCtrl.currentLibraryTitle : "Music"
            libraryId: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentLibraryId ? musicRecommendedTab.appCtrl.currentLibraryId : ""
            libraryType: "artist"
            serverName: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerName ? musicRecommendedTab.appCtrl.currentServerName : ""
            serverUrl: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerUrl ? musicRecommendedTab.appCtrl.currentServerUrl : ""
            serverToken: musicRecommendedTab.appCtrl && musicRecommendedTab.appCtrl.currentServerToken ? musicRecommendedTab.appCtrl.currentServerToken : ""
            rootApp: musicRecommendedTab.rootApp
            movieDelegate: musicRecommendedTab.rootApp ? musicRecommendedTab.rootApp.globalMovieDelegate : null
            customTitle: "Recently Played Playlists"
            customEndpoint: "/playlists?playlistType=audio&sort=lastViewedAt:desc"
            Layout.fillWidth: true
            Layout.preferredHeight: hasItems ? 400 : 0
            visible: hasItems
        }

        Item { Layout.fillHeight: true }
    }
}
