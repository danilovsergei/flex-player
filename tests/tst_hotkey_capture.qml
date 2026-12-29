import QtQuick
import QtCore
import QtTest
import "../src"

Item {
    width: 1280
    height: 720

    Main {
        id: app
        configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        width: 1280
        height: 720
    }

    TestCase {
        name: "HotkeyCaptureTest"
        parent: app.contentItem
        when: windowShown

        function initTestCase() {
            app.appSettings.serverUrl = "https://127.0.0.1:32400";
            app.controller.connectionManager.setIsTestMode(true);
            app.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true);
            app.appSettings.token = "test_token";
            app.controller.startupLogic();
            var sw = findChild(app, "settingsWindow");
            if (sw) sw.closeSettings();
        }

        function test_58_extra_hotkeys() {
            var settingsWin = findChild(app, "settingsWindow");
            verify(settingsWin !== null, "settingsWindow should exist");
            var origPP = app.appSettings.playPauseHotkey;
            var origVolUp = app.appSettings.volumeUpHotkey;
            var origVolDown = app.appSettings.volumeDownHotkey;
            try {
                settingsWin.visible = true;
                settingsWin.openTab(2, "", "");
                waitForRendering(settingsWin);

                var overlay = findChild(settingsWin, "hotkeyOverlay");
                verify(overlay !== null, "hotkeyOverlay should exist");

                var setBtnPP = findChild(settingsWin, "setPpHotkeyBtn");
                verify(setBtnPP !== null, "setPpHotkeyBtn should exist");
                tryCompare(setBtnPP, "visible", true, 2000);
                mouseClick(setBtnPP, setBtnPP.width / 2, setBtnPP.height / 2);
                tryCompare(overlay, "visible", true, 2000);
                tryCompare(overlay, "activeFocus", true, 2000);
                keyClick(Qt.Key_K, Qt.NoModifier, 0);
                tryCompare(overlay, "visible", false, 2000, "hotkeyOverlay should close after K key press");
                var ppHotkeyText = findChild(settingsWin, "ppHotkeyText");
                verify(ppHotkeyText !== null, "ppHotkeyText should exist");
                tryCompare(ppHotkeyText, "text", "K", 2000, "UI should update to show new hotkey \"K\"");

                var setBtnVolUp = findChild(settingsWin, "setVolUpHotkeyBtn");
                verify(setBtnVolUp !== null, "setVolUpHotkeyBtn should exist");
                mouseClick(setBtnVolUp, setBtnVolUp.width / 2, setBtnVolUp.height / 2);
                tryCompare(overlay, "visible", true, 2000);
                tryCompare(overlay, "activeFocus", true, 2000);
                keyClick(Qt.Key_Up, Qt.NoModifier, 0);
                tryCompare(overlay, "visible", false, 2000, "hotkeyOverlay should close after Up key press");
                var volUpText = findChild(settingsWin, "volUpHotkeyText");
                tryCompare(volUpText, "text", "Up", 2000, "UI should update to show new hotkey \"Up\"");

                var setBtnVolDown = findChild(settingsWin, "setVolDownHotkeyBtn");
                verify(setBtnVolDown !== null, "setVolDownHotkeyBtn should exist");
                mouseClick(setBtnVolDown, setBtnVolDown.width / 2, setBtnVolDown.height / 2);
                tryCompare(overlay, "visible", true, 2000);
                tryCompare(overlay, "activeFocus", true, 2000);
                keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                tryCompare(overlay, "visible", false, 2000, "hotkeyOverlay should close after Down key press");
                var volDownText = findChild(settingsWin, "volDownHotkeyText");
                tryCompare(volDownText, "text", "Down", 2000, "UI should update to show new hotkey \"Down\"");
            } finally {
                app.appSettings.playPauseHotkey = origPP;
                app.appSettings.volumeUpHotkey = origVolUp;
                app.appSettings.volumeDownHotkey = origVolDown;
                settingsWin.visible = false;
            }
        }
    }
}
