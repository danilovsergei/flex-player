.pragma library
.import "PlexUrlHelper.js" as PlexUrlHelper

function resolveDetailsEndpoint(rootApp) {
    if (!rootApp) return null;
    var dm = (rootApp.controller && rootApp.controller.detailsModel) ? rootApp.controller.detailsModel : null;
    return PlexUrlHelper.resolveServerEndpoint(
        dm ? dm.currentServerUrl : "",
        dm ? dm.currentServerToken : "",
        rootApp.serverUrl,
        rootApp.token
    );
}

function fetchMetadataList(rootApp, path, label, onSuccess) {
    var ep = resolveDetailsEndpoint(rootApp);
    if (!ep || !rootApp.controller || !rootApp.controller.connectionManager) return;
    rootApp.controller.connectionManager.fetchJson(ep.url + path, ep.token, function(responseText) {
        if (!responseText) return;
        try {
            var data = JSON.parse(responseText);
            if (data && data.MediaContainer && Array.isArray(data.MediaContainer.Metadata)) {
                onSuccess(data.MediaContainer.Metadata);
            }
        } catch (e) {
            console.warn(label + " JSON parse error:", e);
        }
    });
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
