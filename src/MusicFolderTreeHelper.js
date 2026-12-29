.pragma library
.import "PlexUrlHelper.js" as PlexUrlHelper

function extractMetadataItems(container) {
    if (!container || !container.MediaContainer) return null;
    return container.MediaContainer.Metadata || container.MediaContainer.MetadataItem || null;
}

function extractFolderItems(json) {
    if (!json || !json.MediaContainer) return [];
    if (json.MediaContainer.Metadata) return json.MediaContainer.Metadata;
    if (json.MediaContainer.Directory) return json.MediaContainer.Directory;
    return [];
}

function extractTrackFilePath(trackObj) {
    if (!trackObj) return "";
    var firstMedia = (trackObj.Media && trackObj.Media.length > 0) ? trackObj.Media[0] : null;
    var firstPart = (firstMedia && firstMedia.Part && firstMedia.Part.length > 0) ? firstMedia.Part[0] : null;
    return firstPart ? (firstPart.file || "") : "";
}

function findMatchingRootIndex(parts, rootFolders) {
    for (var i = 0; i < parts.length; i++) {
        for (var j = 0; j < rootFolders.length; j++) {
            if (rootFolders[j].title === parts[i]) {
                return i;
            }
        }
    }
    return -1;
}

function extractItemKey(item) {
    if (!item) return "";
    if (item.ratingKey) return String(item.ratingKey);
    if (item.id) return String(item.id);
    if (item.key) return String(item.key);
    return "";
}

function matchTrackInLevel(items, ratingKey, filePath, part) {
    for (var m = 0; m < items.length; m++) {
        var item = items[m];
        if (item.type !== "track") continue;
        var mfile = extractTrackFilePath(item);
        if (item.ratingKey === ratingKey || item.id == ratingKey || (filePath !== "" && mfile === filePath) ||
            item.title === part || item.title + ".flac" === part || item.title + ".mp3" === part) {
            return extractItemKey(item);
        }
    }
    return "";
}

function matchFolderInLevel(items, part) {
    for (var n = 0; n < items.length; n++) {
        var item = items[n];
        if (item.type !== undefined && item.type !== "folder" && item.type !== "artist" && item.type !== "album") continue;
        if (item.title !== part) continue;
        var pId = item.ratingKey ? String(item.ratingKey) : (item.id ? String(item.id) : "");
        if (!pId) {
            var fKey = item.key || "";
            var pMatch = fKey.match(/parent=(\d+)/);
            pId = pMatch ? pMatch[1] : fKey;
        }
        return pId;
    }
    return "";
}

function parseFolderChildItem(item, depth, parentModelId, serverUrl, token, parseTrackMetaFn) {
    var isDir = (item.type === undefined || item.type === "folder" || item.type === "artist" || item.type === "album");
    var itemKey = extractItemKey(item);
    var pId = "";
    if (isDir && itemKey) {
        var pMatch = itemKey.match(/parent=(\d+)/);
        pId = pMatch ? pMatch[1] : itemKey;
    }

    var trackUrl = "";
    if (item.type === "track" && item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
        var partKey = item.Media[0].Part[0].key || item.Media[0].Part[0].file;
        trackUrl = PlexUrlHelper.appendPlexToken(serverUrl + partKey, token);
    }

    var parsedAlbum = "";
    var parsedArtist = "";
    var parsedTitle = "";
    if (item.type === "track" && parseTrackMetaFn) {
        var trackMeta = parseTrackMetaFn(item);
        parsedTitle = trackMeta.title;
        parsedAlbum = trackMeta.album;
        parsedArtist = trackMeta.artist;
    } else {
        parsedAlbum = item.parentTitle || "";
        parsedArtist = item.grandparentTitle || item.originalTitle || "";
        parsedTitle = item.title || "";
    }

    return {
        "nodeId": (isDir && pId) ? pId : itemKey,
        "title": parsedTitle,
        "album": parsedAlbum,
        "artist": parsedArtist,
        "type": item.type || "folder",
        "isFolder": isDir,
        "parentId": pId,
        "depth": depth,
        "expanded": false,
        "mediaUrl": trackUrl,
        "duration": item.duration || 0,
        "parentTreeId": parentModelId || "",
        "ratingKey": (isDir && pId) ? pId : (itemKey || "")
    };
}
