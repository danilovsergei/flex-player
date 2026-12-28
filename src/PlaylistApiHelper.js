.pragma library
.import "PlexUrlHelper.js" as PlexUrlHelper
.import "PlaylistQueueHelper.js" as PlaylistQueueHelper

function buildTrackData(item, serverUrl, token) {
    var trackUrl = "";
    if (item && item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
        var partKey = item.Media[0].Part[0].key || item.Media[0].Part[0].file;
        if (partKey) trackUrl = PlexUrlHelper.appendPlexToken(serverUrl + partKey, token);
    }
    var meta = PlaylistQueueHelper.parseTrackMetadata(item);
    return {
        "title": meta.title,
        "album": meta.album,
        "artist": meta.artist,
        "mediaUrl": trackUrl,
        "duration": (item && item.duration) || 0,
        "isSelected": false,
        "ratingKey": (item && (item.ratingKey || item.key)) || ""
    };
}

function insertTrack(playlistModel, state, trackData) {
    if (state.currentIndex >= playlistModel.count) {
        playlistModel.append(trackData);
    } else {
        playlistModel.insert(state.currentIndex, trackData);
    }
    state.currentIndex++;
}

function formatRequestError(statusCode, errorString) {
    if (errorString && errorString !== "") return errorString;
    if (statusCode > 0) return "HTTP " + statusCode;
    return "Network error";
}

function fetchLatestAudioPlaylist(connMgr, ep, onResult, isStale, onError) {
    if (!connMgr || !ep) return;
    connMgr.requestJson("GET", ep.url + "/playlists?playlistType=audio&sort=updatedAt:desc&limit=1", ep.token, function(responseText, statusCode, errorString) {
        if (isStale && isStale()) return;
        if (statusCode === 200 && errorString === "" && responseText !== "") {
            try {
                var json = JSON.parse(responseText);
                var items = (json.MediaContainer && json.MediaContainer.Metadata) ? json.MediaContainer.Metadata : [];
                if (items.length > 0) {
                    onResult(items[0].ratingKey, items[0].title);
                } else {
                    onResult("", "");
                }
            } catch (e) {
                console.warn("fetchLatestPlaylist catch error:", e);
                if (onError) onError("Invalid response");
            }
        } else if (onError) {
            onError(formatRequestError(statusCode, errorString));
        }
    });
}

function fetchAudioPlaylists(connMgr, ep, plexPlaylistsModel, isStale, onError) {
    if (!connMgr || !ep || !plexPlaylistsModel) return;
    connMgr.requestJson("GET", ep.url + "/playlists", ep.token, function(responseText, statusCode, errorString) {
        if (isStale && isStale()) return;
        if (statusCode === 200 && errorString === "" && responseText !== "") {
            try {
                var json = JSON.parse(responseText);
                var items = (json.MediaContainer && json.MediaContainer.Metadata) ? json.MediaContainer.Metadata : [];
                plexPlaylistsModel.clear();
                for (var i = 0; i < items.length; i++) {
                    var item = items[i];
                    if (item.playlistType === "audio") {
                        plexPlaylistsModel.append({
                            "title": item.title,
                            "ratingKey": item.ratingKey,
                            "smart": item.smart || false,
                            "duration": item.duration || 0,
                            "leafCount": item.leafCount || 0
                        });
                    }
                }
            } catch (e) {
                console.error("Error parsing playlists", e);
                if (onError) onError("Invalid response");
            }
        } else if (onError) {
            onError(formatRequestError(statusCode, errorString));
        }
    });
}

function fetchPlexPlaylistTracks(connMgr, ep, playlistId, playlistModel, insertIndex, isStale, onError) {
    if (!connMgr || !ep || !playlistModel) return;
    var url = ep.url;
    var token = ep.token;
    var state = { currentIndex: insertIndex !== undefined ? insertIndex : playlistModel.count };
    var endpoint = "/playlists/" + encodeURIComponent(playlistId) + "/items";
    connMgr.requestJson("GET", url + endpoint, token, function(responseText, statusCode, errorString) {
        if (isStale && isStale()) return;
        if (statusCode === 200 && errorString === "" && responseText !== "") {
            try {
                var json = JSON.parse(responseText);
                var items = (json.MediaContainer && json.MediaContainer.Metadata) ? json.MediaContainer.Metadata : [];
                for (var i = 0; i < items.length; i++) {
                    var item = items[i];
                    if (item.type === "track") {
                        insertTrack(playlistModel, state, buildTrackData(item, url, token));
                    }
                }
            } catch (e) {
                console.error("Error parsing playlist items", e);
                if (onError) onError("Invalid response");
            }
        } else if (onError) {
            onError(formatRequestError(statusCode, errorString));
        }
    });
}

