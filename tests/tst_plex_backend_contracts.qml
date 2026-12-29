import QtQuick
import QtTest
import flex.plex 1.0
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper
import "../src/PlexUrlHelper.js" as PlexUrlHelper

TestCase {
    id: testRoot
    name: "PlexBackendContractsTest"
    when: windowShown
    width: 800
    height: 600

    PlexApiClient {
        id: testApiClient
    }

    PlexModel {
        id: testModel
    }

    PlexConnectionManager {
        id: testConnManager
    }

    PlexAuth {
        id: authA
    }

    PlexAuth {
        id: authB
    }

    function test_playlist_crud_emits_success_and_validation_errors() {
        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "playlistMutated" }', this)
        spy.target = testApiClient
        try {
            var reqId = testApiClient.createAudioPlaylist("", "mocktoken", "Title", "t1")
            tryVerify(function() { return spy.count === 1 }, 1000, "Missing serverUrl must emit failure asynchronously after returning requestId")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], false, "Missing serverUrl must fail validation")

            spy.clear()
            reqId = testApiClient.createAudioPlaylist("https://127.0.0.1:32400", "mocktoken", "Contract + Mix", "t1,t2")
            tryVerify(function() { return spy.count === 1 }, 5000, "createAudioPlaylist should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "createAudioPlaylist should succeed: " + spy.signalArguments[0][2])

            spy.clear()
            reqId = testApiClient.appendPlaylistItems("https://127.0.0.1:32400", "mocktoken", "p1", "t3")
            tryVerify(function() { return spy.count === 1 }, 5000, "appendPlaylistItems should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "appendPlaylistItems should succeed: " + spy.signalArguments[0][2])

            spy.clear()
            reqId = testApiClient.replacePlaylistItems("https://127.0.0.1:32400", "mocktoken", "p1", "t1")
            tryVerify(function() { return spy.count === 1 }, 5000, "replacePlaylistItems should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "replacePlaylistItems should succeed: " + spy.signalArguments[0][2])

            spy.clear()
            reqId = testApiClient.deletePlaylist("https://127.0.0.1:32400", "mocktoken", "p_contract_temp")
            tryVerify(function() { return spy.count === 1 }, 5000, "deletePlaylist should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "deletePlaylist should succeed: " + spy.signalArguments[0][2])
        } finally {
            spy.destroy()
        }
    }

    function test_plex_model_trailing_slash_token_normalization() {
        var loadSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "itemDetailsLoaded" }', this)
        loadSpy.target = testApiClient
        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "playlistMutated" }', this)
        spy.target = testApiClient
        try {
            testApiClient.fetchItemDetails("https://127.0.0.1:32400/", "mocktoken", "100")
            tryVerify(function() { return loadSpy.count >= 1 }, 5000, "Initial trailing-slash fetchItemDetails should complete")
            compare(testApiClient.currentServerToken, "mocktoken")
            // Empty token with same host minus trailing slash should reuse mocktoken
            var reqId = testApiClient.deletePlaylist("https://127.0.0.1:32400", "", "p_norm_test")
            tryVerify(function() { return spy.count === 1 }, 5000, "Normalized host should reuse token and succeed")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "Normalized deletePlaylist should not fail validation: " + spy.signalArguments[0][2])
        } finally {
            loadSpy.destroy()
            spy.destroy()
        }
    }

    function test_unified_connection_manager_primary_probe_and_failure() {
        testConnManager.setIsTestMode(true)
        testConnManager.setMockResponse("https://127.0.0.1:32400", true)
        testConnManager.setMockResponse("https://remote.example:32400", true)
        testConnManager.setMockResponse("https://dead.example:32400", false)

        var resSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "resolutionFinished" }', this)
        resSpy.target = testConnManager
        try {
            testConnManager.startExhaustiveProbe([
                { address: "dead.example", port: 32400, local: true },
                { address: "remote.example", port: 32400, local: false },
                { address: "127.0.0.1", port: 32400, local: true }
            ])
            compare(testConnManager.activeUrl, "https://127.0.0.1:32400", "Local reachable candidate must win")
            compare(testConnManager.isResolving, false)
            compare(resSpy.count, 1)
            compare(resSpy.signalArguments[0][0], true)

            // Reporting failure on active URL (even with trailing slash) re-probes to next healthy candidate
            testConnManager.setMockResponse("https://127.0.0.1:32400", false)
            resSpy.clear()
            testConnManager.reportFailure("https://127.0.0.1:32400/")
            compare(testConnManager.activeUrl, "https://remote.example:32400", "reportFailure must re-probe to next healthy candidate")
            compare(resSpy.count, 1)
            compare(resSpy.signalArguments[0][0], true)
        } finally {
            resSpy.destroy()
        }
    }

    function test_details_helper_pick_next_episode() {
        compare(PlexDetailsHelper.pickNextEpisode([]), null)
        compare(PlexDetailsHelper.pickNextEpisode(null), null)

        var allWatched = [
            { ratingKey: "1", viewCount: 1, viewOffset: 0 },
            { ratingKey: "2", viewCount: 2, viewOffset: 0 }
        ]
        compare(PlexDetailsHelper.pickNextEpisode(allWatched).ratingKey, "1")

        var midUnwatched = [
            { ratingKey: "1", viewCount: 1, viewOffset: 0 },
            { ratingKey: "2", viewCount: 0, viewOffset: 0 },
            { ratingKey: "3", viewCount: 0, viewOffset: 0 }
        ]
        compare(PlexDetailsHelper.pickNextEpisode(midUnwatched).ratingKey, "2")

        var inProgress = [
            { ratingKey: "1", viewCount: 1, viewOffset: 0 },
            { ratingKey: "2", viewCount: 1, viewOffset: 45000 },
            { ratingKey: "3", viewCount: 0, viewOffset: 0 }
        ]
        compare(PlexDetailsHelper.pickNextEpisode(inProgress).ratingKey, "2")
    }

    function test_plex_auth_persistent_client_id_and_cancel() {
        verify(authA.clientId !== "", "PlexAuth clientId must be non-empty")
        compare(authA.clientId, authB.clientId, "PlexAuth clientId must persist across instances")

        authA.setPinCode("ABCD")
        authA.setIsPolling(true)
        authA.cancelLogin()
        compare(authA.isPolling, false)
        compare(authA.pinCode, "")
    }

    function test_request_json_validation_and_verb_dispatch() {
        var done = false
        var gotBody = ""
        var gotStatus = -1
        var gotErr = ""

        // Unsupported HTTP verb
        testConnManager.requestJson("PATCH", "https://127.0.0.1:32400/library/sections", "tok", function(body, status, err) {
            gotBody = body; gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 2000, "Unsupported verb should invoke callback asynchronously")
        compare(gotBody, "")
        compare(gotStatus, 0)
        verify(gotErr.indexOf("Unsupported HTTP method") !== -1, "Error should describe unsupported verb: " + gotErr)

        // Hostless URL
        done = false; gotStatus = -1; gotErr = ""
        testConnManager.requestJson("GET", "https://", "tok", function(body, status, err) {
            gotBody = body; gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 2000, "Hostless URL should invoke callback asynchronously")
        compare(gotStatus, 0)
        verify(gotErr.indexOf("Invalid request URL") !== -1, "Error should describe invalid URL: " + gotErr)

        // Disallowed scheme must not echo query token in errorString
        done = false; gotStatus = -1; gotErr = ""
        testConnManager.requestJson("GET", "ftp://example.com/path?X-Plex-Token=TOP_SECRET_123", "tok", function(body, status, err) {
            gotBody = body; gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 2000, "Disallowed scheme should invoke callback asynchronously")
        compare(gotStatus, 0)
        verify(gotErr.indexOf("TOP_SECRET_123") === -1, "Invalid URL error must redact query token: " + gotErr)

        // Live mock server GET
        done = false; gotBody = ""; gotStatus = -1; gotErr = "unset"
        testConnManager.requestJson("GET", "https://127.0.0.1:32400/library/sections", "mocktoken", function(body, status, err) {
            gotBody = body; gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 5000, "GET /library/sections should succeed")
        compare(gotStatus, 200)
        compare(gotErr, "")
        verify(gotBody.indexOf("MediaContainer") !== -1, "GET response should contain MediaContainer")

        // Live mock server PUT
        done = false; gotStatus = -1; gotErr = "unset"
        testConnManager.requestJson("PUT", "https://127.0.0.1:32400/:/rate?key=100&identifier=com.plexapp.plugins.library&rating=8", "mocktoken", function(body, status, err) {
            gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 5000, "PUT /:/rate should succeed")
        compare(gotStatus, 200)
        compare(gotErr, "")

        // Non-200 HTTP error path (invalid identifier -> 400)
        done = false; gotBody = "unset"; gotStatus = -1; gotErr = ""
        testConnManager.requestJson("GET", "https://127.0.0.1:32400/:/scrobble?identifier=bad", "mocktoken", function(body, status, err) {
            gotBody = body; gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 5000, "GET /:/scrobble?identifier=bad should return 400")
        compare(gotStatus, 400)
        compare(gotBody, "")
        verify(gotErr !== "", "Non-200 HTTP response must populate errorString")

        // Live mock server POST
        done = false; gotStatus = -1; gotErr = "unset"
        testConnManager.requestJson("POST", "https://127.0.0.1:32400/library/collections", "mocktoken", function(body, status, err) {
            gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 5000, "POST /library/collections should succeed")
        compare(gotStatus, 200)
        compare(gotErr, "")

        // Live mock server DELETE
        done = false; gotStatus = -1; gotErr = "unset"
        testConnManager.requestJson("DELETE", "https://127.0.0.1:32400/playlists/p_contract_temp", "mocktoken", function(body, status, err) {
            gotStatus = status; gotErr = err; done = true
        })
        tryVerify(function() { return done }, 5000, "DELETE /playlists/p_contract_temp should succeed")
        compare(gotStatus, 200)
        compare(gotErr, "")
    }

    function test_plex_details_helper_endpoint_precedence() {
        var fakeRoot = {
            serverUrl: "http://stale-saved:32400",
            token: "primary-tok",
            controller: {
                connectionManager: { activeUrl: "http://live-active:32400/" },
                apiClient: { currentServerUrl: "", currentServerToken: "" }
            }
        }
        var ep = PlexDetailsHelper.resolveDetailsEndpoint(fakeRoot)
        verify(ep !== null)
        compare(ep.url, "http://live-active:32400", "resolveDetailsEndpoint must prefer live activeUrl over saved serverUrl")
        compare(ep.token, "primary-tok")

        // Secondary server without its own token must return null (never leak primary token)
        fakeRoot.controller.apiClient.currentServerUrl = "http://secondary:32400"
        fakeRoot.controller.apiClient.currentServerToken = ""
        compare(PlexDetailsHelper.resolveDetailsEndpoint(fakeRoot), null)

        // resolveLibraryEndpoint also prefers live activeUrl
        var fakeCtrl = {
            currentServerUrl: "",
            currentServerToken: "",
            connectionManager: { activeUrl: "http://live-lib:32400/" }
        }
        var fakeSettings = { serverUrl: "http://stale-lib:32400", token: "lib-tok" }
        var libEp = PlexDetailsHelper.resolveLibraryEndpoint(fakeCtrl, fakeSettings)
        verify(libEp !== null)
        compare(libEp.url, "http://live-lib:32400")
        compare(libEp.token, "lib-tok")
    }

    function test_connection_manager_respects_http_protocol() {
        testConnManager.setIsTestMode(true)
        testConnManager.setMockResponse("http://192.0.2.10:32400", true)
        testConnManager.setMockResponse("https://192.0.2.10:32400", false)
        testConnManager.setMockResponse("https://192.0.2.11:32400", true)
        testConnManager.setMockResponse("https://192.0.2.12:32400", true)

        testConnManager.startExhaustiveProbe([
            { protocol: "http", address: "192.0.2.10", port: 32400, local: true }
        ])
        compare(testConnManager.activeUrl, "http://192.0.2.10:32400", "HTTP-only server connection must preserve http:// protocol")

        testConnManager.startExhaustiveProbe([
            { address: "192.0.2.11", port: 32400, local: true }
        ])
        compare(testConnManager.activeUrl, "https://192.0.2.11:32400", "Missing protocol must default to https://")

        testConnManager.startExhaustiveProbe([
            { protocol: "ftp", address: "192.0.2.12", port: 32400, local: true }
        ])
        compare(testConnManager.activeUrl, "https://192.0.2.12:32400", "Unsupported protocol must default safely to https://")

        testConnManager.setMockResponse("http://[2001:db8::1]:32400", true)
        testConnManager.startExhaustiveProbe([
            { protocol: "http", address: "2001:db8::1", port: 32400, local: true }
        ])
        compare(testConnManager.activeUrl, "http://[2001:db8::1]:32400", "IPv6 literal addresses must be bracketed")

        testConnManager.setMockResponse("http://192.0.2.13:70000", true)
        testConnManager.setMockResponse("http://192.0.2.14:32400", true)
        testConnManager.startExhaustiveProbe([
            { protocol: "http", address: "192.0.2.13", port: 70000, local: true },
            { protocol: "http", address: "192.0.2.14", port: 32400, local: false }
        ])
        compare(testConnManager.activeUrl, "http://192.0.2.14:32400", "Out-of-range port (>65535) must be skipped")
    }

    function test_ssl_allowlist_scopes_ignore_to_lan_and_configured_hosts() {
        verify(testConnManager.isAllowedSslUrl("https://127.0.0.1:32400/identity"), "Loopback IPv4 must be allowed")
        verify(testConnManager.isAllowedSslUrl("https://localhost:32400/identity"), "localhost must be allowed")
        verify(testConnManager.isAllowedSslUrl("https://192.168.1.5:32400/identity"), "192.168/16 must be allowed")
        verify(testConnManager.isAllowedSslUrl("https://10.0.0.2:32400/identity"), "10/8 must be allowed")
        verify(testConnManager.isAllowedSslUrl("https://172.16.5.1:32400/identity"), "172.16/12 must be allowed")
        verify(!testConnManager.isAllowedSslUrl("https://abc-123.plex.direct:32400/identity"), "*.plex.direct must keep full TLS verification")

        verify(!testConnManager.isAllowedSslUrl("https://plex.tv/api/v2/pins"), "Public plex.tv must keep TLS verification")
        verify(!testConnManager.isAllowedSslUrl("https://plex.tv./api/v2/pins"), "Trailing-dot plex.tv. must keep TLS verification")
        verify(!testConnManager.isAllowedSslUrl("https://PLEX.TV./api/v2/pins"), "Uppercase trailing-dot PLEX.TV. must keep TLS verification")
        verify(!testConnManager.isAllowedSslUrl("https://metadata.provider.plex.tv/library"), "*.plex.tv must keep TLS verification")
        verify(!testConnManager.isAllowedSslUrl("https://evil.example/payload"), "Arbitrary public host must keep TLS verification")

        // Only local:true non-IP LAN hostnames registered via syncServers are allowlisted; remote hosts, public IPs, and plex.tv stay blocked
        testConnManager.setIsTestMode(true)
        testConnManager.setMockResponse("https://plex.lan:32400", true)
        testConnManager.setMockResponse("https://custom-plex.example:32400", true)
        testConnManager.syncServers(JSON.stringify([
            { name: "RemotePlex", enabled: true, connections: [
                { protocol: "https", address: "plex.lan", port: 32400, local: true },
                { protocol: "https", address: "198.51.100.10", port: 32400, local: true },
                { protocol: "https", address: "evil.example", port: 32400, local: true },
                { protocol: "https", address: "custom-plex.example", port: 32400, local: false },
                { protocol: "https", address: "plex.tv", port: 443, local: false }
            ]}
        ]), "tok")
        verify(testConnManager.isAllowedSslUrl("https://plex.lan:32400/library/sections"), "local:true LAN hostname must be allowed")
        verify(!testConnManager.isAllowedSslUrl("https://198.51.100.10:32400/library/sections"), "Public IP must never be allowlisted even if local:true")
        verify(!testConnManager.isAllowedSslUrl("https://evil.example:32400/library/sections"), "Public domain must never be allowlisted even if local:true")
        verify(!testConnManager.isAllowedSslUrl("https://custom-plex.example:32400/library/sections"), "Remote host (local:false) must keep full TLS verification")
        verify(!testConnManager.isAllowedSslUrl("https://plex.tv/api/v2/pins"), "plex.tv must never be added to SSL allowlist even if listed in server config")

        // Verify filterIgnorableSslErrors only ignores expected self-signed/LAN error types and fails closed on mixed/revoked/expired or non-LAN hosts
        verify(sslPolicyTestBridge.allowsErrors("https://plex.lan:32400/identity", ["selfSigned", "hostMismatch"]), "Allowlisted LAN host should ignore expected self-signed/mismatch errors")
        verify(!sslPolicyTestBridge.allowsErrors("https://plex.lan:32400/identity", ["selfSigned", "expired"]), "Mixed self-signed + expired errors must fail closed")
        verify(!sslPolicyTestBridge.allowsErrors("https://plex.lan:32400/identity", ["revoked"]), "Revoked certificate must fail closed even on LAN")
        verify(!sslPolicyTestBridge.allowsErrors("https://abc-123.plex.direct:32400/identity", ["selfSigned"]), "*.plex.direct must fail closed")
        verify(!sslPolicyTestBridge.allowsErrors("https://evil.example:32400/identity", ["selfSigned"]), "Public domain must fail closed")

        // Disabling the server evicts plex.lan from the allowlist
        testConnManager.syncServers(JSON.stringify([]), "tok")
        verify(!testConnManager.isAllowedSslUrl("https://plex.lan:32400/library/sections"), "Removed server host must be evicted from SSL allowlist")
    }

    function test_fetch_item_details_sequence_guard_and_encoding() {
        // Verify buildDetailsResourceUrl never leaks primary token onto secondary server
        var fakeRoot = {
            serverUrl: "http://primary:32400",
            token: "primary-tok",
            controller: {
                connectionManager: { activeUrl: "http://primary:32400" },
                apiClient: { currentServerUrl: "http://secondary:32400", currentServerToken: "" }
            }
        }
        compare(PlexDetailsHelper.buildDetailsResourceUrl(fakeRoot, "/library/metadata/1/thumb"), "", "Secondary server without token must return empty URL")

        // Verify percent-encoding and safe token append
        fakeRoot.controller.apiClient.currentServerToken = "sec tok&1"
        compare(
            PlexDetailsHelper.buildDetailsResourceUrl(fakeRoot, "/library/metadata/1/thumb", "_r=2"),
            "http://secondary:32400/library/metadata/1/thumb?X-Plex-Token=sec%20tok%261&_r=2",
            "buildDetailsResourceUrl must encode token and preserve extra query"
        )
        compare(
            PlexDetailsHelper.buildDetailsResourceUrl(fakeRoot, "https://cdn.external.example/poster.jpg"),
            "https://cdn.external.example/poster.jpg",
            "buildDetailsResourceUrl must not prefix or leak token onto external absolute URLs"
        )
        compare(
            PlexDetailsHelper.buildDetailsResourceUrl(fakeRoot, "http://secondary:32400/library/metadata/1/thumb"),
            "http://secondary:32400/library/metadata/1/thumb?X-Plex-Token=sec%20tok%261",
            "buildDetailsResourceUrl must append encoded token to same-origin absolute URLs without duplicating origin"
        )

        // Overlapping fetchItemDetails: only the latest request emits and updates currentServerUrl/Token
        var detailsModel = Qt.createQmlObject('import flex.plex 1.0; PlexApiClient {}', testRoot, "seqDetailsModel")
        var loadedCount = 0
        var lastPayload = ""
        detailsModel.itemDetailsLoaded.connect(function(payload) {
            loadedCount++
            lastPayload = payload
        })
        try {
            detailsModel.fetchItemDetails("https://127.0.0.1:32400", "stale-tok", "100")
            detailsModel.fetchItemDetails("https://127.0.0.1:32400", "latest-tok", "200")
            tryVerify(function() { return loadedCount >= 1 }, 5000, "Latest fetchItemDetails should emit itemDetailsLoaded")
            wait(100)
            compare(loadedCount, 1, "Stale overlapping fetchItemDetails response must be discarded")
            compare(detailsModel.currentServerUrl, "https://127.0.0.1:32400")
            compare(detailsModel.currentServerToken, "latest-tok", "currentServerToken must reflect the latest completed fetch")
            verify(lastPayload.indexOf("200") !== -1, "Payload must correspond to latest ratingKey 200")

            // Failed fetchItemDetails must emit requestFailed (not itemDetailsLoaded) and NOT overwrite active currentServerUrl/Token
            var failedOps = []
            detailsModel.requestFailed.connect(function(op) {
                failedOps.push(op)
            })
            loadedCount = 0
            detailsModel.fetchItemDetails("https://127.0.0.1:9999", "bad-tok", "300")
            tryVerify(function() { return failedOps.length >= 1 }, 5000, "Failed fetchItemDetails should emit requestFailed")
            compare(failedOps[0], "fetchItemDetails")
            compare(loadedCount, 0, "Failed fetchItemDetails must not emit itemDetailsLoaded")
            compare(detailsModel.currentServerUrl, "https://127.0.0.1:32400", "Failed request must not clobber currentServerUrl")
            compare(detailsModel.currentServerToken, "latest-tok", "Failed request must not clobber currentServerToken")
        } finally {
            detailsModel.destroy()
        }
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

    function test_hardening_identity_probe_redirect_302_clear_session_and_sse_event_cap() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "hardenCm")
        var model = Qt.createQmlObject('import flex.plex 1.0; PlexModel {}', testRoot, "hardenModel")
        var listener = Qt.createQmlObject('import flex.plex 1.0; PlexNotificationListener {}', testRoot, "hardenSse")
        var failedSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "requestFailed" }', testRoot, "hardenFailedSpy")
        failedSpy.target = model
        var libSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "notificationReceived" }', testRoot, "hardenLibSpy")
        libSpy.target = listener
        verify(libSpy.valid, "notificationReceived SignalSpy must be valid")

        try {
            // (a) Reset probe tracker and run live /identity probe — must omit X-Plex-Token
            var resetDone = false
            cm.fetchJson("https://127.0.0.1:32400/tests/identity_probe_status?reset=1", "mocktoken", function() { resetDone = true })
            tryVerify(function() { return resetDone }, 5000, "Reset identity probe status")

            cm.setIsTestMode(false)
            cm.token = "secret-probe-tok"
            cm.startExhaustiveProbe([{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }])
            tryCompare(cm, "activeUrl", "https://127.0.0.1:32400", 5000, "Live /identity probe should succeed")

            var probeInfo = null
            cm.fetchJson("https://127.0.0.1:32400/tests/identity_probe_status", "mocktoken", function(body, status) {
                if (status === 200 && body) probeInfo = JSON.parse(body)
            })
            tryVerify(function() { return probeInfo !== null }, 5000, "Should read identity probe status")
            verify(probeInfo.probeCount >= 1, "Mock server should have observed /identity probe")
            compare(probeInfo.sawTokenHeader, "", "/identity probe must NOT send X-Plex-Token header")

            // (b) 302 redirect with valid JSON body must fail cleanly in both PlexModel::fetchEndpoint and requestJson
            var redirStatus = 0
            var redirBody = "unset"
            cm.fetchJson("https://127.0.0.1:32400/tests/redirect_302", "mocktoken", function(body, status) {
                redirBody = body
                redirStatus = status
            })
            tryVerify(function() { return redirStatus !== 0 }, 5000, "requestJson should finish on 302")
            compare(redirStatus, 302, "requestJson must not follow 302 redirects")
            compare(redirBody, "", "requestJson must drop redirect body")

            model.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/tests/redirect_302")
            tryVerify(function() { return failedSpy.count === 1 }, 5000, "PlexModel::fetchEndpoint must emit requestFailed on 302")
            compare(failedSpy.signalArguments[0][0], "fetchEndpoint")
            compare(failedSpy.signalArguments[0][1], 302)

            // (c) In-flight requestJson callback must be dropped when clearSession() runs
            var slowCalled = false
            cm.fetchJson("https://127.0.0.1:32400/tests/slow_json", "mocktoken", function() { slowCalled = true })
            cm.clearSession()
            wait(550)
            compare(slowCalled, false, "In-flight requestJson callback must be aborted/dropped after clearSession()")

            // (d) SSE oversized event: name (>1024 bytes) must drop frame without breaking stream
            listener.connectToServer("https://127.0.0.1:32400", "mocktoken")
            tryCompare(listener, "connected", true, 5000, "SSE listener should connect")

            var pushDone = false
            cm.requestJson("POST", "https://127.0.0.1:32400/tests/push_sse_scenario?name=oversized_event_name", "mocktoken", function() { pushDone = true })
            tryVerify(function() { return pushDone }, 5000, "Should push oversized_event_name scenario")
            wait(250)
            compare(libSpy.count, 0, "Oversized SSE event name frame must be dropped")

            var pushValidDone = false
            cm.requestJson("POST", "https://127.0.0.1:32400/tests/push_sse_scenario?name=timeline_state9", "mocktoken", function() { pushValidDone = true })
            tryVerify(function() { return pushValidDone }, 5000, "Should push valid timeline_state9 scenario")
            tryVerify(function() { return libSpy.count === 1 }, 5000, "Valid SSE frame after oversized event name must still be delivered")
        } finally {
            listener.disconnectFromServer()
            libSpy.destroy()
            failedSpy.destroy()
            listener.destroy()
            model.destroy()
            cm.destroy()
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

    function test_remote_plex_direct_preserves_https_uri_in_probe_and_helpers() {
        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "pdConnMgr")
        cm.setIsTestMode(true)
        var remoteUri = "https://203-0-113-10.abc.plex.direct:22469"
        cm.setMockResponse(remoteUri, true)
        cm.setMockResponse("https://203.0.113.10:22469", false)
        cm.setMockResponse("https://192.168.1.20:32400", true)
        cm.setMockResponse("https://192-168-1-20.abc.plex.direct:32400", false)

        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: ""; property string token: "primary-tok"; property string serverList: "[]"; property string enabledLibraries: "{}"; property int connectionVersion: 4 }', testRoot, "pdSettings")
        var initialServerList = JSON.stringify([
            {
                name: "RemoteDirect",
                enabled: true,
                owned: true,
                remoteUrl: remoteUri,
                connections: [
                    { protocol: "https", address: "203.0.113.10", port: 22469, uri: remoteUri, local: false }
                ]
            }
        ])
        fakeSettings.serverList = initialServerList
        var ctrlComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/GlobalController.qml")
        compare(ctrlComp.status, Component.Ready)
        var ctrl = ctrlComp.createObject(testRoot, {
            connectionManager: cm,
            appSettings: fakeSettings
        })
        verify(ctrl !== null)
        try {
            cm.startExhaustiveProbe([
                { protocol: "https", address: "203.0.113.10", port: 22469, uri: remoteUri, local: false }
            ])
            compare(cm.activeUrl, remoteUri, "Remote *.plex.direct probe must preserve HTTPS conn.uri")

            cm.startExhaustiveProbe([
                { protocol: "https", address: "192.168.1.20", port: 32400, uri: "https://192-168-1-20.abc.plex.direct:32400", local: true }
            ])
            compare(cm.activeUrl, "https://192.168.1.20:32400", "Local *.plex.direct with private IP should still probe direct LAN address over HTTPS")

            compare(
                PlexUrlHelper.sanitizePlexDirectUrl(remoteUri, "203.0.113.10", 22469),
                remoteUri,
                "sanitizePlexDirectUrl must not downgrade public remote *.plex.direct HTTPS to HTTP"
            )
            compare(
                PlexUrlHelper.resolveConnectionUrl({ protocol: "https", address: "203.0.113.10", port: 22469, uri: remoteUri, local: false }),
                remoteUri,
                "resolveConnectionUrl must preserve remote HTTPS uri"
            )
            compare(
                PlexUrlHelper.resolveConnectionUrl({ protocol: "https", address: "192.168.1.20", port: 32400, uri: "https://192-168-1-20.abc.plex.direct:32400", local: true }),
                "https://192.168.1.20:32400",
                "resolveConnectionUrl must preserve HTTPS for local *.plex.direct connections"
            )

            ctrl.startupLogic()
            var saved = JSON.parse(fakeSettings.serverList)
            compare(saved[0].remoteUrl, remoteUri, "startupLogic must not purge or downgrade remoteUrl plex.direct entries")
        } finally {
            ctrl.destroy()
            fakeSettings.destroy()
            cm.destroy()
        }
    }
}
