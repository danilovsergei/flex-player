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

            // Empty token must NOT silently inherit m_detailsToken from fetchItemDetails
            var emptyTokReqId = testApiClient.deletePlaylist("https://127.0.0.1:32400", "", "p_norm_test")
            tryVerify(function() { return spy.count === 1 }, 5000, "Empty-token deletePlaylist should fail validation")
            compare(spy.signalArguments[0][0], emptyTokReqId)
            compare(spy.signalArguments[0][1], false, "Empty-token deletePlaylist must not inherit fetchItemDetails token")

            // Explicit token with trailing slash must normalize URL and succeed (no double-slash 404)
            var reqId = testApiClient.deletePlaylist("https://127.0.0.1:32400/", "mocktoken", "p_norm_test")
            tryVerify(function() { return spy.count === 2 }, 5000, "Normalized trailing-slash deletePlaylist should succeed")
            compare(spy.signalArguments[1][0], reqId)
            compare(spy.signalArguments[1][1], true, "Normalized deletePlaylist should succeed: " + spy.signalArguments[1][2])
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
