import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import flex.mpv 1.0
import flex.plex 1.0

ApplicationWindow {
    id: mainWindow
    width: 1280
    height: 720
    visible: true
    title: qsTr("Flex Player")
    color: "#1e1e1e"
    objectName: "mainWindow"

    palette.text: "#E5A00D"
    palette.windowText: "#E5A00D"
    palette.highlightedText: "#000000"
    palette.highlight: "#E5A00D"
    palette.buttonText: "#E5A00D"
    palette.base: "#111111"
    palette.window: "#111111"

    property bool isTestMode: false
    property int previousTab: 0

        PlexConnectionManager {
        id: connectionManager
        objectName: "connectionManager"
        // localUrl removed
        // remoteUrl removed
        token: appSettings.token
        
        onActiveUrlChanged: {
            if (activeUrl !== "" && activeUrl !== appSettings.serverUrl) {
                appSettings.serverUrl = activeUrl
            }
        }
    }

    AppConfig {
        id: appSettings
        isTestMode: mainWindow.isTestMode
    }


    property alias appSettings: appSettings
    property alias serverUrl: appSettings.serverUrl
    property alias token: appSettings.token
    property alias homeLibrariesList: controller.homeLibrariesList
    property alias controller: controller
    property alias playerView: playerView
    property alias rootLayout: rootLayout

    GlobalController {
        connectionManager: connectionManager
        id: controller
        mainWindow: mainWindow
        appSettings: appSettings
        playerView: playerView
        settingsWindow: settingsWindow
    }

    property int currentTab: 0
    property bool sidebarCollapsed: false
    property bool _autoCollapsedForMusic: false
    
    onCurrentTabChanged: {
        mainWindow.syncPosterScrollFocus();
        if (currentTab !== 7 && _autoCollapsedForMusic) {
            mainWindow.sidebarCollapsed = false;
            _autoCollapsedForMusic = false;
        }
        if (currentTab === 0 && controller && controller.connectionManager && controller.connectionManager.activeUrl !== "" && (!playerView || !playerView.visible)) {
            controller.refreshHomeContent();
        }
    }
    
    property Component globalMovieDelegate: movieDelegate

    // Virtual property to allow headless tests to spoof fullscreen states
    property bool manualFullScreen: false
    property bool isFullScreenMode: manualFullScreen || mainWindow.visibility === Window.FullScreen || mainWindow.visibility === Window.AutomaticVisibility

    readonly property color plexOrange: "#E5A00D"
    property var _pendingMatchPreThumbs: ({})
    property int _sseDetailsGen: 0

    function clearPendingSseDetailsRefresh() {
        _sseDetailsGen++;
    }

    function sseTabMatchesType(sseTab, type) {
        if (sseTab === 4) return type === "show";
        if (sseTab === 5) return type === "season";
        if (sseTab === 10) return type === "playlist";
        if (sseTab === 3) return type !== "show" && type !== "season" && type !== "artist" && type !== "album" && type !== "playlist";
        return false;
    }

    function isPrimaryServer(url) {
        var primaryUrl = (controller && controller.connectionManager) ? controller.connectionManager.activeUrl : "";
        primaryUrl = primaryUrl.replace(/\/+$/, "");
        var candidate = (url || "").replace(/\/+$/, "");
        return primaryUrl !== "" && (candidate === "" || candidate === primaryUrl);
    }

    function startSseDetailsRefresh(tabIndex, ratingKey) {
        if (!ratingKey) {
            return;
        }
        var url = resolveDetailsServerUrl();
        var tok = resolveDetailsServerToken();
        if (!isPrimaryServer(url) || url === "" || tok === "") {
            return;
        }
        var key = ratingKey.toString();
        var gen = ++_sseDetailsGen;
        controller.connectionManager.fetchJson(url + "/library/metadata/" + encodeURIComponent(key), tok, function(responseText) {
            if (gen !== mainWindow._sseDetailsGen || mainWindow.currentTab !== tabIndex || !responseText) {
                return;
            }
            if (playerView && playerView.visible) {
                return;
            }
            try {
                var parsed = JSON.parse(responseText);
                var meta = parsed.MediaContainer && parsed.MediaContainer.Metadata ? parsed.MediaContainer.Metadata[0] : null;
                if (!meta || !meta.ratingKey || meta.ratingKey.toString() !== key || !mainWindow.sseTabMatchesType(tabIndex, meta.type)) {
                    return;
                }
                if (tabIndex === 3) {
                    if (movieDetailsView.isMutating || matchMovieDialog.opened || movieDetailsView.unmatchError !== "") {
                        return;
                    }
                    if (movieDetailsView.rawJson !== responseText) {
                        movieDetailsView.rawJson = responseText;
                    }
                } else if (tabIndex === 4) {
                    if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey && seriesDetailsView.detailsData.ratingKey.toString() === key) {
                        var showUnchanged = (seriesDetailsView.rawJson === responseText);
                        seriesDetailsView.rawJson = responseText;
                        if (showUnchanged) {
                            seriesDetailsView.fetchSeasons();
                            seriesDetailsView.fetchEpisodes();
                        }
                    }
                } else if (tabIndex === 5) {
                    if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey && seasonDetailsView.detailsData.ratingKey.toString() === key) {
                        var seasonUnchanged = (seasonDetailsView.rawJson === responseText);
                        seasonDetailsView.rawJson = responseText;
                        if (seasonUnchanged) {
                            seasonDetailsView.fetchEpisodes();
                        }
                    }
                } else if (tabIndex === 10) {
                    if (!playlistDetailsView.isPlayingAudio && playlistDetailsView.detailsData && playlistDetailsView.detailsData.ratingKey && playlistDetailsView.detailsData.ratingKey.toString() === key) {
                        var playlistUnchanged = (playlistDetailsView.rawJson === responseText);
                        playlistDetailsView.rawJson = responseText;
                        if (playlistUnchanged) {
                            playlistDetailsView.fetchTracks();
                        }
                    }
                }
            } catch (e) {
                console.warn("SSE details refresh parse error:", e);
            }
        });
    }

    function handleRealtimeUpdate(reason) {
        if (playerView && playerView.visible) {
            return;
        }
        if (currentTab === 0) {
            if (reason === "timeline") {
                controller.refreshHomeContent();
            } else {
                controller.refreshContinueWatchingOnly();
            }
        } else if (currentTab === 1 && controller.currentLibraryId !== "") {
            if (!isPrimaryServer(controller.currentServerUrl)) {
                return;
            }
            var primaryUrl = controller.connectionManager ? controller.connectionManager.activeUrl : "";
            var libUrl = controller.currentServerUrl !== "" ? controller.currentServerUrl : (primaryUrl !== "" ? primaryUrl : appSettings.serverUrl);
            var libTok = controller.currentServerToken !== "" ? controller.currentServerToken : appSettings.token;
            if (libUrl === "" || libTok === "") {
                return;
            }
            controller.libraryDeckModel.fetchEndpoint(libUrl, libTok, "/library/sections/" + controller.currentLibraryId + "/onDeck");
            if (reason === "timeline") {
                var itemType = controller.currentLibraryType === "show" ? "2" : "1";
                controller.libraryRecentModel.fetchEndpoint(libUrl, libTok, "/library/sections/" + controller.currentLibraryId + "/all?type=" + itemType + "&sort=addedAt:desc");
                if (controller.currentLibraryType === "movie") {
                    controller.libraryCollectionsModel.fetchEndpoint(libUrl, libTok, "/library/sections/" + controller.currentLibraryId + "/collections");
                }
            }
            if (libraryView.libraryTab === 2 && libraryView.browserView && libraryView.browserView.editingCollectionId === "") {
                if (reason === "timeline" || (reason === "playing" && (libraryView.browserView.inProgressFilterActive || libraryView.browserView.unwatchedFilterActive))) {
                    libraryView.browserView.applyFilters();
                }
            }
        } else if (currentTab === 2 && currentCollectionId !== "") {
            var colUrl = (currentCollectionServerUrl && currentCollectionServerUrl !== "") ? currentCollectionServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
            if (!isPrimaryServer(colUrl)) {
                return;
            }
            var colToken = (currentCollectionServerToken && currentCollectionServerToken !== "") ? currentCollectionServerToken : appSettings.token;
            if (colUrl !== "" && colToken !== "") {
                controller.collectionMoviesModel.fetchEndpoint(colUrl, colToken, "/library/collections/" + currentCollectionId + "/children");
            }
        } else if (currentTab === 3) {
            if (movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey && !movieDetailsView.isMutating && !matchMovieDialog.opened && movieDetailsView.unmatchError === "") {
                startSseDetailsRefresh(3, movieDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === 4) {
            if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey) {
                startSseDetailsRefresh(4, seriesDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === 5) {
            if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey) {
                startSseDetailsRefresh(5, seasonDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === 7) {
            if (isPrimaryServer(controller.currentServerUrl) && typeof musicBrowserView.refreshRealtime === "function") {
                musicBrowserView.refreshRealtime(reason);
            }
        } else if (currentTab === 10) {
            if (reason === "timeline" && playlistDetailsView.detailsData && playlistDetailsView.detailsData.ratingKey && !playlistDetailsView.isPlayingAudio) {
                startSseDetailsRefresh(10, playlistDetailsView.detailsData.ratingKey);
            }
        }
    }

    function isCurrentDetailsItem(serverUrl, ratingKey) {
        return mainWindow.currentTab === 3 &&
            mainWindow.resolveDetailsServerUrl() === serverUrl &&
            movieDetailsView.detailsData &&
            movieDetailsView.detailsData.ratingKey &&
            movieDetailsView.detailsData.ratingKey.toString() === ratingKey;
    }

    function handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, mode, preThumb) {
        var isCurrentItem = mainWindow.isCurrentDetailsItem(serverUrl, ratingKey);
        if (!success) {
            if (isCurrentItem) {
                if (mode === "match") {
                    movieDetailsView.isMatching = false;
                } else {
                    movieDetailsView.isUnmatching = false;
                }
                movieDetailsView.unmatchError = "Failed to " + mode + ": " + errorMessage;
            }
            return;
        }
        if (isCurrentItem) {
            clearPendingSseDetailsRefresh();
            controller.detailsModel.fetchItemDetails(serverUrl, token, ratingKey);
        }
        unmatchThumbPollTimer.startPolling(serverUrl, token, ratingKey, mode, preThumb || "");
        mainWindow.refreshAllViewsAfterMutation();
    }

    function handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage) {
        var isCurrentItem = mainWindow.isCurrentDetailsItem(serverUrl, ratingKey);
        if (!success) {
            if (isCurrentItem) {
                movieDetailsView.isUpdatingWatched = false;
                movieDetailsView.unmatchError = "Failed to mark " + (watched ? "watched" : "unwatched") + ": " + errorMessage;
            }
            return;
        }
        if (isCurrentItem) {
            clearPendingSseDetailsRefresh();
            controller.detailsModel.fetchItemDetails(serverUrl, token, ratingKey);
        }
        mainWindow.refreshAllViewsAfterMutation();
    }

    function resolveDetailsServerUrl() {
        return controller.detailsModel.currentServerUrl !== "" ? controller.detailsModel.currentServerUrl : appSettings.serverUrl;
    }

    function resolveDetailsServerToken() {
        return controller.detailsModel.currentServerToken !== "" ? controller.detailsModel.currentServerToken : appSettings.token;
    }

    function refreshAllViewsAfterMutation() {
        var shouldRefreshBrowser = (libraryView.libraryTab === 2 || controller.libraryAllModel.rowCount() > 0);
        controller.refreshAllContent();

        if (shouldRefreshBrowser && libraryView.browserView && typeof libraryView.browserView.applyFilters === "function") {
            libraryView.browserView.applyFilters();
        }

        if (mainWindow.currentCollectionId !== "") {
            var colUrl = (currentCollectionServerUrl && currentCollectionServerUrl !== "") ? currentCollectionServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
            var colToken = (currentCollectionServerToken && currentCollectionServerToken !== "") ? currentCollectionServerToken : appSettings.token;
            controller.collectionMoviesModel.fetchEndpoint(colUrl, colToken, "/library/collections/" + mainWindow.currentCollectionId + "/children");
        }

        if (controller.lastSearchQuery !== "") {
            controller.performSearch(controller.lastSearchQuery);
        }
    }

    function startupLogic() { controller.startupLogic() }
    function loadLibraryContent(id, title, type, serverUrl, uniqueId, serverToken, serverName) { 
        if (type === "artist" && appSettings && appSettings.minimizeSidebarOnMusic) {
            if (!mainWindow.sidebarCollapsed) {
                mainWindow._autoCollapsedForMusic = true;
                mainWindow.sidebarCollapsed = true;
            }
        }
        controller.loadLibraryContent(id, title, type, serverUrl, uniqueId, serverToken, serverName) 
    }
    function getLibraryIcon(type) { return controller.getLibraryIcon(type) }
    function formatTime(seconds) { return controller.formatTime(seconds) }
    
    function openSearchResults() {
        if (mainWindow.currentTab !== 6) {
            mainWindow.previousTab = mainWindow.currentTab;
            mainWindow.currentTab = 6;
        }
        Qt.callLater(mainWindow.syncPosterScrollFocus);
    }

    property string currentCollectionId: ""
    property string currentCollectionServerUrl: ""
    property string currentCollectionServerToken: ""

    function openCollection(ratingKey, itemServerUrl, itemServerToken) {
        if (mainWindow.currentTab === 0 || mainWindow.currentTab === 1) {
            mainWindow.previousTab = mainWindow.currentTab;
        }
        currentCollectionId = ratingKey;
        currentCollectionServerUrl = itemServerUrl;
        currentCollectionServerToken = itemServerToken;
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        var token = (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token;
        console.warn("openCollection called with ratingKey:", ratingKey, "url:", url);
        controller.collectionMoviesModel.fetchEndpoint(url, token, "/library/collections/" + ratingKey + "/children");
        mainWindow.currentTab = 2;
        Qt.callLater(mainWindow.syncPosterScrollFocus);
    }
    function openPlaylist(ratingKey, itemServerUrl, itemServerToken) {
        clearPendingSseDetailsRefresh();
        if (mainWindow.currentTab === 0 || mainWindow.currentTab === 1 || mainWindow.currentTab === 7) {
            mainWindow.previousTab = mainWindow.currentTab;
        }
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
    }

    function openShow(ratingKey, itemServerUrl, itemServerToken) {
        clearPendingSseDetailsRefresh();
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
    }

    function openDetails(ratingKey, itemServerUrl, itemServerToken) {
        clearPendingSseDetailsRefresh();
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
    }

    function openArtist(ratingKey, itemServerUrl, itemServerToken) {
        clearPendingSseDetailsRefresh();
        if (mainWindow.currentTab !== 8) {
            if (mainWindow.currentTab === 0 || mainWindow.currentTab === 1 || mainWindow.currentTab === 7) {
                mainWindow.previousTab = mainWindow.currentTab;
            }
            artistDetailsView.historyStack = [];
        } else {
            var newStack = artistDetailsView.historyStack.slice();
            newStack.push(artistDetailsView.rawJson);
            artistDetailsView.historyStack = newStack;
        }
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
    }

    function openAlbum(ratingKey, itemServerUrl, itemServerToken) {
        clearPendingSseDetailsRefresh();
        if (mainWindow.currentTab !== 9) {
            if (mainWindow.currentTab === 0 || mainWindow.currentTab === 1 || mainWindow.currentTab === 7 || mainWindow.currentTab === 8) {
                mainWindow.previousTab = mainWindow.currentTab;
            }
            albumDetailsView.historyStack = [];
        } else {
            var newStackAlbum = albumDetailsView.historyStack.slice();
            newStackAlbum.push(albumDetailsView.rawJson);
            albumDetailsView.historyStack = newStackAlbum;
        }
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
    }
    function setLibraryEnabled(id, enabled, type, title) { controller.setLibraryEnabled(id, enabled, type, title) }
    function runHdrCommand(cmd) { controller.runHdrCommand(cmd) }
    function closeSettings() { controller.closeSettings() }

    Component.onCompleted: {
        controller.startupLogic()
    }

    onClosing: {
        posterScrollController.stop()
        if (playerView.hdrWasEnabledByApp) {
            console.log("Main: App closing while HDR active. Disabling system HDR...")
            runHdrCommand(appSettings.hdrDisableCommand)
        }
    }

    onActiveChanged: {
        if (!mainWindow.active) posterScrollController.stop()
    }

    function hasActivePopupOrOverlay() {
        if (playerView.visible || settingsWindow.visible || matchMovieDialog.opened || topToolbar.searchPopup.opened) return true
        var overlay = mainWindow.Overlay ? mainWindow.Overlay.overlay : null
        if (overlay && overlay.children) {
            for (var i = 0; i < overlay.children.length; i++) {
                var child = overlay.children[i]
                if (!child || !child.visible || !child.enabled) continue
                if (child.contentItem &&
                    (child.contentItem.objectName === "posterToolTipContent" ||
                     child.contentItem.objectName === "passiveToolTipContent")) continue
                if (child.contentItem === topToolbar.searchPopup.contentItem && !topToolbar.searchPopup.opened) continue
                if (child.contentItem === matchMovieDialog.contentItem && !matchMovieDialog.opened) continue
                if (child.width > 0 && child.height > 0) return true
            }
        }
        return false
    }

    TextEdit {
        id: clipboardHelper
        visible: false
    }

    signal clipboardCopied(string copiedText)

    function showCopyToast() {
        copyToastTimer.restart();
    }

    function copyToClipboard(str, showToast) {
        if (!str || str === "") return false;
        clipboardHelper.text = str;
        clipboardHelper.selectAll();
        clipboardHelper.copy();
        clipboardHelper.text = "";
        mainWindow.clipboardCopied(str);
        if (showToast !== false) {
            mainWindow.showCopyToast();
        }
        return true;
    }

    Timer {
        id: copyToastTimer
        interval: 1500
        repeat: false
    }

    Rectangle {
        id: copyToast
        objectName: "copyToast"
        parent: mainWindow.contentItem
        z: 9999
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        visible: copyToastTimer.running
        width: copyToastRow.implicitWidth + 28
        height: 38
        radius: 8
        color: "#1a1a1a"
        border.color: "#757575"
        border.width: 1
        Accessible.role: Accessible.StaticText
        Accessible.name: copyToastTimer.running ? "Copied!" : ""

        Row {
            id: copyToastRow
            anchors.centerIn: parent
            spacing: 8

            Image {
                width: 16
                height: 16
                sourceSize.width: 16
                sourceSize.height: 16
                anchors.verticalCenter: parent.verticalCenter
                fillMode: Image.PreserveAspectFit
                source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='%234CAF50' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><polyline points='20 6 9 17 4 12'></polyline></svg>"
            }

            Text {
                text: "Copied!"
                color: "#4CAF50"
                font.pixelSize: 14
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    function activePosterScrollTarget() {
        if (currentTab === 0) return homeView.scrollFlickable
        if (currentTab === 1) return libraryView.activeScrollFlickable
        if (currentTab === 2) return collectionMoviesView.scrollGrid
        if (currentTab === 5) return seasonDetailsView.scrollGrid
        if (currentTab === 6) return searchResultsView.scrollGrid
        return null
    }

    function syncPosterScrollFocus() {
        posterScrollController.stop()
        if (activePosterScrollTarget() !== null &&
            rootLayout.visible &&
            !hasActivePopupOrOverlay()) {
            rootLayout.forceActiveFocus()
        }
    }

    PosterScrollController {
        id: posterScrollController
        targetFlickable: mainWindow.activePosterScrollTarget()
        speedPxPerSec: appSettings ? appSettings.posterScrollSpeed : 1200
        minSpeedPxPerSec: appSettings ? appSettings.minPosterScrollSpeed : 300
        maxSpeedPxPerSec: appSettings ? appSettings.maxPosterScrollSpeed : 4000
        defaultSpeedPxPerSec: appSettings ? appSettings.defaultPosterScrollSpeed : 1200
        enabled: rootLayout.visible && !playerView.visible && !settingsWindow.visible && !matchMovieDialog.opened
        blockedCheck: function() { return mainWindow.hasActivePopupOrOverlay() }
    }

    function toggleFullScreen() {
        if (isTestMode) { console.log("DEBUG: toggleFullScreen in test mode, manualFullScreen was: " + manualFullScreen);
            manualFullScreen = !manualFullScreen;
            return;
        }
        if (mainWindow.visibility === Window.FullScreen) {
            mainWindow.showNormal()
        } else {
            mainWindow.showFullScreen()
        }
    }
    Shortcut {
        sequence: appSettings.fullscreenHotkey
        onActivated: toggleFullScreen()
    }
    
    function triggerShortcut(action) {
        if (action === "Refresh") {
            refreshPage();
        } else if (action === "Fullscreen") {
            toggleFullScreen();
        }
    }

    signal globalRefreshTriggered()

    function refreshPage() {
        clearPendingSseDetailsRefresh();
        console.warn("Global refresh triggered for tab:", currentTab);
        globalRefreshTriggered();
        refreshToast.show();
        if (currentTab === 0) {
            controller.refreshHomeContent();
        } else if (currentTab === 1) {
            controller.loadLibraryContent(controller.currentLibraryId, controller.currentLibraryTitle, controller.currentLibraryType, controller.currentServerUrl, controller.currentLibraryUniqueId, controller.currentServerToken, controller.currentServerName);
        } else if (currentTab === 2) {
            openCollection(currentCollectionId, currentCollectionServerUrl, currentCollectionServerToken);
        } else if (currentTab === 3) {
            if (movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, movieDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === 4) {
            if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, seriesDetailsView.detailsData.ratingKey);
                if (typeof seriesDetailsView.fetchSeasons === "function") seriesDetailsView.fetchSeasons();
                if (typeof seriesDetailsView.fetchEpisodes === "function") seriesDetailsView.fetchEpisodes();
            }
        } else if (currentTab === 5) {
            if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, seasonDetailsView.detailsData.ratingKey);
                if (typeof seasonDetailsView.fetchEpisodes === "function") seasonDetailsView.fetchEpisodes();
            }
        } else if (currentTab === 6) {
            controller.performSearch(controller.lastSearchQuery || "");
        } else if (currentTab === 7) {
            if (typeof musicBrowserView.refreshPage === "function") {
                musicBrowserView.refreshPage();
            }
        } else if (currentTab === 8) {
            if (artistDetailsView.detailsData && artistDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, artistDetailsView.detailsData.ratingKey);
                if (typeof artistDetailsView.fetchAlbums === "function") artistDetailsView.fetchAlbums();
                if (typeof artistDetailsView.fetchSimilarArtists === "function") artistDetailsView.fetchSimilarArtists();
            }
        } else if (currentTab === 9) {
            if (albumDetailsView.detailsData && albumDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, albumDetailsView.detailsData.ratingKey);
                if (typeof albumDetailsView.fetchTracks === "function") albumDetailsView.fetchTracks();
            }
        } else if (currentTab === 10) {
            if (playlistDetailsView.detailsData && playlistDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, playlistDetailsView.detailsData.ratingKey);
                if (typeof playlistDetailsView.fetchTracks === "function") playlistDetailsView.fetchTracks();
            }
        }
    }
    Shortcut {
        sequence: appSettings.refreshHotkey
        onActivated: refreshPage()
    }
    



    property var testGlobalRecentModel: controller.globalRecentModel
    property var testLibraryDeckModel: controller.libraryDeckModel
    property var testGlobalDeckModel: controller.globalDeckModel
    property var testCollectionsModel: controller.collectionsModel
    property var testCollectionMoviesModel: controller.collectionMoviesModel
    property var testAllLibrariesModel: controller.allLibrariesModel
    property var testAppSettings: appSettings


    Component {
        id: movieDelegate
        MoviePosterDelegate {
            onOpenCollection: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openCollection(ratingKey, itemServerUrl, itemServerToken);
            }
            onOpenShow: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.clearPendingSseDetailsRefresh();
                console.log("Opening show/season: " + ratingKey)
                var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
                controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
            }
            onPlayMedia: function(title, mediaUrl, viewOffset, ratingKey, duration) {
                console.log("Starting embedded playback for: " + title + " | mediaUrl: " + mediaUrl)
                rootLayout.visible = false
                playerView.visible = true
                playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, "auto", "no", [])
            }
            onOpenDetails: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.clearPendingSseDetailsRefresh();
                console.log("Opening details for: " + ratingKey + " itemServerUrl: " + itemServerUrl);
                var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
                controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
            }
            onOpenAlbum: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openAlbum(ratingKey, itemServerUrl, itemServerToken);
            }
            onOpenArtist: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openArtist(ratingKey, itemServerUrl, itemServerToken);
            }
            onOpenPlaylist: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openPlaylist(ratingKey, itemServerUrl, itemServerToken);
            }
            onDeleteCollectionRequested: function(ratingKey, itemServerUrl) {
                console.log("Deleting collection: " + ratingKey);
                var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
                var token = controller.currentServerToken !== "" ? controller.currentServerToken : appSettings.token;
                controller.libraryAllModel.deleteEndpoint(url, token, "/library/collections/" + ratingKey);
                
                // Refresh the current view
                refreshCollectionsTimer.start();
            }
            onEditSmartCollectionRequested: function(ratingKey, title, contentUri, itemServerUrl) {
                console.warn("Editing smart collection (caught): " + ratingKey);
                mainWindow.currentTab = 1; // Switch to LibraryRecommendView/LibraryBrowserView
                
                // Using QML object tree navigation instead of findChild since findChild is not natively available in QML JS
                var recommendView = rootLayout.children[1].children[1].children[1]; // libraryView (LibraryRecommendView)
                
                if (recommendView) {
                    recommendView.libraryTab = 2; // 2 is LibraryBrowserView
                    var browserView = recommendView.browserView;
                    if (browserView && browserView.loadSmartCollection) {
                        browserView.loadSmartCollection(ratingKey, title, contentUri);
                    } else {
                        console.error("Could not find loadSmartCollection on browserView property");
                    }
                } else {
                    console.error("Could not find recommendView");
                }
            }
        }

    }

    Timer {
        id: unmatchThumbPollTimer
        objectName: "unmatchThumbPollTimer"
        property string pendingServerUrl: ""
        property string pendingToken: ""
        property string pendingRatingKey: ""
        property string pendingMode: "unmatch"
        property string baselineThumb: ""
        property bool sawPostMatchBaseline: false
        property int attempts: 0
        property int maxAttempts: 20
        property int pollIntervalMs: 1500
        property bool pollInFlight: false
        property int pollGeneration: 0
        interval: pollIntervalMs
        repeat: true

        function hasRichMetadata(meta) {
            if (!meta) return false;
            return Boolean(
                (meta.summary && meta.summary !== "") ||
                (Array.isArray(meta.Genre) && meta.Genre.length > 0) ||
                (Array.isArray(meta.Role) && meta.Role.length > 0)
            );
        }

        function observeMetadata(meta) {
            if (!meta) return false;
            var hasThumb = Boolean(meta.thumb && meta.thumb !== "");
            if (pendingMode === "match") {
                if (movieDetailsView.isUnmatchedGuid(meta.guid)) return false;
                if (!hasThumb) {
                    sawPostMatchBaseline = true;
                    return false;
                }
                if (hasRichMetadata(meta)) return true;
                if (!sawPostMatchBaseline) {
                    sawPostMatchBaseline = true;
                    if (baselineThumb === "") return true;
                    // Plex synchronously bumps /thumb/<ts> on PUT /match before agents write the real poster/summary.
                    baselineThumb = meta.thumb;
                    return false;
                }
                return meta.thumb !== baselineThumb;
            }
            return hasThumb;
        }

        function startPolling(serverUrl, token, ratingKey, mode, prevThumb) {
            pollGeneration++;
            pendingServerUrl = serverUrl;
            pendingToken = token;
            pendingRatingKey = ratingKey;
            pendingMode = mode || "unmatch";
            baselineThumb = prevThumb || "";
            sawPostMatchBaseline = false;
            attempts = 0;
            pollInFlight = false;
            restart();
        }

        function stopPolling() {
            pollGeneration++;
            stop();
            pendingServerUrl = "";
            pendingToken = "";
            pendingRatingKey = "";
            pendingMode = "unmatch";
            baselineThumb = "";
            sawPostMatchBaseline = false;
            attempts = 0;
            pollInFlight = false;
        }

        onTriggered: {
            if (pendingRatingKey === "" || pendingServerUrl === "") {
                stopPolling();
                return;
            }
            if (pollInFlight) return;
            attempts++;
            if (attempts > maxAttempts) {
                stopPolling();
                return;
            }
            var sUrl = pendingServerUrl;
            var sTok = pendingToken;
            var rk = pendingRatingKey;
            var gen = pollGeneration;
            pollInFlight = true;
            controller.connectionManager.fetchJson(sUrl + "/library/metadata/" + encodeURIComponent(rk), sTok, function(responseText) {
                if (unmatchThumbPollTimer.pollGeneration !== gen) {
                    return;
                }
                unmatchThumbPollTimer.pollInFlight = false;
                if (!responseText) {
                    return;
                }
                try {
                    var parsed = JSON.parse(responseText);
                    var meta = parsed.MediaContainer && parsed.MediaContainer.Metadata ? parsed.MediaContainer.Metadata[0] : null;
                    if (unmatchThumbPollTimer.observeMetadata(meta)) {
                        unmatchThumbPollTimer.stopPolling();
                        if (mainWindow.isCurrentDetailsItem(sUrl, rk)) {
                            movieDetailsView.mediaRefreshNonce++;
                            if (movieDetailsView.rawJson === responseText) movieDetailsView.resetUnmatchState();
                            movieDetailsView.rawJson = responseText;
                        }
                        mainWindow.refreshAllViewsAfterMutation();
                    }
                } catch(e) {
                    console.warn("unmatchThumbPollTimer parse error:", e);
                }
            });
        }
    }

    Timer {
        id: refreshCollectionsTimer
        interval: 1000
        onTriggered: {
            var url = controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl;
            if (controller.currentLibraryId !== "") {
                controller.libraryCollectionsModel.fetchEndpoint(url, appSettings.token, "/library/sections/" + controller.currentLibraryId + "/collections")
            }
        }
    }

    ColumnLayout {
        id: rootLayout
        anchors.fill: parent
        spacing: 0
        focus: true
        onVisibleChanged: {
            if (!rootLayout.visible) posterScrollController.stop()
            else Qt.callLater(mainWindow.syncPosterScrollFocus)
        }
        Keys.onPressed: function(event) { posterScrollController.handleKeyPress(event) }
        Keys.onReleased: function(event) { posterScrollController.handleKeyRelease(event) }


        TopToolbar {
            id: topToolbar
            objectName: "topToolbar"
            rootApp: mainWindow
            onSettingsRequested: controller.openSettings()
            onSidebarToggleRequested: mainWindow.sidebarCollapsed = !mainWindow.sidebarCollapsed
        }

        RowLayout {
            id: mainLayout
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0


            SidebarView {
                id: sidebar
                objectName: "sidebarView"
                mainWindow: mainWindow
            }


            StackLayout {
                id: contentStack
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: currentTab


                HomeView {
                    id: homeView
                    rootApp: mainWindow
                    continueWatchingModel: controller.globalDeckModel
                    recentlyAddedModel: controller.globalRecentModel
                    homeLibrariesList: controller.homeLibrariesList
                    enabledLibraries: appSettings.enabledLibraries
                    movieDelegate: movieDelegate
                    onOpenSettingsRequested: controller.openSettings(1)
                }


                LibraryRecommendView {
                    id: libraryView
                    appSettings: mainWindow.appSettings
                    currentLibraryId: controller.currentLibraryId
                    currentLibraryTitle: controller.currentLibraryTitle
                    currentLibraryType: controller.currentLibraryType
                    continueWatchingModel: controller.libraryDeckModel
                    recentlyAddedModel: controller.libraryRecentModel
                    collectionsModel: controller.libraryCollectionsModel
                    movieDelegate: movieDelegate
                    onLibraryTabChanged: mainWindow.syncPosterScrollFocus()
                }
                

                CollectionMoviesView {
                    id: collectionMoviesView
                    appSettings: mainWindow.appSettings
                    collectionMoviesModel: controller.collectionMoviesModel
                    movieDelegate: movieDelegate
                    onBackToCollections: currentTab = mainWindow.previousTab
                }


                MovieDetailsView {
                    id: movieDetailsView
                    rootApp: mainWindow
                    onBackRequested: currentTab = mainWindow.previousTab
                    onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
                        rootLayout.visible = false
                        playerView.visible = true
                        playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams)
                    }
                    onUnmatchRequested: function(ratingKey) {
                        controller.detailsModel.unmatchItem(mainWindow.resolveDetailsServerUrl(), mainWindow.resolveDetailsServerToken(), ratingKey);
                    }
                    onMatchDialogRequested: function(ratingKey, title, year) {
                        matchMovieDialog.openForMovie(mainWindow.resolveDetailsServerUrl(), mainWindow.resolveDetailsServerToken(), ratingKey, title, year);
                    }
                    onSetWatchedRequested: function(ratingKey, watched) {
                        controller.detailsModel.setWatchedState(mainWindow.resolveDetailsServerUrl(), mainWindow.resolveDetailsServerToken(), ratingKey, watched);
                    }
                }
                

                SeriesDetailsView {
                    id: seriesDetailsView
                    rootApp: mainWindow
                    onBackRequested: currentTab = mainWindow.previousTab
                    onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
                        rootLayout.visible = false
                        playerView.visible = true
                        playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams)
                    }
                    onOpenSeasonRequested: function(ratingKey) {
                        mainWindow.clearPendingSseDetailsRefresh();
                        console.log("Opening season from series: " + ratingKey);
                        seasonDetailsView.seriesData = seriesDetailsView.detailsData;
                        controller.detailsModel.fetchItemDetails(appSettings.serverUrl, appSettings.token, ratingKey);
                    }
                }
                

                SeasonDetailsView {
                    id: seasonDetailsView
                    rootApp: mainWindow
                    onBackRequested: currentTab = 4
                    onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
                        rootLayout.visible = false
                        playerView.visible = true
                        playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams)
                    }
                }
                
                SearchResultsView {
                    id: searchResultsView
                    rootApp: mainWindow
                    movieDelegate: globalMovieDelegate
                }
            
                MusicBrowserView {
                    id: musicBrowserView
                }

                ArtistDetailsView {
                    id: artistDetailsView
                    rootApp: mainWindow
                    onBackRequested: currentTab = mainWindow.previousTab
                }

                AlbumDetailsView {
                    id: albumDetailsView
                    rootApp: mainWindow
                    onBackRequested: currentTab = mainWindow.previousTab
                }

                PlaylistDetailsView {
                    id: playlistDetailsView
                    rootApp: mainWindow
                    onBackRequested: currentTab = mainWindow.previousTab
                }
            }
            

            Connections {
                target: controller.detailsModel
                function onItemDetailsLoaded(jsonString) {
                    try {
                        var parsed = JSON.parse(jsonString);
                        var meta = parsed.MediaContainer.Metadata[0];
                        var type = meta.type;
                        console.warn("onItemDetailsLoaded: got type " + type);

                        if (meta && meta.ratingKey &&
                            meta.ratingKey.toString() === unmatchThumbPollTimer.pendingRatingKey &&
                            mainWindow.resolveDetailsServerUrl() === unmatchThumbPollTimer.pendingServerUrl &&
                            unmatchThumbPollTimer.observeMetadata(meta)) {
                            unmatchThumbPollTimer.stopPolling();
                            movieDetailsView.mediaRefreshNonce++;
                        }
                        
                        if (mainWindow.currentTab === 0 || mainWindow.currentTab === 1 || mainWindow.currentTab === 2 || mainWindow.currentTab === 7) {
                            mainWindow.previousTab = mainWindow.currentTab;
                        }

                        if (type === "show") {
                            seriesDetailsView.rawJson = jsonString;
                            mainWindow.currentTab = 4;
                        } else if (type === "season") {
                            seasonDetailsView.rawJson = jsonString;
                            mainWindow.currentTab = 5;
                        } else if (type === "artist") {
                            artistDetailsView.rawJson = jsonString;
                            mainWindow.currentTab = 8;
                        } else if (type === "album") {
                            albumDetailsView.rawJson = jsonString;
                            mainWindow.currentTab = 9;
                        } else if (type === "playlist") {
                            playlistDetailsView.rawJson = jsonString;
                            mainWindow.currentTab = 10;
                        } else {
                            if (movieDetailsView.rawJson === jsonString) movieDetailsView.resetUnmatchState();
                            movieDetailsView.rawJson = jsonString;
                            mainWindow.currentTab = 3;
                        }
                    } catch(e) {
                        if (mainWindow.currentTab === 0 || mainWindow.currentTab === 1 || mainWindow.currentTab === 2 || mainWindow.currentTab === 7) {
                            mainWindow.previousTab = mainWindow.currentTab;
                        }
                        if (movieDetailsView.rawJson === jsonString) movieDetailsView.resetUnmatchState();
                        movieDetailsView.rawJson = jsonString;
                        mainWindow.currentTab = 3;
                    }
                }

                function onItemUnmatched(serverUrl, token, ratingKey, success, errorMessage) {
                    mainWindow.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "unmatch", "");
                }

                function onItemMatched(serverUrl, token, ratingKey, success, errorMessage) {
                    var key = serverUrl + "|" + ratingKey;
                    var preThumb = mainWindow._pendingMatchPreThumbs.hasOwnProperty(key)
                        ? mainWindow._pendingMatchPreThumbs[key]
                        : "";
                    delete mainWindow._pendingMatchPreThumbs[key];
                    mainWindow.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "match", preThumb);
                }

                function onItemWatchedStateChanged(serverUrl, token, ratingKey, watched, success, errorMessage) {
                    mainWindow.handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage);
                }
            }
        }
    }


    PlayerView {
        id: playerView
        objectName: "playerView"
        rootApp: mainWindow
        isFullScreenMode: mainWindow.isFullScreenMode
        onTimelineUpdateRequested: function(state, timeMs) {
            if (playerView.currentRatingKey !== "") {
                controller.globalDeckModel.updateTimeline(appSettings.serverUrl, appSettings.token, playerView.currentRatingKey, state, timeMs, playerView.currentDuration)
            }
        }
        onPlaybackStopped: function(finalTimeMs) {
            if (playerView.currentRatingKey !== "") {
                controller.globalDeckModel.updateTimeline(appSettings.serverUrl, appSettings.token, playerView.currentRatingKey, "stopped", finalTimeMs, playerView.currentDuration);
                
                var mToken = controller.detailsModel.currentServerToken !== "" ? controller.detailsModel.currentServerToken : appSettings.token;
                var mUrl = controller.detailsModel.currentServerUrl !== "" ? controller.detailsModel.currentServerUrl : appSettings.serverUrl;
                clearPendingSseDetailsRefresh();
                controller.detailsModel.fetchItemDetails(mUrl, mToken, playerView.currentRatingKey);
                
                playerView.currentRatingKey = "";
            }
            controller.refreshAllContent();
            rootLayout.visible = true
        }
    }

    MatchMovieDialog {
        id: matchMovieDialog
        connectionManager: controller.connectionManager
        onClosed: Qt.callLater(mainWindow.syncPosterScrollFocus)
        onMatchSelected: function(guid, name, year) {
            var sUrl = matchMovieDialog.serverUrl;
            var sTok = matchMovieDialog.serverToken;
            var rk = matchMovieDialog.ratingKey;
            var isCurrent = mainWindow.isCurrentDetailsItem(sUrl, rk);
            var preThumb = (isCurrent && movieDetailsView.detailsData.thumb)
                ? movieDetailsView.detailsData.thumb.toString()
                : "";
            mainWindow._pendingMatchPreThumbs[sUrl + "|" + rk] = preThumb;
            if (isCurrent) {
                movieDetailsView.isMatching = true;
                movieDetailsView.unmatchError = "";
            }
            controller.detailsModel.matchItem(sUrl, sTok, rk, guid, name, year);
        }
    }

    SettingsWindow {
        id: settingsWindow
        allLibrariesModel: controller.allLibrariesModel
        collectionsModel: controller.collectionsModel
        onVisibleChanged: {
            if (settingsWindow.visible) posterScrollController.stop()
            else Qt.callLater(mainWindow.syncPosterScrollFocus)
        }
    }

    Rectangle {
        id: refreshToast
        objectName: "refreshToast"
        width: toastText.width + 40
        height: 40
        color: "#333333"
        radius: 20
        anchors.bottom: parent.bottom
        anchors.bottomMargin: yOffset
        anchors.horizontalCenter: parent.horizontalCenter
        property real yOffset: -50 // hidden by default
        z: 9999

        Behavior on yOffset {
            NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
        }

        Text {
            id: toastText
            anchors.centerIn: parent
            text: qsTr("Refreshing...")
            color: mainWindow.plexOrange
            font.pixelSize: 16
            font.bold: true
        }

        Timer {
            id: hideToastTimer
            interval: 2000
            onTriggered: refreshToast.yOffset = -50
        }

        function show() {
            yOffset = 30
            hideToastTimer.restart()
        }
    }
}


