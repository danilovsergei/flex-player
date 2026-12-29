import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import flex.mpv 1.0
import flex.plex 1.0
import "Theme.js" as Theme
import "AppTabs.js" as AppTabs
import "PlexUrlHelper.js" as PlexUrlHelper
import "PlexDetailsHelper.js" as PlexDetailsHelper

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
    palette.highlightedText: Theme.textOnAccent
    palette.highlight: Theme.accent
    palette.buttonText: Theme.accent
    palette.base: Theme.bgBase
    palette.window: Theme.bgBase

    property string configFilePath: ""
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

        Component.onCompleted: {
            if (token === "" && appSettings && appSettings.token !== "") {
                token = appSettings.token;
            }
        }

        onActiveUrlChanged: {
            if (activeUrl !== "" && activeUrl !== appSettings.serverUrl) {
                appSettings.serverUrl = activeUrl
            }
        }
    }

    AppConfig {
        id: appSettings
        configFilePath: mainWindow.configFilePath !== ""
            ? mainWindow.configFilePath
            : (StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/flex-player/config.ini")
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
        onMutationError: function(message) {
            mainWindow.showActionErrorToast(message);
        }
        onSessionCleared: {
            posterMutationTracker.resetSession();
            refreshCollectionsTimer.stop();
            clearPendingSseDetailsRefresh();
            currentCollectionId = "";
            currentCollectionServerUrl = "";
            currentCollectionServerToken = "";
            movieDetailsView.rawJson = "{}";
            seriesDetailsView.rawJson = "{}";
            seasonDetailsView.rawJson = "{}";
            artistDetailsView.rawJson = "{}";
            albumDetailsView.rawJson = "{}";
            playlistDetailsView.rawJson = "{}";
            if (musicBrowserView && typeof musicBrowserView.resetSession === "function") {
                musicBrowserView.resetSession();
            }
            if (matchMovieDialog && typeof matchMovieDialog.resetSession === "function") {
                matchMovieDialog.resetSession();
            }
            if (playerView && typeof playerView.resetSession === "function") {
                playerView.resetSession();
            }
            tabHistory = [];
            previousTab = AppTabs.Home;
            currentTab = AppTabs.Home;
            rootLayout.visible = true;
        }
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
    property bool _wasWindowFullScreen: false
    property bool isFullScreenMode: manualFullScreen || mainWindow.visibility === Window.FullScreen || mainWindow.visibility === Window.AutomaticVisibility

    onVisibilityChanged: function(visibility) {
        if (visibility === Window.FullScreen) {
            _wasWindowFullScreen = true;
        } else if (_wasWindowFullScreen) {
            _wasWindowFullScreen = false;
            manualFullScreen = false;
        }
    }

    readonly property color plexOrange: Theme.accent
    readonly property bool authTokenExpired: settingsWindow.authTokenExpired
    readonly property string authErrorMessage: settingsWindow.authErrorMessage

    function recheckAuthToken() {
        settingsWindow.recheckAuthToken();
    }

    SseRefreshCoordinator {
        id: sseCoordinator
        hostWindow: mainWindow
        libraryView: libraryView
        movieDetailsView: movieDetailsView
        seriesDetailsView: seriesDetailsView
        seasonDetailsView: seasonDetailsView
        playlistDetailsView: playlistDetailsView
        musicBrowserView: musicBrowserView
        matchMovieDialog: matchMovieDialog
    }

    property alias _sseDetailsGen: sseCoordinator._sseDetailsGen
    property alias _pendingMatchPreThumbs: posterMutationTracker._pendingMatchPreThumbs

    function clearPendingSseDetailsRefresh() { sseCoordinator.clearPendingSseDetailsRefresh(); }
    function clearSupersededSseRefresh() { sseCoordinator.clearSupersededSseRefresh(); }
    function handleRealtimeUpdate(reason) { sseCoordinator.handleRealtimeUpdate(reason); }

    function isLoadedDetailsItem(serverUrl, ratingKey) { return posterMutationTracker.isLoadedDetailsItem(serverUrl, ratingKey); }
    function isCurrentDetailsItem(serverUrl, ratingKey) { return posterMutationTracker.isCurrentDetailsItem(serverUrl, ratingKey); }
    function isUnmatchedGuid(guid) { return posterMutationTracker.isUnmatchedGuid(guid); }
    function setMutationPending(serverUrl, ratingKey, kind) { posterMutationTracker.setMutationPending(serverUrl, ratingKey, kind); }
    function pendingMutationKind(serverUrl, ratingKey) { return posterMutationTracker.pendingMutationKind(serverUrl, ratingKey); }
    function isMutationPending(serverUrl, ratingKey) { return posterMutationTracker.isMutationPending(serverUrl, ratingKey); }
    function handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, mode, preThumb) {
        posterMutationTracker.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, mode, preThumb);
    }
    function handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage) {
        posterMutationTracker.handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage);
    }

    function resolveNavigationEndpoint(itemServerUrl, itemServerToken) {
        var cmUrl = (controller && controller.connectionManager) ? controller.connectionManager.activeUrl : "";
        var primaryUrl = cmUrl !== "" ? cmUrl : appSettings.serverUrl;
        var primaryToken = PlexUrlHelper.resolvePrimaryToken(controller ? controller.connectionManager : null, appSettings);
        var trimmedItemUrl = (itemServerUrl || "").toString().trim();
        var hasExplicitUrl = trimmedItemUrl !== "";
        var overrideUrl = hasExplicitUrl ? trimmedItemUrl : controller.currentServerUrl;
        var overrideToken = (itemServerToken && itemServerToken !== "") ? itemServerToken : (hasExplicitUrl ? "" : controller.currentServerToken);
        return PlexUrlHelper.resolveServerEndpoint(overrideUrl, overrideToken, primaryUrl, primaryToken);
    }

    function resolveDetailsServerUrl() {
        var ep = PlexDetailsHelper.resolveDetailsEndpoint(mainWindow);
        return ep ? ep.url : "";
    }

    function resolveDetailsServerToken() {
        var ep = PlexDetailsHelper.resolveDetailsEndpoint(mainWindow);
        return ep ? ep.token : "";
    }

    function refreshAllViewsAfterMutation() {
        var shouldRefreshBrowser = (libraryView.libraryTab === 2 || controller.libraryAllModel.rowCount() > 0);
        controller.refreshAllContent();

        if (shouldRefreshBrowser && libraryView.browserView && typeof libraryView.browserView.applyFilters === "function") {
            libraryView.browserView.applyFilters();
        }

        if (mainWindow.currentCollectionId !== "") {
            var colEp = resolveNavigationEndpoint(currentCollectionServerUrl, currentCollectionServerToken);
            if (colEp) {
                controller.collectionMoviesModel.fetchEndpoint(colEp.url, colEp.token, "/library/collections/" + mainWindow.currentCollectionId + "/children");
            }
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
        var ep = resolveNavigationEndpoint(itemServerUrl, itemServerToken);
        if (itemServerUrl && itemServerUrl !== "" && !ep) return;
        if (mainWindow.currentTab !== AppTabs.Collection) {
            mainWindow.pushTabHistory(mainWindow.currentTab);
        }
        currentCollectionId = ratingKey;
        currentCollectionServerUrl = ep ? ep.url : "";
        currentCollectionServerToken = ep ? ep.token : "";
        if (ep) {
            controller.collectionMoviesModel.fetchEndpoint(ep.url, ep.token, "/library/collections/" + ratingKey + "/children");
        }
        mainWindow.currentTab = AppTabs.Collection;
        Qt.callLater(mainWindow.syncPosterScrollFocus);
    }
    function fetchDetailsItem(ratingKey, itemServerUrl, itemServerToken) {
        var ep = resolveNavigationEndpoint(itemServerUrl, itemServerToken);
        if (!ep) return;
        clearPendingSseDetailsRefresh();
        controller.apiClient.fetchItemDetails(ep.url, ep.token, ratingKey);
    }
    function openPlaylist(ratingKey, itemServerUrl, itemServerToken) { fetchDetailsItem(ratingKey, itemServerUrl, itemServerToken); }
    function openShow(ratingKey, itemServerUrl, itemServerToken) { fetchDetailsItem(ratingKey, itemServerUrl, itemServerToken); }
    function openDetails(ratingKey, itemServerUrl, itemServerToken) { fetchDetailsItem(ratingKey, itemServerUrl, itemServerToken); }

    function openArtist(ratingKey, itemServerUrl, itemServerToken) {
        var ep = resolveNavigationEndpoint(itemServerUrl, itemServerToken);
        if (itemServerUrl && itemServerUrl !== "" && !ep) return;
        clearPendingSseDetailsRefresh();
        if (mainWindow.currentTab !== AppTabs.ArtistDetails) {
            artistDetailsView.historyStack = [];
        } else {
            var newStack = artistDetailsView.historyStack.slice();
            newStack.push(artistDetailsView.rawJson);
            artistDetailsView.historyStack = newStack;
        }
        if (ep) {
            controller.apiClient.fetchItemDetails(ep.url, ep.token, ratingKey);
        }
    }

    function openAlbum(ratingKey, itemServerUrl, itemServerToken) {
        var ep = resolveNavigationEndpoint(itemServerUrl, itemServerToken);
        if (itemServerUrl && itemServerUrl !== "" && !ep) return;
        clearPendingSseDetailsRefresh();
        if (mainWindow.currentTab !== AppTabs.AlbumDetails) {
            albumDetailsView.historyStack = [];
        } else {
            var newStackAlbum = albumDetailsView.historyStack.slice();
            newStackAlbum.push(albumDetailsView.rawJson);
            albumDetailsView.historyStack = newStackAlbum;
        }
        if (ep) {
            controller.apiClient.fetchItemDetails(ep.url, ep.token, ratingKey);
        }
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

    readonly property bool overlayActive: playerView.visible || settingsWindow.visible || matchMovieDialog.opened || topToolbar.searchPopup.opened

    function hasActivePopupOrOverlay() {
        if (overlayActive) return true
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
    property alias refreshToast: toastOverlay.refreshToast

    function showActionErrorToast(msg) {
        toastOverlay.showActionErrorToast(msg);
    }

    ToastOverlay {
        id: toastOverlay
        overlayParent: mainWindow.Overlay.overlay
        windowWidth: mainWindow.width
        anchorTop: matchMovieDialog.opened
        hideRefreshToast: matchMovieDialog.opened
        refreshAccentColor: mainWindow.plexOrange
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
        if (mainWindow.visibility === Window.FullScreen) {
            mainWindow.showNormal();
            manualFullScreen = false;
        } else if (manualFullScreen) {
            manualFullScreen = false;
        } else {
            mainWindow.showFullScreen();
            if (mainWindow.visibility !== Window.FullScreen) {
                manualFullScreen = true;
            }
        }
    }
    Shortcut {
        sequence: appSettings.fullscreenHotkey
        enabled: !settingsWindow.visible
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
        toastOverlay.showRefreshToast();
        if (currentTab === AppTabs.Home) {
            controller.refreshHomeContent();
        } else if (currentTab === AppTabs.Library) {
            controller.loadLibraryContent(controller.currentLibraryId, controller.currentLibraryTitle, controller.currentLibraryType, controller.currentServerUrl, controller.currentLibraryUniqueId, controller.currentServerToken, controller.currentServerName);
        } else if (currentTab === AppTabs.Collection) {
            openCollection(currentCollectionId, currentCollectionServerUrl, currentCollectionServerToken);
        } else if (currentTab === AppTabs.MovieDetails) {
            if (movieDetailsView.detailsData && movieDetailsView.detailsData.ratingKey) {
                controller.apiClient.fetchItemDetails(controller.apiClient.currentServerUrl, controller.apiClient.currentServerToken, movieDetailsView.detailsData.ratingKey);
            }
        } else if (currentTab === AppTabs.SeriesDetails) {
            if (seriesDetailsView.detailsData && seriesDetailsView.detailsData.ratingKey) {
                controller.apiClient.fetchItemDetails(controller.apiClient.currentServerUrl, controller.apiClient.currentServerToken, seriesDetailsView.detailsData.ratingKey);
                if (typeof seriesDetailsView.fetchSeasons === "function") seriesDetailsView.fetchSeasons();
                if (typeof seriesDetailsView.fetchEpisodes === "function") seriesDetailsView.fetchEpisodes();
            }
        } else if (currentTab === AppTabs.SeasonDetails) {
            if (seasonDetailsView.detailsData && seasonDetailsView.detailsData.ratingKey) {
                controller.apiClient.fetchItemDetails(controller.apiClient.currentServerUrl, controller.apiClient.currentServerToken, seasonDetailsView.detailsData.ratingKey);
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
                controller.apiClient.fetchItemDetails(controller.apiClient.currentServerUrl, controller.apiClient.currentServerToken, artistDetailsView.detailsData.ratingKey);
                if (typeof artistDetailsView.fetchAlbums === "function") artistDetailsView.fetchAlbums();
                if (typeof artistDetailsView.fetchSimilarArtists === "function") artistDetailsView.fetchSimilarArtists();
            }
        } else if (currentTab === AppTabs.AlbumDetails) {
            if (albumDetailsView.detailsData && albumDetailsView.detailsData.ratingKey) {
                controller.apiClient.fetchItemDetails(controller.apiClient.currentServerUrl, controller.apiClient.currentServerToken, albumDetailsView.detailsData.ratingKey);
                if (typeof albumDetailsView.fetchTracks === "function") albumDetailsView.fetchTracks();
            }
        } else if (currentTab === AppTabs.PlaylistDetails) {
            if (playlistDetailsView.detailsData && playlistDetailsView.detailsData.ratingKey) {
                controller.apiClient.fetchItemDetails(controller.apiClient.currentServerUrl, controller.apiClient.currentServerToken, playlistDetailsView.detailsData.ratingKey);
                if (typeof playlistDetailsView.fetchTracks === "function") playlistDetailsView.fetchTracks();
            }
        }
    }
    Shortcut {
        sequence: appSettings.refreshHotkey
        enabled: !settingsWindow.visible
        onActivated: refreshPage()
    }
    






    Component {
        id: movieDelegate
        MoviePosterDelegate {
            rootApp: mainWindow
            onOpenCollection: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openCollection(ratingKey, itemServerUrl, itemServerToken);
            }
            onOpenShow: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openShow(ratingKey, itemServerUrl, itemServerToken);
            }
            onPlayMedia: function(title, mediaUrl, viewOffset, ratingKey, duration) {
                rootLayout.visible = false
                playerView.visible = true
                playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, "auto", "no", [])
            }
            onOpenDetails: function(ratingKey, itemServerUrl, itemServerToken) {
                mainWindow.openDetails(ratingKey, itemServerUrl, itemServerToken);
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
            onDeleteCollectionRequested: function(ratingKey, itemServerUrl, itemServerToken) {
                var delUrl = (itemServerUrl && itemServerUrl !== "") ? itemServerUrl : controller.currentServerUrl;
                var delToken = "";
                if (itemServerToken && itemServerToken !== "") {
                    delToken = itemServerToken;
                } else if (!itemServerUrl || itemServerUrl === "" || PlexUrlHelper.normalizeUrl(itemServerUrl) === PlexUrlHelper.normalizeUrl(controller.currentServerUrl)) {
                    delToken = controller.currentServerToken;
                }
                var rk = (ratingKey === undefined || ratingKey === null) ? "" : String(ratingKey).trim();
                if (rk === "" || rk === "." || rk === "..") return;
                var delEp = mainWindow.resolveNavigationEndpoint(delUrl, delToken);
                if (!delEp) return;
                controller.apiClient.deleteEndpoint(delEp.url, delEp.token, "/library/collections/" + encodeURIComponent(rk));
                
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
        hostWindow: mainWindow
        movieDetailsView: movieDetailsView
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
        objectName: "refreshCollectionsTimer"
        interval: 1000
        onTriggered: {
            if (controller.currentLibraryId === "") return;
            var ep = PlexDetailsHelper.resolveLibraryEndpoint(controller, appSettings);
            if (ep) {
                controller.libraryCollectionsModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + controller.currentLibraryId + "/collections")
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

        AuthErrorBanner {
            id: authErrorBanner
            visible: mainWindow.authTokenExpired
            errorMessage: mainWindow.authErrorMessage
            onSignInRequested: settingsWindow.openTab(0)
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
                    rootApp: mainWindow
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
                    rootApp: mainWindow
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
                        var ep = PlexDetailsHelper.resolveDetailsEndpoint(mainWindow);
                        if (!ep) return;
                        mainWindow.clearPendingSseDetailsRefresh();
                        seasonDetailsView.seriesData = seriesDetailsView.detailsData;
                        controller.apiClient.fetchItemDetails(ep.url, ep.token, ratingKey);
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
                    rootApp: mainWindow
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
                target: controller.apiClient
                function onItemDetailsLoaded(jsonString) {
                    mainWindow.clearPendingSseDetailsRefresh();
                    try {
                        var parsed = JSON.parse(jsonString);
                        var metaList = (parsed && parsed.MediaContainer && Array.isArray(parsed.MediaContainer.Metadata))
                            ? parsed.MediaContainer.Metadata
                            : null;
                        var meta = (metaList && metaList.length > 0) ? metaList[0] : null;
                        if (!meta) {
                            mainWindow.showActionErrorToast("Failed to load item details");
                            return;
                        }
                        var type = meta.type;

                        if (meta.ratingKey) {
                            mainWindow.clearSupersededSseRefresh();
                            posterMutationTracker.clearAwaitingRefreshForKey(mainWindow.resolveDetailsServerUrl(), meta.ratingKey);
                            if (posterMutationTracker.observeDetailsMetadata(mainWindow.resolveDetailsServerUrl(), meta)) {
                                movieDetailsView.mediaRefreshNonce++;
                            }
                        }
                        
                        var targetTab = AppTabs.MovieDetails;
                        if (type === "show") {
                            var showUnchanged = (seriesDetailsView.rawJson === jsonString);
                            seriesDetailsView.rawJson = jsonString;
                            if (showUnchanged) {
                                seriesDetailsView.fetchSeasons();
                                seriesDetailsView.fetchEpisodes();
                            }
                            targetTab = AppTabs.SeriesDetails;
                        } else if (type === "season") {
                            var seasonUnchanged = (seasonDetailsView.rawJson === jsonString);
                            seasonDetailsView.rawJson = jsonString;
                            if (seasonUnchanged) {
                                seasonDetailsView.fetchEpisodes();
                            }
                            targetTab = AppTabs.SeasonDetails;
                        } else if (type === "artist") {
                            var artistUnchanged = (artistDetailsView.rawJson === jsonString);
                            artistDetailsView.rawJson = jsonString;
                            if (artistUnchanged) {
                                artistDetailsView.fetchAlbums();
                                artistDetailsView.fetchSimilarArtists();
                            }
                            targetTab = AppTabs.ArtistDetails;
                        } else if (type === "album") {
                            var albumUnchanged = (albumDetailsView.rawJson === jsonString);
                            albumDetailsView.rawJson = jsonString;
                            if (albumUnchanged) {
                                albumDetailsView.fetchTracks();
                            }
                            targetTab = AppTabs.AlbumDetails;
                        } else if (type === "playlist") {
                            var playlistUnchanged = (playlistDetailsView.rawJson === jsonString);
                            playlistDetailsView.rawJson = jsonString;
                            if (playlistUnchanged) {
                                playlistDetailsView.fetchTracks();
                            }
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
                        console.warn("Main: failed to parse item details:", e);
                        mainWindow.showActionErrorToast("Failed to load item details");
                    }
                }

                function onItemUnmatched(serverUrl, token, ratingKey, success, errorMessage) {
                    mainWindow.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "unmatch", "");
                }

                function onItemMatched(serverUrl, token, ratingKey, success, errorMessage) {
                    var preThumb = posterMutationTracker.consumeMatchPreThumb(serverUrl, ratingKey);
                    mainWindow.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "match", preThumb);
                }

                function onItemWatchedStateChanged(serverUrl, token, ratingKey, watched, success, errorMessage) {
                    mainWindow.handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage);
                }

                function onRequestFailed(op, status, err) {
                    if (op === "fetchItemDetails") {
                        mainWindow.clearPendingSseDetailsRefresh();
                    }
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
                var ep = playerView.currentServerUrl !== ""
                    ? { url: playerView.currentServerUrl, token: playerView.currentServerToken }
                    : PlexDetailsHelper.resolveDetailsEndpoint(mainWindow);
                if (ep && ep.url !== "" && ep.token !== "") {
                    controller.apiClient.updateTimeline(ep.url, ep.token, playerView.currentRatingKey, state, timeMs, playerView.currentDuration)
                }
            }
        }
        onOpenLoginSettingsRequested: settingsWindow.openTab(0)
        onPlaybackStopped: function(finalTimeMs) {
            if (finalTimeMs >= 0) {
                if (playerView.currentRatingKey !== "") {
                    var ep = playerView.currentServerUrl !== ""
                        ? { url: playerView.currentServerUrl, token: playerView.currentServerToken }
                        : PlexDetailsHelper.resolveDetailsEndpoint(mainWindow);
                    if (ep && ep.url !== "" && ep.token !== "") {
                        controller.apiClient.updateTimeline(ep.url, ep.token, playerView.currentRatingKey, "stopped", finalTimeMs, playerView.currentDuration);
                        clearPendingSseDetailsRefresh();
                        controller.apiClient.fetchItemDetails(ep.url, ep.token, playerView.currentRatingKey);
                    }
                    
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
            posterMutationTracker.recordMatchPreThumb(sUrl, rk, preThumb);
            posterMutationTracker.setMutationPending(sUrl, rk, "match");
            if (isCurrent) {
                movieDetailsView.isMatching = true;
                movieDetailsView.unmatchError = "";
            }
            controller.apiClient.matchItem(sUrl, sTok, rk, guid, name, year);
        }
    }

    SettingsWindow {
        id: settingsWindow
        rootApp: mainWindow
        allLibrariesModel: controller.allLibrariesModel
        systemIntegration: controller.systemIntegration
        onAuthLoginFailed: function(message) {
            mainWindow.showActionErrorToast(message)
        }
        onVisibleChanged: {
            if (settingsWindow.visible) posterScrollController.stop()
            else Qt.callLater(mainWindow.syncPosterScrollFocus)
        }
    }
}


