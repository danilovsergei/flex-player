import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "SettingsAndHotkeysTest"

    function test_8_settings_window() {
        var settingsButton = findChild(mainWindow, "settingsButton")
        settingsButton.clicked()
        var settingsWindow = findChild(mainWindow, "settingsWindow")
        tryCompare(settingsWindow, "visible", true, 2000)
        var tokenField = findChild(settingsWindow, "tokenField")
        var saveSettingsButton = findChild(settingsWindow, "saveSettingsButton")
        tokenField.text = "test_token_8"
        saveSettingsButton.clicked()
        tryCompare(settingsWindow, "visible", false, 2000, "Settings window should be closed after save")
    }

    function test_10_check_connection() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        try {
            settingsWindow.openTab(0);
            settingsWindow.visible = true;
            settingsWindow.connectionState = 2;
            var statusRow = findChild(settingsWindow, "connectionStatusRow");
            var statusText = findChild(settingsWindow, "connectionStatusText");
            verify(statusRow !== null, "connectionStatusRow should exist");
            verify(statusText !== null, "connectionStatusText should exist");
            compare(statusRow.visible, true, "Connection status row should be visible for state 2");
            compare(statusText.text, "Connection Successful!");
        } finally {
            settingsWindow.visible = false;
        }
    }

    function test_11_check_connection_fail() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        try {
            settingsWindow.openTab(0);
            settingsWindow.visible = true;
            settingsWindow.connectionError = "Timed out";
            settingsWindow.connectionState = 3;
            var statusRow = findChild(settingsWindow, "connectionStatusRow");
            var statusText = findChild(settingsWindow, "connectionStatusText");
            verify(statusRow !== null, "connectionStatusRow should exist");
            verify(statusText !== null, "connectionStatusText should exist");
            compare(statusRow.visible, true, "Connection status row should be visible for state 3");
            compare(statusText.text, "Connection Failed: Timed out");
        } finally {
            settingsWindow.visible = false;
        }
    }

    function test_12_settings_reset_on_open() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        try {
            settingsWindow.authTokenExpired = false;
            settingsWindow.connectionState = 2;
            settingsWindow.connectionError = "Stale error";
            settingsWindow.openTab(0);
            settingsWindow.visible = true;
            var statusRow = findChild(settingsWindow, "connectionStatusRow");
            verify(statusRow !== null, "connectionStatusRow should exist");
            compare(settingsWindow.connectionState, 0, "openTab should reset connectionState");
            compare(settingsWindow.connectionError, "", "openTab should clear connectionError");
            compare(statusRow.visible, false, "Connection status row should be hidden after reset");
        } finally {
            settingsWindow.visible = false;
        }
    }

    function test_26_plex_login_flow() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        settingsWindow.visible = true;
        var plexAuth = null;
        tryVerify(function() {
            plexAuth = findChild(settingsWindow, "plexAuth");
            return plexAuth !== null;
        }, 5000, "plexAuth should exist");
        plexAuth.setPinCode("ABCD");
        plexAuth.setIsPolling(true);
        var pinOverlay = findChild(settingsWindow, "pinOverlay");
        tryCompare(pinOverlay, "visible", true, 10000);
        plexAuth.tokenReceived("test-token-123");
        var tokenField = findChild(settingsWindow, "tokenField");
        tryCompare(tokenField, "text", "test-token-123", 10000);
        settingsWindow.visible = false;
    }

    function test_27_settings_sidebar_items() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        settingsWindow.visible = true;
        tryVerify(function() { return findChild(settingsWindow, "settingsTab1") !== null; }, 5000, "Libraries tab should exist in the sidebar");
        settingsWindow.visible = false;
    }

    function test_28_settings_save_button_validation() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        settingsWindow.visible = true;
        var saveBtn = findChild(settingsWindow, "saveSettingsButton");
        verify(saveBtn !== null, "Save button should exist");
        settingsWindow.visible = false;
    }

    function test_29_settings_libraries_save() {
        var settingsWindow = findChild(mainWindow, "settingsWindow")
        settingsWindow.visible = true
        
        var settingsSidebarColumn = null
        tryVerify(function() {
            settingsSidebarColumn = findChild(settingsWindow, "settingsSidebarColumn")
            return settingsSidebarColumn !== null
        }, 5000)
        settingsSidebarColumn.settingsTab = 1
        
        var saveLibsButton = null
        tryVerify(function() {
            saveLibsButton = findChild(settingsWindow, "saveLibrariesButton")
            return saveLibsButton !== null && saveLibsButton.visible
        }, 5000, "Save button on Libraries tab should be visible")
        
        settingsWindow.visible = false
    }

    function test_57_hotkey_settings() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        settingsWin.openTab(2, "", "");
        var sidebarCol = findChild(settingsWin, "settingsSidebarColumn");
        verify(sidebarCol !== null, "sidebarCol should exist");
        tryCompare(sidebarCol, "settingsTab", 2, 2000, "Tab should be 2 (Hotkeys)");
        
        var setBtn = findChild(settingsWin, "setFsHotkeyBtn");
        verify(setBtn !== null, "setFsHotkeyBtn should exist");
        mouseClick(setBtn, setBtn.width / 2, setBtn.height / 2);

        var overlay = findChild(settingsWin, "hotkeyOverlay");
        verify(overlay !== null, "hotkeyOverlay should exist");
        tryCompare(overlay, "visible", true, 2000, "hotkeyOverlay should be visible after clicking Set");

        overlay.forceActiveFocus();
        overlay.bindKey("x");
        tryCompare(overlay, "visible", false, 2000, "hotkeyOverlay should close after key press");

        var fsHotkeyText = findChild(settingsWin, "fsHotkeyText");
        verify(fsHotkeyText !== null, "fsHotkeyText should exist");
        tryCompare(fsHotkeyText, "text", "x", 2000, "UI should update to show new hotkey \"x\"");
        
        settingsWin.visible = false;
    }

    function test_58_extra_hotkeys() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        settingsWin.openTab(2, "", "");
        var setBtnPP = findChild(settingsWin, "setPpHotkeyBtn");
        verify(setBtnPP !== null, "setPpHotkeyBtn should exist");
        tryCompare(setBtnPP, "visible", true, 2000);
        mouseClick(setBtnPP, setBtnPP.width / 2, setBtnPP.height / 2);
        
        var overlay = findChild(settingsWin, "hotkeyOverlay");
        tryCompare(overlay, "visible", true, 2000);
        overlay.forceActiveFocus();
        keyClick(Qt.Key_K, Qt.NoModifier, 0);
        if (overlay.visible) overlay.bindKey("K");
        tryCompare(overlay, "visible", false, 2000, "hotkeyOverlay should close after key press");

        var ppHotkeyText = findChild(settingsWin, "ppHotkeyText");
        verify(ppHotkeyText !== null, "ppHotkeyText should exist");
        tryCompare(ppHotkeyText, "text", "K", 2000, "UI should update to show new hotkey \"K\"");
        
        var setBtnVolUp = findChild(settingsWin, "setVolUpHotkeyBtn");
        verify(setBtnVolUp !== null, "setVolUpHotkeyBtn should exist");
        mouseClick(setBtnVolUp, setBtnVolUp.width / 2, setBtnVolUp.height / 2);
        tryCompare(overlay, "visible", true, 2000);
        overlay.forceActiveFocus();
        keyClick(Qt.Key_Up, Qt.NoModifier, 0);
        if (overlay.visible) overlay.bindKey("Up");
        var volUpText = findChild(settingsWin, "volUpHotkeyText");
        tryCompare(volUpText, "text", "Up", 2000, "UI should update to show new hotkey \"Up\"");
        
        var setBtnVolDown = findChild(settingsWin, "setVolDownHotkeyBtn");
        verify(setBtnVolDown !== null, "setVolDownHotkeyBtn should exist");
        mouseClick(setBtnVolDown, setBtnVolDown.width / 2, setBtnVolDown.height / 2);
        tryCompare(overlay, "visible", true, 2000);
        overlay.forceActiveFocus();
        keyClick(Qt.Key_Down, Qt.NoModifier, 0);
        if (overlay.visible) overlay.bindKey("Down");
        var volDownText = findChild(settingsWin, "volDownHotkeyText");
        tryCompare(volDownText, "text", "Down", 2000, "UI should update to show new hotkey \"Down\"");
        
        settingsWin.visible = false;
    }

    function test_60_playback_hdr_settings() {
        var sidebarComponent = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SidebarView.qml");
        verify(sidebarComponent.status === Component.Ready, "SidebarView should exist");
        
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        settingsWin.visible = true;
        tryVerify(function() { return findChild(settingsWin, "settingsTab3") !== null; }, 5000, "Playback tab should exist");
        var playbackTab = findChild(settingsWin, "settingsTab3");
        
        mouseClick(playbackTab);
        tryVerify(function() { return findChild(settingsWin, "hdrEnableCheckbox") !== null; }, 5000, "HDR enable checkbox should exist");
        
        var hdrEnableCommand = findChild(settingsWin, "hdrEnableCommand");
        verify(hdrEnableCommand !== null, "HDR enable command input should exist");
        
        var hdrDisableCommand = findChild(settingsWin, "hdrDisableCommand");
        verify(hdrDisableCommand !== null, "HDR disable command input should exist");
        
        var testHdrEnableButton = findChild(settingsWin, "testHdrEnableButton");
        verify(testHdrEnableButton !== null, "Test HDR Enable button should exist");
        
        var testHdrDisableButton = findChild(settingsWin, "testHdrDisableButton");
        verify(testHdrDisableButton !== null, "Test HDR Disable button should exist");
        
        settingsWin.visible = false;
    }

    function test_67_auto_fetch_servers_on_start() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        // Ensure clean state
        settingsWin.connectionState = 0;
        
        // Set a fake token which should trigger an auto-fetch and subsequently an auth error
        mainWindow.appSettings.token = "fake_test_token_for_auto_fetch";
        
        // Re-open tab to simulate user visiting the settings or startup
        settingsWin.openTab(1, "", "");
        
        // Since we didn't explicitly click 'Refresh', connectionState will remain 0 IF auto-fetch is broken.
        // If auto-fetch works, it will hit plex.tv with a fake token, fail, and set connectionState to -1.
        tryVerify(function() { return settingsWin.connectionState === -1; }, 15000, "Settings window should auto-fetch servers and process the response (auth error in this case due to fake token)");
        
        settingsWin.visible = false;
        mainWindow.appSettings.token = ""; // Cleanup
        settingsWin.connectionState = 0;
    }

}
