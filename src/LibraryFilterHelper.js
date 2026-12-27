.pragma library

var BOOLEAN_FILTER_LABELS = {
    "unwatched": "Unwatched",
    "hdr": "HDR",
    "dovi": "DOVI",
    "atmos": "Atmos",
    "inProgress": "In Progress",
    "unmatched": "Unmatched",
    "duplicate": "Duplicates"
};

var VALUE_FILTER_LABELS = {
    "genre": "Genre",
    "year": "Year",
    "decade": "Decade",
    "contentRating": "Content Rating",
    "collection": "Collection",
    "director": "Director",
    "actor": "Actor",
    "writer": "Writer",
    "producer": "Producer",
    "country": "Country",
    "studio": "Studio",
    "resolution": "Resolution",
    "videoCodec": "Video Codec",
    "audioCodec": "Audio Codec",
    "subtitleCodec": "Subtitle Codec",
    "audioLayout": "Audio Layout",
    "audioLanguage": "Audio Language",
    "subtitleLanguage": "Subtitle Language",
    "editionTitle": "Edition Title",
    "label": "Label"
};

function safeDecode(rawVal) {
    var decoded = rawVal;
    try {
        var prev = "";
        while (decoded !== prev) {
            prev = decoded;
            decoded = decodeURIComponent(decoded);
        }
    } catch (e) {
        console.warn("LibraryFilterHelper decode error:", rawVal, e);
    }
    return decoded;
}

function parseSmartCollectionUri(contentUri) {
    var result = {
        matchAny: false,
        filters: []
    };
    if (!contentUri) return result;
    var qMark = contentUri.indexOf("?");
    if (qMark === -1) return result;
    var queryStr = contentUri.substring(qMark + 1);
    if (queryStr === "") return result;

    var params = queryStr.split("&");
    for (var i = 0; i < params.length; i++) {
        var match = params[i].match(/^([^=!<>&]+)([=!<>&]+)(.*)$/);
        if (!match) continue;
        var k = safeDecode(match[1]);
        var op = match[2];
        var v = safeDecode(match[3]);

        if (k === "or" && v === "1") {
            result.matchAny = true;
        } else if (BOOLEAN_FILTER_LABELS.hasOwnProperty(k)) {
            result.filters.push({
                "fieldKey": k,
                "operatorModifier": op + v,
                "label": BOOLEAN_FILTER_LABELS[k],
                "filterValue": ""
            });
        } else if (VALUE_FILTER_LABELS.hasOwnProperty(k)) {
            result.filters.push({
                "fieldKey": k,
                "operatorModifier": op,
                "label": VALUE_FILTER_LABELS[k],
                "filterValue": v
            });
        }
    }
    return result;
}
