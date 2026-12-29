import QtQuick
import QtTest
import flex.plex 1.0
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper
import "../src/PlexUrlHelper.js" as PlexUrlHelper

TestCase {
    id: testRoot
    name: "TokenIsolationContractsTest"
    when: windowShown
    width: 800
    height: 600

    PlexConnectionManager {
        id: testConnManager
    }

    function test_global_controller_load_library_isolates_secondary_token() {
        var ctrlComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/GlobalController.qml")
        compare(ctrlComp.status, Component.Ready, "GlobalController.qml must load cleanly")
        var fakeSettings = {
            serverUrl: "https://127.0.0.1:32400",
            token: "primary-secret-token",
            enabledLibraries: "{}",
            serverList: "[]"
        }
        var ctrl = createTemporaryObject(ctrlComp, testRoot, {
            connectionManager: testConnManager,
            appSettings: fakeSettings
        })
        verify(ctrl !== null, "GlobalController instance should be created")
        ctrl.loadLibraryContent("1", "Secondary Movies", "movie", "https://secondary.invalid:32400", "sec_1", "", "Secondary")
        compare(ctrl.currentServerToken, "", "Secondary server without token must never inherit primary appSettings.token")

        ctrl.loadLibraryContent("2", "Primary Movies", "movie", "", "prim_2", "", "Primary")
        compare(ctrl.currentServerToken, "primary-secret-token", "Primary server with empty override may use appSettings.token")
    }

    function test_plex_model_does_not_leak_token_to_external_urls() {
        var model = Qt.createQmlObject('import flex.plex 1.0; PlexModel {}', testRoot, "extUrlModel")
        try {
            model.fetchEndpoint("https://127.0.0.1:32400", "tok with&chars", "/tests/external_urls")
            tryVerify(function() { return model.rowCount() === 2 }, 5000, "Mock /tests/external_urls should return 2 items")

            var rel = model.get(0)
            compare(String(rel.thumbUrl), "https://127.0.0.1:32400/library/metadata/900/thumb?X-Plex-Token=tok%20with%26chars",
                    "Relative thumbUrl must receive percent-encoded X-Plex-Token")
            compare(String(rel.mediaUrl), "https://127.0.0.1:32400/library/parts/900/file.mkv?X-Plex-Token=tok%20with%26chars",
                    "Relative mediaUrl must receive percent-encoded X-Plex-Token")

            var ext = model.get(1)
            compare(String(ext.thumbUrl), "https://cdn.external.example/poster.jpg", "External thumbUrl must never receive X-Plex-Token")
            compare(String(ext.mediaUrl), "https://cdn.external.example/video.mkv", "External mediaUrl must never receive X-Plex-Token")
        } finally {
            model.destroy()
        }
    }

    function test_poster_mutation_tracker_isolates_secondary_server_token() {
        var trackerComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/PosterMutationTracker.qml")
        compare(trackerComp.status, Component.Ready, "PosterMutationTracker.qml must load cleanly")

        var calls = []
        var fakeDetailsModel = {
            setWatchedState: function(url, tok, rk, w) { calls.push({ op: "watched", url: url, tok: tok, rk: rk, w: w }) },
            unmatchItem: function(url, tok, rk) { calls.push({ op: "unmatch", url: url, tok: tok, rk: rk }) }
        }
        var tracker = createTemporaryObject(trackerComp, testRoot, {
            appSettings: { serverUrl: "https://primary.invalid:32400", token: "primary-secret" },
            appController: {
                currentServerUrl: "https://primary.invalid:32400",
                currentServerToken: "primary-secret",
                connectionManager: { activeUrl: "https://primary.invalid:32400" },
                apiClient: fakeDetailsModel
            }
        })
        verify(tracker !== null)
        var matchCalls = []
        tracker.openMatchDialogRequested.connect(function(url, tok, rk) {
            matchCalls.push({ url: url, tok: tok, rk: rk })
        })

        // Secondary server without its own token must abort all 3 actions without leaking primary token
        tracker.requestWatched("101", true, "https://secondary.invalid:32400", "")
        tracker.requestUnmatch("101", "https://secondary.invalid:32400", "")
        tracker.requestMatch("101", "Title", "2020", "https://secondary.invalid:32400", "", "")
        compare(calls.length, 0, "Secondary server without token must not invoke setWatchedState/unmatchItem")
        compare(matchCalls.length, 0, "Secondary server without token must not open match dialog with leaked token")

        // Secondary server WITH its own distinct token must succeed with that token only
        tracker.requestWatched("101", true, "https://secondary.invalid:32400", "sec-tok")
        compare(calls.length, 1)
        compare(calls[0].url, "https://secondary.invalid:32400")
        compare(calls[0].tok, "sec-tok")
    }

    function test_filter_chips_and_rails_isolate_secondary_server_token() {
        var fakeConnMgr = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "isoConnMgr")
        fakeConnMgr.setIsTestMode(true)
        fakeConnMgr.setMockResponse("https://primary.invalid:32400", true)
        fakeConnMgr.startExhaustiveProbe([
            { protocol: "https", address: "primary.invalid", port: 32400, local: false }
        ])
        compare(fakeConnMgr.activeUrl, "https://primary.invalid:32400")

        var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentLibraryId: "1"; property string currentLibraryType: "movie"; property string currentServerUrl: "https://secondary.invalid:32400"; property string currentServerToken: ""; property var connectionManager: null }', testRoot, "isoCtrl")
        fakeCtrl.connectionManager = fakeConnMgr
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://primary.invalid:32400"; property string token: "primary-secret" }', testRoot, "isoSettings")
        var fakeRootApp = Qt.createQmlObject('import QtQuick; QtObject { property var controller: null; property var appSettings: null }', testRoot, "isoRootApp")
        fakeRootApp.controller = fakeCtrl
        fakeRootApp.appSettings = fakeSettings

        try {
            // 1. ValueFilterChip
            var vfcComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/ValueFilterChip.qml")
            compare(vfcComp.status, Component.Ready, "ValueFilterChip.qml must load cleanly")
            var vfc = createTemporaryObject(vfcComp, testRoot, {
                filterType: "genre",
                isAdded: true,
                appCtrl: fakeCtrl,
                appSet: fakeSettings
            })
            verify(vfc !== null)
            var vfcModel = findChild(vfc, "filterOptionsModel")
            var vfcClick = findChild(vfc, "chipClickArea")
            verify(vfcModel !== null && vfcClick !== null)
            vfcClick.clicked(null)
            compare(vfcModel.currentServerToken, "", "ValueFilterChip must not inherit primary token on secondary server")
            compare(vfcModel.currentServerUrl, "https://primary.invalid:32400", "ValueFilterChip must not call fetchEndpoint toward secondary server when token is empty")

            fakeCtrl.currentServerToken = "sec-tok"
            vfcClick.clicked(null)
            compare(vfcModel.currentServerUrl, "https://secondary.invalid:32400", "ValueFilterChip must target secondary server URL when token is provided")
            compare(vfcModel.currentServerToken, "sec-tok", "ValueFilterChip must use secondary server token when provided")

            // 2. AdvancedFilterChip (Component.onCompleted + click paths)
            fakeCtrl.currentServerToken = ""
            var afcComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/AdvancedFilterChip.qml")
            compare(afcComp.status, Component.Ready, "AdvancedFilterChip.qml must load cleanly")
            var afc = createTemporaryObject(afcComp, testRoot, {
                initialField: "genre",
                initialVal: "action",
                initialLabel: "",
                appCtrl: fakeCtrl,
                appSet: fakeSettings
            })
            verify(afc !== null)
            var afcModel = findChild(afc, "filterOptionsModel")
            var afcClick = findChild(afc, "advValueClickArea")
            verify(afcModel !== null && afcClick !== null)
            compare(afcModel.currentServerToken, "", "AdvancedFilterChip onCompleted must not inherit primary token on secondary server")
            afcClick.clicked(null)
            compare(afcModel.currentServerToken, "", "AdvancedFilterChip click must not inherit primary token on secondary server")

            fakeCtrl.currentServerToken = "sec-tok"
            afcClick.clicked(null)
            compare(afcModel.currentServerUrl, "https://secondary.invalid:32400", "AdvancedFilterChip click must target secondary server URL when token is provided")
            compare(afcModel.currentServerToken, "sec-tok", "AdvancedFilterChip click must use secondary server token when provided")

            // 3. LibraryRail
            var lrComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/LibraryRail.qml")
            compare(lrComp.status, Component.Ready, "LibraryRail.qml must load cleanly")
            var rail = createTemporaryObject(lrComp, testRoot, {
                rootApp: fakeRootApp,
                libraryId: "1",
                libraryType: "movie",
                serverUrl: "https://secondary.invalid:32400",
                serverToken: ""
            })
            verify(rail !== null)
            var railModel = findChild(rail, "delegateRecentModel")
            verify(railModel !== null)
            compare(rail.refresh(), false, "LibraryRail must not fetch on secondary server with empty token")
            compare(railModel.currentServerToken, "", "LibraryRail must not inherit primary token")

            rail.serverToken = "sec-tok"
            compare(rail.refresh(), true, "LibraryRail should fetch when secondary token is provided")
            compare(railModel.currentServerUrl, "https://secondary.invalid:32400")
            compare(railModel.currentServerToken, "sec-tok")

            // 4. ContinueWatchingRail
            var cwComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/ContinueWatchingRail.qml")
            compare(cwComp.status, Component.Ready, "ContinueWatchingRail.qml must load cleanly")
            var cw = createTemporaryObject(cwComp, testRoot, {
                rootApp: fakeRootApp,
                serverName: "Secondary",
                serverUrl: "https://secondary.invalid:32400",
                serverToken: ""
            })
            verify(cw !== null)
            var cwModel = findChild(cw, "delegateCwModel")
            verify(cwModel !== null)
            compare(cw.refresh(), false, "ContinueWatchingRail must not fetch on secondary server with empty token")
            compare(cwModel.currentServerToken, "", "ContinueWatchingRail must not inherit primary token")

            cw.serverToken = "sec-tok"
            compare(cw.refresh(), true, "ContinueWatchingRail should fetch when secondary token is provided")
            compare(cwModel.currentServerUrl, "https://secondary.invalid:32400")
            compare(cwModel.currentServerToken, "sec-tok")
        } finally {
            fakeRootApp.destroy()
            fakeSettings.destroy()
            fakeCtrl.destroy()
            fakeConnMgr.destroy()
        }
    }

    function test_clearing_token_revokes_session_and_disconnects_sse() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "logoutConnMgr")
        cm.setIsTestMode(true)
        cm.setMockResponse("https://custom-logout.example:32400", true)
        cm.setMockResponse("https://plex.lan:32400", true)
        var serverListJson = JSON.stringify([
            {
                name: "RemotePlex",
                enabled: true,
                accessToken: "server-override-tok",
                connections: [
                    { protocol: "https", address: "custom-logout.example", port: 32400, local: false },
                    { protocol: "https", address: "plex.lan", port: 32400, local: true }
                ]
            }
        ])
        var enabledLibsJson = JSON.stringify({
            "RemotePlex_1": { id: "1", title: "Remote Movies", type: "movie", serverName: "RemotePlex", serverUrl: "https://custom-logout.example:32400" }
        })
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: ""; property string token: "primary-tok"; property string serverList: "[]"; property string enabledLibraries: "{}"; property int connectionVersion: 4 }', testRoot, "logoutSettings")
        fakeSettings.serverList = serverListJson
        fakeSettings.enabledLibraries = enabledLibsJson

        var ctrlComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/GlobalController.qml")
        compare(ctrlComp.status, Component.Ready, "GlobalController.qml must load cleanly")
        var ctrl = ctrlComp.createObject(testRoot, {
            connectionManager: cm,
            appSettings: fakeSettings
        })
        verify(ctrl !== null, "GlobalController instance should be created")

        try {
            ctrl.startupLogic()
            compare(cm.token, "server-override-tok", "startupLogic should apply primary accessToken override")
            compare(cm.activeUrl, "https://plex.lan:32400")
            verify(!cm.isAllowedSslUrl("https://custom-logout.example:32400/identity"), "Remote server host (local:false) must keep TLS verification")
            verify(cm.isAllowedSslUrl("https://plex.lan:32400/identity"), "local:true LAN hostname should be allowlisted")
            verify(cm.getServer("RemotePlex") !== null, "RemotePlex server node should exist")
            compare(ctrl.homeLibrariesList.length, 1)
            compare(ctrl.activeServersList.length, 1)

            fakeSettings.token = ""
            ctrl.startupLogic()
            compare(cm.token, "", "Clearing token must revoke connectionManager.token even after imperative override")
            compare(cm.activeUrl, "", "Clearing token must clear connectionManager.activeUrl")
            verify(cm.getServer("RemotePlex") === null, "Clearing token must remove active server nodes")
            verify(!cm.isAllowedSslUrl("https://plex.lan:32400/identity"), "Clearing token must clear dynamic SSL allowlist")
            compare(ctrl.homeLibrariesList.length, 0, "Clearing token must clear homeLibrariesList")
            compare(ctrl.activeServersList.length, 0, "Clearing token must clear activeServersList")
            verify(!ctrl.notificationListener.connected, "Clearing token must leave notificationListener disconnected")

            // Explicit persisted-server clear
            fakeSettings.serverList = serverListJson
            fakeSettings.serverUrl = "https://custom-logout.example:32400"
            ctrl.clearActiveSession(true)
            compare(fakeSettings.serverList, "[]", "clearActiveSession(true) must clear persisted serverList")
            compare(fakeSettings.serverUrl, "", "clearActiveSession(true) must clear persisted serverUrl")
        } finally {
            ctrl.destroy()
            fakeSettings.destroy()
            cm.destroy()
        }
    }

    function test_clearing_token_disconnects_live_sse_and_resets_models() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "logoutSseConnMgr")
        cm.setIsTestMode(true)
        cm.setMockResponse("https://mock-remote.test:32400", true)
        var serverListJson = JSON.stringify([
            {
                name: "RemotePlex",
                enabled: true,
                accessToken: "server-override-tok",
                connections: [
                    { protocol: "https", address: "mock-remote.test", port: 32400, local: false }
                ]
            }
        ])
        var enabledLibsJson = JSON.stringify({
            "RemotePlex_1": { id: "1", title: "Remote Movies", type: "movie", serverName: "RemotePlex", serverUrl: "https://mock-remote.test:32400" }
        })
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: ""; property string token: "primary-tok"; property string serverList: "[]"; property string enabledLibraries: "{}"; property int connectionVersion: 4 }', testRoot, "logoutSseSettings")
        fakeSettings.serverList = serverListJson
        fakeSettings.enabledLibraries = enabledLibsJson

        var ctrlComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/GlobalController.qml")
        compare(ctrlComp.status, Component.Ready, "GlobalController.qml must load cleanly")
        var ctrl = ctrlComp.createObject(testRoot, {
            connectionManager: cm,
            appSettings: fakeSettings
        })
        verify(ctrl !== null)

        try {
            ctrl.startupLogic()
            ctrl.libraryAllModel.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/library/sections")
            tryVerify(function() { return ctrl.libraryAllModel.rowCount() > 0 }, 5000, "libraryAllModel should load sections before logout reset")
            ctrl.searchResultsModel.append({ title: "Stale Search Result" })
            ctrl.currentServerToken = "server-override-tok"
            ctrl.currentLibraryId = "1"
            tryCompare(ctrl.notificationListener, "connected", true, 5000, "SSE listener must connect via startupLogic before testing disconnect")

            // (a) appSettings.onTokenChanged must tear down everything WITHOUT calling startupLogic()
            fakeSettings.token = ""
            compare(cm.token, "", "onTokenChanged must revoke connectionManager.token")
            compare(cm.activeUrl, "", "onTokenChanged must clear activeUrl")
            verify(cm.getServer("RemotePlex") === null, "onTokenChanged must remove server nodes")
            verify(!cm.isAllowedSslUrl("https://mock-remote.test:32400/identity"), "onTokenChanged must clear SSL allowlist")
            compare(ctrl.currentServerToken, "", "onTokenChanged must clear currentServerToken")
            compare(ctrl.currentLibraryId, "", "onTokenChanged must clear currentLibraryId")
            compare(ctrl.libraryAllModel.rowCount(), 0, "onTokenChanged must reset libraryAllModel")
            compare(ctrl.apiClient.currentServerUrl, "", "onTokenChanged must reset apiClient")
            compare(ctrl.searchResultsModel.count, 0, "onTokenChanged must clear searchResultsModel")
            verify(!ctrl.notificationListener.connected, "onTokenChanged must disconnect live SSE listener")

            // (b) Whitespace token in startupLogic() tears down an active session cleanly
            fakeSettings.token = "primary-tok"
            ctrl.startupLogic()
            tryCompare(ctrl.notificationListener, "connected", true, 5000, "SSE listener must reconnect before whitespace test")
            fakeSettings.token = "   "
            ctrl.startupLogic()
            compare(cm.token, "", "Whitespace token must clear active session")
            verify(!ctrl.notificationListener.connected, "Whitespace token must disconnect live SSE")

            // (c) clearActiveSession while appSettings.token is non-empty must disconnect live SSE and NOT spuriously reconnect
            fakeSettings.token = "primary-tok"
            fakeSettings.serverList = serverListJson
            ctrl.startupLogic()
            compare(cm.activeUrl, "https://mock-remote.test:32400")
            tryCompare(ctrl.notificationListener, "connected", true, 5000, "SSE listener must connect before clearActiveSession(true)")
            ctrl.clearActiveSession(true)
            compare(cm.activeUrl, "", "clearActiveSession must clear activeUrl even while appSettings.token is non-empty")
            verify(!ctrl.notificationListener.connected, "clearActiveSession must disconnect live SSE and not spuriously reconnect")
            compare(fakeSettings.serverList, "[]")
            compare(fakeSettings.serverUrl, "")
        } finally {
            ctrl.destroy()
            fakeSettings.destroy()
            cm.destroy()
        }
    }

    function test_settings_empty_token_save_reopens_settings_and_clears_servers() {
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://example.invalid:32400"; property string token: "saved-tok"; property string serverList: "[{\\"name\\":\\"S\\"}]"; property string enabledLibraries: "{}"; property string localServerUrl: ""; property string remoteServerUrl: ""; property int connectionVersion: 4 }', testRoot, "swSettings")
        var openCalls = 0
        var clearCalls = 0
        var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property var onOpen: null; property var onClear: null; function openSettings() { if (onOpen) onOpen() } function clearActiveSession(p) { if (onClear) onClear(p) } }', testRoot, "swCtrl")
        fakeCtrl.onOpen = function() { openCalls++ }
        fakeCtrl.onClear = function(p) { if (p) clearCalls++ }
        var fakeRoot = Qt.createQmlObject('import QtQuick; QtObject { property var appSettings: null; property var connectionManager: null; property var controller: null }', testRoot, "swRoot")
        fakeRoot.appSettings = fakeSettings
        fakeRoot.controller = fakeCtrl

        var swComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsWindow.qml")
        compare(swComp.status, Component.Ready, "SettingsWindow.qml must load cleanly")
        var sw = createTemporaryObject(swComp, testRoot, {
            width: 800,
            height: 600,
            rootApp: fakeRoot,
            visible: true
        })
        verify(sw !== null)
        try {
            sw.tokenField.text = "   "
            var saveBtn = findChild(sw, "saveSettingsButton")
            verify(saveBtn !== null, "saveSettingsButton should exist")
            saveBtn.clicked()
            compare(fakeSettings.token, "", "Whitespace token save must persist empty token")
            compare(fakeSettings.serverList, "[]", "Empty token save must clear serverList")
            compare(fakeSettings.serverUrl, "", "Empty token save must clear serverUrl")
            compare(clearCalls, 1, "Empty token save must call controller.clearActiveSession(true)")
            compare(openCalls, 1, "Empty token save must reopen settings via controller.openSettings()")
        } finally {
            sw.rootApp = null
            fakeRoot.destroy()
            fakeSettings.destroy()
            fakeCtrl.destroy()
        }
    }

    function test_first_launch_migration_and_plex_model_error_signals() {
        // (a) First-launch connectionVersion < 4 migration must clear serverList, bump version to 4, and open Settings
        var openTabCalls = 0
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://old.invalid:32400"; property string token: "tok"; property string serverList: "[{\\"name\\":\\"Old\\"}]"; property string enabledLibraries: "{}"; property int connectionVersion: 0 }', testRoot, "migSettings")
        var fakeSw = Qt.createQmlObject('import QtQuick; QtObject { property var onOpen: null; function openTab(i, u, t) { if (onOpen) onOpen() } }', testRoot, "migSw")
        fakeSw.onOpen = function() { openTabCalls++ }
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "migCm")
        var ctrlComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/GlobalController.qml")
        compare(ctrlComp.status, Component.Ready)
        var ctrl = ctrlComp.createObject(testRoot, {
            connectionManager: cm,
            appSettings: fakeSettings,
            settingsWindow: fakeSw
        })
        verify(ctrl !== null)
        try {
            ctrl.startupLogic()
            compare(fakeSettings.connectionVersion, 4, "Migration must bump connectionVersion to 4")
            compare(fakeSettings.serverList, "[]", "Migration must clear serverList")
            compare(openTabCalls, 1, "First-launch migration must open Settings")
        } finally {
            ctrl.destroy()
            cm.destroy()
            fakeSw.destroy()
            fakeSettings.destroy()
        }

        // (b) PlexModel/PlexApiClient error signals for empty fetchEndpoint, path-traversal collectionId, and failed deleteEndpoint
        var errModel = Qt.createQmlObject('import flex.plex 1.0; PlexModel {}', testRoot, "errSigModel")
        var errApi = Qt.createQmlObject('import flex.plex 1.0; PlexApiClient {}', testRoot, "errSigApi")
        var failedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "requestFailed" }', testRoot, "errFailedSpy")
        failedSpy.target = errModel
        var apiFailedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "requestFailed" }', testRoot, "errApiFailedSpy")
        apiFailedSpy.target = errApi
        var loadedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "endpointLoaded" }', testRoot, "errLoadedSpy")
        loadedSpy.target = errModel
        try {
            errModel.fetchEndpoint("", "tok", "/library/sections")
            tryVerify(function() { return failedSpy.count === 1 && loadedSpy.count === 1 }, 2000, "Empty fetchEndpoint must emit requestFailed and endpointLoaded(true)")
            compare(failedSpy.signalArguments[0][0], "fetchEndpoint")
            compare(loadedSpy.signalArguments[0][0], true)

            apiFailedSpy.clear()
            errApi.addToCollection("https://127.0.0.1:32400", "tok", "..", "1")
            tryVerify(function() { return apiFailedSpy.count === 1 }, 2000, "addToCollection must reject '..' collectionId")
            compare(apiFailedSpy.signalArguments[0][0], "addToCollection")

            apiFailedSpy.clear()
            errApi.updateSmartCollection("https://127.0.0.1:32400", "tok", "..", "1", "title=a")
            tryVerify(function() { return apiFailedSpy.count === 1 }, 2000, "updateSmartCollection must reject '..' collectionId")
            compare(apiFailedSpy.signalArguments[0][0], "updateSmartCollection")

            apiFailedSpy.clear()
            errApi.deleteEndpoint("https://127.0.0.1:9999", "tok", "/library/collections/1")
            tryVerify(function() { return apiFailedSpy.count === 1 }, 5000, "Failed deleteEndpoint must emit requestFailed")
            compare(apiFailedSpy.signalArguments[0][0], "deleteEndpoint")
        } finally {
            loadedSpy.destroy()
            apiFailedSpy.destroy()
            failedSpy.destroy()
            errApi.destroy()
            errModel.destroy()
        }
    }

    function test_shared_server_without_access_token_never_inherits_primary_token() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "sharedTokCm")
        cm.setIsTestMode(true)
        var serverListJson = JSON.stringify([
            {
                name: "SharedExplicit",
                enabled: true,
                owned: false,
                accessToken: "",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
            },
            {
                name: "SharedBySource",
                enabled: true,
                sourceTitle: "Alice",
                accessToken: "",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32401, local: true }]
            },
            {
                name: "OwnedHome",
                enabled: true,
                owned: true,
                accessToken: "",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32402, local: true }]
            }
        ])
        var enabledLibsJson = JSON.stringify({
            "SharedExplicit_1": { id: "1", title: "Shared Movies", type: "movie", serverName: "SharedExplicit", serverUrl: "https://127.0.0.1:32400" },
            "SharedBySource_2": { id: "2", title: "Alice Movies", type: "movie", serverName: "SharedBySource", serverUrl: "https://127.0.0.1:32401" },
            "OwnedHome_3": { id: "3", title: "My Movies", type: "movie", serverName: "OwnedHome", serverUrl: "https://127.0.0.1:32402" }
        })
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: ""; property string token: "primary-acct-tok"; property string serverList: "[]"; property string enabledLibraries: "{}"; property int connectionVersion: 4 }', testRoot, "sharedTokSettings")
        fakeSettings.serverList = serverListJson
        fakeSettings.enabledLibraries = enabledLibsJson
        var ctrlComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/GlobalController.qml")
        compare(ctrlComp.status, Component.Ready, "GlobalController.qml must load cleanly")
        var ctrl = ctrlComp.createObject(testRoot, {
            connectionManager: cm,
            appSettings: fakeSettings
        })
        verify(ctrl !== null)
        var tabComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsLibrariesTab.qml")
        compare(tabComp.status, Component.Ready, "SettingsLibrariesTab.qml must load cleanly")
        var servers = JSON.parse(serverListJson)
        var tab = createTemporaryObject(tabComp, testRoot.Window.contentItem, {
            width: 800,
            height: 600,
            visible: true,
            connectionManager: cm,
            appSettings: fakeSettings,
            localServersList: [servers[0]]
        })
        verify(tab !== null)
        try {
            ctrl.startupLogic()
            compare(cm.token, "", "Primary shared server with empty accessToken must not inherit account token")
            compare(cm.getServer("SharedExplicit").token, "", "owned:false server must not inherit globalToken")
            compare(cm.getServer("SharedBySource").token, "", "Server with sourceTitle and missing owned must not inherit globalToken")
            compare(cm.getServer("OwnedHome").token, "primary-acct-tok", "owned:true server should fall back to globalToken")

            var libByName = {}
            for (var i = 0; i < ctrl.homeLibrariesList.length; i++) {
                libByName[ctrl.homeLibrariesList[i].serverName] = ctrl.homeLibrariesList[i]
            }
            compare(libByName["SharedExplicit"].serverToken, "", "homeLibrariesList must not leak account token to owned:false server")
            compare(libByName["SharedBySource"].serverToken, "", "homeLibrariesList must not leak account token to shared sourceTitle server")
            compare(libByName["OwnedHome"].serverToken, "primary-acct-tok", "homeLibrariesList should keep account token fallback for owned:true server")

            var srvList = findChild(tab, "serverLibrariesList")
            verify(srvList !== null)
            srvList.forceLayout()
            var sharedDel = srvList.itemAtIndex(0)
            tryVerify(function() { return srvList.itemAtIndex(0) !== null }, 5000, "Shared server delegate should instantiate")
            sharedDel = srvList.itemAtIndex(0)
            compare(sharedDel.isOwned, false, "SettingsLibrariesTab delegate must treat owned:false as unowned")
            compare(sharedDel.serverToken, "", "SettingsLibrariesTab must not leak primary token to unowned server missing accessToken")
            compare(cm.primaryServerOwned, false, "Primary shared server must mark primaryServerOwned false")
            compare(ctrl.primaryToken, "", "GlobalController.primaryToken must not fall back to account token for unowned primary")
            compare(PlexUrlHelper.resolvePrimaryToken(cm, fakeSettings), "", "resolvePrimaryToken must not fall back to account token for unowned primary")
            compare(ctrl.allLibrariesModel.currentServerToken, "", "allLibrariesModel must not receive account token for unowned primary")
            verify(!ctrl.notificationListener.connected, "SSE listener must not connect with account token for unowned primary")
            var srvByName = {}
            for (var j = 0; j < ctrl.activeServersList.length; j++) {
                srvByName[ctrl.activeServersList[j].serverName] = ctrl.activeServersList[j]
            }
            compare(srvByName["SharedExplicit"].serverToken, "", "activeServersList must not leak account token to owned:false server")
            compare(srvByName["SharedBySource"].serverToken, "", "activeServersList must not leak account token to shared sourceTitle server")
            compare(srvByName["OwnedHome"].serverToken, "primary-acct-tok", "activeServersList should keep account token fallback for owned:true server")
            fakeSettings.token = "rotated-acct-tok"
            compare(cm.token, "", "Token rotation must not leak account token into unowned primary connectionManager.token")
            compare(ctrl.primaryToken, "", "Token rotation must not leak account token into unowned primaryToken")
            compare(cm.activeUrl, "https://127.0.0.1:32400", "Mock primary server must have resolved before verifying allLibrariesModel token")
            tab.localServersList = servers
            srvList.forceLayout()
            tryVerify(function() { return srvList.itemAtIndex(2) !== null }, 5000, "Owned secondary server delegate should instantiate")
            compare(srvList.itemAtIndex(2).isOwned, true, "OwnedHome delegate must be owned")
            compare(srvList.itemAtIndex(2).serverToken, "rotated-acct-tok", "Owned secondary server in SettingsLibrariesTab must still receive account token when primary is shared")
            compare(PlexUrlHelper.isOwnedServer({ owned: null }), false, "owned:null must fail closed")
            compare(PlexUrlHelper.isOwnedServer({ owned: 1 }), true, "owned:1 must be treated as owned")
            compare(PlexUrlHelper.isOwnedServer({ owned: "1" }), true, "owned:'1' must be treated as owned")
            compare(PlexUrlHelper.isOwnedServer({ owned: 1.5 }), false, "owned:1.5 must fail closed")
            cm.clearSession()
            compare(cm.primaryServerOwned, true, "clearSession must reset primaryServerOwned to true")
        } finally {
            tab.connectionManager = null
            tab.appSettings = null
            ctrl.destroy()
            fakeSettings.destroy()
            cm.destroy()
        }
    }
}
