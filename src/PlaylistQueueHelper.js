.pragma library

function parseTrackMetadata(item, fallbackAlbum, fallbackArtist) {
    var title = (item && item.title !== undefined && item.title !== null) ? String(item.title).trim() : "";
    var album = (item && item.parentTitle !== undefined && item.parentTitle !== null) ? String(item.parentTitle).trim() : "";
    var artist = (item && item.grandparentTitle !== undefined && item.grandparentTitle !== null) ? String(item.grandparentTitle).trim() : "";
    if (!artist && item && item.originalTitle !== undefined && item.originalTitle !== null) artist = String(item.originalTitle).trim();

    if (!album && fallbackAlbum !== undefined && fallbackAlbum !== null) album = String(fallbackAlbum).trim();
    if (!artist && fallbackArtist !== undefined && fallbackArtist !== null) artist = String(fallbackArtist).trim();

    if (!title || !album || !artist) {
        var filePath = "";
        if (item && item.Media && item.Media.length > 0 && item.Media[0].Part && item.Media[0].Part.length > 0) {
            filePath = String(item.Media[0].Part[0].file || "").trim();
        }
        if (filePath !== "") {
            var parts = filePath.split(/[\\/]/).filter(function(p) { return p !== ""; });
            if (!title && parts.length > 0) {
                var fileName = parts[parts.length - 1];
                var lastDot = fileName.lastIndexOf(".");
                title = (lastDot > 0) ? fileName.slice(0, lastDot) : fileName;
            }
            if (parts.length >= 3) {
                if (!album) {
                    album = parts[parts.length - 2].replace(/^\d{4}\s*-\s*/, "").replace(/^\d{4}\s+/, "").replace(/!$/, "").trim();
                }
                if (!artist) {
                    var aStr = parts[parts.length - 3].trim();
                    if (aStr === aStr.toUpperCase() && aStr.length > 1) {
                        aStr = aStr.charAt(0) + aStr.slice(1).toLowerCase();
                    }
                    artist = aStr;
                }
            }
        }
    }
    return { "title": title, "album": album, "artist": artist };
}

function computeColumnLayout(maxT, maxA, maxAr, colTimeWidth, colTitleWidth, colAlbumWidth, colArtistWidth, userHasResized) {
    var nextTitle = colTitleWidth;
    var nextAlbum = colAlbumWidth;
    var nextArtist = colArtistWidth;
    var totalText = maxT + maxA + maxAr;
    if (totalText > 0 && !userHasResized) {
        var remaining = 1.0 - colTimeWidth - 0.05;
        var nT = Math.max(0.15, (maxT / totalText) * remaining);
        var nA = Math.max(0.15, (maxA / totalText) * remaining);
        var nAr = Math.max(0.15, (maxAr / totalText) * remaining);
        var normTotal = nT + nA + nAr;
        nextTitle = (nT / normTotal) * remaining;
        nextAlbum = (nA / normTotal) * remaining;
        nextArtist = (nAr / normTotal) * remaining;
    }

    var reqW = 0;
    if (nextTitle > 0) reqW = Math.max(reqW, maxT / nextTitle);
    if (nextAlbum > 0) reqW = Math.max(reqW, maxA / nextAlbum);
    if (nextArtist > 0) reqW = Math.max(reqW, maxAr / nextArtist);

    return {
        "colTitleWidth": nextTitle,
        "colAlbumWidth": nextAlbum,
        "colArtistWidth": nextArtist,
        "requiredWidth": Math.max(400, reqW + 40)
    };
}
