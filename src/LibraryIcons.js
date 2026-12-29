.pragma library

function iconForType(type) {
    if (type === "movie") return "🎬";
    if (type === "show") return "📺";
    if (type === "artist") return "🎵";
    if (type === "photo") return "📷";
    return "📁";
}
