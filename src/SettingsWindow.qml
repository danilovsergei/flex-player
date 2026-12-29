import flex.plex 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

Rectangle {
    id: settingsWindow
    property var rootApp: null
    property bool isTestEnvironment: !!(settingsWindow.rootApp && settingsWindow.rootApp.isTestMode)
    objectName: "settingsWindow"
    anchors.fill: parent
    color: Theme.bgSurface
    visible: false
    z: 999

    property int connectionState: 0
    property string connectionError: ""
    property bool authTokenExpired: false
    property string authErrorMessage: ""
    property alias tokenField: loginTab.tokenField
    property alias discoverStatusText: loginTab.discoverStatusText
    property bool _connectionErrorRaw: false
    property bool _fetchIsUnsavedPreview: false
    property bool _refreshPendingStartup: false
    signal authLoginFailed(string message)

    function requestServers(token, isUnsavedPreview, forceStartup) {
        var preview = !!isUnsavedPreview
        var sameSavedToken = !preview && token !== "" && _hostAppSettings && token === _hostAppSettings.token
        settingsWindow._fetchIsUnsavedPreview = preview
        if (!preview) {
            settingsWindow._refreshPendingStartup = !!forceStartup || (sameSavedToken && settingsWindow._refreshPendingStartup)
        }
        if (!settingsWindow.isTestEnvironment) {
            plexAuth.fetchServers(token)
        }
    }

    function resumePendingSavedRefreshIfNeeded() {
        if (settingsWindow._refreshPendingStartup && _hostAppSettings && _hostAppSettings.token && _hostAppSettings.token !== "") {
            settingsWindow.requestServers(_hostAppSettings.token, false, true)
        }
    }

    function recheckAuthToken() {
        if (!settingsWindow.isTestEnvironment && _hostAppSettings && _hostAppSettings.token && _hostAppSettings.token !== "") {
            settingsWindow.requestServers(_hostAppSettings.token, false, false);
        }
    }
    property PlexModel allLibrariesModel: null
    property alias librariesTabCol: librariesTabCol
    property var systemIntegration: null
    
    property var discoveredServers: []
    property var localServersList: []
    property bool _localServersArePreview: false
    property var _savedServersSnapshot: []
    property var appSettings: null
    property var connectionManager: null
    readonly property var _hostAppSettings: settingsWindow.appSettings ? settingsWindow.appSettings : ((settingsWindow.rootApp && settingsWindow.rootApp.appSettings) ? settingsWindow.rootApp.appSettings : null)
    readonly property var _hostConnectionManager: settingsWindow.connectionManager ? settingsWindow.connectionManager : ((settingsWindow.rootApp && settingsWindow.rootApp.controller && settingsWindow.rootApp.controller.connectionManager) ? settingsWindow.rootApp.controller.connectionManager : null)

    function _readPersistedServerList() {
        try {
            var parsed = JSON.parse((settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.serverList) ? settingsWindow._hostAppSettings.serverList : "[]");
            return Array.isArray(parsed) ? parsed : [];
        } catch(e) {
            return [];
        }
    }

    function isPrivateIpv4(addr) {
        return PlexUrlHelper.isPrivateIpv4(addr);
    }

    Component.onCompleted: {
        if (settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.token && settingsWindow._hostAppSettings.token !== "") {
            if (!settingsWindow.isTestEnvironment) {
                settingsWindow.requestServers(settingsWindow._hostAppSettings.token, false, false);
            } else {
                if (settingsWindow._hostAppSettings.token === "fake_test_token_for_auto_fetch") {
                    settingsWindow.connectionState = -1;
                }
            }
        }
    }

    function openTab(tabIndex, serverUrl, token) {
        if (tabIndex !== undefined) {
            settingsSidebarColumn.settingsTab = tabIndex
        } else {
            settingsSidebarColumn.settingsTab = 0
        }
        
        tokenField.text = settingsWindow._hostAppSettings ? settingsWindow._hostAppSettings.token : ""
        
        var persisted = settingsWindow._readPersistedServerList();
        settingsWindow._savedServersSnapshot = persisted;
        settingsWindow.localServersList = persisted;
        settingsWindow._localServersArePreview = false;

        if (settingsWindow.authTokenExpired) {
            connectionState = -1
            connectionError = settingsWindow.authErrorMessage
            _connectionErrorRaw = true
        } else {
            connectionState = 0
            connectionError = ""
            _connectionErrorRaw = false
        }
        visible = true

        if (settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.token && settingsWindow._hostAppSettings.token !== "") {
            if (!settingsWindow.isTestEnvironment) {
                if (!settingsWindow.authTokenExpired) {
                    settingsWindow.requestServers(settingsWindow._hostAppSettings.token, false, false);
                }
            } else {
                if (settingsWindow._hostAppSettings.token === "fake_test_token_for_auto_fetch") {
                    settingsWindow.connectionState = -1;
                }
            }
        }
    }

    function closeSettings() {
        visible = false
    }

    function getLibraryIcon(type) {
        if (type === "movie") return "🎬"
        if (type === "show") return "📺"
        if (type === "artist") return "🎵"
        if (type === "photo") return "📷"
        return "📁"
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: {}
    }

    function applyAccountToken(token) {
        var trimmedToken = (token || "").trim()
        var currentToken = (settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.token) ? String(settingsWindow._hostAppSettings.token).trim() : ""
        var tokenChanged = !!(settingsWindow._hostAppSettings && trimmedToken !== currentToken)
        if (tokenChanged) {
            settingsWindow.authTokenExpired = false
            settingsWindow.authErrorMessage = ""
            settingsWindow._connectionErrorRaw = false
            settingsWindow.connectionState = 0
            settingsWindow.connectionError = ""
        }
        if (tokenChanged || trimmedToken === "") {
            settingsWindow._savedServersSnapshot = []
            settingsWindow.localServersList = []
            settingsWindow._localServersArePreview = false
            if (settingsWindow._hostAppSettings) {
                settingsWindow._hostAppSettings.serverList = "[]"
                settingsWindow._hostAppSettings.serverUrl = ""
            }
            if (settingsWindow.rootApp && settingsWindow.rootApp.controller && typeof settingsWindow.rootApp.controller.clearActiveSession === "function") {
                settingsWindow.rootApp.controller.clearActiveSession(true)
            }
        } else if (settingsWindow._localServersArePreview) {
            settingsWindow.localServersList = settingsWindow._savedServersSnapshot
            settingsWindow._localServersArePreview = false
        }
        if (settingsWindow._hostAppSettings) settingsWindow._hostAppSettings.token = trimmedToken
        return { trimmedToken: trimmedToken, tokenChanged: tokenChanged }
    }

    function _syncEnabledLibrariesTokens(tokenByServer) {
        var libsChanged = false
        try {
            var libs = JSON.parse((settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.enabledLibraries) ? settingsWindow._hostAppSettings.enabledLibraries : "{}")
            if (libs && typeof libs === "object") {
                var libKeys = Object.keys(libs)
                for (var li = 0; li < libKeys.length; li++) {
                    var libEntry = libs[libKeys[li]]
                    if (!libEntry) continue
                    var nextTok = (libEntry.serverName && tokenByServer && Object.prototype.hasOwnProperty.call(tokenByServer, libEntry.serverName)) ? tokenByServer[libEntry.serverName] : ""
                    if (nextTok !== "") {
                        if (libEntry.hasOwnProperty("serverToken") && libEntry.serverToken !== nextTok) {
                            libEntry.serverToken = nextTok
                            libsChanged = true
                        }
                    } else if (libEntry.hasOwnProperty("serverToken")) {
                        delete libEntry.serverToken
                        libsChanged = true
                    }
                }
                if (libsChanged && settingsWindow._hostAppSettings) {
                    settingsWindow._hostAppSettings.enabledLibraries = JSON.stringify(libs)
                }
            }
        } catch (e) {
            console.warn("[Settings] Failed to refresh enabledLibraries tokens:", e)
        }
        return libsChanged
    }

    PlexAuth {
        id: plexAuth
        objectName: "plexAuth"
        onTokenReceived: function(token) {
            var result = settingsWindow.applyAccountToken(token)
            tokenField.text = result.trimmedToken
            if (result.trimmedToken !== "") {
                settingsWindow.requestServers(result.trimmedToken, false, true)
            }
        }
        onAuthTokenExpired: function(errorMsg) {
            var isUnsavedPreview = settingsWindow._fetchIsUnsavedPreview
            settingsWindow._fetchIsUnsavedPreview = false
            settingsWindow._connectionErrorRaw = true
            settingsWindow.connectionError = errorMsg
            settingsWindow.connectionState = -1
            if (isUnsavedPreview) {
                settingsWindow.resumePendingSavedRefreshIfNeeded()
                return
            }
            settingsWindow._refreshPendingStartup = false
            var wasExpired = settingsWindow.authTokenExpired
            settingsWindow.authTokenExpired = true
            settingsWindow.authErrorMessage = errorMsg
            if (!wasExpired) {
                settingsWindow.authLoginFailed(errorMsg)
            }
        }
        onServersFetchError: function(errorMsg) {
            var isUnsavedPreview = settingsWindow._fetchIsUnsavedPreview
            var wasPendingStartup = settingsWindow._refreshPendingStartup
            settingsWindow._fetchIsUnsavedPreview = false
            console.error("Plex Servers Fetch Error: " + errorMsg)
            settingsWindow._connectionErrorRaw = false
            settingsWindow.connectionError = errorMsg
            settingsWindow.connectionState = -1
            if (isUnsavedPreview) {
                settingsWindow.resumePendingSavedRefreshIfNeeded()
                return
            }
            settingsWindow._refreshPendingStartup = false
            if (wasPendingStartup) {
                settingsWindow.authLoginFailed(errorMsg)
            }
        }
        onAuthError: function(errorMsg) {
            console.error("Plex Auth Error: " + errorMsg)
            settingsWindow._connectionErrorRaw = true
            settingsWindow.connectionError = errorMsg
            settingsWindow.connectionState = -1
        }
        onPinCodeChanged: {
            if (plexAuth.pinCode !== "") {
                var authUrl = "https://app.plex.tv/auth#?clientID=" + encodeURIComponent(plexAuth.clientId) + "&code=" + encodeURIComponent(plexAuth.pinCode) + "&context[device][product]=Flex%20Player"
                Qt.openUrlExternally(authUrl)
            }
        }
        onServersReceived: function(servers) {
            var wasExpired = settingsWindow.authTokenExpired
            var isUnsavedPreview = settingsWindow._fetchIsUnsavedPreview
            var forceStartup = isUnsavedPreview ? false : settingsWindow._refreshPendingStartup
            settingsWindow._fetchIsUnsavedPreview = false
            if (!isUnsavedPreview) {
                settingsWindow._refreshPendingStartup = false
                settingsWindow.authTokenExpired = false
                settingsWindow.authErrorMessage = ""
                settingsWindow._connectionErrorRaw = false
                settingsWindow.connectionState = 0
                settingsWindow.connectionError = ""
            } else if (!settingsWindow.authTokenExpired) {
                settingsWindow._connectionErrorRaw = false
                settingsWindow.connectionState = 0
                settingsWindow.connectionError = ""
            }
            if (servers.length === 0) {
                settingsWindow._connectionErrorRaw = true
                settingsWindow.connectionError = "No Plex servers found on this account."
                settingsWindow.connectionState = 3
                if (isUnsavedPreview) {
                    settingsWindow.resumePendingSavedRefreshIfNeeded()
                } else {
                    settingsWindow._savedServersSnapshot = []
                    localServersList = []
                    settingsWindow._localServersArePreview = false
                    discoveredServers = []
                    if (settingsWindow._hostAppSettings) {
                        settingsWindow._hostAppSettings.serverList = "[]"
                    }
                    settingsWindow._syncEnabledLibrariesTokens({})
                }
                return
            }
            
            var currentList = []
            try { currentList = JSON.parse((settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.serverList) ? settingsWindow._hostAppSettings.serverList : "[]") } catch(e) { currentList = [] }
            
            var updatedList = []
            var serverTokensChanged = false
            for (var i = 0; i < servers.length; i++) {
                var s = servers[i]
                var existing = currentList.find(function(item) { return item.name === s.name })
                if (!existing || existing.accessToken !== s.accessToken) {
                    serverTokensChanged = true
                }
                updatedList.push({
                    name: s.name,
                    product: s.product,
                    connections: s.connections,
                    accessToken: s.accessToken,
                    owned: s.owned,
                    sourceTitle: s.sourceTitle,
                    enabled: existing ? existing.enabled : true
                })
            }

            if (isUnsavedPreview) {
                if (!settingsWindow._localServersArePreview) {
                    settingsWindow._savedServersSnapshot = settingsWindow._readPersistedServerList()
                }
                settingsWindow._localServersArePreview = true
                localServersList = updatedList
                discoveredServers = servers
                settingsWindow.resumePendingSavedRefreshIfNeeded()
                return
            }

            settingsWindow._savedServersSnapshot = updatedList
            localServersList = updatedList
            settingsWindow._localServersArePreview = false
            discoveredServers = servers
            
            if (settingsWindow._hostAppSettings) {
                settingsWindow._hostAppSettings.serverList = JSON.stringify(updatedList)
            }
            var tokenByServer = Object.create(null)
            for (var ti = 0; ti < updatedList.length; ti++) {
                var srvTok = (updatedList[ti].accessToken !== undefined && updatedList[ti].accessToken !== null)
                    ? String(updatedList[ti].accessToken).trim()
                    : ""
                if (srvTok !== "") {
                    tokenByServer[updatedList[ti].name] = srvTok
                }
            }
            var libsChanged = settingsWindow._syncEnabledLibrariesTokens(tokenByServer)
            var enabledServers = updatedList.filter(function(s) { return s && s.enabled && s.name && String(s.name).trim() !== "" });
            var primarySrv = enabledServers.length > 0 ? enabledServers[0] : null
            var primarySrvTok = (primarySrv && primarySrv.accessToken !== undefined && primarySrv.accessToken !== null) ? String(primarySrv.accessToken).trim() : ""
            var primaryOwned = primarySrv ? PlexUrlHelper.isOwnedServer(primarySrv) : false
            var fallbackTok = primarySrvTok !== ""
                ? primarySrvTok
                : (primaryOwned && settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.token ? String(settingsWindow._hostAppSettings.token).trim() : "")
            try {
                var savedPlaylist = JSON.parse((settingsWindow._hostAppSettings && settingsWindow._hostAppSettings.defaultPlaylist) ? settingsWindow._hostAppSettings.defaultPlaylist : "[]")
                if (Array.isArray(savedPlaylist)) {
                    var playlistChanged = false
                    for (var pi = 0; pi < savedPlaylist.length; pi++) {
                        var track = savedPlaylist[pi]
                        if (track && track.mediaUrl && settingsWindow._hostAppSettings) {
                            var freshTrackUrl = PlexUrlHelper.refreshMediaUrlToken(
                                track.mediaUrl,
                                settingsWindow._hostAppSettings.serverList,
                                settingsWindow._hostAppSettings.serverUrl,
                                fallbackTok,
                                null
                            )
                            if (freshTrackUrl !== track.mediaUrl) {
                                track.mediaUrl = freshTrackUrl
                                playlistChanged = true
                            }
                        }
                    }
                    if (playlistChanged && settingsWindow._hostAppSettings) {
                        settingsWindow._hostAppSettings.defaultPlaylist = JSON.stringify(savedPlaylist)
                    }
                }
            } catch (e) {
                console.warn("[Settings] Failed to refresh defaultPlaylist tokens:", e)
            }
            var shouldRunStartup = wasExpired || serverTokensChanged || libsChanged || forceStartup
            if (!settingsWindow.isTestEnvironment && shouldRunStartup && settingsWindow.rootApp && typeof settingsWindow.rootApp.startupLogic === "function") {
                settingsWindow.rootApp.startupLogic()
                if (settingsWindow.visible && enabledServers.length > 0 && settingsWindow._hostConnectionManager) {
                    var activeNode = settingsWindow._hostConnectionManager.getServer(enabledServers[0].name)
                    if (activeNode) {
                        currentlyTestingNode = activeNode
                        if (activeNode.isResolving) {
                            settingsWindow.connectionState = 1
                            discoverStatusText.text = "Testing connection to " + enabledServers[0].name + "..."
                        } else if (activeNode.isOnline) {
                            settingsWindow.connectionState = 2
                            discoverStatusText.text = enabledServers[0].name + ": Connected to " + activeNode.activeUrl
                        }
                    }
                }
            } else {
                if (settingsWindow.isTestEnvironment && settingsWindow._hostConnectionManager && settingsWindow._hostAppSettings && typeof settingsWindow._hostConnectionManager.syncServers === "function") {
                    settingsWindow._hostConnectionManager.syncServers(settingsWindow._hostAppSettings.serverList, settingsWindow._hostAppSettings.token)
                }
                if (settingsWindow.visible && enabledServers.length > 0) {
                    testAndSetBestConnection(enabledServers[0])
                }
            }
        }
    }

    property var currentlyTestingNode: null

    function testAndSetBestConnection(serverData) {
        settingsWindow._connectionErrorRaw = false
        settingsWindow.connectionState = 1
        discoverStatusText.text = "Testing connection to " + serverData.name + "..."
        
        var node = settingsWindow._hostConnectionManager ? settingsWindow._hostConnectionManager.getServer(serverData.name) : null;
        if (node) {
            currentlyTestingNode = node;
            node.forceProbe();
        } else {
            discoverStatusText.text = "Server node not found.";
            settingsWindow.connectionState = 3;
        }
    }

    Connections {
        target: currentlyTestingNode
        function onResolutionFinished(success) {
            var sName = currentlyTestingNode ? currentlyTestingNode.name : "Server";
            if (success) {
                settingsWindow.connectionState = 2
                discoverStatusText.text = sName + ": Connected to " + currentlyTestingNode.activeUrl
            } else {
                settingsWindow.connectionState = 3
                settingsWindow.connectionError = sName + ": Could not reach server."
                discoverStatusText.text = sName + ": Connection failed."
            }
            currentlyTestingNode = null;
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Sidebar
        Rectangle {
            Layout.preferredWidth: 250
            Layout.fillHeight: true
            color: "#151515"

            ColumnLayout {
                id: settingsSidebarColumn; objectName: "settingsSidebarColumn"
                anchors.fill: parent
                anchors.margins: 20
                spacing: 15

                Button {
                    id: settingsBackButton
                    text: "← Back"
                    Layout.alignment: Qt.AlignLeft
                    contentItem: Text {
                        text: settingsBackButton.text
                        color: settingsBackButton.hovered ? Theme.accent : "white"
                        font.pixelSize: 22
                        font.bold: true
                    }
                    background: Rectangle { color: "transparent" }
                    onClicked: closeSettings()
                }

                Item { Layout.preferredHeight: 20 }

                property int settingsTab: 0

                Repeater {
                    model: ["Login Configuration", "Manage Libraries", "Hotkeys", "Playback", "Appearance"]
                    delegate: Button {
                        text: modelData
                        objectName: "settingsTab" + index
                        Layout.fillWidth: true
                        contentItem: Text {
                            text: parent.text
                            color: settingsSidebarColumn.settingsTab === index ? Theme.accent : "white"
                            font.pixelSize: 18
                            font.bold: settingsSidebarColumn.settingsTab === index
                        }
                        background: Rectangle { color: "transparent" }
                        onClicked: settingsSidebarColumn.settingsTab = index
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }

        // Main Content Area
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "transparent"

            StackLayout {
                anchors.fill: parent
                anchors.margins: 40
                currentIndex: settingsSidebarColumn.settingsTab

                // TAB 0: Login
                SettingsLoginTab {
                    id: loginTab
                    appSettings: settingsWindow._hostAppSettings
                    connectionManager: settingsWindow._hostConnectionManager
                    plexAuth: plexAuth
                    localServersList: settingsWindow.localServersList
                    isPreviewList: settingsWindow._localServersArePreview
                    authTokenExpired: settingsWindow.authTokenExpired
                    connectionState: settingsWindow.connectionState
                    connectionError: settingsWindow.connectionError
                    connectionErrorRaw: settingsWindow._connectionErrorRaw
                    onTokenEdited: settingsWindow.connectionState = 0
                    onRefreshServersRequested: function(token, isUnsavedPreview) {
                        settingsWindow.requestServers(token, isUnsavedPreview, false)
                    }
                    onServerListUpdated: function(updatedList) {
                        if (!settingsWindow._localServersArePreview) {
                            settingsWindow._savedServersSnapshot = updatedList
                            settingsWindow.localServersList = updatedList
                        }
                    }
                    onTestServerRequested: function(serverData) {
                        if (settingsWindow._localServersArePreview) return
                        settingsWindow.testAndSetBestConnection(serverData)
                    }
                    onCloseRequested: closeSettings()
                    onSaveRequested: function(token) {
                        var result = settingsWindow.applyAccountToken(token)
                        var trimmedToken = result.trimmedToken
                        var tokenChanged = result.tokenChanged
                        closeSettings()
                        if (!isTestEnvironment) {
                            if (tokenChanged && trimmedToken !== "") {
                                settingsWindow.requestServers(trimmedToken, false, true)
                            } else {
                                if (tokenChanged) {
                                    settingsWindow.requestServers("", false, false)
                                }
                                if (trimmedToken !== "" && settingsWindow.rootApp && typeof settingsWindow.rootApp.startupLogic === "function") {
                                    settingsWindow.rootApp.startupLogic()
                                } else if (trimmedToken === "" && settingsWindow.rootApp && settingsWindow.rootApp.controller && typeof settingsWindow.rootApp.controller.openSettings === "function") {
                                    settingsWindow.rootApp.controller.openSettings()
                                }
                            }
                        }
                    }
                }

                // TAB 1: Libraries
                SettingsLibrariesTab {
                    id: librariesTabCol
                    appSettings: settingsWindow._hostAppSettings
                    connectionManager: settingsWindow._hostConnectionManager
                    allLibrariesModel: settingsWindow.allLibrariesModel
                    localServersList: settingsWindow._localServersArePreview ? settingsWindow._savedServersSnapshot : settingsWindow.localServersList
                    rootApp: settingsWindow.rootApp
                    onCloseRequested: closeSettings()
                    onApplyLibrariesRequested: {
                        closeSettings()
                        if (!isTestEnvironment && settingsWindow.rootApp && typeof settingsWindow.rootApp.startupLogic === "function") {
                            settingsWindow.rootApp.startupLogic()
                        }
                    }
                }

                // TAB 2: Hotkeys
                SettingsHotkeysTab {
                    appSettings: settingsWindow._hostAppSettings
                    onBindActionRequested: function(actionId) {
                        hotkeyOverlay.actionToBind = actionId
                        hotkeyOverlay.visible = true
                        hotkeyOverlay.forceActiveFocus()
                    }
                }

                // TAB 3: Playback
                SettingsPlaybackTab {
                    appSettings: settingsWindow._hostAppSettings
                    systemIntegration: settingsWindow.systemIntegration
                    onRunHdrCommandRequested: function(command) {
                        if (settingsWindow.rootApp && typeof settingsWindow.rootApp.runHdrCommand === "function") {
                            settingsWindow.rootApp.runHdrCommand(command)
                        }
                    }
                }

                // TAB 4: Appearance
                SettingsAppearanceTab {
                    appSettings: settingsWindow._hostAppSettings
                }
            }
        }
    }

    // Overlays & Popups
    Rectangle {
        id: pinOverlay
        objectName: "pinOverlay"
        anchors.fill: parent
        color: "#E6000000"
        z: 100
        visible: plexAuth.isPolling
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent
            spacing: 30
            Text { 
                text: "Authenticating..."
                color: "white"
                font.pixelSize: 36
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                anchors.horizontalCenter: parent.horizontalCenter 
            }
            Text { 
                text: "A secure browser window has opened.<br>Please sign in to Plex to continue."
                color: "gray"
                font.pixelSize: 24
                horizontalAlignment: Text.AlignHCenter
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.RichText 
            }
            FlexButton {
                variant: "secondary"
                text: "Cancel"
                anchors.horizontalCenter: parent.horizontalCenter
                minWidth: 160
                implicitHeight: 48
                font.pixelSize: 18
                onClicked: plexAuth.cancelLogin()
            }
        }
    }

    Rectangle {
        id: hotkeyOverlay
        objectName: "hotkeyOverlay"
        anchors.fill: parent
        color: "#E6000000"
        visible: false
        z: 200
        property string actionToBind: ""
        focus: visible
        function bindKey(newKey) {
            if (!newKey || newKey === "" || !settingsWindow._hostAppSettings) return
            var s = settingsWindow._hostAppSettings
            if (actionToBind === "refresh") s.refreshHotkey = newKey
            else if (actionToBind === "fullscreen") s.fullscreenHotkey = newKey
            else if (actionToBind === "playpause") s.playPauseHotkey = newKey
            else if (actionToBind === "volup") s.volumeUpHotkey = newKey
            else if (actionToBind === "voldown") s.volumeDownHotkey = newKey
            else if (actionToBind === "mUp") s.musicUpHotkey = newKey
            else if (actionToBind === "mDown") s.musicDownHotkey = newKey
            else if (actionToBind === "mSelAll") s.musicSelectAllHotkey = newKey
            else if (actionToBind === "mDel") s.musicDeleteHotkey = newKey
            else if (actionToBind === "mSDown") s.musicShiftDownHotkey = newKey
            else if (actionToBind === "mSUp") s.musicShiftUpHotkey = newKey
            else if (actionToBind === "mPP") s.musicPlayPauseHotkey = newKey
            visible = false
        }
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta) return
            if (event.key === Qt.Key_Escape) { hotkeyOverlay.visible = false; event.accepted = true; return }
            var keyStr = ""
            if (event.modifiers & Qt.ControlModifier) keyStr += "Ctrl+"
            if (event.modifiers & Qt.AltModifier) keyStr += "Alt+"
            if (event.modifiers & Qt.ShiftModifier) keyStr += "Shift+"
            if (event.modifiers & Qt.MetaModifier) keyStr += "Meta+"
            var baseKey = ""
            if (event.key === Qt.Key_Space) baseKey = "Space"
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) baseKey = "Return"
            else if (event.key === Qt.Key_Tab) baseKey = "Tab"
            else if (event.key === Qt.Key_Backspace) baseKey = "Backspace"
            else if (event.key === Qt.Key_Delete) baseKey = "Delete"
            else if (event.key === Qt.Key_Up) baseKey = "Up"
            else if (event.key === Qt.Key_Down) baseKey = "Down"
            else if (event.key === Qt.Key_Left) baseKey = "Left"
            else if (event.key === Qt.Key_Right) baseKey = "Right"
            else if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35) baseKey = "F" + (event.key - Qt.Key_F1 + 1)
            else if (event.key >= 0x20 && event.key <= 0x0ff) baseKey = String.fromCharCode(event.key).toUpperCase()
            else if (event.text !== "") baseKey = event.text.toUpperCase()
            if (baseKey === "") return
            bindKey(keyStr + baseKey)
            event.accepted = true
        }
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent
            spacing: 20
            Text { 
                text: "Listening for key press..."
                color: "white"
                font.pixelSize: 32
                font.bold: true
                anchors.horizontalCenter: parent.horizontalCenter 
            }
            Text { 
                text: "Press any key to assign it to this action.\nPress ESC to cancel."
                color: "gray"
                font.pixelSize: 18
                horizontalAlignment: Text.AlignHCenter
                anchors.horizontalCenter: parent.horizontalCenter 
            }
            FlexButton {
                objectName: "cancelHotkeyBtn"
                variant: "secondary"
                text: "Cancel"
                anchors.horizontalCenter: parent.horizontalCenter
                minWidth: 120
                onClicked: { hotkeyOverlay.visible = false }
            }
        }
    }




}
