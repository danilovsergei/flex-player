import flex.plex 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "PlexUrlHelper.js" as PlexUrlHelper

Rectangle {
    id: settingsWindow
    readonly property var _hostRootApp: (typeof rootApp !== "undefined" && rootApp)
        ? rootApp
        : ((typeof mainWindow !== "undefined" && mainWindow) ? mainWindow : null)
    property bool isTestEnvironment: !!(_hostRootApp && _hostRootApp.isTestMode)
    objectName: "settingsWindow"
    anchors.fill: parent
    color: "#1e1e1e"
    visible: false
    z: 999

    property int connectionState: 0
    property string connectionError: ""
    property bool authTokenExpired: false
    property string authErrorMessage: ""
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
    property var collectionsModel: null
    
    property var discoveredServers: []
    property var localServersList: []
    readonly property var _hostAppSettings: typeof appSettings !== "undefined" ? appSettings : null
    readonly property var _hostConnectionManager: typeof connectionManager !== "undefined" ? connectionManager : null

    function isPrivateIpv4(addr) {
        return PlexUrlHelper.isPrivateIpv4(addr);
    }

    Component.onCompleted: {
        if (appSettings.token && appSettings.token !== "") {
            if (!settingsWindow.isTestEnvironment) {
                settingsWindow.requestServers(appSettings.token, false, false);
            } else {
                if (appSettings.token === "fake_test_token_for_auto_fetch") {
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
        
        tokenField.text = appSettings.token
        
        try {
            settingsWindow.localServersList = JSON.parse(appSettings.serverList || "[]");
        } catch(e) {
            settingsWindow.localServersList = [];
        }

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

        if (appSettings.token && appSettings.token !== "") {
            if (!settingsWindow.isTestEnvironment) {
                if (!settingsWindow.authTokenExpired) {
                    settingsWindow.requestServers(appSettings.token, false, false);
                }
            } else {
                if (appSettings.token === "fake_test_token_for_auto_fetch") {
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

    PlexAuth {
        id: plexAuth
        objectName: "plexAuth"
        onTokenReceived: function(token) {
            settingsWindow.authTokenExpired = false
            settingsWindow.authErrorMessage = ""
            settingsWindow._connectionErrorRaw = false
            settingsWindow.connectionState = 0
            settingsWindow.connectionError = ""
            tokenField.text = token
            if (!settingsWindow.isTestEnvironment) {
                appSettings.token = token
                settingsWindow.requestServers(token, false, true)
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
                var authUrl = "https://app.plex.tv/auth#?clientID=" + plexAuth.clientId + "&code=" + plexAuth.pinCode + "&context[device][product]=Flex%20Player"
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
            console.log("[Settings] Received " + servers.length + " servers from Plex");
            if (servers.length === 0) {
                settingsWindow._connectionErrorRaw = true
                settingsWindow.connectionError = "No Plex servers found on this account."
                settingsWindow.connectionState = 3
                if (isUnsavedPreview) {
                    settingsWindow.resumePendingSavedRefreshIfNeeded()
                }
                return
            }
            
            var currentList = []
            try { currentList = JSON.parse(appSettings.serverList || "[]") } catch(e) { currentList = [] }
            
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

            localServersList = updatedList
            discoveredServers = servers
            if (isUnsavedPreview) {
                settingsWindow.resumePendingSavedRefreshIfNeeded()
                return
            }
            
            appSettings.serverList = JSON.stringify(updatedList)
            var tokenByServer = {}
            for (var ti = 0; ti < updatedList.length; ti++) {
                if (updatedList[ti].accessToken) {
                    tokenByServer[updatedList[ti].name] = updatedList[ti].accessToken
                }
            }
            var libsChanged = false
            try {
                var libs = JSON.parse(appSettings.enabledLibraries || "{}")
                if (libs && typeof libs === "object") {
                    var libKeys = Object.keys(libs)
                    for (var li = 0; li < libKeys.length; li++) {
                        var libEntry = libs[libKeys[li]]
                        if (libEntry && libEntry.serverName && tokenByServer[libEntry.serverName] && libEntry.serverToken !== tokenByServer[libEntry.serverName]) {
                            libEntry.serverToken = tokenByServer[libEntry.serverName]
                            libsChanged = true
                        }
                    }
                    if (libsChanged) {
                        appSettings.enabledLibraries = JSON.stringify(libs)
                    }
                }
            } catch (e) {
                console.warn("[Settings] Failed to refresh enabledLibraries tokens:", e)
            }
            try {
                var savedPlaylist = JSON.parse(appSettings.defaultPlaylist || "[]")
                if (Array.isArray(savedPlaylist)) {
                    var playlistChanged = false
                    for (var pi = 0; pi < savedPlaylist.length; pi++) {
                        var track = savedPlaylist[pi]
                        if (track && track.mediaUrl) {
                            var freshTrackUrl = PlexUrlHelper.refreshMediaUrlToken(
                                track.mediaUrl,
                                appSettings.serverList,
                                appSettings.serverUrl,
                                appSettings.token,
                                null
                            )
                            if (freshTrackUrl !== track.mediaUrl) {
                                track.mediaUrl = freshTrackUrl
                                playlistChanged = true
                            }
                        }
                    }
                    if (playlistChanged) {
                        appSettings.defaultPlaylist = JSON.stringify(savedPlaylist)
                    }
                }
            } catch (e) {
                console.warn("[Settings] Failed to refresh defaultPlaylist tokens:", e)
            }
            var enabledServers = updatedList.filter(function(s) { return s.enabled });
            var shouldRunStartup = wasExpired || serverTokensChanged || libsChanged || forceStartup
            if (!settingsWindow.isTestEnvironment && shouldRunStartup && typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.startupLogic === "function") {
                mainWindow.startupLogic()
                if (settingsWindow.visible && enabledServers.length > 0 && typeof connectionManager !== "undefined" && connectionManager) {
                    var activeNode = connectionManager.getServer(enabledServers[0].name)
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
                if (settingsWindow.isTestEnvironment && typeof connectionManager !== "undefined" && connectionManager && typeof connectionManager.syncServers === "function") {
                    connectionManager.syncServers(appSettings.serverList, appSettings.token)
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
        
        var node = connectionManager.getServer(serverData.name);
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
                ColumnLayout {
                    spacing: 25
                    
                    Text {
                        text: "Login Configuration"
                        color: "white"
                        font.pixelSize: 32
                        font.bold: true
                        Layout.bottomMargin: 10
                    }

                    ColumnLayout {
                        spacing: 8
                        Text { text: "Plex API Token"; color: "#9A9A9A"; font.pixelSize: 14 }
                        RowLayout {
                            spacing: 15
                            TextField {
                                id: tokenField
                                objectName: "tokenField"
                                Layout.preferredWidth: 450
                                placeholderText: "Paste your Plex token here"
                                placeholderTextColor: "#9A9A9A"
                                text: appSettings.token
                                color: "white"
                                font.pixelSize: 16
                                background: Rectangle {
                                    color: "#2e2e2e"
                                    radius: 8
                                    border.width: 1
                                    border.color: tokenField.activeFocus ? Theme.accent : (settingsWindow.authTokenExpired ? Theme.danger : "#666666")
                                }
                                leftPadding: 15
                                rightPadding: 15
                                topPadding: 10
                                bottomPadding: 10
                                onTextEdited: settingsWindow.connectionState = 0
                            }
                            FlexButton {
                                objectName: "getFromPlexButton"
                                variant: "primary"
                                text: "Login with Plex"
                                minWidth: 160
                                implicitHeight: 44
                                onClicked: plexAuth.requestPin()
                            }
                        }
                    }

                    ColumnLayout {
                        spacing: 15
                        Layout.topMargin: 10
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "Servers"; color: "white"; font.pixelSize: 22; font.bold: true; Layout.fillWidth: true }
                            Button {
                                text: "🔄 Refresh"
                                visible: tokenField.text !== ""
                                hoverEnabled: true
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                onClicked: settingsWindow.requestServers(tokenField.text, tokenField.text !== appSettings.token, false)
                                background: Rectangle { color: "transparent" }
                                contentItem: Text {
                                    text: parent.text
                                    color: parent.hovered ? Theme.accentHover : Theme.accent
                                    font.pixelSize: 14
                                    font.bold: true
                                }
                            }
                        }
                        
                        ListView {
                            id: serverCheckList
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(localServersList.length * 50 + 10, 300)
                            model: localServersList
                            clip: true
                            delegate: RowLayout {
                                    Component.onCompleted: console.log("[Settings] Created library delegate: " + model.title)
                                width: serverCheckList.width
                                height: 45
                                spacing: 15
                                FlexCheckBox {
                                    checked: modelData.enabled
                                    onClicked: {
                                        var list = JSON.parse(appSettings.serverList || "[]")
                                        for (var i = 0; i < list.length; i++) {
                                            if (list[i].name === modelData.name) {
                                                list[i].enabled = checked
                                            }
                                        }
                                        appSettings.serverList = JSON.stringify(list)
                                        localServersList = list
                                    }
                                }
                                property var serverNode: typeof connectionManager !== "undefined" ? connectionManager.getServer(modelData.name) : null
                                property bool isOffline: serverNode ? !serverNode.isOnline : false
                                Text { text: "🖥️ " + modelData.name + (isOffline ? " ❌" : ""); color: isOffline ? "#888" : "white"; font.pixelSize: 18; Layout.fillWidth: true }
                                FlexButton {
                                    variant: "secondary"
                                    text: "Test"
                                    minWidth: 80
                                    implicitHeight: 32
                                    font.pixelSize: 13
                                    buttonRadius: 6
                                    onClicked: testAndSetBestConnection(modelData)
                                }
                            }
                        }


                    }

                    Text {
                        id: discoverStatusText
                        objectName: "discoverStatusText"
                        text: ""
                        color: Theme.accent
                        font.pixelSize: 14
                        visible: text !== ""
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        visible: settingsWindow.connectionState !== 0
                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            color: settingsWindow.connectionState === 1 ? Theme.accent : (settingsWindow.connectionState === 2 ? Theme.success : Theme.danger)
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: settingsWindow.connectionState === 1
                                ? "Connecting..."
                                : (settingsWindow.connectionState === 2
                                    ? "Connection Successful!"
                                    : (settingsWindow._connectionErrorRaw
                                        ? settingsWindow.connectionError
                                        : "Connection Failed: " + settingsWindow.connectionError))
                            color: "white"
                            font.pixelSize: 14
                        }
                    }

                    TextField { id: serverUrlField; objectName: "serverUrlField"; visible: false; text: appSettings.serverUrl }

                    RowLayout {
                        Layout.topMargin: 20
                        spacing: 15
                        FlexButton {
                            variant: "secondary"
                            text: "Cancel"
                            minWidth: 120
                            onClicked: closeSettings()
                        }
                        FlexButton {
                            id: saveSettingsButton
                            objectName: "saveSettingsButton"
                            variant: "primary"
                            text: "Save & Apply"
                            minWidth: 160
                            onClicked: {
                                var tokenChanged = (tokenField.text !== appSettings.token)
                                if (tokenChanged) {
                                    settingsWindow.authTokenExpired = false
                                    settingsWindow.authErrorMessage = ""
                                    settingsWindow._connectionErrorRaw = false
                                    settingsWindow.connectionState = 0
                                    settingsWindow.connectionError = ""
                                }
                                appSettings.token = tokenField.text
                                closeSettings()
                                if (!isTestEnvironment) {
                                    if (tokenChanged && tokenField.text !== "") {
                                        settingsWindow.requestServers(tokenField.text, false, true)
                                    } else {
                                        if (tokenChanged) {
                                            settingsWindow.requestServers("", false, false)
                                        }
                                        mainWindow.startupLogic()
                                    }
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

                // TAB 1: Libraries
                SettingsLibrariesTab {
                    id: librariesTabCol
                    appSettings: settingsWindow._hostAppSettings
                    connectionManager: settingsWindow._hostConnectionManager
                    allLibrariesModel: settingsWindow.allLibrariesModel
                    localServersList: settingsWindow.localServersList
                    rootApp: settingsWindow._hostRootApp
                    onCloseRequested: closeSettings()
                    onApplyLibrariesRequested: {
                        closeSettings()
                        if (!isTestEnvironment) mainWindow.startupLogic()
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
                ColumnLayout {
                    spacing: 20
                    Text { text: "Playback Configuration"; color: "white"; font.pixelSize: 32; font.bold: true; Layout.bottomMargin: 10 }
                    
                    FlexCheckBox {
                        id: hdrEnableCheckbox
                        objectName: "hdrEnableCheckbox"
                        text: "Automatically Toggle system HDR on HDR movie playback"
                        checked: appSettings ? appSettings.autoToggleHdr : false
                        enabled: collectionsModel && (!collectionsModel.isFlatpak || collectionsModel.hasFlatpakSpawnPermission)
                        onCheckedChanged: { appSettings.autoToggleHdr = checked }
                    }
                    ColumnLayout {
                        visible: collectionsModel.isFlatpak && !collectionsModel.hasFlatpakSpawnPermission
                        spacing: 5
                        Layout.fillWidth: true
                        Text { 
                            text: "Flatpak permission required to enable automatic HDR. Run this command and **restart the application**:"
                            color: "#FF5252"
                            font.pixelSize: 13
                            font.bold: true 
                        }
                        TextField {
                            text: "flatpak override --user --talk-name=org.freedesktop.Flatpak io.github.danilovsergei.flex-player"
                            readOnly: true
                            selectByMouse: true
                            Layout.fillWidth: true
                            font.family: "Monospace"
                            font.pixelSize: 12
                            background: Rectangle { 
                                color: "#000000"
                                radius: 4
                                border.color: "#FF5252"
                                border.width: 1 
                            }
                            color: "#00FF00"
                            topPadding: 8
                            bottomPadding: 8
                            leftPadding: 10
                        }
                    }
                    FlexCheckBox {
                        id: singleClickPlaylistCheckbox
                        objectName: "singleClickPlaylistCheckbox"
                        text: "Single Click to add tracks to playlist"
                        checked: appSettings ? appSettings.singleClickToPlaylist : false
                        onCheckedChanged: { appSettings.singleClickToPlaylist = checked }
                    }
                    Text { text: "HDR Enable Command"; color: "#9A9A9A"; font.pixelSize: 14; Layout.topMargin: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 780
                        spacing: 10
                        TextField {
                            id: hdrEnableCommand
                            objectName: "hdrEnableCommand"
                            text: appSettings.hdrEnableCommand || "kscreen-doctor output.DP-1.hdr.enable"
                            color: "white"
                            font.pixelSize: 16
                            Layout.fillWidth: true
                            leftPadding: 12
                            rightPadding: 12
                            topPadding: 8
                            bottomPadding: 8
                            background: Rectangle {
                                color: "#2e2e2e"
                                radius: 6
                                border.width: 1
                                border.color: hdrEnableCommand.activeFocus ? Theme.accent : "#666666"
                            }
                            onTextChanged: { appSettings.hdrEnableCommand = text }
                        }
                        FlexButton {
                            objectName: "testHdrEnableButton"
                            variant: "secondary"
                            text: "Test"
                            minWidth: 80
                            implicitHeight: 36
                            font.pixelSize: 14
                            buttonRadius: 6
                            onClicked: mainWindow.runHdrCommand(hdrEnableCommand.text)
                        }
                    }
                    Text { text: "HDR Disable Command"; color: "#9A9A9A"; font.pixelSize: 14; Layout.topMargin: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 780
                        spacing: 10
                        TextField {
                            id: hdrDisableCommand
                            objectName: "hdrDisableCommand"
                            text: appSettings.hdrDisableCommand || "kscreen-doctor output.DP-1.hdr.disable"
                            color: "white"
                            font.pixelSize: 16
                            Layout.fillWidth: true
                            leftPadding: 12
                            rightPadding: 12
                            topPadding: 8
                            bottomPadding: 8
                            background: Rectangle {
                                color: "#2e2e2e"
                                radius: 6
                                border.width: 1
                                border.color: hdrDisableCommand.activeFocus ? Theme.accent : "#666666"
                            }
                            onTextChanged: { appSettings.hdrDisableCommand = text }
                        }
                        FlexButton {
                            objectName: "testHdrDisableButton"
                            variant: "secondary"
                            text: "Test"
                            minWidth: 80
                            implicitHeight: 36
                            font.pixelSize: 14
                            buttonRadius: 6
                            onClicked: mainWindow.runHdrCommand(hdrDisableCommand.text)
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
                // TAB 4: Appearance
                ColumnLayout {
                    spacing: 20
                    Text { text: "Appearance"; color: "white"; font.pixelSize: 32; font.bold: true; Layout.bottomMargin: 10 }
                    
                    Text { text: "Music Library:"; color: Theme.accent; font.pixelSize: 20; font.bold: true }
                    
                    FlexCheckBox {
                        id: minimizeSidebarCheckbox
                        objectName: "minimizeSidebarCheckbox"
                        text: "Minimize sidebar when switching to \"Music\" library"
                        checked: appSettings ? appSettings.minimizeSidebarOnMusic : false
                        onCheckedChanged: { appSettings.minimizeSidebarOnMusic = checked }
                    }

                    Text { text: "Album Details:"; color: Theme.accent; font.pixelSize: 20; font.bold: true; Layout.topMargin: 20 }
                    
                    RowLayout {
                        spacing: 15
                        Text {
                            text: "Keep album playlist always in:"
                            color: "white"
                            font.pixelSize: 16
                        }
                        FlexComboBox {
                            id: albumLayoutModeDropdown
                            objectName: "albumLayoutModeDropdown"
                            Layout.fillWidth: false
                            Layout.preferredWidth: 200
                            Layout.preferredHeight: 40
                            model: {
                                var v = [];
                                v.push("Auto (Responsive)");
                                v.push("Vertical");
                                v.push("Horizontal");
                                return v;
                            }
                            currentIndex: appSettings ? appSettings.albumLayoutMode : 0
                            onActivated: function(index) {
                                if (appSettings) {
                                    appSettings.albumLayoutMode = index;
                                }
                            }
                            font.pixelSize: 16
                            implicitWidth: 200
                        }
                    }

                    Text { text: "Scrolling:"; color: Theme.accent; font.pixelSize: 20; font.bold: true; Layout.topMargin: 20 }

                    RowLayout {
                        spacing: 15
                        Text {
                            text: "Scroll speed:"
                            color: "white"
                            font.pixelSize: 16
                        }
                        Slider {
                            id: posterScrollSpeedSlider
                            objectName: "posterScrollSpeedSlider"
                            from: appSettings ? appSettings.minPosterScrollSpeed : 300
                            to: appSettings ? appSettings.maxPosterScrollSpeed : 4000
                            stepSize: 100
                            snapMode: Slider.SnapAlways
                            function clampSpeed(raw) {
                                var def = appSettings ? appSettings.defaultPosterScrollSpeed : 1200
                                var v = (raw && raw > 0) ? Math.round(raw) : def
                                return Math.max(from, Math.min(to, v))
                            }
                            value: clampSpeed(appSettings ? appSettings.posterScrollSpeed : 1200)
                            Layout.preferredWidth: 260
                            implicitHeight: 36
                            hoverEnabled: true
                            Accessible.name: "Scroll speed"
                            Accessible.description: "Controls mouse wheel and keyboard hold scroll speed, " + posterScrollSpeedSlider.from + " to " + posterScrollSpeedSlider.to + " pixels per second"
                            HoverHandler {
                                cursorShape: posterScrollSpeedSlider.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                            Connections {
                                target: appSettings
                                function onPosterScrollSpeedChanged() {
                                    var clamped = posterScrollSpeedSlider.clampSpeed(appSettings.posterScrollSpeed)
                                    if (Math.round(posterScrollSpeedSlider.value) !== clamped) {
                                        posterScrollSpeedSlider.value = clamped
                                    }
                                }
                            }
                            onMoved: {
                                if (appSettings) {
                                    appSettings.posterScrollSpeed = Math.round(value)
                                }
                            }
                            background: Rectangle {
                                x: posterScrollSpeedSlider.leftPadding
                                y: posterScrollSpeedSlider.topPadding + posterScrollSpeedSlider.availableHeight / 2 - height / 2
                                implicitWidth: 260
                                implicitHeight: 6
                                width: posterScrollSpeedSlider.availableWidth
                                height: implicitHeight
                                radius: 3
                                color: "#2e2e2e"
                                border.width: 1
                                border.color: posterScrollSpeedSlider.enabled ? "#6B6B6B" : "#4A4A4A"
                                Rectangle {
                                    width: posterScrollSpeedSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 3
                                    color: posterScrollSpeedSlider.enabled ? Theme.accent : "#7A6230"
                                }
                            }
                            handle: Rectangle {
                                x: posterScrollSpeedSlider.leftPadding + posterScrollSpeedSlider.visualPosition * (posterScrollSpeedSlider.availableWidth - width)
                                y: posterScrollSpeedSlider.topPadding + posterScrollSpeedSlider.availableHeight / 2 - height / 2
                                implicitWidth: 18
                                implicitHeight: 18
                                radius: 9
                                color: !posterScrollSpeedSlider.enabled ? "#7A6230" : (posterScrollSpeedSlider.pressed ? "white" : Theme.accent)
                                border.width: posterScrollSpeedSlider.visualFocus ? 2 : (posterScrollSpeedSlider.hovered ? 1.5 : 0)
                                border.color: posterScrollSpeedSlider.visualFocus ? "white" : "#F5D07A"
                            }
                        }
                        Text {
                            id: posterScrollSpeedValueText
                            objectName: "posterScrollSpeedValueText"
                            text: Math.round(posterScrollSpeedSlider.value) + " px/s"
                            color: Theme.accent
                            font.pixelSize: 16
                            font.bold: true
                            Layout.preferredWidth: 95
                        }
                    }

                    Text {
                        objectName: "posterScrollSpeedHintText"
                        text: "Controls mouse wheel speed (" + Math.round(posterScrollSpeedSlider.value * (appSettings ? appSettings.wheelNotchSeconds : 0.2)) + " px/notch) and touchpad scroll scaling across library, details, and music views, plus Up/Down key hold speed on poster views (default: " + (appSettings ? appSettings.defaultPosterScrollSpeed : 1200) + " px/s)."
                        color: "#9A9A9A"
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                        Layout.maximumWidth: 780
                    }

                    Item { Layout.fillHeight: true }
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
            if (!newKey || newKey === "") return
            if (actionToBind === "refresh") appSettings.refreshHotkey = newKey
            else if (actionToBind === "fullscreen") appSettings.fullscreenHotkey = newKey
            else if (actionToBind === "playpause") appSettings.playPauseHotkey = newKey
            else if (actionToBind === "volup") appSettings.volumeUpHotkey = newKey
            else if (actionToBind === "voldown") appSettings.volumeDownHotkey = newKey
            else if (actionToBind === "mUp") appSettings.musicUpHotkey = newKey
            else if (actionToBind === "mDown") appSettings.musicDownHotkey = newKey
            else if (actionToBind === "mSelAll") appSettings.musicSelectAllHotkey = newKey
            else if (actionToBind === "mDel") appSettings.musicDeleteHotkey = newKey
            else if (actionToBind === "mSDown") appSettings.musicShiftDownHotkey = newKey
            else if (actionToBind === "mSUp") appSettings.musicShiftUpHotkey = newKey
            else if (actionToBind === "mPP") appSettings.musicPlayPauseHotkey = newKey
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
