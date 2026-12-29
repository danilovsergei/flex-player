import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "ConnectivityRaceTest"
    when: windowShown
    width: 800
    height: 600

    Item {
        id: rootApp 
        property var appSettings: AppConfig { 
            id: appCfg
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini" 
            connectionVersion: 5
        }
        property var connectionManager: PlexConnectionManager { 
            id: connMgr
            objectName: "connectionManager" 
        }
        
        anchors.fill: parent

        SettingsWindow {
            id: settingsWindow
            anchors.fill: parent
            visible: true
            
            // Explicitly provide dependencies that are usually global
            appSettings: rootApp.appSettings
            connectionManager: rootApp.connectionManager
        }
    }

    function test_connectivity_race_and_priority() {
        var cm = connMgr;
        
        // 1. Simulate a Plex resource response with messy data
        var mockServer = {
            name: "omv-test",
            product: "Plex Media Server",
            connections: [
                { address: "198.51.100.10", port: 32400, local: true, protocol: "https" },
                { address: "203.0.113.10", port: 22469, local: false, protocol: "https" },
                { address: "192.0.2.10", port: 32400, local: true, protocol: "https" }
            ]
        };

        // 2. Setup mock responses in the C++ engine
        cm.setIsTestMode(true);
        // Docker fails
        cm.setMockResponse("https://198.51.100.10:32400", false);
        // External succeeds
        cm.setMockResponse("https://203.0.113.10:22469", true);
        // Internal succeeds (This must win because it's Local!)
        cm.setMockResponse("https://192.0.2.10:32400", true);

        // 3. Trigger the probe logic (as the "Test" button does)
        console.log("Starting test probe...");
        cm.startExhaustiveProbe(mockServer.connections);

        // 4. Assert State transitions (Synchronous in mock mode)
        compare(cm.activeUrl, "https://192.0.2.10:32400", "Local IP should win even if External succeeds");
        
        console.log("Test passed: Local IP successfully won the race over External IP.");
    }

    function test_async_probe_local_grace_timer_remote_fallback_and_probe_gen() {
        var cm = connMgr;
        function setIdentityDelay(ms) {
            var done = false;
            var ok = false;
            cm.fetchJson("https://127.0.0.1:32401/tests/set_identity_delay?ms=" + ms, "mocktoken", function(body, status) {
                ok = (status === 200);
                done = true;
            });
            tryVerify(function() { return done; }, 5000, "Setting mock identity delay should finish");
            verify(ok, "Setting mock identity delay to " + ms + "ms should return HTTP 200");
        }

        var remoteAndLocal = [
            { protocol: "https", address: "127.0.0.1", port: 32400, uri: "https://mock-remote.test:32400", local: false },
            { protocol: "https", address: "127.0.0.1", port: 32401, local: true }
        ];

        cm.clearSession();
        cm.setIsTestMode(false);
        try {
            // Subcase A: grace timer waits for delayed local (150ms < 500ms grace) so local beats fast remote
            setIdentityDelay(150);
            cm.startExhaustiveProbe(remoteAndLocal);
            tryVerify(function() { return !cm.isResolving && cm.activeUrl !== ""; }, 5000, "Subcase A probe should resolve");
            compare(cm.activeUrl, "https://127.0.0.1:32401", "Grace timer must let delayed local win over fast remote");

            // Subcase B: grace timer expires before very slow local (800ms > 500ms grace); remote wins via conn.uri and late local reply is dropped
            cm.clearSession();
            setIdentityDelay(800);
            cm.startExhaustiveProbe(remoteAndLocal);
            tryVerify(function() { return !cm.isResolving && cm.activeUrl !== ""; }, 5000, "Subcase B probe should resolve on remote grace timeout");
            compare(cm.activeUrl, "https://mock-remote.test:32400", "Expired grace timer must pick remote conn.uri");
            wait(450);
            compare(cm.activeUrl, "https://mock-remote.test:32400", "Late local reply after grace timeout must be dropped by m_probeGen");

            // Subcase C: dead local immediately falls back to live remote via conn.uri
            cm.clearSession();
            setIdentityDelay(0);
            cm.startExhaustiveProbe([
                { protocol: "https", address: "127.0.0.1", port: 1, local: true },
                { protocol: "https", address: "127.0.0.1", port: 32400, uri: "https://mock-remote.test:32400", local: false }
            ]);
            tryVerify(function() { return !cm.isResolving && cm.activeUrl !== ""; }, 5000, "Subcase C probe should fall back to remote");
            compare(cm.activeUrl, "https://mock-remote.test:32400", "Failed local must fall back to remote conn.uri");

            // Subcase D: clearSession() invalidates in-flight probe via m_probeGen
            cm.clearSession();
            setIdentityDelay(250);
            cm.startExhaustiveProbe([
                { protocol: "https", address: "127.0.0.1", port: 32401, local: true }
            ]);
            compare(cm.isResolving, true, "Probe should be in flight before clearSession");
            cm.clearSession();
            wait(350);
            compare(cm.activeUrl, "", "In-flight probe reply after clearSession must be discarded");
            compare(cm.isResolving, false, "isResolving must remain false after clearSession");
        } finally {
            setIdentityDelay(0);
            cm.clearSession();
            cm.setIsTestMode(true);
        }
    }
}
