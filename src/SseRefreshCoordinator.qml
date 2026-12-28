import QtQuick
import "AppTabs.js" as AppTabs
import "PlexDetailsHelper.js" as PlexDetailsHelper
import "PlexUrlHelper.js" as PlexUrlHelper

Item {
    id: coordinator
    visible: false
    width: 0
    height: 0

    property var hostWindow: null
    property var libraryView: null
    property var movieDetailsView: null
    property var seriesDetailsView: null
    property var seasonDetailsView: null
    property var playlistDetailsView: null
    property var musicBrowserView: null
    property var matchMovieDialog: null
    property int _sseDetailsGen: 0

    function clearPendingSseDetailsRefresh() {
        _sseDetailsGen++;
    }

    function clearSupersededSseRefresh() {
        if (hostWindow && hostWindow.controller && hostWindow.controller.notificationListener) {
            hostWindow.controller.notificationListener.clearPendingRefresh();
        }
    }

    function sseTabMatchesType(sseTab, type) {
        if (sseTab === AppTabs.SeriesDetails) return type === "show";
        if (sseTab === AppTabs.SeasonDetails) return type === "season";
        if (sseTab === AppTabs.PlaylistDetails) return type === "playlist";
        if (sseTab === AppTabs.MovieDetails) {
            return type !== "show" && type !== "season" && type !== "artist" && type !== "album" && type !== "playlist";
        }
        return false;
    }

    function isPrimaryServer(url) {
        var primaryUrl = (hostWindow && hostWindow.controller && hostWindow.controller.connectionManager)
            ? hostWindow.controller.connectionManager.activeUrl
            : "";
        primaryUrl = PlexUrlHelper.normalizeUrl(primaryUrl);
        var candidate = PlexUrlHelper.normalizeUrl(url);
        return primaryUrl !== "" && (candidate === "" || candidate === primaryUrl);
    }

    function startSseDetailsRefresh(tabIndex, ratingKey) {
        if (!hostWindow || !ratingKey) {
            return;
        }
        var url = hostWindow.resolveDetailsServerUrl();
        var tok = hostWindow.resolveDetailsServerToken();
        if (!isPrimaryServer(url) || url === "" || tok === "") {
            return;
        }
        var key = ratingKey.toString();
        var gen = ++_sseDetailsGen;
        hostWindow.controller.connectionManager.fetchJson(url + "/library/metadata/" + encodeURIComponent(key), tok, function(responseText) {
            if (!coordinator.hostWindow || gen !== coordinator._sseDetailsGen || coordinator.hostWindow.currentTab !== tabIndex || !responseText) {
                return;
            }
            var hw = coordinator.hostWindow;
            if (hw.playerView && hw.playerView.visible) {
                return;
            }
            try {
                var parsed = JSON.parse(responseText);
                var meta = parsed.MediaContainer && parsed.MediaContainer.Metadata ? parsed.MediaContainer.Metadata[0] : null;
                if (!meta || !meta.ratingKey || meta.ratingKey.toString() !== key || !coordinator.sseTabMatchesType(tabIndex, meta.type)) {
                    return;
                }
                if (tabIndex === AppTabs.MovieDetails) {
                    if (!coordinator.movieDetailsView || coordinator.movieDetailsView.isMutating || (coordinator.matchMovieDialog && coordinator.matchMovieDialog.opened) || coordinator.movieDetailsView.unmatchError !== "") {
                        return;
                    }
                    if (coordinator.movieDetailsView.rawJson !== responseText) {
                        coordinator.movieDetailsView.rawJson = responseText;
                    }
                } else if (tabIndex === AppTabs.SeriesDetails) {
                    if (coordinator.seriesDetailsView && coordinator.seriesDetailsView.detailsData && coordinator.seriesDetailsView.detailsData.ratingKey && coordinator.seriesDetailsView.detailsData.ratingKey.toString() === key) {
                        var showUnchanged = (coordinator.seriesDetailsView.rawJson === responseText);
                        coordinator.seriesDetailsView.rawJson = responseText;
                        if (showUnchanged) {
                            coordinator.seriesDetailsView.fetchSeasons();
                            coordinator.seriesDetailsView.fetchEpisodes();
                        }
                    }
                } else if (tabIndex === AppTabs.SeasonDetails) {
                    if (coordinator.seasonDetailsView && coordinator.seasonDetailsView.detailsData && coordinator.seasonDetailsView.detailsData.ratingKey && coordinator.seasonDetailsView.detailsData.ratingKey.toString() === key) {
                        var seasonUnchanged = (coordinator.seasonDetailsView.rawJson === responseText);
                        coordinator.seasonDetailsView.rawJson = responseText;
                        if (seasonUnchanged) {
                            coordinator.seasonDetailsView.fetchEpisodes();
                        }
                    }
                } else if (tabIndex === AppTabs.PlaylistDetails) {
                    if (coordinator.playlistDetailsView && !coordinator.playlistDetailsView.isPlayingAudio && coordinator.playlistDetailsView.detailsData && coordinator.playlistDetailsView.detailsData.ratingKey && coordinator.playlistDetailsView.detailsData.ratingKey.toString() === key) {
                        var playlistUnchanged = (coordinator.playlistDetailsView.rawJson === responseText);
                        coordinator.playlistDetailsView.rawJson = responseText;
                        if (playlistUnchanged) {
                            coordinator.playlistDetailsView.fetchTracks();
                        }
                    }
                }
            } catch (e) {
                console.warn("SSE details refresh parse error:", e);
            }
        });
    }

    function handleRealtimeUpdate(reason) {
        if (!hostWindow) {
            return;
        }
        var hw = hostWindow;
        var ctrl = hw.controller;
        if (!ctrl || (hw.playerView && hw.playerView.visible)) {
            return;
        }
        if (hw.currentTab === AppTabs.Home) {
            if (reason === "timeline") {
                ctrl.refreshHomeContent();
            } else {
                ctrl.refreshContinueWatchingOnly();
            }
        } else if (hw.currentTab === AppTabs.Library && ctrl.currentLibraryId !== "") {
            if (!isPrimaryServer(ctrl.currentServerUrl)) {
                return;
            }
            var libEp = PlexDetailsHelper.resolveLibraryEndpoint(ctrl, hw.appSettings);
            if (!libEp) {
                return;
            }
            ctrl.libraryDeckModel.fetchEndpoint(libEp.url, libEp.token, "/library/sections/" + ctrl.currentLibraryId + "/onDeck");
            if (reason === "timeline") {
                var itemType = ctrl.currentLibraryType === "show" ? "2" : "1";
                ctrl.libraryRecentModel.fetchEndpoint(libEp.url, libEp.token, "/library/sections/" + ctrl.currentLibraryId + "/all?type=" + itemType + "&sort=addedAt:desc");
                if (ctrl.currentLibraryType === "movie") {
                    ctrl.libraryCollectionsModel.fetchEndpoint(libEp.url, libEp.token, "/library/sections/" + ctrl.currentLibraryId + "/collections");
                }
            }
            if (coordinator.libraryView && coordinator.libraryView.libraryTab === 2 && coordinator.libraryView.browserView && coordinator.libraryView.browserView.editingCollectionId === "") {
                if (reason === "timeline" || (reason === "playing" && (coordinator.libraryView.browserView.inProgressFilterActive || coordinator.libraryView.browserView.unwatchedFilterActive))) {
                    coordinator.libraryView.browserView.applyFilters();
                }
            }
        } else if (hw.currentTab === AppTabs.Collection && hw.currentCollectionId !== "") {
            var colEp = hw.resolveNavigationEndpoint(hw.currentCollectionServerUrl, hw.currentCollectionServerToken);
            if (!colEp || !isPrimaryServer(colEp.url)) {
                return;
            }
            ctrl.collectionMoviesModel.fetchEndpoint(colEp.url, colEp.token, "/library/collections/" + hw.currentCollectionId + "/children");
        } else if (hw.currentTab === AppTabs.MovieDetails) {
            if (coordinator.movieDetailsView && coordinator.movieDetailsView.detailsData && coordinator.movieDetailsView.detailsData.ratingKey && !coordinator.movieDetailsView.isMutating && !(coordinator.matchMovieDialog && coordinator.matchMovieDialog.opened) && coordinator.movieDetailsView.unmatchError === "") {
                startSseDetailsRefresh(AppTabs.MovieDetails, coordinator.movieDetailsView.detailsData.ratingKey);
            }
        } else if (hw.currentTab === AppTabs.SeriesDetails) {
            if (coordinator.seriesDetailsView && coordinator.seriesDetailsView.detailsData && coordinator.seriesDetailsView.detailsData.ratingKey) {
                startSseDetailsRefresh(AppTabs.SeriesDetails, coordinator.seriesDetailsView.detailsData.ratingKey);
            }
        } else if (hw.currentTab === AppTabs.SeasonDetails) {
            if (coordinator.seasonDetailsView && coordinator.seasonDetailsView.detailsData && coordinator.seasonDetailsView.detailsData.ratingKey) {
                startSseDetailsRefresh(AppTabs.SeasonDetails, coordinator.seasonDetailsView.detailsData.ratingKey);
            }
        } else if (hw.currentTab === AppTabs.Music) {
            if (isPrimaryServer(ctrl.currentServerUrl) && coordinator.musicBrowserView && typeof coordinator.musicBrowserView.refreshRealtime === "function") {
                coordinator.musicBrowserView.refreshRealtime(reason);
            }
        } else if (hw.currentTab === AppTabs.PlaylistDetails) {
            if (reason === "timeline" && coordinator.playlistDetailsView && coordinator.playlistDetailsView.detailsData && coordinator.playlistDetailsView.detailsData.ratingKey && !coordinator.playlistDetailsView.isPlayingAudio) {
                startSseDetailsRefresh(AppTabs.PlaylistDetails, coordinator.playlistDetailsView.detailsData.ratingKey);
            }
        }
    }
}
