import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import flex.mpv 1.0
import flex.plex 1.0
import "Theme.js" as Theme
import "AppTabs.js" as AppTabs

ApplicationWindow {
    id: mainWindow
    width: 1280
    height: 720
    visible: true
    title: qsTr("Flex Player")
    color: Theme.bgSurface
    objectName: "mainWindow"

    palette.text: Theme.accent
    palette.windowText: Theme.accent
    palette.highlightedText: "#000000"
    palette.highlight: Theme.accent
    palette.buttonText: Theme.accent
    palette.base: Theme.bgBase
    palette.window: Theme.bgBase

    property bool isTestMode: false
    property int previousTab: AppTabs.Home
    property var tabHistory: []

    function pushTabHistory(fromTab) {
        if (fromTab === undefined || fromTab === null) return;
        var next = tabHistory.slice();
        if (next.length === 0 || next[next.length - 1] !== fromTab) {
            next.push(fromTab);
            if (next.length > 50) next.shift();
        }
        tabHistory = next;
        previousTab = fromTab;
    }

    function navigateBack(fallbackTab) {
        var next = tabHistory.slice();
        while (next.length > 0) {
            var prev = next.pop();
            if (prev !== currentTab) {
                tabHistory = next;
                previousTab = next.length > 0 ? next[next.length - 1] : AppTabs.Home;
                currentTab = prev;
                Qt.callLater(mainWindow.syncPosterScrollFocus);
                return;
            }
        }
        tabHistory = [];
        var target = (previousTab !== currentTab) ? previousTab : (fallbackTab !== undefined ? fallbackTab : AppTabs.Home);
        previousTab = AppTabs.Home;
        currentTab = target;
        Qt.callLater(mainWindow.syncPosterScrollFocus);
    }

    PlexConnectionManager {
        id: connectionManager
        objectName: "connectionManager"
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

    property int currentTab: AppTabs.Home
    property bool sidebarCollapsed: false
    property bool _autoCollapsedForMusic: false
    
    onCurrentTabChanged: {
        mainWindow.syncPosterScrollFocus();
        if (AppTabs.isRootTab(currentTab)) {
            mainWindow.tabHistory = [];
            mainWindow.previousTab = AppTabs.Home;
        }
        if (currentTab !== AppTabs.Music && _autoCollapsedForMusic) {
            mainWindow.sidebarCollapsed = false;
            _autoCollapsedForMusic = false;
        }
        if (currentTab === AppTabs.Home && controller && controller.connectionManager && controller.connectionManager.activeUrl !== "" && (!playerView || !playerView.visible)) {
            controller.refreshHomeContent();
        }
    }
    
    property Component globalMovieDelegate: movieDelegate

    // Virtual property to allow headless tests to spoof fullscreen states
    property bool manualFullScreen: false
    property bool isFullScreenMode: manualFullScreen || mainWindow.visibility === Window.FullScreen || mainWindow.visibility === Window.AutomaticVisibility

    readonly property color plexOrange: Theme.accent
    readonly property bool authTokenExpired: settingsWindow.authTokenExpired
    readonly property string authErrorMessage: settingsWindow.authErrorMessage

    function recheckAuthToken() {
        settingsWindow.recheckAuthToken();
    }
    property var _pendingMatchPreThumbs: ({})
    property int _sseDetailsGen: 0

    function clearPendingSseDetailsRefresh() {
        _sseDetailsGen++;
    }

    function clearSupersededSseRefresh() {
        if (controller && controller.notificationListener) {
            controller.notificationListener.clearPendingRefresh();
        }
    }

    function sseTabMatchesType(sseTab, type) {
        if (sseTab === AppTabs.SeriesDetails) return type === "show";
        if (sseTab === AppTabs.SeasonDetails) return type === "season";
        if (sseTab === AppTabs.PlaylistDetails) return type === "playlist";
        if (sseTab === AppTabs.MovieDetails) return type !== "show" && type !== "season" && type !== "artist" && type !== "album" && type !== "playlist";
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
                if (tabIndex === AppTabs.MovieDetails) {
                    if (movieDetailsView.isMutating || matchMovieDialog.opened || movieDetailsView.unmatchError !== "") {
                        return;
                    }
                    if (movieDetailsView.rawJson !== responseText) {
                        movieDetailsView.rawJson = responseText;
                    }
                } else if (tabIndex === AppTabs.SeriesDetails) {
                    if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey && seriesDetailsView.detailsData.ratingKey.toString() === key) {
                        var showUnchanged = (seriesDetailsView.rawJson === responseText);
                        seriesDetailsView.rawJson = responseText;
                        if (showUnchanged) {
                            seriesDetailsView.fetchSeasons();
                            seriesDetailsView.fetchEpisodes();
                        }
                    }
                } else if (tabIndex === AppTabs.SeasonDetails) {
                    if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey && seasonDetailsView.detailsData.ratingKey.toString() === key) {
                        var seasonUnchanged = (seasonDetailsView.rawJson === responseText);
                        seasonDetailsView.rawJson = responseText;
                        if (seasonUnchanged) {
                            seasonDetailsView.fetchEpisodes();
                        }
                    }
                } else if (tabIndex === AppTabs.PlaylistDetails) {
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
        if (currentTab === AppTabs.Home) {
            if (reason === "timeline") {
                controller.refreshHomeContent();
            } else {
                controller.refreshContinueWatchingOnly();
            }
        } else if (currentTab === AppTabs.Library && controller.currentLibraryId !== "") {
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
        } else if (currentTab === AppTabs.Collection && currentCollectionId !== "") {
            var colUrl = (currentCollectionServerUrl && currentCollectionServerUrl !== "") ? currentCollectionServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
            if (!isPrimaryServer(colUrl)) {
                return;
            }
            var colToken = (currentCollectionServerToken && currentCollectionServerToken !== "") ? currentCollectionServerToken : appSettings.token;
            if (colUrl !== "" && colToken !== "") {
                controller.collectionMoviesModel.fetchEndpoint(colUrl, colToken, "/library/collections/" + currentCollectionId + "/children");
            }
        } else if (currentTab === AppTabs.MovieDetails) {
            if (movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey && !movieDetailsView.isMutating && !matchMovieDialog.opened && movieDetailsView.unmatchError === "") {
                startSseDetailsRefresh(AppTabs.MovieDetails, movieDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === AppTabs.SeriesDetails) {
            if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey) {
                startSseDetailsRefresh(AppTabs.SeriesDetails, seriesDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === AppTabs.SeasonDetails) {
            if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey) {
                startSseDetailsRefresh(AppTabs.SeasonDetails, seasonDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === AppTabs.Music) {
            if (isPrimaryServer(controller.currentServerUrl) && typeof musicBrowserView.refreshRealtime === "function") {
                musicBrowserView.refreshRealtime(reason);
            }
        } else if (currentTab === AppTabs.PlaylistDetails) {
            if (reason === "timeline" && playlistDetailsView.detailsData && playlistDetailsView.detailsData.ratingKey && !playlistDetailsView.isPlayingAudio) {
                startSseDetailsRefresh(AppTabs.PlaylistDetails, playlistDetailsView.detailsData.ratingKey);
            }
        }
    }

    function isLoadedDetailsItem(serverUrl, ratingKey) {
        return posterMutationTracker.normalizeUrl(mainWindow.resolveDetailsServerUrl()) === posterMutationTracker.normalizeUrl(serverUrl) &&
            movieDetailsView.detailsData &&
            movieDetailsView.detailsData.ratingKey &&
            movieDetailsView.detailsData.ratingKey.toString() === ratingKey;
    }

    function isCurrentDetailsItem(serverUrl, ratingKey) {
        return mainWindow.currentTab === AppTabs.MovieDetails && mainWindow.isLoadedDetailsItem(serverUrl, ratingKey);
    }

    function isUnmatchedGuid(guid) { return posterMutationTracker.isUnmatchedGuid(guid); }
    function setMutationPending(serverUrl, ratingKey, kind) { posterMutationTracker.setMutationPending(serverUrl, ratingKey, kind); }
    function pendingMutationKind(serverUrl, ratingKey) { return posterMutationTracker.pendingMutationKind(serverUrl, ratingKey); }
    function isMutationPending(serverUrl, ratingKey) { return posterMutationTracker.isMutationPending(serverUrl, ratingKey); }

    function handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, mode, preThumb) {
        var isLoadedItem = mainWindow.isLoadedDetailsItem(serverUrl, ratingKey);
        var isCurrentItem = mainWindow.currentTab === AppTabs.MovieDetails && isLoadedItem;
        if (!success) {
            posterMutationTracker.setMutationPending(serverUrl, ratingKey, "");
            var errMsg = "Failed to " + mode + ": " + errorMessage;
            if (isLoadedItem) {
                if (mode === "match") {
                    movieDetailsView.isMatching = false;
                } else {
                    movieDetailsView.isUnmatching = false;
                }
            }
            if (isCurrentItem) {
                console.warn("[PosterMutation]", errMsg);
                movieDetailsView.unmatchError = errMsg;
            } else {
                mainWindow.showActionErrorToast(errMsg);
            }
            return;
        }
        posterMutationTracker.markMutationAwaitingRefresh(serverUrl, ratingKey);
        clearSupersededSseRefresh();
        if (isCurrentItem) {
            clearPendingSseDetailsRefresh();
            controller.detailsModel.fetchItemDetails(serverUrl, token, ratingKey);
        } else if (isLoadedItem) {
            if (mode === "match") {
                movieDetailsView.isMatching = false;
            } else {
                movieDetailsView.isUnmatching = false;
            }
        }
        posterMutationTracker.startThumbPolling(serverUrl, token, ratingKey, mode, preThumb || "");
        mainWindow.refreshAllViewsAfterMutation();
    }

    function handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage) {
        var isLoadedItem = mainWindow.isLoadedDetailsItem(serverUrl, ratingKey);
        var isCurrentItem = mainWindow.currentTab === AppTabs.MovieDetails && isLoadedItem;
        if (!success) {
            posterMutationTracker.setMutationPending(serverUrl, ratingKey, "");
            var errMsg = "Failed to mark " + (watched ? "watched" : "unwatched") + ": " + errorMessage;
            if (isLoadedItem) {
                movieDetailsView.isUpdatingWatched = false;
            }
            if (isCurrentItem) {
                console.warn("[PosterMutation]", errMsg);
                movieDetailsView.unmatchError = errMsg;
            } else {
                mainWindow.showActionErrorToast(errMsg);
            }
            return;
        }
        posterMutationTracker.markMutationAwaitingRefresh(serverUrl, ratingKey);
        clearSupersededSseRefresh();
        if (isCurrentItem) {
            clearPendingSseDetailsRefresh();
            controller.detailsModel.fetchItemDetails(serverUrl, token, ratingKey);
        } else if (isLoadedItem) {
            movieDetailsView.isUpdatingWatched = false;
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
        if (mainWindow.currentTab !== AppTabs.Search) {
            mainWindow.pushTabHistory(mainWindow.currentTab);
            mainWindow.currentTab = AppTabs.Search;
        }
        Qt.callLater(mainWindow.syncPosterScrollFocus);
    }

    property string currentCollectionId: ""
    property string currentCollectionServerUrl: ""
    property string currentCollectionServerToken: ""

    function openCollection(ratingKey, itemServerUrl, itemServerToken) {
        if (mainWindow.currentTab !== AppTabs.Collection) {
            mainWindow.pushTabHistory(mainWindow.currentTab);
        }
        currentCollectionId = ratingKey;
        currentCollectionServerUrl = itemServerUrl;
        currentCollectionServerToken = itemServerToken;
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        var token = (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token;
        controller.collectionMoviesModel.fetchEndpoint(url, token, "/library/collections/" + ratingKey + "/children");
        mainWindow.currentTab = AppTabs.Collection;
        Qt.callLater(mainWindow.syncPosterScrollFocus);
    }
    function openPlaylist(ratingKey, itemServerUrl, itemServerToken) {
        clearPendingSseDetailsRefresh();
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
        if (mainWindow.currentTab !== AppTabs.ArtistDetails) {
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
        if (mainWindow.currentTab !== AppTabs.AlbumDetails) {
            albumDetailsView.historyStack = [];
        } else {
            var newStackAlbum = albumDetailsView.historyStack.slice();
            newStackAlbum.push(albumDetailsView.rawJson);
            albumDetailsView.historyStack = newStackAlbum;
        }
        var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
        controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
    }
    function setLibraryEnabled(id, enabled, type, title, serverName) { controller.setLibraryEnabled(id, enabled, type, title, serverName) }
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
                if (child.objectName === "toastStack" || child.objectName === "refreshToast") continue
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
        toastOverlay.showCopyToast();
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

    property alias actionErrorToastMessage: toastOverlay.actionErrorToastMessage

    function showActionErrorToast(msg) {
        toastOverlay.showActionErrorToast(msg);
    }

    ToastOverlay {
        id: toastOverlay
        overlayParent: mainWindow.Overlay.overlay
        windowWidth: mainWindow.width
        anchorTop: matchMovieDialog.opened
        refreshToastClearance: refreshToast.yOffset + refreshToast.height + 8
    }

    function activePosterScrollTarget() {
        if (currentTab === AppTabs.Home) return homeView.scrollFlickable
        if (currentTab === AppTabs.Library) return libraryView.activeScrollFlickable
        if (currentTab === AppTabs.Collection) return collectionMoviesView.scrollGrid
        if (currentTab === AppTabs.SeasonDetails) return seasonDetailsView.scrollGrid
        if (currentTab === AppTabs.Search) return searchResultsView.scrollGrid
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
        if (isTestMode) {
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
        clearSupersededSseRefresh();
        globalRefreshTriggered();
        refreshToast.show();
        if (currentTab === AppTabs.Home) {
            controller.refreshHomeContent();
        } else if (currentTab === AppTabs.Library) {
            controller.loadLibraryContent(controller.currentLibraryId, controller.currentLibraryTitle, controller.currentLibraryType, controller.currentServerUrl, controller.currentLibraryUniqueId, controller.currentServerToken, controller.currentServerName);
        } else if (currentTab === AppTabs.Collection) {
            openCollection(currentCollectionId, currentCollectionServerUrl, currentCollectionServerToken);
        } else if (currentTab === AppTabs.MovieDetails) {
            if (movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, movieDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === AppTabs.SeriesDetails) {
            if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, seriesDetailsView.detailsData.ratingKey);
                if (typeof seriesDetailsView.fetchSeasons === "function") seriesDetailsView.fetchSeasons();
                if (typeof seriesDetailsView.fetchEpisodes === "function") seriesDetailsView.fetchEpisodes();
            }
        } else if (currentTab === AppTabs.SeasonDetails) {
            if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, seasonDetailsView.detailsData.ratingKey);
                if (typeof seasonDetailsView.fetchEpisodes === "function") seasonDetailsView.fetchEpisodes();
            }
        } else if (currentTab === AppTabs.Search) {
            controller.performSearch(controller.lastSearchQuery || "");
        } else if (currentTab === AppTabs.Music) {
            if (typeof musicBrowserView.refreshPage === "function") {
                musicBrowserView.refreshPage();
            }
        } else if (currentTab === AppTabs.ArtistDetails) {
            if (artistDetailsView.detailsData && artistDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, artistDetailsView.detailsData.ratingKey);
                if (typeof artistDetailsView.fetchAlbums === "function") artistDetailsView.fetchAlbums();
                if (typeof artistDetailsView.fetchSimilarArtists === "function") artistDetailsView.fetchSimilarArtists();
            }
        } else if (currentTab === AppTabs.AlbumDetails) {
            if (albumDetailsView.detailsData && albumDetailsView.detailsData.ratingKey) {
                controller.detailsModel.fetchItemDetails(controller.detailsModel.currentServerUrl, controller.detailsModel.currentServerToken, albumDetailsView.detailsData.ratingKey);
                if (typeof albumDetailsView.fetchTracks === "function") albumDetailsView.fetchTracks();
            }
        } else if (currentTab === AppTabs.PlaylistDetails) {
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
                var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
                controller.detailsModel.fetchItemDetails(url, (itemServerToken && itemServerToken !== "") ? itemServerToken : appSettings.token, ratingKey);
            }
            onPlayMedia: function(title, mediaUrl, viewOffset, ratingKey, duration) {
                rootLayout.visible = false
                playerView.visible = true
                playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, "auto", "no", [])
            }
            onOpenDetails: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.clearPendingSseDetailsRefresh();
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
            onSetWatchedRequested: function(ratingKey, watched, itemServerUrl, itemServerToken) {
                posterMutationTracker.requestWatched(ratingKey, watched, itemServerUrl, itemServerToken);
            }
            onUnmatchRequested: function(ratingKey, itemServerUrl, itemServerToken) {
                posterMutationTracker.requestUnmatch(ratingKey, itemServerUrl, itemServerToken);
            }
            onMatchDialogRequested: function(ratingKey, title, year, itemServerUrl, itemServerToken, thumbUrl) {
                posterMutationTracker.requestMatch(ratingKey, title, year, itemServerUrl, itemServerToken, thumbUrl);
            }
            onDeleteCollectionRequested: function(ratingKey, itemServerUrl) {
                var url = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : (controller.currentServerUrl !== "" ? controller.currentServerUrl : controller.connectionManager.activeUrl);
                var token = controller.currentServerToken !== "" ? controller.currentServerToken : appSettings.token;
                controller.libraryAllModel.deleteEndpoint(url, token, "/library/collections/" + ratingKey);
                
                // Refresh the current view
                refreshCollectionsTimer.start();
            }
            onEditSmartCollectionRequested: function(ratingKey, title, contentUri, itemServerUrl) {
                mainWindow.currentTab = AppTabs.Library; // Switch to LibraryRecommendView/LibraryBrowserView
                
                var recommendView = libraryView;
                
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

    PosterMutationTracker {
        id: posterMutationTracker
        objectName: "posterMutationTracker"
        appController: controller
        appSettings: mainWindow.appSettings
        currentTab: mainWindow.currentTab
        libraryTab: libraryView.libraryTab
        onOpenMatchDialogRequested: function(serverUrl, token, ratingKey, title, year, initialThumb) {
            matchMovieDialog.openForMovie(serverUrl, token, ratingKey, title, year, initialThumb);
        }
        onPollResolved: function(sUrl, rk, responseText) {
            if (mainWindow.isCurrentDetailsItem(sUrl, rk)) {
                movieDetailsView.mediaRefreshNonce++;
                if (movieDetailsView.rawJson === responseText) movieDetailsView.resetUnmatchState();
                movieDetailsView.rawJson = responseText;
            }
            mainWindow.refreshAllViewsAfterMutation();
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

        Rectangle {
            id: authErrorBanner
            objectName: "authErrorBanner"
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.max(48, authBannerRow.implicitHeight + 16) : 0
            visible: mainWindow.authTokenExpired
            color: "#2A1414"
            Accessible.role: Accessible.AlertMessage
            Accessible.name: visible ? authBannerText.text : ""

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Theme.danger
            }

            RowLayout {
                id: authBannerRow
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 12

                Image {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    sourceSize.width: 18
                    sourceSize.height: 18
                    fillMode: Image.PreserveAspectFit
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18' viewBox='0 0 24 24' fill='none' stroke='%23FF6B6B' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><circle cx='12' cy='12' r='10'></circle><line x1='12' y1='8' x2='12' y2='12'></line><line x1='12' y1='16' x2='12.01' y2='16'></line></svg>"
                }

                Text {
                    id: authBannerText
                    Layout.fillWidth: true
                    text: mainWindow.authErrorMessage !== ""
                        ? mainWindow.authErrorMessage
                        : "Cannot log in to Plex: your session token is expired or invalid. Please sign in again."
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.pixelSize: 14
                    font.bold: true
                    wrapMode: Text.WordWrap
                }

                FlexButton {
                    id: authBannerLoginButton
                    objectName: "authBannerLoginButton"
                    variant: "primary"
                    text: "Sign In"
                    minWidth: 100
                    implicitHeight: 34
                    font.pixelSize: 14
                    buttonRadius: 6
                    onClicked: settingsWindow.openTab(0)
                }
            }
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
                    onRailRefreshCompleted: {
                        if (mainWindow.currentTab === AppTabs.Home) posterMutationTracker.clearAwaitingRefreshMutations();
                    }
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
                    onBackToCollections: mainWindow.navigateBack()
                }


                MovieDetailsView {
                    id: movieDetailsView
                    rootApp: mainWindow
                    onBackRequested: mainWindow.navigateBack()
                    onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
                        rootLayout.visible = false
                        playerView.visible = true
                        playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams)
                    }
                    onUnmatchRequested: function(ratingKey) {
                        posterMutationTracker.requestUnmatch(ratingKey, mainWindow.resolveDetailsServerUrl(), mainWindow.resolveDetailsServerToken());
                    }
                    onMatchDialogRequested: function(ratingKey, title, year) {
                        matchMovieDialog.openForMovie(mainWindow.resolveDetailsServerUrl(), mainWindow.resolveDetailsServerToken(), ratingKey, title, year);
                    }
                    onSetWatchedRequested: function(ratingKey, watched) {
                        posterMutationTracker.requestWatched(ratingKey, watched, mainWindow.resolveDetailsServerUrl(), mainWindow.resolveDetailsServerToken());
                    }
                }
                

                SeriesDetailsView {
                    id: seriesDetailsView
                    rootApp: mainWindow
                    onBackRequested: mainWindow.navigateBack()
                    onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
                        rootLayout.visible = false
                        playerView.visible = true
                        playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams)
                    }
                    onOpenSeasonRequested: function(ratingKey) {
                        mainWindow.clearPendingSseDetailsRefresh();
                        seasonDetailsView.seriesData = seriesDetailsView.detailsData;
                        controller.detailsModel.fetchItemDetails(appSettings.serverUrl, appSettings.token, ratingKey);
                    }
                }
                

                SeasonDetailsView {
                    id: seasonDetailsView
                    rootApp: mainWindow
                    onBackRequested: mainWindow.navigateBack(AppTabs.SeriesDetails)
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
                    onBackRequested: mainWindow.navigateBack()
                }

                AlbumDetailsView {
                    id: albumDetailsView
                    rootApp: mainWindow
                    onBackRequested: mainWindow.navigateBack()
                }

                PlaylistDetailsView {
                    id: playlistDetailsView
                    rootApp: mainWindow
                    onBackRequested: mainWindow.navigateBack()
                }
            }
            

            Connections {
                target: controller.detailsModel
                function onItemDetailsLoaded(jsonString) {
                    mainWindow.clearPendingSseDetailsRefresh();
                    try {
                        var parsed = JSON.parse(jsonString);
                        var meta = parsed.MediaContainer.Metadata[0];
                        var type = meta.type;

                        if (meta && meta.ratingKey) {
                            mainWindow.clearSupersededSseRefresh();
                            posterMutationTracker.clearAwaitingRefreshForKey(mainWindow.resolveDetailsServerUrl(), meta.ratingKey);
                            if (posterMutationTracker.observeDetailsMetadata(mainWindow.resolveDetailsServerUrl(), meta)) {
                                movieDetailsView.mediaRefreshNonce++;
                            }
                        }
                        
                        var targetTab = AppTabs.MovieDetails;
                        if (type === "show") {
                            seriesDetailsView.rawJson = jsonString;
                            targetTab = AppTabs.SeriesDetails;
                        } else if (type === "season") {
                            seasonDetailsView.rawJson = jsonString;
                            targetTab = AppTabs.SeasonDetails;
                        } else if (type === "artist") {
                            artistDetailsView.rawJson = jsonString;
                            targetTab = AppTabs.ArtistDetails;
                        } else if (type === "album") {
                            albumDetailsView.rawJson = jsonString;
                            targetTab = AppTabs.AlbumDetails;
                        } else if (type === "playlist") {
                            playlistDetailsView.rawJson = jsonString;
                            targetTab = AppTabs.PlaylistDetails;
                        } else {
                            if (movieDetailsView.rawJson === jsonString) movieDetailsView.resetUnmatchState();
                            movieDetailsView.rawJson = jsonString;
                        }
                        if (mainWindow.currentTab !== targetTab) {
                            mainWindow.pushTabHistory(mainWindow.currentTab);
                        }
                        mainWindow.currentTab = targetTab;
                    } catch(e) {
                        if (mainWindow.currentTab !== AppTabs.MovieDetails) {
                            mainWindow.pushTabHistory(mainWindow.currentTab);
                        }
                        if (movieDetailsView.rawJson === jsonString) movieDetailsView.resetUnmatchState();
                        movieDetailsView.rawJson = jsonString;
                        mainWindow.currentTab = AppTabs.MovieDetails;
                    }
                }

                function onItemUnmatched(serverUrl, token, ratingKey, success, errorMessage) {
                    mainWindow.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "unmatch", "");
                }

                function onItemMatched(serverUrl, token, ratingKey, success, errorMessage) {
                    var key = posterMutationTracker.mutationKey(serverUrl, ratingKey);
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
        onOpenLoginSettingsRequested: settingsWindow.openTab(0)
        onPlaybackStopped: function(finalTimeMs) {
            if (finalTimeMs >= 0) {
                if (playerView.currentRatingKey !== "") {
                    controller.globalDeckModel.updateTimeline(appSettings.serverUrl, appSettings.token, playerView.currentRatingKey, "stopped", finalTimeMs, playerView.currentDuration);
                    
                    var mToken = controller.detailsModel.currentServerToken !== "" ? controller.detailsModel.currentServerToken : appSettings.token;
                    var mUrl = controller.detailsModel.currentServerUrl !== "" ? controller.detailsModel.currentServerUrl : appSettings.serverUrl;
                    clearPendingSseDetailsRefresh();
                    controller.detailsModel.fetchItemDetails(mUrl, mToken, playerView.currentRatingKey);
                    
                    playerView.currentRatingKey = "";
                }
                controller.refreshAllContent();
            } else {
                playerView.currentRatingKey = "";
            }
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
            var preThumb = (isCurrent && movieDetailsView.detailsData && movieDetailsView.detailsData.thumb && movieDetailsView.detailsData.thumb !== "")
                ? movieDetailsView.detailsData.thumb.toString()
                : (matchMovieDialog.initialThumb || "");
            mainWindow._pendingMatchPreThumbs[posterMutationTracker.mutationKey(sUrl, rk)] = preThumb;
            posterMutationTracker.setMutationPending(sUrl, rk, "match");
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
        onAuthLoginFailed: function(message) {
            mainWindow.showActionErrorToast(message)
        }
        onVisibleChanged: {
            if (settingsWindow.visible) posterScrollController.stop()
            else Qt.callLater(mainWindow.syncPosterScrollFocus)
        }
    }

    Rectangle {
        id: refreshToast
        objectName: "refreshToast"
        parent: mainWindow.Overlay.overlay ? mainWindow.Overlay.overlay : mainWindow.contentItem
        visible: !matchMovieDialog.opened
        width: toastText.width + 40
        height: 40
        color: Theme.bgHover
        radius: 20
        anchors.bottom: parent ? parent.bottom : undefined
        anchors.bottomMargin: yOffset
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        property real yOffset: -50 // hidden by default
        z: 10000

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


