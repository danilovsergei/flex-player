.pragma library

var valueFilterFields = [
    { name: "Genre", propKey: "genre", fieldType: "string" },
    { name: "Year", propKey: "year", fieldType: "number" },
    { name: "Decade", propKey: "decade", fieldType: "number" },
    { name: "Content Rating", propKey: "contentRating", fieldType: "string" },
    { name: "Collection", propKey: "collection", fieldType: "string" },
    { name: "Director", propKey: "director", fieldType: "string" },
    { name: "Actor", propKey: "actor", fieldType: "string" },
    { name: "Writer", propKey: "writer", fieldType: "string" },
    { name: "Producer", propKey: "producer", fieldType: "string" },
    { name: "Country", propKey: "country", fieldType: "string" },
    { name: "Studio", propKey: "studio", fieldType: "string" },
    { name: "Resolution", propKey: "resolution", fieldType: "string" },
    { name: "Video Codec", propKey: "videoCodec", fieldType: "string" },
    { name: "Audio Codec", propKey: "audioCodec", fieldType: "string" },
    { name: "Subtitle Codec", propKey: "subtitleCodec", fieldType: "string" },
    { name: "Audio Layout", propKey: "audioLayout", fieldType: "string" },
    { name: "Audio Language", propKey: "audioLanguage", fieldType: "string" },
    { name: "Subtitle Language", propKey: "subtitleLanguage", fieldType: "string" },
    { name: "Edition", propKey: "editionTitle", fieldType: "string" },
    { name: "Labels", propKey: "label", fieldType: "string" }
];

var booleanFields = [
    { text: "Unwatched", value: "unwatched" },
    { text: "In Progress", value: "inProgress" },
    { text: "HDR", value: "hdr" },
    { text: "DOVI", value: "dovi" },
    { text: "Atmos", value: "atmos" },
    { text: "Unmatched", value: "unmatched" },
    { text: "Duplicates", value: "duplicate" }
];

function stringFields() {
    var out = [{ text: "Title", value: "title" }];
    for (var i = 0; i < valueFilterFields.length; i++) {
        var f = valueFilterFields[i];
        if (f.fieldType === "string") {
            out.push({ text: f.name, value: f.propKey });
        }
    }
    return out;
}

function numberFields() {
    var out = [];
    for (var i = 0; i < valueFilterFields.length; i++) {
        var f = valueFilterFields[i];
        if (f.fieldType === "number") {
            out.push({ text: f.name, value: f.propKey });
        }
    }
    return out;
}
