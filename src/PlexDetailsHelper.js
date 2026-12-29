.pragma library
.import "PlexUrlHelper.js" as PlexUrlHelper

function resolveDetailsEndpoint(rootApp) {
    if (!rootApp) return null;
    var dm = (rootApp.controller && rootApp.controller.apiClient) ? rootApp.controller.apiClient : null;
    var cm = (rootApp.controller && rootApp.controller.connectionManager) ? rootApp.controller.connectionManager : null;
    var activeUrl = (cm && cm.activeUrl) ? cm.activeUrl : "";
    var primaryUrl = activeUrl !== "" ? activeUrl : (rootApp.serverUrl || "");
    var primaryToken = PlexUrlHelper.resolvePrimaryToken(cm, rootApp.appSettings || rootApp);
    return PlexUrlHelper.resolveServerEndpoint(
        dm ? dm.currentServerUrl : "",
        dm ? dm.currentServerToken : "",
        primaryUrl,
        primaryToken
    );
}

function buildDetailsResourceUrl(rootApp, path, extraQuery) {
    if (!rootApp || !path) return "";
    var ep = resolveDetailsEndpoint(rootApp);
    if (!ep) return "";
    var raw = path.toString().trim();
    if (raw === "") return "";
    var isAbsoluteHttp = /^https?:\/\//i.test(raw);
    var url = "";
    if (isAbsoluteHttp) {
        var pathOrigin = PlexUrlHelper.extractOrigin(raw);
        var epOrigin = PlexUrlHelper.extractOrigin(ep.url);
        url = (pathOrigin !== "" && pathOrigin === epOrigin)
            ? PlexUrlHelper.appendPlexToken(raw, ep.token)
            : raw;
    } else {
        url = PlexUrlHelper.appendPlexToken(ep.url + raw, ep.token);
    }
    if (extraQuery && extraQuery !== "") {
        url += (url.indexOf("?") !== -1 ? "&" : "?") + extraQuery;
    }
    return url;
}

function resolveLibraryEndpoint(appCtrl, appSettings) {
    if (!appCtrl) return null;
    var cm = appCtrl.connectionManager || null;
    var activeUrl = (cm && cm.activeUrl) ? cm.activeUrl : "";
    var primaryUrl = activeUrl !== "" ? activeUrl : (appSettings ? appSettings.serverUrl : "");
    var primaryToken = PlexUrlHelper.resolvePrimaryToken(cm, appSettings);
    return PlexUrlHelper.resolveServerEndpoint(
        appCtrl.currentServerUrl,
        appCtrl.currentServerToken,
        primaryUrl,
        primaryToken
    );
}

function rateItem(rootApp, ratingKey, ratingValue, label) {
    if (!ratingKey) return;
    var ep = resolveDetailsEndpoint(rootApp);
    if (!ep || !rootApp.controller || !rootApp.controller.connectionManager) return;
    var sessGen = (rootApp.controller && rootApp.controller.sessionGen !== undefined) ? rootApp.controller.sessionGen : -1;
    var url = ep.url + "/:/rate?key=" + encodeURIComponent(ratingKey) + "&identifier=com.plexapp.plugins.library&rating=" + encodeURIComponent(ratingValue);
    rootApp.controller.connectionManager.requestJson("PUT", url, ep.token, function(responseText, statusCode, errorString) {
        if (sessGen !== -1 && (!rootApp || !rootApp.controller || rootApp.controller.sessionGen !== sessGen)) return;
        if ((statusCode !== undefined && statusCode !== 200) || (errorString && errorString !== "")) {
            var detail = (errorString && errorString !== "")
                ? errorString
                : (statusCode > 0 ? ("HTTP " + statusCode) : "Network error");
            var msg = "Failed to save rating: " + detail;
            console.error((label ? (label + " ") : "") + msg);
            if (rootApp && rootApp.controller && typeof rootApp.controller.mutationError === "function") {
                rootApp.controller.mutationError(msg);
            }
        }
    });
}

function populateTrackQueue(tracks, playlistQueue, serverUrl, serverToken, fallbackAlbum, fallbackArtist) {
    playlistQueue.playlistModel.clear();
    if (!Array.isArray(tracks)) return;
    for (var i = 0; i < tracks.length; i++) {
        var track = tracks[i];
        var trackUrl = "";
        if (track.Media && track.Media.length > 0 && track.Media[0].Part && track.Media[0].Part.length > 0) {
            var part = track.Media[0].Part[0];
            var partKey = part.key || part.file || "";
            if (partKey) trackUrl = PlexUrlHelper.appendPlexToken(serverUrl + partKey, serverToken);
        }
        var meta = playlistQueue.parseTrackMetadata(track, fallbackAlbum, fallbackArtist);
        playlistQueue.playlistModel.append({
            "title": meta.title,
            "album": meta.album,
            "artist": meta.artist,
            "mediaUrl": trackUrl,
            "duration": track.duration || 0,
            "isSelected": false,
            "ratingKey": track.ratingKey || track.key || ""
        });
    }
}

