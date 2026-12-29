import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    id: testRoot
    name: "MpvAsyncCommandTest"
    when: windowShown
    width: 1280
    height: 720

    property var activeApp: null

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    function createApp() {
        var app = createTemporaryObject(appComponent, testRoot.Window.contentItem);
        verify(app !== null, "Main app should be created");
        activeApp = app;
        app.appSettings.token = "";
        app.appSettings.enabledLibraries = "{}";
        app.appSettings.serverList = "[]";
        return app;
    }

    function cleanup() {
        if (activeApp && activeApp.appSettings) {
            activeApp.appSettings.token = "";
            activeApp.appSettings.serverList = "[]";
            activeApp.appSettings.enabledLibraries = "{}";
        }
        activeApp = null;
    }

    function test_mpv_command_queued_stop_and_hidden_blackout_guards() {
        var app = createApp();
        var player = findChild(app, "playerView");
        var mpv = findChild(app, "mpvObject");
        var blackout = findChild(player, "videoBlackout");
        verify(player !== null && mpv !== null && blackout !== null);

        var filePath = Qt.resolvedUrl("dummy1.mkv").toString().replace(/^file:\/\//, "");
        player.visible = true;
        player.playMedia(filePath, 0, "", 10000, "auto", "no", []);
        tryCompare(mpv, "idleActive", false, 10000);

        // Exiting player must hide immediately via queued stop and transition mpv back to idle
        player.exitPlayer();
        compare(player.visible, false);
        tryCompare(mpv, "idleActive", true, 10000);

        // Late videoReconfig while player is hidden must not lift videoBlackout
        mpv.videoReconfig();
        wait(350);
        compare(player.visible, false);
        // Re-show player to read videoBlackout's own visibility (Item.visible inherits parent)
        player.visible = true;
        compare(blackout.visible, true);

        // Already-running revealTimer must not lift videoBlackout if player is hidden before it fires
        mpv.videoReconfig();
        player.visible = false;
        wait(350);
        player.visible = true;
        compare(blackout.visible, true);
        player.visible = false;
    }
}
