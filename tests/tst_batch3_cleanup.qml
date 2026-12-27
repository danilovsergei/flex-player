import QtQuick
import QtTest
import flex.plex 1.0
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper

TestCase {
    name: "Batch3CleanupTest"
    when: windowShown
    width: 800
    height: 600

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
        spy.target = testModel
        try {
            var reqId = testModel.createAudioPlaylist("", "mocktoken", "Title", "t1")
            tryVerify(function() { return spy.count === 1 }, 1000, "Missing serverUrl must emit failure asynchronously after returning requestId")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], false, "Missing serverUrl must fail validation")

            spy.clear()
            reqId = testModel.createAudioPlaylist("https://127.0.0.1:32400", "mocktoken", "Batch3 + Mix", "t1,t2")
            tryVerify(function() { return spy.count === 1 }, 5000, "createAudioPlaylist should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "createAudioPlaylist should succeed: " + spy.signalArguments[0][2])

            spy.clear()
            reqId = testModel.appendPlaylistItems("https://127.0.0.1:32400", "mocktoken", "p1", "t3")
            tryVerify(function() { return spy.count === 1 }, 5000, "appendPlaylistItems should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "appendPlaylistItems should succeed: " + spy.signalArguments[0][2])

            spy.clear()
            reqId = testModel.replacePlaylistItems("https://127.0.0.1:32400", "mocktoken", "p1", "t1")
            tryVerify(function() { return spy.count === 1 }, 5000, "replacePlaylistItems should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "replacePlaylistItems should succeed: " + spy.signalArguments[0][2])

            spy.clear()
            reqId = testModel.deletePlaylist("https://127.0.0.1:32400", "mocktoken", "p_batch3_temp")
            tryVerify(function() { return spy.count === 1 }, 5000, "deletePlaylist should complete against mock server")
            compare(spy.signalArguments[0][0], reqId)
            compare(spy.signalArguments[0][1], true, "deletePlaylist should succeed: " + spy.signalArguments[0][2])
        } finally {
            spy.destroy()
        }
    }

    function test_plex_model_trailing_slash_token_normalization() {
        var loadSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "endpointLoaded" }', this)
        loadSpy.target = testModel
        var spy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "playlistMutated" }', this)
        spy.target = testModel
        try {
            testModel.fetchEndpoint("https://127.0.0.1:32400/", "mocktoken", "/library/sections")
            compare(testModel.currentServerToken, "mocktoken")
            tryVerify(function() { return loadSpy.count >= 1 }, 5000, "Initial trailing-slash fetchEndpoint should complete")
            // Empty token with same host minus trailing slash should reuse mocktoken
            var reqId = testModel.deletePlaylist("https://127.0.0.1:32400", "", "p_norm_test")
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
}