function fetchMetadataList(rootApp, path, label, onSuccess, isStale, onError) {
    var ep = resolveDetailsEndpoint(rootApp);
    var cm = (rootApp && rootApp.controller) ? rootApp.controller.connectionManager : null;
    if (!ep || !cm) {
        if (onError) onError("No server connection available");
        return;
    }
    var sessGen = (rootApp.controller && rootApp.controller.sessionGen !== undefined) ? rootApp.controller.sessionGen : -1;
    function reportError(detail) {
        var msg = "Failed to load " + (label || "details") + ": " + detail;
        console.warn(msg);
        if (rootApp && rootApp.controller && typeof rootApp.controller.mutationError === "function") {
            rootApp.controller.mutationError(msg);
        }
    }
    function handleResponse(responseText, statusCode, errorString) {
        if ((sessGen !== -1 && (!rootApp || !rootApp.controller || rootApp.controller.sessionGen !== sessGen)) || (isStale && isStale())) return;
        if ((statusCode !== undefined && statusCode !== 200) || (errorString && errorString !== "") || !responseText) {
            var detail = (errorString && errorString !== "")
                ? errorString
                : (statusCode > 0 ? ("HTTP " + statusCode) : "Network error");
            reportError(detail);
            if (onError) onError(detail);
            return;
        }
        try {
            var data = JSON.parse(responseText);
            var items = (data && data.MediaContainer && Array.isArray(data.MediaContainer.Metadata))
                ? data.MediaContainer.Metadata
                : [];
            onSuccess(items, ep);
        } catch (e) {
            var parseDetail = "Invalid response (" + e + ")";
            reportError(parseDetail);
            if (onError) onError(parseDetail);
        }
    }
    if (typeof cm.requestJson === "function") {
        cm.requestJson("GET", ep.url + path, ep.token, handleResponse);
    } else {
        cm.fetchJson(ep.url + path, ep.token, handleResponse);
    }
}

function pickNextEpisode(episodes) {
    if (!episodes || episodes.length === 0) return null;
    for (var i = 0; i < episodes.length; i++) {
        if (!episodes[i].viewCount || episodes[i].viewCount === 0 || episodes[i].viewOffset > 0) {
            return episodes[i];
        }
    }
    return episodes[0];
}

function parseDetailsItem(rawJson) {
    if (!rawJson || rawJson === "{}" || rawJson === "undefined") return null;
    try {
        var parsed = JSON.parse(rawJson);
        if (parsed && parsed.MediaContainer && Array.isArray(parsed.MediaContainer.Metadata) && parsed.MediaContainer.Metadata.length > 0) {
            return parsed.MediaContainer.Metadata[0];
        }
    } catch (e) {
        console.warn("PlexDetailsHelper parseDetailsItem error:", e);
        return null;
    }
    return null;
}

function formatTime(seconds) {
    if (isNaN(seconds) || seconds < 0) return "00:00";
    var m = Math.floor(seconds / 60);
    var s = Math.floor(seconds % 60);
    var h = Math.floor(m / 60);
    m = m % 60;
    var mStr = (m < 10 ? "0" : "") + m;
    var sStr = (s < 10 ? "0" : "") + s;
    if (h > 0) return h + ":" + mStr + ":" + sStr;
    return mStr + ":" + sStr;
}

function isUnmatchedGuid(guid) {
    return typeof guid === "string" && (
        guid.indexOf("local://") === 0 ||
        guid.indexOf("tv.plex.agents.none://") === 0 ||
        guid.indexOf("com.plexapp.agents.none://") === 0
    );
}

function popHistoryOrBack(view) {
    if (!view) return;
    if (view.historyStack && view.historyStack.length > 0) {
        var newStack = view.historyStack.slice();
        var prevJson = newStack.pop();
        view.historyStack = newStack;
        view.rawJson = prevJson;
    } else {
        view.backRequested();
    }
}

function fetchTrackList(rootApp, path, label, playlistQueue, isStale, onTracksLoaded, fallbackAlbum, fallbackArtist) {
    fetchMetadataList(
        rootApp,
        path,
        label,
        function(items, ep) {
            if (onTracksLoaded) onTracksLoaded(items);
            if (items.length > 0) {
                populateTrackQueue(items, playlistQueue, ep.url, ep.token, fallbackAlbum, fallbackArtist);
            } else {
                playlistQueue.playlistModel.clear();
            }
        },
        isStale,
        function() {
            playlistQueue.playlistModel.clear();
            if (onTracksLoaded) onTracksLoaded([]);
        }
    );
}
