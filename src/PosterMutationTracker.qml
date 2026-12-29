import QtQuick
import "AppTabs.js" as AppTabs
import "PlexUrlHelper.js" as PlexUrlHelper
import "PlexDetailsHelper.js" as PlexDetailsHelper

Item {
    id: trackerRoot
    property var hostWindow: null
    property var sseCoordinator: null
    property var movieDetailsView: null
    property var appController: null
    property var appSettings: null
    property int currentTab: AppTabs.Home
    property int libraryTab: 0

    property var pendingPosterMutations: ({})
    property var pendingAwaitingRefresh: ({})
    property var _pendingMatchPreThumbs: ({})
    property int pendingPosterMutationVersion: 0
    property bool _libRecentLoaded: false
    property bool _libDeckLoaded: false

    signal openMatchDialogRequested(string serverUrl, string token, string ratingKey, string title, string year, string initialThumb)
    signal pollResolved(string serverUrl, string ratingKey, string responseText)

    function normalizeUrl(url) {
        return PlexUrlHelper.normalizeUrl(url);
    }

    function isLoadedDetailsItem(serverUrl, ratingKey) {
        if (!trackerRoot.hostWindow || !trackerRoot.movieDetailsView) return false;
        return trackerRoot.normalizeUrl(trackerRoot.hostWindow.resolveDetailsServerUrl()) === trackerRoot.normalizeUrl(serverUrl) &&
            trackerRoot.movieDetailsView.detailsData &&
            trackerRoot.movieDetailsView.detailsData.ratingKey &&
            trackerRoot.movieDetailsView.detailsData.ratingKey.toString() === ratingKey;
    }

    function isCurrentDetailsItem(serverUrl, ratingKey) {
        return trackerRoot.currentTab === AppTabs.MovieDetails && trackerRoot.isLoadedDetailsItem(serverUrl, ratingKey);
    }

    function recordMatchPreThumb(serverUrl, ratingKey, preThumb) {
        trackerRoot._pendingMatchPreThumbs[trackerRoot.mutationKey(serverUrl, ratingKey)] = preThumb;
    }

    function consumeMatchPreThumb(serverUrl, ratingKey) {
        var key = trackerRoot.mutationKey(serverUrl, ratingKey);
        var preThumb = trackerRoot._pendingMatchPreThumbs.hasOwnProperty(key)
            ? trackerRoot._pendingMatchPreThumbs[key]
            : "";
        delete trackerRoot._pendingMatchPreThumbs[key];
        return preThumb;
    }

    function handleMetadataMutation(serverUrl, token, ratingKey, success, errorMessage, mode, preThumb) {
        var hw = trackerRoot.hostWindow;
        var mdv = trackerRoot.movieDetailsView;
        var isLoadedItem = trackerRoot.isLoadedDetailsItem(serverUrl, ratingKey);
        var isCurrentItem = trackerRoot.currentTab === AppTabs.MovieDetails && isLoadedItem;
        if (!success) {
            trackerRoot.setMutationPending(serverUrl, ratingKey, "");
            var errMsg = "Failed to " + mode + ": " + errorMessage;
            if (isLoadedItem && mdv) {
                if (mode === "match") mdv.isMatching = false;
                else mdv.isUnmatching = false;
            }
            if (isCurrentItem && mdv) {
                console.warn("[PosterMutation]", errMsg);
                mdv.unmatchError = errMsg;
            } else if (hw) {
                hw.showActionErrorToast(errMsg);
            }
            return;
        }
        trackerRoot.markMutationAwaitingRefresh(serverUrl, ratingKey);
        if (trackerRoot.sseCoordinator) trackerRoot.sseCoordinator.clearSupersededSseRefresh();
        if (isCurrentItem) {
            if (trackerRoot.sseCoordinator) trackerRoot.sseCoordinator.clearPendingSseDetailsRefresh();
            if (trackerRoot.appController && trackerRoot.appController.apiClient) {
                trackerRoot.appController.apiClient.fetchItemDetails(serverUrl, token, ratingKey);
            }
        } else if (isLoadedItem && mdv) {
            if (mode === "match") mdv.isMatching = false;
            else mdv.isUnmatching = false;
        }
        trackerRoot.startThumbPolling(serverUrl, token, ratingKey, mode, preThumb || "");
        if (hw) hw.refreshAllViewsAfterMutation();
    }

    function handleWatchedMutation(serverUrl, token, ratingKey, watched, success, errorMessage) {
        var hw = trackerRoot.hostWindow;
        var mdv = trackerRoot.movieDetailsView;
        var isLoadedItem = trackerRoot.isLoadedDetailsItem(serverUrl, ratingKey);
        var isCurrentItem = trackerRoot.currentTab === AppTabs.MovieDetails && isLoadedItem;
        if (!success) {
            trackerRoot.setMutationPending(serverUrl, ratingKey, "");
            var errMsg = "Failed to mark " + (watched ? "watched" : "unwatched") + ": " + errorMessage;
            if (isLoadedItem && mdv) {
                mdv.isUpdatingWatched = false;
            }
            if (isCurrentItem && mdv) {
                console.warn("[PosterMutation]", errMsg);
                mdv.unmatchError = errMsg;
            } else if (hw) {
                hw.showActionErrorToast(errMsg);
            }
            return;
        }
        trackerRoot.markMutationAwaitingRefresh(serverUrl, ratingKey);
        if (trackerRoot.sseCoordinator) trackerRoot.sseCoordinator.clearSupersededSseRefresh();
        if (isCurrentItem) {
            if (trackerRoot.sseCoordinator) trackerRoot.sseCoordinator.clearPendingSseDetailsRefresh();
            if (trackerRoot.appController && trackerRoot.appController.apiClient) {
                trackerRoot.appController.apiClient.fetchItemDetails(serverUrl, token, ratingKey);
            }
        } else if (isLoadedItem && mdv) {
            mdv.isUpdatingWatched = false;
        }
        if (hw) hw.refreshAllViewsAfterMutation();
    }

    function isUnmatchedGuid(guid) {
        return PlexDetailsHelper.isUnmatchedGuid(guid);
    }

    function resolveActionEndpoint(itemServerUrl, itemServerToken) {
        var primaryUrl = "";
        var cm = trackerRoot.appController ? trackerRoot.appController.connectionManager : null;
        var primaryToken = PlexUrlHelper.resolvePrimaryToken(cm, trackerRoot.appSettings);
        if (cm && cm.activeUrl !== "") {
            primaryUrl = cm.activeUrl;
        } else if (trackerRoot.appSettings) {
            primaryUrl = trackerRoot.appSettings.serverUrl;
        }
        var trimmedItemUrl = (itemServerUrl || "").toString().trim();
        var hasExplicitUrl = trimmedItemUrl !== "";
        var overrideUrl = hasExplicitUrl ? trimmedItemUrl : (trackerRoot.appController ? trackerRoot.appController.currentServerUrl : "");
        var overrideToken = (itemServerToken && itemServerToken !== "")
            ? itemServerToken
            : (hasExplicitUrl ? "" : (trackerRoot.appController ? trackerRoot.appController.currentServerToken : ""));
        return PlexUrlHelper.resolveServerEndpoint(overrideUrl, overrideToken, primaryUrl, primaryToken);
    }

    function resolveActionServerUrl(itemServerUrl) {
        if (itemServerUrl && itemServerUrl !== "") return itemServerUrl;
        if (trackerRoot.appController) {
            if (trackerRoot.appController.currentServerUrl !== "") return trackerRoot.appController.currentServerUrl;
            if (trackerRoot.appController.connectionManager && trackerRoot.appController.connectionManager.activeUrl !== "") return trackerRoot.appController.connectionManager.activeUrl;
        }
        return trackerRoot.appSettings ? trackerRoot.appSettings.serverUrl : "";
    }

    function mutationKey(serverUrl, ratingKey) {
        return trackerRoot.normalizeUrl(trackerRoot.resolveActionServerUrl(serverUrl)) + "|" + (ratingKey || "").toString();
    }

    function extractRelativeThumbPath(thumbUrl) {
        if (!thumbUrl || thumbUrl === "") return "";
        var s = thumbUrl.toString();
        var libIdx = s.indexOf("/library/");
        if (libIdx === -1) return "";
        var rel = s.substring(libIdx);
        var qIdx = rel.indexOf("?");
        return qIdx === -1 ? rel : rel.substring(0, qIdx);
    }

    function setMutationPending(serverUrl, ratingKey, kind) {
        if (!ratingKey) return;
        var key = trackerRoot.mutationKey(serverUrl, ratingKey);
        delete trackerRoot.pendingAwaitingRefresh[key];
        if (kind && kind !== "") {
            trackerRoot.pendingPosterMutations[key] = kind;
        } else {
            delete trackerRoot.pendingPosterMutations[key];
        }
        trackerRoot.pendingPosterMutationVersion++;
    }

    function markMutationAwaitingRefresh(serverUrl, ratingKey) {
        if (!ratingKey) return;
        var key = trackerRoot.mutationKey(serverUrl, ratingKey);
        if (!trackerRoot.pendingPosterMutations.hasOwnProperty(key)) return;
        trackerRoot.pendingAwaitingRefresh[key] = Date.now() + 1500;
        trackerRoot._libRecentLoaded = false;
        trackerRoot._libDeckLoaded = false;
        if (!pendingRefreshFallbackTimer.running) {
            pendingRefreshFallbackTimer.start();
        }
    }

    function clearExpiredAwaitingRefreshMutations() {
        var now = Date.now();
        var keys = Object.keys(trackerRoot.pendingAwaitingRefresh);
        var clearedAny = false;
        var remaining = 0;
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i];
            if (trackerRoot.pendingAwaitingRefresh[k] <= now) {
                delete trackerRoot.pendingAwaitingRefresh[k];
                delete trackerRoot.pendingPosterMutations[k];
                clearedAny = true;
            } else {
                remaining++;
            }
        }
        if (remaining === 0) {
            pendingRefreshFallbackTimer.stop();
            trackerRoot._libRecentLoaded = false;
            trackerRoot._libDeckLoaded = false;
        }
        if (clearedAny) {
            trackerRoot.pendingPosterMutationVersion++;
        }
    }

    function clearAwaitingRefreshForKey(serverUrl, ratingKey) {
        if (!ratingKey) return;
        var key = trackerRoot.mutationKey(serverUrl, ratingKey);
        if (!trackerRoot.pendingAwaitingRefresh.hasOwnProperty(key)) return;
        delete trackerRoot.pendingAwaitingRefresh[key];
        delete trackerRoot.pendingPosterMutations[key];
        if (Object.keys(trackerRoot.pendingAwaitingRefresh).length === 0) {
            pendingRefreshFallbackTimer.stop();
            trackerRoot._libRecentLoaded = false;
            trackerRoot._libDeckLoaded = false;
        }
        trackerRoot.pendingPosterMutationVersion++;
    }

    function clearAwaitingRefreshMutations() {
        var keys = Object.keys(trackerRoot.pendingAwaitingRefresh);
        if (keys.length === 0) return;
        for (var i = 0; i < keys.length; i++) {
            delete trackerRoot.pendingPosterMutations[keys[i]];
        }
        trackerRoot.pendingAwaitingRefresh = ({});
        trackerRoot._libRecentLoaded = false;
        trackerRoot._libDeckLoaded = false;
        pendingRefreshFallbackTimer.stop();
        trackerRoot.pendingPosterMutationVersion++;
    }

    function resetSession() {
        unmatchThumbPollTimer.stopPolling();
        pendingRefreshFallbackTimer.stop();
        trackerRoot.pendingPosterMutations = ({});
        trackerRoot.pendingAwaitingRefresh = ({});
        trackerRoot._pendingMatchPreThumbs = ({});
        trackerRoot._libRecentLoaded = false;
        trackerRoot._libDeckLoaded = false;
        trackerRoot.pendingPosterMutationVersion++;
    }

    function pendingMutationKind(serverUrl, ratingKey) {
        var _v = trackerRoot.pendingPosterMutationVersion;
        if (!ratingKey) return "";
        return trackerRoot.pendingPosterMutations[trackerRoot.mutationKey(serverUrl, ratingKey)] || "";
    }

    function isMutationPending(serverUrl, ratingKey) {
        return trackerRoot.pendingMutationKind(serverUrl, ratingKey) !== "";
    }

    function requestWatched(ratingKey, watched, itemServerUrl, itemServerToken) {
        if (!ratingKey || !trackerRoot.appController) return;
        var ep = trackerRoot.resolveActionEndpoint(itemServerUrl, itemServerToken);
        if (!ep) {
            console.warn("PosterMutationTracker: aborting watched mutation — missing token for server", itemServerUrl);
            return;
        }
        trackerRoot.setMutationPending(ep.url, ratingKey, "watched");
        trackerRoot.appController.apiClient.setWatchedState(ep.url, ep.token, ratingKey.toString(), watched);
    }

    function requestUnmatch(ratingKey, itemServerUrl, itemServerToken) {
        if (!ratingKey || !trackerRoot.appController) return;
        var ep = trackerRoot.resolveActionEndpoint(itemServerUrl, itemServerToken);
        if (!ep) {
            console.warn("PosterMutationTracker: aborting unmatch mutation — missing token for server", itemServerUrl);
            return;
        }
        trackerRoot.setMutationPending(ep.url, ratingKey, "unmatch");
        trackerRoot.appController.apiClient.unmatchItem(ep.url, ep.token, ratingKey.toString());
    }

    function requestMatch(ratingKey, title, year, itemServerUrl, itemServerToken, thumbUrl) {
        if (!ratingKey) return;
        var ep = trackerRoot.resolveActionEndpoint(itemServerUrl, itemServerToken);
        if (!ep) {
            console.warn("PosterMutationTracker: aborting match dialog — missing token for server", itemServerUrl);
            return;
        }
        trackerRoot.openMatchDialogRequested(
            ep.url,
            ep.token,
            ratingKey.toString(),
            title || "",
            year || "",
            trackerRoot.extractRelativeThumbPath(thumbUrl)
        );
    }

    function startThumbPolling(serverUrl, token, ratingKey, mode, prevThumb) {
        unmatchThumbPollTimer.startPolling(serverUrl, token, ratingKey, mode, prevThumb);
    }

    function observeDetailsMetadata(serverUrl, meta) {
        return unmatchThumbPollTimer.observeDetailsMetadata(serverUrl, meta);
    }

    Timer {
        id: pendingRefreshFallbackTimer
        interval: 250
        repeat: true
        onTriggered: trackerRoot.clearExpiredAwaitingRefreshMutations()
    }

    Timer {
        id: unmatchThumbPollTimer
        objectName: "unmatchThumbPollTimer"
        property var activePolls: ({})
        property string _latestKey: ""
        property string pendingRatingKey: ""
        property string baselineThumb: ""
        property int maxAttempts: 20
        property int pollIntervalMs: 1500
        property int pollGeneration: 0
        interval: pollIntervalMs
        repeat: true

        function _syncLegacySummary() {
            var latest = _latestKey !== "" ? activePolls[_latestKey] : null;
            if (!latest) {
                var remaining = Object.keys(activePolls);
                _latestKey = remaining.length > 0 ? remaining[remaining.length - 1] : "";
                latest = _latestKey !== "" ? activePolls[_latestKey] : null;
            }
            pendingRatingKey = latest ? latest.ratingKey : "";
            baselineThumb = latest ? latest.baselineThumb : "";
        }

        function hasRichMetadata(meta) {
            if (!meta) return false;
            return Boolean(
                (meta.summary && meta.summary !== "") ||
                (Array.isArray(meta.Genre) && meta.Genre.length > 0) ||
                (Array.isArray(meta.Role) && meta.Role.length > 0)
            );
        }

        function observeMetadataForEntry(entry, meta) {
            if (!entry || !meta) return false;
            var hasThumb = Boolean(meta.thumb && meta.thumb !== "");
            if (entry.mode === "match") {
                if (trackerRoot.isUnmatchedGuid(meta.guid)) return false;
                if (!hasThumb) {
                    entry.sawPostMatchBaseline = true;
                    return false;
                }
                if (hasRichMetadata(meta)) return true;
                if (!entry.sawPostMatchBaseline) {
                    entry.sawPostMatchBaseline = true;
                    if (entry.baselineThumb === "") return true;
                    // Plex synchronously bumps /thumb/<ts> on PUT /match before agents write the real poster/summary.
                    entry.baselineThumb = meta.thumb;
                    if (entry.key === _latestKey) {
                        baselineThumb = entry.baselineThumb;
                    }
                    return false;
                }
                return meta.thumb !== entry.baselineThumb;
            }
            return hasThumb;
        }

        function observeMetadata(meta) {
            var entry = _latestKey !== "" ? activePolls[_latestKey] : null;
            return observeMetadataForEntry(entry, meta);
        }

        function observeDetailsMetadata(serverUrl, meta) {
            if (!meta || !meta.ratingKey) return false;
            var key = trackerRoot.mutationKey(serverUrl, meta.ratingKey);
            var entry = activePolls[key];
            if (!entry) return false;
            if (observeMetadataForEntry(entry, meta)) {
                removePoll(key);
                return true;
            }
            return false;
        }

        function startPolling(serverUrl, token, ratingKey, mode, prevThumb) {
            if (!ratingKey) return;
            pollGeneration++;
            var normUrl = trackerRoot.normalizeUrl(serverUrl);
            var key = trackerRoot.mutationKey(normUrl, ratingKey);
            activePolls[key] = {
                key: key,
                serverUrl: normUrl,
                token: token,
                ratingKey: ratingKey.toString(),
                mode: mode || "unmatch",
                baselineThumb: prevThumb || "",
                sawPostMatchBaseline: false,
                attempts: 0,
                inFlight: false,
                gen: pollGeneration
            };
            _latestKey = key;
            _syncLegacySummary();
            if (!running) {
                start();
            }
        }

        function removePoll(key) {
            if (!key || !activePolls.hasOwnProperty(key)) return;
            delete activePolls[key];
            if (Object.keys(activePolls).length === 0) {
                stop();
            }
            _syncLegacySummary();
        }

        function stopPolling(serverUrl, ratingKey) {
            if (ratingKey !== undefined && ratingKey !== "") {
                removePoll(trackerRoot.mutationKey(serverUrl, ratingKey));
                return;
            }
            pollGeneration++;
            stop();
            activePolls = ({});
            _latestKey = "";
            _syncLegacySummary();
        }

        function pollEntry(entry) {
            if (!trackerRoot.appController || !trackerRoot.appController.connectionManager) return;
            var entryKey = entry.key;
            var entryGen = entry.gen;
            var sUrl = entry.serverUrl;
            var sTok = entry.token;
            var rk = entry.ratingKey;
            entry.inFlight = true;
            trackerRoot.appController.connectionManager.fetchJson(sUrl + "/library/metadata/" + encodeURIComponent(rk), sTok, function(responseText) {
                var current = unmatchThumbPollTimer.activePolls[entryKey];
                if (!current || current.gen !== entryGen) {
                    return;
                }
                current.inFlight = false;
                if (!responseText) {
                    return;
                }
                try {
                    var parsed = JSON.parse(responseText);
                    var meta = parsed.MediaContainer && parsed.MediaContainer.Metadata ? parsed.MediaContainer.Metadata[0] : null;
                    if (unmatchThumbPollTimer.observeMetadataForEntry(current, meta)) {
                        unmatchThumbPollTimer.removePoll(entryKey);
                        trackerRoot.pollResolved(sUrl, rk, responseText);
                    }
                } catch(e) {
                    console.warn("unmatchThumbPollTimer parse error:", e);
                }
            });
        }

        onTriggered: {
            var keys = Object.keys(activePolls);
            if (keys.length === 0) {
                stop();
                return;
            }
            for (var i = 0; i < keys.length; i++) {
                var entry = activePolls[keys[i]];
                if (!entry || entry.inFlight) continue;
                entry.attempts++;
                if (entry.attempts > maxAttempts) {
                    removePoll(entry.key);
                    continue;
                }
                pollEntry(entry);
            }
        }
    }

    Connections {
        target: trackerRoot.appController ? trackerRoot.appController.collectionMoviesModel : null
        function onEndpointLoaded(isLatest) {
            if (isLatest && trackerRoot.currentTab === AppTabs.Collection) trackerRoot.clearAwaitingRefreshMutations();
        }
    }
    Connections {
        target: trackerRoot.appController ? trackerRoot.appController.libraryAllModel : null
        function onEndpointLoaded(isLatest) {
            if (isLatest && trackerRoot.currentTab === AppTabs.Library && trackerRoot.libraryTab === 2) trackerRoot.clearAwaitingRefreshMutations();
        }
    }
    Connections {
        target: trackerRoot.appController ? trackerRoot.appController.libraryRecentModel : null
        function onEndpointLoaded(isLatest) {
            if (!isLatest || trackerRoot.currentTab !== AppTabs.Library || trackerRoot.libraryTab !== 0) return;
            trackerRoot._libRecentLoaded = true;
            if (trackerRoot._libDeckLoaded) trackerRoot.clearAwaitingRefreshMutations();
        }
    }
    Connections {
        target: trackerRoot.appController ? trackerRoot.appController.libraryDeckModel : null
        function onEndpointLoaded(isLatest) {
            if (!isLatest || trackerRoot.currentTab !== AppTabs.Library || trackerRoot.libraryTab !== 0) return;
            trackerRoot._libDeckLoaded = true;
            if (trackerRoot._libRecentLoaded) trackerRoot.clearAwaitingRefreshMutations();
        }
    }
    Connections {
        target: trackerRoot.appController ? trackerRoot.appController.libraryCollectionsModel : null
        function onEndpointLoaded(isLatest) {
            if (isLatest && trackerRoot.currentTab === AppTabs.Library && trackerRoot.libraryTab === 1) trackerRoot.clearAwaitingRefreshMutations();
        }
    }
    Connections {
        target: trackerRoot.appController
        function onIsSearchingChanged() {
            if (trackerRoot.currentTab === AppTabs.Search && trackerRoot.appController && !trackerRoot.appController.isSearching) {
                trackerRoot.clearAwaitingRefreshMutations();
            }
        }
    }
}
