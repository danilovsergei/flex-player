.pragma library

function normalizeUrl(url) {
    return (url || "").toString().trim().replace(/\/+$/, "");
}

function isPrivateIpv4(addr) {
    if (!addr) return false;
    var s = addr.toString();
    return s.indexOf("192.168.") === 0 ||
           s.indexOf("10.") === 0 ||
           /^172\.(1[6-9]|2\d|3[01])\./.test(s);
}

function sanitizePlexDirectUrl(uri, fallbackAddress, port) {
    if (typeof uri !== "string" || uri === "") return "";
    if (uri.indexOf("plex.direct") === -1) return uri;
    var match = uri.match(/(\d+-\d+-\d+-\d+)/);
    var portStr = (port !== undefined && port !== null && port !== "") ? String(port) : "32400";
    if (match) {
        var ip = match[1].replace(/-/g, ".");
        if (!isPrivateIpv4(ip)) {
            return normalizeUrl(uri);
        }
        return "http://" + ip + ":" + portStr;
    }
    if (fallbackAddress) {
        if (!isPrivateIpv4(fallbackAddress)) {
            return normalizeUrl(uri);
        }
        return "http://" + fallbackAddress + ":" + portStr;
    }
    return "";
}

function resolveConnectionUrl(conn) {
    if (!conn || typeof conn !== "object") return "";
    var rawUri = normalizeUrl(conn.uri);
    var uriMatch = rawUri.match(/^(https?):\/\/([^/?#:]+|\[[^\]]+\])(?::(\d+))?(?:[/?#]|$)/i);
    var hasHttpUri = false;
    if (uriMatch) {
        var uriPort = uriMatch[3] ? parseInt(uriMatch[3], 10) : -1;
        hasHttpUri = (uriPort === -1 || (uriPort > 0 && uriPort <= 65535));
    }
    var addr = (conn.address || "").toString().trim();
    if (hasHttpUri && (!conn.local || rawUri.toLowerCase().indexOf("plex.direct") === -1 || addr === "")) {
        return rawUri;
    }
    if (addr !== "") {
        if (addr.indexOf(":") !== -1 && addr.charAt(0) !== "[") {
            addr = "[" + addr + "]";
        }
        var proto = (conn.protocol || "").toString().trim().toLowerCase();
        if (proto !== "http" && proto !== "https") {
            proto = "https";
        }
        var rawPort = (conn.port !== undefined && conn.port !== null && conn.port !== "") ? parseInt(conn.port, 10) : 32400;
        var portStr = (!isNaN(rawPort) && rawPort > 0 && rawPort <= 65535) ? String(rawPort) : "32400";
        return proto + "://" + addr + ":" + portStr;
    }
    return hasHttpUri ? rawUri : "";
}

function resolveNodeUrl(connectionManager, serverName, fallbackUrl) {
    if (connectionManager && serverName && serverName !== "" && typeof connectionManager.getServer === "function") {
        var node = connectionManager.getServer(serverName);
        if (node && node.activeUrl && node.activeUrl !== "") {
            return node.activeUrl;
        }
    }
    return fallbackUrl || "";
}

function resolvePrimaryToken(connectionManager, appSettings) {
    var cmTok = (connectionManager && connectionManager.token !== undefined && connectionManager.token !== null)
        ? connectionManager.token.toString().trim()
        : "";
    if (cmTok !== "") return cmTok;
    if (connectionManager && connectionManager.primaryServerOwned === false) return "";
    return (appSettings && appSettings.token !== undefined && appSettings.token !== null)
        ? appSettings.token.toString().trim()
        : "";
}

function resolveServerEndpoint(overrideUrl, overrideToken, primaryUrl, primaryToken) {
    var normPrimary = normalizeUrl(primaryUrl);
    var normOverrideUrl = normalizeUrl(overrideUrl);
    var url = normOverrideUrl !== "" ? normOverrideUrl : normPrimary;
    var isPrimary = (url !== "" && normPrimary !== "" && url === normPrimary);
    var normOverrideToken = (overrideToken || "").toString().trim();
    var token = normOverrideToken !== "" ? normOverrideToken : (isPrimary ? (primaryToken || "").toString().trim() : "");
    if (url === "" || token === "") return null;
    return { url: url, token: token };
}

function extractOrigin(url) {
    if (!url) return "";
    var match = url.toString().trim().match(/^(https?:\/\/[^/?#]+)/i);
    return match ? match[1].toLowerCase() : "";
}

function extractHostPort(origin) {
    if (!origin) return "";
    var match = origin.toString().trim().match(/^https?:\/\/([^/?#]+)/i);
    return match ? match[1].toLowerCase() : "";
}

function extractEndpointFromMediaUrl(mediaUrl) {
    if (!mediaUrl) return null;
    var s = mediaUrl.toString();
    var url = extractOrigin(s);
    if (url === "") return null;
    var tokenMatch = s.match(/[?&]X-Plex-Token=([^&#]+)/i);
    if (!tokenMatch || !tokenMatch[1]) return null;
    var token = tokenMatch[1];
    try {
        token = decodeURIComponent(token);
    } catch (e) {
        // Keep raw token fragment if malformed percent encoding
    }
    token = token.toString().trim();
    if (token === "") return null;
    return { url: url, token: token };
}

function replacePlexToken(mediaUrl, freshToken) {
    if (!mediaUrl || !freshToken) return mediaUrl;
    var s = mediaUrl.toString();
    var tokenRegex = /([?&]X-Plex-Token=)[^&#]*/i;
    if (!tokenRegex.test(s)) return s;
    return s.replace(tokenRegex, "$1" + encodeURIComponent(freshToken.toString()));
}

function appendPlexToken(url, token) {
    if (!url) return "";
    var s = url.toString();
    var t = (token || "").toString();
    if (t === "") return s;
    if (/[?&]X-Plex-Token=/i.test(s)) {
        return replacePlexToken(s, t);
    }
    var sep = s.indexOf("?") !== -1 ? "&" : "?";
    return s + sep + "X-Plex-Token=" + encodeURIComponent(t);
}

function refreshMediaUrlToken(mediaUrl, serverListJson, fallbackServerUrl, fallbackToken, resolvedUrlsByServer) {
    if (!mediaUrl) return mediaUrl;
    var s = mediaUrl.toString();
    if (!/[?&]X-Plex-Token=/i.test(s)) return s;
    var origin = extractOrigin(s);
    if (origin === "") return s;
    var hostPort = extractHostPort(origin);

    var servers = [];
    try {
        var parsed = JSON.parse(serverListJson || "[]");
        if (Array.isArray(parsed)) servers = parsed;
    } catch (e) {
        servers = [];
    }

    for (var i = 0; i < servers.length; i++) {
        var srv = servers[i];
        if (!srv) continue;
        var matched = false;
        if (resolvedUrlsByServer && srv.name && resolvedUrlsByServer[srv.name]) {
            if (extractOrigin(resolvedUrlsByServer[srv.name]) === origin) {
                matched = true;
            }
        }
        if (!matched && Array.isArray(srv.connections)) {
            for (var j = 0; j < srv.connections.length; j++) {
                if (connectionMatchesOrigin(srv.connections[j], origin, hostPort)) {
                    matched = true;
                    break;
                }
            }
        }
        if (matched) {
            var srvTok = (srv.accessToken !== undefined && srv.accessToken !== null) ? String(srv.accessToken).trim() : "";
            if (srvTok !== "") {
                return replacePlexToken(s, srvTok);
            }
            if (!isOwnedServer(srv)) {
                return s;
            }
        }
    }

    if (fallbackServerUrl && fallbackToken && extractOrigin(fallbackServerUrl) === origin) {
        return replacePlexToken(s, fallbackToken);
    }
    return s;
}

function connectionMatchesOrigin(conn, targetOrigin, targetHostPort) {
    if (!conn) return false;
    if (conn.uri && extractOrigin(conn.uri) === targetOrigin) {
        return true;
    }
    if (conn.uri) {
        var sanitized = sanitizePlexDirectUrl(conn.uri, conn.address, conn.port);
        if (sanitized !== "" && extractOrigin(sanitized) === targetOrigin) {
            return true;
        }
    }
    if (conn.address && conn.address !== "") {
        var connPort = (conn.port !== undefined && conn.port !== null && conn.port !== "") ? conn.port : 32400;
        if ((conn.address + ":" + connPort).toLowerCase() === targetHostPort) {
            return true;
        }
    }
    return false;
}

function isOwnedServer(serverObj) {
    if (!serverObj || typeof serverObj !== "object") return false;
    if (serverObj.owned !== undefined) {
        return serverObj.owned === true || serverObj.owned === "1" || serverObj.owned === 1;
    }
    return !(serverObj.sourceTitle && String(serverObj.sourceTitle).trim() !== "");
}
