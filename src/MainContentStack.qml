import QtQuick
import QtQuick.Layouts
import "AppTabs.js" as AppTabs
import "PlexDetailsHelper.js" as PlexDetailsHelper

StackLayout {
    id: stackRoot

    required property var mainWindow
    required property var controller
    required property var appSettings
    required property var playerView
    required property var rootLayout
    required property var posterMutationTracker
    required property var sseCoordinator
    required property var matchMovieDialog
    required property Component movieDelegate

    property alias homeView: homeView
    property alias libraryView: libraryView
    property alias collectionMoviesView: collectionMoviesView
    property alias movieDetailsView: movieDetailsView
    property alias seriesDetailsView: seriesDetailsView
    property alias seasonDetailsView: seasonDetailsView
    property alias searchResultsView: searchResultsView
    property alias musicBrowserView: musicBrowserView
    property alias artistDetailsView: artistDetailsView
    property alias albumDetailsView: albumDetailsView
    property alias playlistDetailsView: playlistDetailsView

    function resetDetailViews() {
        movieDetailsView.rawJson = "{}";
        seriesDetailsView.rawJson = "{}";
        seasonDetailsView.rawJson = "{}";
        artistDetailsView.rawJson = "{}";
        albumDetailsView.rawJson = "{}";
        playlistDetailsView.rawJson = "{}";
        if (typeof musicBrowserView.resetSession === "function") {
            musicBrowserView.resetSession();
        }
    }

    function activePosterScrollTarget(tab) {
        if (tab === AppTabs.Home) return homeView.scrollFlickable;
        if (tab === AppTabs.Library) return libraryView.activeScrollFlickable;
        if (tab === AppTabs.Collection) return collectionMoviesView.scrollGrid;
        if (tab === AppTabs.SeasonDetails) return seasonDetailsView.scrollGrid;
        if (tab === AppTabs.Search) return searchResultsView.scrollGrid;
        return null;
    }

    function refreshDetailsView(view, extraFns) {
        if (!view || !view.detailsData || !view.detailsData.ratingKey) return;
        controller.apiClient.fetchItemDetails(
            controller.apiClient.currentServerUrl,
            controller.apiClient.currentServerToken,
            view.detailsData.ratingKey
        );
        if (!extraFns) return;
        for (var i = 0; i < extraFns.length; i++) {
            var fnName = extraFns[i];
            if (typeof view[fnName] === "function") view[fnName]();
        }
    }

    function refreshCurrentTab(tab) {
        if (tab === AppTabs.Home) {
            controller.refreshHomeContent();
        } else if (tab === AppTabs.Library) {
            controller.loadLibraryContent(controller.currentLibraryId, controller.currentLibraryTitle, controller.currentLibraryType, controller.currentServerUrl, controller.currentLibraryUniqueId, controller.currentServerToken, controller.currentServerName);
        } else if (tab === AppTabs.Collection) {
            mainWindow.openCollection(mainWindow.currentCollectionId, mainWindow.currentCollectionServerUrl, mainWindow.currentCollectionServerToken);
        } else if (tab === AppTabs.MovieDetails) {
            refreshDetailsView(movieDetailsView);
        } else if (tab === AppTabs.SeriesDetails) {
            refreshDetailsView(seriesDetailsView, ["fetchSeasons", "fetchEpisodes"]);
        } else if (tab === AppTabs.SeasonDetails) {
            refreshDetailsView(seasonDetailsView, ["fetchEpisodes"]);
        } else if (tab === AppTabs.Search) {
            controller.performSearch(controller.lastSearchQuery || "");
        } else if (tab === AppTabs.Music) {
            if (typeof musicBrowserView.refreshPage === "function") {
                musicBrowserView.refreshPage();
            }
        } else if (tab === AppTabs.ArtistDetails) {
            refreshDetailsView(artistDetailsView, ["fetchAlbums", "fetchSimilarArtists"]);
        } else if (tab === AppTabs.AlbumDetails) {
            refreshDetailsView(albumDetailsView, ["fetchTracks"]);
        } else if (tab === AppTabs.PlaylistDetails) {
            refreshDetailsView(playlistDetailsView, ["fetchTracks"]);
        }
    }

    function playInPlayer(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
        stackRoot.rootLayout.visible = false;
        stackRoot.playerView.visible = true;
        stackRoot.playerView.playMedia(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams);
    }

    HomeView {
        id: homeView
        rootApp: stackRoot.mainWindow
        homeLibrariesList: stackRoot.controller.homeLibrariesList
        enabledLibraries: stackRoot.appSettings.enabledLibraries
        movieDelegate: stackRoot.movieDelegate
        onOpenSettingsRequested: stackRoot.controller.openSettings(1)
        onRailRefreshCompleted: {
            if (stackRoot.mainWindow.currentTab === AppTabs.Home) {
                stackRoot.posterMutationTracker.clearAwaitingRefreshMutations();
            }
        }
    }

    LibraryRecommendView {
        id: libraryView
        rootApp: stackRoot.mainWindow
        appSettings: stackRoot.appSettings
        currentLibraryId: stackRoot.controller.currentLibraryId
        currentLibraryTitle: stackRoot.controller.currentLibraryTitle
        currentLibraryType: stackRoot.controller.currentLibraryType
        continueWatchingModel: stackRoot.controller.libraryDeckModel
        recentlyAddedModel: stackRoot.controller.libraryRecentModel
        collectionsModel: stackRoot.controller.libraryCollectionsModel
        movieDelegate: stackRoot.movieDelegate
        onLibraryTabChanged: stackRoot.mainWindow.syncPosterScrollFocus()
    }

    CollectionMoviesView {
        id: collectionMoviesView
        rootApp: stackRoot.mainWindow
        appSettings: stackRoot.appSettings
        collectionMoviesModel: stackRoot.controller.collectionMoviesModel
        movieDelegate: stackRoot.movieDelegate
        onBackToCollections: stackRoot.mainWindow.navigateBack()
    }

    MovieDetailsView {
        id: movieDetailsView
        rootApp: stackRoot.mainWindow
        posterMutationTracker: stackRoot.posterMutationTracker
        onBackRequested: stackRoot.mainWindow.navigateBack()
        onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
            stackRoot.playInPlayer(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams);
        }
        onUnmatchRequested: function(ratingKey) {
            stackRoot.posterMutationTracker.requestUnmatch(ratingKey, stackRoot.mainWindow.resolveDetailsServerUrl(), stackRoot.mainWindow.resolveDetailsServerToken());
        }
        onMatchDialogRequested: function(ratingKey, title, year) {
            stackRoot.matchMovieDialog.openForMovie(stackRoot.mainWindow.resolveDetailsServerUrl(), stackRoot.mainWindow.resolveDetailsServerToken(), ratingKey, title, year);
        }
        onSetWatchedRequested: function(ratingKey, watched) {
            stackRoot.posterMutationTracker.requestWatched(ratingKey, watched, stackRoot.mainWindow.resolveDetailsServerUrl(), stackRoot.mainWindow.resolveDetailsServerToken());
        }
    }

    SeriesDetailsView {
        id: seriesDetailsView
        rootApp: stackRoot.mainWindow
        onBackRequested: stackRoot.mainWindow.navigateBack()
        onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
            stackRoot.playInPlayer(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams);
        }
        onOpenSeasonRequested: function(ratingKey) {
            var ep = PlexDetailsHelper.resolveDetailsEndpoint(stackRoot.mainWindow);
            if (!ep) return;
            if (stackRoot.sseCoordinator) stackRoot.sseCoordinator.clearPendingSseDetailsRefresh();
            seasonDetailsView.seriesData = seriesDetailsView.detailsData;
            stackRoot.controller.apiClient.fetchItemDetails(ep.url, ep.token, ratingKey);
        }
    }

    SeasonDetailsView {
        id: seasonDetailsView
        rootApp: stackRoot.mainWindow
        onBackRequested: stackRoot.mainWindow.navigateBack(AppTabs.SeriesDetails)
        onPlayMediaRequested: function(title, mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams) {
            stackRoot.playInPlayer(mediaUrl, viewOffset, ratingKey, duration, audioId, subId, streams);
        }
    }

    SearchResultsView {
        id: searchResultsView
        rootApp: stackRoot.mainWindow
        movieDelegate: stackRoot.movieDelegate
        onBackRequested: stackRoot.mainWindow.navigateBack()
    }

    MusicBrowserView {
        id: musicBrowserView
        rootApp: stackRoot.mainWindow
    }

    ArtistDetailsView {
        id: artistDetailsView
        rootApp: stackRoot.mainWindow
        onBackRequested: stackRoot.mainWindow.navigateBack()
    }

    AlbumDetailsView {
        id: albumDetailsView
        rootApp: stackRoot.mainWindow
        onBackRequested: stackRoot.mainWindow.navigateBack()
    }

    PlaylistDetailsView {
        id: playlistDetailsView
        rootApp: stackRoot.mainWindow
        onBackRequested: stackRoot.mainWindow.navigateBack()
    }

    Connections {
        target: stackRoot.controller.apiClient
        function onItemDetailsLoaded(jsonString) {
            if (stackRoot.sseCoordinator) stackRoot.sseCoordinator.clearPendingSseDetailsRefresh();
            try {
                var parsed = JSON.parse(jsonString);
                var metaList = (parsed && parsed.MediaContainer && Array.isArray(parsed.MediaContainer.Metadata))
                    ? parsed.MediaContainer.Metadata
                    : null;
                var meta = (metaList && metaList.length > 0) ? metaList[0] : null;
                if (!meta) {
                    stackRoot.mainWindow.showActionErrorToast("Failed to load item details");
                    return;
                }
                var type = meta.type;

                if (meta.ratingKey) {
                    if (stackRoot.sseCoordinator) stackRoot.sseCoordinator.clearSupersededSseRefresh();
                    stackRoot.posterMutationTracker.clearAwaitingRefreshForKey(stackRoot.mainWindow.resolveDetailsServerUrl(), meta.ratingKey);
                    if (stackRoot.posterMutationTracker.observeDetailsMetadata(stackRoot.mainWindow.resolveDetailsServerUrl(), meta)) {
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
                if (stackRoot.mainWindow.currentTab !== targetTab) {
                    stackRoot.mainWindow.pushTabHistory(stackRoot.mainWindow.currentTab);
                }
                stackRoot.mainWindow.currentTab = targetTab;
            } catch (e) {
                console.warn("MainContentStack: failed to parse item details:", e);
                stackRoot.mainWindow.showActionErrorToast("Failed to load item details");
            }
        }

        function onItemUnmatched(serverUrl, token, ratingKey, success, errorMessage) {
            stackRoot.posterMutationTracker.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "unmatch", "");
        }

        function onItemMatched(serverUrl, token, ratingKey, success, errorMessage) {
            var preThumb = stackRoot.posterMutationTracker.consumeMatchPreThumb(serverUrl, ratingKey);
            stackRoot.posterMutationTracker.handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, "match", preThumb);
        }

        function onItemWatchedStateChanged(serverUrl, token, ratingKey, watched, success, errorMessage) {
            stackRoot.posterMutationTracker.handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage);
        }

        function onRequestFailed(op, status, err) {
            if (op === "fetchItemDetails" && stackRoot.sseCoordinator) {
                stackRoot.sseCoordinator.clearPendingSseDetailsRefresh();
            }
        }
    }
}