function walkFolderTracksDfs(connMgr, ep, libId, folderId, onTrack, onDone, isStale, onError) {
    if (!connMgr || !ep) return;
    var url = ep.url;
    var token = ep.token;
    var pendingFolders = [folderId];
    var visited = Object.create(null);
    var reportedError = false;

    function reportOnce(detail) {
        if (reportedError) return;
        reportedError = true;
        if (onError) onError(detail);
    }

    function processNext() {
        if (isStale && isStale()) return;
        var pId = null;
        while (pendingFolders.length > 0) {
            var candidate = pendingFolders.shift();
            if (!visited[candidate]) {
                visited[candidate] = true;
                pId = candidate;
                break;
            }
        }
        if (pId === null) {
            if (onDone) onDone(reportedError);
            return;
        }
        var endpoint = "/library/sections/" + encodeURIComponent(libId) + "/folder";
        if (pId !== "") endpoint += "?parent=" + encodeURIComponent(pId);
        connMgr.requestJson("GET", url + endpoint, token, function(responseText, statusCode, errorString) {
            if (isStale && isStale()) return;
            if (statusCode === 200 && errorString === "" && responseText !== "") {
                var json = null;
                try {
                    json = JSON.parse(responseText);
                } catch (e) {
                    console.error("Error parsing folder items", e);
                    reportOnce("Invalid response");
                    processNext();
                    return;
                }
                var items = [];
                if (json.MediaContainer && json.MediaContainer.Metadata) items = json.MediaContainer.Metadata;
                else if (json.MediaContainer && json.MediaContainer.Directory) items = json.MediaContainer.Directory;

                var childFolders = [];
                for (var i = 0; i < items.length; i++) {
                    var item = items[i];
                    var isDir = (item.type === undefined || item.type === "folder" || item.type === "artist" || item.type === "album");
                    if (isDir) {
                        var itemKey = item.ratingKey || item.key || "";
                        var childPId = "";
                        if (itemKey) {
                            var pMatch = itemKey.match(/parent=(\d+)/);
                            childPId = pMatch ? pMatch[1] : itemKey;
                        }
                        if (childPId !== "") childFolders.push(childPId);
                    } else if (item.type === "track") {
                        onTrack(item);
                    }
                }
                if (childFolders.length > 0) {
                    pendingFolders = childFolders.concat(pendingFolders);
                }
            } else {
                reportOnce(formatRequestError(statusCode, errorString));
            }
            processNext();
        });
    }

    processNext();
}

function crawlFolderTracksDfs(connMgr, ep, libId, folderId, playlistModel, insertIndex, isStale, onError) {
    if (!connMgr || !ep || !playlistModel) return;
    var url = ep.url;
    var token = ep.token;
    var state = { currentIndex: insertIndex !== undefined ? insertIndex : playlistModel.count };
    walkFolderTracksDfs(connMgr, ep, libId, folderId, function(item) {
        insertTrack(playlistModel, state, buildTrackData(item, url, token));
    }, null, isStale, onError);
}

function collectFolderTrackKeysDfs(connMgr, ep, libId, folderId, onDone, isStale, onError) {
    if (!connMgr || !ep) return;
    var keys = [];
    walkFolderTracksDfs(connMgr, ep, libId, folderId, function(item) {
        var rk = item && (item.ratingKey || item.key);
        if (rk !== undefined && rk !== null && String(rk) !== "") {
            keys.push(String(rk));
        }
    }, function(hadError) {
        if (onDone) onDone(keys, hadError);
    }, isStale, onError);
}

function parseTrackDetailsResponse(responseText, statusCode, errorString) {
    if (statusCode !== 200 || errorString !== "" || responseText === "") {
        var errMsg = statusCode > 0
            ? ("Failed to fetch details (HTTP " + statusCode + ").")
            : ("Failed to fetch details: " + errorString);
        return { trackPath: errMsg, trackSize: "Error", trackBitrate: "Error" };
    }
    try {
        var json = JSON.parse(responseText);
        if (json.MediaContainer && json.MediaContainer.Metadata && json.MediaContainer.Metadata.length > 0) {
            var meta = json.MediaContainer.Metadata[0];
            var physicalPath = "Unknown";
            var sizeBytes = 0;
            var bitrate = 0;
            if (meta.Media && meta.Media.length > 0) {
                bitrate = meta.Media[0].bitrate || 0;
                if (meta.Media[0].Part && meta.Media[0].Part.length > 0) {
                    var part = meta.Media[0].Part[0];
                    physicalPath = part.file || "Unknown";
                    sizeBytes = part.size || 0;
                }
            }
            return {
                trackPath: physicalPath,
                trackSize: sizeBytes > 0 ? (sizeBytes / (1024 * 1024)).toFixed(2) + " MB" : "Unknown",
                trackBitrate: bitrate > 0 ? bitrate + " kbps" : "Unknown"
            };
        }
        return { trackPath: "Failed to parse details.", trackSize: "Failed", trackBitrate: "Failed" };
    } catch (e) {
        return { trackPath: "Failed to parse details response.", trackSize: "Error", trackBitrate: "Error" };
    }
}

function fetchTrackDetails(connMgr, ep, rk, onResult) {
    if (!rk) {
        onResult({ trackPath: "No rating key available.", trackSize: "Unknown", trackBitrate: "Unknown" });
        return;
    }
    if (!connMgr || !ep) {
        onResult({ trackPath: "Failed to fetch details: no server endpoint available.", trackSize: "Error", trackBitrate: "Error" });
        return;
    }
    var endpoint = rk.indexOf("/library/metadata/") === 0 ? rk : ("/library/metadata/" + encodeURIComponent(rk));
    connMgr.requestJson("GET", ep.url + endpoint, ep.token, function(responseText, statusCode, errorString) {
        onResult(parseTrackDetailsResponse(responseText, statusCode, errorString));
    });
}
