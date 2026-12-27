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
