import QtQuick
import flex.plex 1.0
import "PlexUrlHelper.js" as PlexUrlHelper

Item {
    id: root
    visible: false

    property var mainWindow
    property var appSettings
    property var playerView
    property var settingsWindow
    property var connectionManager
    

    property bool isScrubbing: false
    property bool wasPausedBeforeScrub: false
    property real lastSeekTime: 0
    property int consecutiveSeekCount: 0
    
    property var homeLibrariesList: []
    property var activeServersList: []
    property string currentLibraryId: "1"
    property string currentLibraryUniqueId: "1"
    property string currentLibraryTitle: "Movies"
    property string currentLibraryType: "movie"
    property string currentServerUrl: ""
    property string currentServerToken: ""
    property string currentServerName: ""
    property int sessionGen: 0
    property double _lastFetchErrorToastMs: 0
    property string _lastFetchErrorMsg: ""
    readonly property string primaryToken: (connectionManager && (connectionManager.token || "").trim() !== "")
        ? connectionManager.token.trim()
        : ((connectionManager && connectionManager.primaryServerOwned === false)
            ? ""
            : ((appSettings && appSettings.token) ? appSettings.token.trim() : ""))


    signal hdrCommandExecuted(string command)
    signal mutationError(string message)
    signal sessionCleared()

    function handleModelRequestFailed(op, statusCode, errMsg) {
        var detail = (errMsg && errMsg !== "") ? errMsg : "Request failed";
        if (statusCode > 0 && detail.indexOf("HTTP " + statusCode) !== 0) {
            detail = "HTTP " + statusCode + ": " + detail;
        }
        if (op === "fetchEndpoint") {
            var isTlsError = /(ssl|tls|certificate)/i.test(detail);
            if ((!statusCode || statusCode <= 0) && !isTlsError) return;
            var fetchMsg = "Failed to load library data: " + detail;
            var nowMs = Date.now();
            if (fetchMsg === root._lastFetchErrorMsg && (nowMs - root._lastFetchErrorToastMs) < 3000) {
                return;
            }
            root._lastFetchErrorMsg = fetchMsg;
            root._lastFetchErrorToastMs = nowMs;
            root.mutationError(fetchMsg);
            return;
        }
        if (op === "fetchItemDetails") {
            detail = "Failed to load item details: " + detail;
        }
        root.mutationError(detail);
    }

    PlexModel {
        connectionManager: root.connectionManager
        id: m_collectionsModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_collectionMoviesModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_allLibrariesModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_detailsModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_libraryRecentlyAddedModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_libraryContinueWatchingModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_libraryCollectionsModel
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }
    PlexModel {
        connectionManager: root.connectionManager
        id: m_libraryAllModel
        objectName: "libraryAllModel"
        onRequestFailed: function(op, status, err) { root.handleModelRequestFailed(op, status, err); }
    }


    property alias collectionsModel: m_collectionsModel
    property alias collectionMoviesModel: m_collectionMoviesModel
    property alias allLibrariesModel: m_allLibrariesModel
    property alias detailsModel: m_detailsModel
    property alias libraryRecentModel: m_libraryRecentlyAddedModel
    property alias libraryDeckModel: m_libraryContinueWatchingModel
    property alias libraryCollectionsModel: m_libraryCollectionsModel
    property alias libraryAllModel: m_libraryAllModel
    property alias notificationListener: m_notificationListener

    PlexNotificationListener {
        id: m_notificationListener
        objectName: "plexNotificationListener"
        onLibraryRefreshNeeded: function(reason) {
            if (playerView && playerView.visible) {
                return;
            }
            if (mainWindow && typeof mainWindow.handleRealtimeUpdate === "function") {
                mainWindow.handleRealtimeUpdate(reason);
            }
        }
    }

    property var searchResultsModel: ListModel {}
    property int currentSearchId: 0
    property bool isSearching: false
    property string lastSearchQuery: ""

    function performSearch(query) {
        lastSearchQuery = query;
        currentSearchId++;
        var reqId = currentSearchId;
        
        searchResultsModel.clear();
        if (!query || query.trim() === "") {
            isSearching = false;
            return;
        }
        
        isSearching = true;
        var servers = activeServersList;
        var completedRequests = 0;
        
        var enabledLibs = parseEnabledLibraries();
        var validLibraryIds = {};
        var eKeys = Object.keys(enabledLibs);
        for (var e = 0; e < eKeys.length; e++) {
            var lib = enabledLibs[eKeys[e]];
            var sName = lib.serverName;
            if (!sName) continue;
            var prefix = sName + "_";
            var fallbackId = eKeys[e].indexOf(prefix) === 0
                ? eKeys[e].substring(prefix.length)
                : (eKeys[e].lastIndexOf("_") !== -1 ? eKeys[e].substring(eKeys[e].lastIndexOf("_") + 1) : eKeys[e]);
            var libId = lib.id || fallbackId;
            if (!validLibraryIds[sName]) validLibraryIds[sName] = [];
            validLibraryIds[sName].push(libId.toString());
        }
        
        var targets = [];
        var primaryUrl = connectionManager ? connectionManager.activeUrl : "";
        var primaryToken = root.primaryToken;
        for (var i = 0; i < servers.length; i++) {
            var liveUrl = PlexUrlHelper.resolveNodeUrl(connectionManager, servers[i].serverName, servers[i].serverUrl);
            var ep = PlexUrlHelper.resolveServerEndpoint(liveUrl, servers[i].serverToken, primaryUrl, primaryToken);
            if (!ep) continue; // Unresolved or missing non-primary token, skip
            targets.push({
                serverUrl: ep.url,
                serverName: servers[i].serverName,
                serverToken: ep.token
            });
        }
        if (targets.length === 0) {
            isSearching = false;
            return;
        }

        var lastError = "";
        for (var t = 0; t < targets.length; t++) {
            var target = targets[t];
            var targetUrl = target.serverUrl + "/hubs/search?query=" + encodeURIComponent(query);
            (function(url, name, token) {
                connectionManager.fetchJson(targetUrl, token, function(responseText, statusCode, errorString) {
                    completedRequests++;
                    if (reqId === currentSearchId) {
                        var failed = (statusCode !== undefined && statusCode !== 200) || (errorString && errorString !== "");
                        if (failed) {
                            lastError = (errorString && errorString !== "") ? errorString : ("HTTP " + statusCode);
                        } else if (responseText !== "") {
                            try {
                                var json = JSON.parse(responseText);
                                var hubs = json.MediaContainer.Hub;
                                if (hubs) {
                                    for (var j = 0; j < hubs.length; j++) {
                                        var hub = hubs[j];
                                        var items = hub.Metadata;
                                        if (items) {
                                            for (var k = 0; k < items.length; k++) {
                                                var item = items[k];
                                                var itemLibId = item.librarySectionID ? item.librarySectionID.toString() : "";
                                                if (itemLibId !== "" && validLibraryIds[name] && validLibraryIds[name].indexOf(itemLibId) === -1) {
                                                    continue;
                                                }
                                                var thumb = item.thumb || "";
                                                if (thumb !== "" && thumb.indexOf("http") !== 0) {
                                                    thumb = PlexUrlHelper.appendPlexToken(url + thumb, token);
                                                }
                                                var iType = item.type || hub.type;
                                                var leafCount = item.leafCount || 0;
                                                var viewedLeafCount = item.viewedLeafCount || 0;
                                                var isWatched = false;
                                                if (iType === "show" || iType === "season") {
                                                    isWatched = (leafCount > 0 && viewedLeafCount === leafCount);
                                                } else {
                                                    isWatched = (item.viewCount !== undefined && item.viewCount > 0);
                                                }
                                                
                                                searchResultsModel.append({
                                                    title: item.title,
                                                    type: iType,
                                                    year: item.year || 0,
                                                    ratingKey: item.ratingKey || item.key,
                                                    thumbUrl: thumb,
                                                    serverName: name,
                                                    serverUrl: url,
                                                    serverToken: token,
                                                    guid: item.guid || "",
                                                    leafCount: leafCount,
                                                    viewedLeafCount: viewedLeafCount,
                                                    isWatched: isWatched
                                                });
                                            }
                                        }
                                    }
                                }
                            } catch(e) {
                                lastError = "Invalid search response";
                                console.log("Search parse error: " + e);
                            }
                        }
                    }
                    if (reqId === currentSearchId && completedRequests === targets.length) {
                        isSearching = false;
                        if (lastError !== "" && searchResultsModel.count === 0) {
                            root.mutationError("Search failed: " + lastError);
                        }
                    }
                });
            })(target.serverUrl, target.serverName, target.serverToken);
        }
    }

    function throttleSeek(direction) {
        var now = Date.now()
        if (now - lastSeekTime < 50) return 
        
        lastSeekTime = now
        consecutiveSeekCount++
        scrubEndTimer.restart()
        
        if (!isScrubbing && consecutiveSeekCount > 1) {
            isScrubbing = true
            wasPausedBeforeScrub = playerView.mpvObject.paused
            playerView.mpvObject.paused = true
        }
        
        var seekAmount = 5
        if (consecutiveSeekCount > 30) seekAmount = 30
        else if (consecutiveSeekCount > 5) seekAmount = 10
        
        playerView.mpvObject.command(["seek", direction * seekAmount, "relative", "keyframes"])
    }

    Timer {
        id: scrubEndTimer
        interval: 300
        onTriggered: {
            if (isScrubbing) {
                isScrubbing = false
                if (playerView.visible) {
                    playerView.mpvObject.command(["seek", "0", "relative", "exact"])
                    playerView.mpvObject.paused = wasPausedBeforeScrub
                }
            }
            consecutiveSeekCount = 0
        }
    }

    function getLibraryIcon(type) {
        if (type === "show") return "📺"
        if (type === "artist") return "🎵"
        if (type === "photo") return "📷"
        return "🎬"
    }
    
    function parseEnabledLibraries() {
        try {
            var raw = JSON.parse(appSettings.enabledLibraries);
            var filtered = {};
            var keys = Object.keys(raw);
            for (var i = 0; i < keys.length; i++) {
                if (keys[i].indexOf("_") !== -1) {
                    filtered[keys[i]] = raw[keys[i]];
                }
            }
            return filtered;
        } catch (e) {
            return {}
        }
    }
    
    function setLibraryEnabled(id, enabled, type, title, serverName) {
        var libs = parseEnabledLibraries()
        var idStr = (id !== undefined && id !== null) ? id.toString() : ""
        var resolvedServerName = serverName || ""
        var resolvedId = idStr
        if (resolvedServerName !== "" && idStr.indexOf(resolvedServerName + "_") === 0) {
            resolvedId = idStr.substring(resolvedServerName.length + 1)
        } else if (resolvedServerName === "") {
            var sep = idStr.lastIndexOf("_")
            if (sep !== -1) {
                resolvedServerName = idStr.substring(0, sep)
                resolvedId = idStr.substring(sep + 1)
            }
        }
        var storageKey = (resolvedServerName !== "" && idStr.indexOf(resolvedServerName + "_") !== 0)
            ? (resolvedServerName + "_" + idStr)
            : idStr
        if (enabled) {
            libs[storageKey] = { id: resolvedId, type: type, title: title, serverName: resolvedServerName }
        } else {
            delete libs[storageKey]
        }
        appSettings.enabledLibraries = JSON.stringify(libs)
    }

    function closeSettings() {
        settingsWindow.visible = false
        startupLogic()
    }

    function runHdrCommand(cmd) {
        if (m_detailsModel && cmd !== "") {
            m_detailsModel.executeSystemCommand(cmd);
            hdrCommandExecuted(cmd)
        }
    }
    
    function resolveFreshMediaUrl(mediaUrl) {
        var resolvedUrlsByServer = {};
        if (connectionManager && appSettings && appSettings.serverList) {
            try {
                var servers = JSON.parse(appSettings.serverList || "[]");
                if (Array.isArray(servers)) {
                    for (var i = 0; i < servers.length; i++) {
                        var s = servers[i];
                        if (!s || !s.name) continue;
                        var node = connectionManager.getServer(s.name);
                        if (node && node.activeUrl && node.activeUrl !== "") {
                            resolvedUrlsByServer[s.name] = node.activeUrl;
                        }
                    }
                }
            } catch (e) {
                console.warn("GlobalController: Failed to inspect serverList for token refresh:", e);
            }
        }
        var primaryUrl = (connectionManager ? connectionManager.activeUrl : "") || (appSettings ? appSettings.serverUrl : "");
        var fallbackEp = PlexUrlHelper.resolveServerEndpoint(currentServerUrl, currentServerToken, primaryUrl, root.primaryToken);
        return PlexUrlHelper.refreshMediaUrlToken(
            mediaUrl,
            appSettings ? appSettings.serverList : "[]",
            fallbackEp ? fallbackEp.url : "",
            fallbackEp ? fallbackEp.token : "",
            resolvedUrlsByServer
        );
    }

    function loadLibraryContent(id, title, type, serverUrl, uniqueId, serverToken, serverName) {
        currentLibraryId = id
        currentLibraryUniqueId = uniqueId || id
        currentLibraryTitle = title
        currentLibraryType = type
        currentServerName = serverName || ""
        var hasExplicitUrl = (serverUrl || "").toString().trim() !== ""
        currentServerUrl = hasExplicitUrl ? PlexUrlHelper.resolveNodeUrl(connectionManager, currentServerName, serverUrl) : ""
        var primaryUrl = (connectionManager && connectionManager.activeUrl !== "") ? connectionManager.activeUrl : (appSettings ? appSettings.serverUrl : "")
        var ep = PlexUrlHelper.resolveServerEndpoint(currentServerUrl, serverToken, primaryUrl, root.primaryToken)
        currentServerToken = ep ? ep.token : ""

        m_libraryRecentlyAddedModel.clear();
        m_libraryContinueWatchingModel.clear();
        m_libraryCollectionsModel.clear();
        m_libraryAllModel.clear();

        if (!ep || type === "artist") {
            return;
        }

        // Universally fetch ALL items sorted by addedAt descending to ensure we get the full list
        // instead of relying on the potentially broken or limited /recentlyAdded endpoint per library.
        if (type === "show") {
            m_libraryRecentlyAddedModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + id + "/all?type=2&sort=addedAt:desc")
        } else {
            m_libraryRecentlyAddedModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + id + "/all?type=1&sort=addedAt:desc")
        }

        m_libraryContinueWatchingModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + id + "/onDeck")
        m_libraryCollectionsModel.fetchEndpoint(ep.url, ep.token, "/library/sections/" + id + "/collections")
    }

    function openSettings(tabIndex) {
        if (!settingsWindow) return;
        settingsWindow.openTab(tabIndex, connectionManager ? connectionManager.activeUrl : "", appSettings ? appSettings.token : "")
    }

    function clearActiveSession(clearPersistedServers) {
        root.sessionGen++;
        root._lastFetchErrorMsg = "";
        root._lastFetchErrorToastMs = 0;
        m_notificationListener.connectToServer("", "");
        homeLibrariesList = [];
        activeServersList = [];
        currentServerUrl = "";
        currentServerToken = "";
        currentServerName = "";
        if (connectionManager) {
            if (typeof connectionManager.clearSession === "function") {
                connectionManager.clearSession();
            } else {
                connectionManager.token = "";
            }
        }
        root.sessionCleared();
        currentLibraryId = "";
        currentLibraryUniqueId = "";
        currentSearchId++;
        isSearching = false;
        lastSearchQuery = "";
        if (searchResultsModel) {
            searchResultsModel.clear();
        }
        var modelsToReset = [
            m_allLibrariesModel,
            m_libraryRecentlyAddedModel,
            m_libraryContinueWatchingModel,
            m_libraryCollectionsModel,
            m_libraryAllModel,
            m_collectionsModel,
            m_collectionMoviesModel,
            m_detailsModel
        ];
        for (var mi = 0; mi < modelsToReset.length; mi++) {
            var m = modelsToReset[mi];
            if (!m) continue;
            if (typeof m.resetSession === "function") {
                m.resetSession();
            } else {
                m.clear();
            }
        }
        if (clearPersistedServers && appSettings) {
            appSettings.serverList = "[]";
            appSettings.serverUrl = "";
            if (appSettings.localServerUrl !== undefined) {
                appSettings.localServerUrl = "";
            }
            if (appSettings.remoteServerUrl !== undefined) {
                appSettings.remoteServerUrl = "";
            }
            if (appSettings.defaultPlaylist !== undefined) {
                appSettings.defaultPlaylist = "[]";
            }
            if (appSettings.enabledLibraries !== undefined) {
                try {
                    var parsedLibs = JSON.parse(appSettings.enabledLibraries || "{}");
                    if (parsedLibs && typeof parsedLibs === "object" && !Array.isArray(parsedLibs)) {
                        var libKeys = Object.keys(parsedLibs);
                        for (var li = 0; li < libKeys.length; li++) {
                            if (parsedLibs[libKeys[li]] && typeof parsedLibs[libKeys[li]] === "object") {
                                delete parsedLibs[libKeys[li]].serverToken;
                            }
                        }
                        appSettings.enabledLibraries = JSON.stringify(parsedLibs);
                    } else {
                        appSettings.enabledLibraries = "{}";
                    }
                } catch (e) {
                    appSettings.enabledLibraries = "{}";
                }
            }
        }
    }


    signal homeContentRefreshRequested()
    signal continueWatchingRefreshRequested()

    function syncNotificationListener() {
        var activeUrl = connectionManager ? connectionManager.activeUrl : "";
        var tok = root.primaryToken;
        if (activeUrl !== "" && tok !== "") {
            m_notificationListener.connectToServer(activeUrl, tok);
        } else {
            m_notificationListener.disconnectFromServer();
        }
    }

    function refreshContinueWatchingOnly() {
        var activeUrl = connectionManager ? connectionManager.activeUrl : "";
        if (activeUrl === "") {
            return;
        }
        continueWatchingRefreshRequested();
    }

    function refreshHomeContent() {
        var activeUrl = connectionManager ? connectionManager.activeUrl : "";
        if (activeUrl === "") {
            startupLogic();
            return;
        }
        homeContentRefreshRequested();
    }

    function refreshAllContent() {
        homeContentRefreshRequested();
        
        if (currentLibraryId !== "") {
            loadLibraryContent(currentLibraryId, currentLibraryTitle, currentLibraryType, currentServerUrl, currentLibraryUniqueId, currentServerToken, currentServerName);
        }
    }

    function startupLogic() {
        if (!appSettings) {
            clearActiveSession(false);
            openSettings();
            return;
        }
        // ONE-TIME FACTORY RESET for Connectivity Refactor
        if (appSettings.connectionVersion < 4) {
            console.log("[Migration] Connection logic version mismatch. Performing factory reset of server list.");
            appSettings.serverList = "[]";
            appSettings.connectionVersion = 4;
            if (!(typeof mainWindow !== "undefined" && mainWindow && mainWindow.isTestMode)) {
                clearActiveSession(false);
                openSettings();
            }
            return;
        }
        
        if ((appSettings.token || "").trim() === "") {
            clearActiveSession(false);
            openSettings();
            return;
        }

        var serverList = [];
        try {
            serverList = JSON.parse(appSettings.serverList || "[]");
        } catch(e) { serverList = []; }

        var enabledServers = serverList.filter(function(s) { return s && s.enabled && s.name && String(s.name).trim() !== ""; });
        
        if (enabledServers.length === 0) {
            clearActiveSession(false);
            openSettings();
            return;
        }

        var primary = enabledServers[0];
        var primaryOwned = PlexUrlHelper.isOwnedServer(primary);
        connectionManager.syncServers(appSettings.serverList, appSettings.token);
        var primaryTok = (primary.accessToken !== undefined && primary.accessToken !== null) ? String(primary.accessToken).trim() : "";
        connectionManager.token = primaryTok !== "" ? primaryTok : (primaryOwned ? (appSettings.token || "").trim() : "");
        connectionManager.startExhaustiveProbe(primary.connections || []);

        var enabledLibs = parseEnabledLibraries();
        var libArray = [];
        var enabledServerNames = [];
        var serverTokensByName = {};
        var serverOwnedByName = {};
        for (var k = 0; k < enabledServers.length; k++) {
            enabledServerNames.push(enabledServers[k].name);
            serverOwnedByName[enabledServers[k].name] = PlexUrlHelper.isOwnedServer(enabledServers[k]);
            var eTok = (enabledServers[k].accessToken !== undefined && enabledServers[k].accessToken !== null) ? String(enabledServers[k].accessToken).trim() : "";
            if (eTok !== "") {
                serverTokensByName[enabledServers[k].name] = eTok;
            }
        }

        var activeServersMap = {};
        var keys = Object.keys(enabledLibs);
        for (var i = 0; i < keys.length; i++) {
            var lib = enabledLibs[keys[i]];
            if (lib.type !== "movie" && lib.type !== "show" && lib.type !== "season" && lib.type !== "artist") continue;
            
            var sName = lib.serverName || primary.name;
            if (enabledServerNames.indexOf(sName) === -1) {
                console.warn("GlobalController: skipping library because " + sName + " is not in enabledServerNames");
                continue;
            }
            
            var sUrl = lib.serverUrl || "";
            if (sName === primary.name) {
                sUrl = ""; // FORCE dynamic resolution for the primary server
            }
            var sOwned = serverOwnedByName[sName] === true;
            var acctTok = (appSettings && appSettings.token) ? String(appSettings.token).trim() : "";
            var rawLibTok = (lib.serverToken !== undefined && lib.serverToken !== null) ? String(lib.serverToken).trim() : "";
            var libTok = (rawLibTok !== "" && (sOwned || rawLibTok !== acctTok)) ? rawLibTok : "";
            var sToken = serverTokensByName[sName] || libTok || (sOwned ? acctTok : "");
            if (!activeServersMap[sName]) activeServersMap[sName] = { url: sUrl, token: sToken };
            
            libArray.push({
                uniqueId: keys[i],
                id: lib.id || keys[i],
                title: lib.title,
                type: lib.type,
                serverName: sName,
                serverUrl: sUrl,
                serverToken: sToken
            });
        }
        homeLibrariesList = libArray;
        
        var serverArray = [];
        var sKeys = Object.keys(activeServersMap);
        for (var j = 0; j < sKeys.length; j++) {
            serverArray.push({ serverName: sKeys[j], serverUrl: activeServersMap[sKeys[j]].url, serverToken: activeServersMap[sKeys[j]].token });
        }
        activeServersList = serverArray;

        // Fetching will happen in onResolutionFinished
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

    Connections {
        target: appSettings
        function onTokenChanged() {
            if (appSettings && (appSettings.token || "").trim() === "") {
                root.clearActiveSession(false);
            } else if (connectionManager && (connectionManager.token || "").trim() === "" && connectionManager.primaryServerOwned !== false) {
                connectionManager.token = appSettings.token;
            }
        }
    }

    Connections {
        target: connectionManager
        function onActiveUrlChanged() {
            root.syncNotificationListener();
        }
        function onTokenChanged() {
            root.syncNotificationListener();
        }
        function onResolutionFinished(success) {
            if (success) {
                var activeUrl = connectionManager.activeUrl;
                var token = root.primaryToken;
                if (token !== "") {
                    m_allLibrariesModel.fetchEndpoint(activeUrl, token, "/library/sections");
                }
                root.syncNotificationListener();
            } else {
                m_notificationListener.disconnectFromServer();
            }
        }
    }
}