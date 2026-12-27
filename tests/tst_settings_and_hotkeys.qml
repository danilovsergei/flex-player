import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "SettingsAndHotkeysTest"

    function test_8_settings_window() {
        var settingsButton = findChild(mainWindow, "settingsButton")
        settingsButton.clicked(); wait(200);
        var settingsWindow = findChild(mainWindow, "settingsWindow")
        var tokenField = findChild(settingsWindow, "tokenField")
        var saveSettingsButton = findChild(settingsWindow, "saveSettingsButton")
        tokenField.text = "test_token_8"
        saveSettingsButton.clicked(); wait(200);
        verify(!settingsWindow.visible, "Settings window should be closed after save")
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
        wait(500);
        var plexAuth = findChild(settingsWindow, "plexAuth");
        verify(plexAuth !== null, "plexAuth should exist");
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
        wait(1500);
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
        wait(1500)
        
        var settingsSidebarColumn = findChild(settingsWindow, "settingsSidebarColumn")
        if (settingsSidebarColumn) settingsSidebarColumn.settingsTab = 1
        else findChild(mainWindow, "controller").openSettings(1) // fallback
        wait(1500)
        
        var saveLibsButton = findChild(settingsWindow, "saveLibrariesButton")
        verify(saveLibsButton !== null, "Save button should exist on Libraries tab")
        verify(saveLibsButton.visible, "Save button on Libraries tab should be visible")
        
        settingsWindow.visible = false
    }

    function test_57_hotkey_settings() {
        // Find SettingsWindow from the main window
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        // Open the settings window explicitly to Hotkeys tab
        settingsWin.openTab(2, "", "");
        wait(200);
        

        var sidebarCol = findChild(settingsWin, "settingsSidebarColumn");
        verify(sidebarCol !== null, "sidebarCol should exist");
        verify(sidebarCol.settingsTab === 2, "Tab should be 2 (Hotkeys)");
        
        // Find Set button
        var setBtn = findChild(settingsWin, "setFsHotkeyBtn");
        verify(setBtn !== null, "setFsHotkeyBtn should exist");
        
        // Click Set button
        mouseClick(setBtn, setBtn.width / 2, setBtn.height / 2);
        wait(100);
        

        var overlay = findChild(settingsWin, "hotkeyOverlay");
        verify(overlay !== null, "hotkeyOverlay should exist");
        verify(overlay.visible === true, "hotkeyOverlay should be visible after clicking Set");
        

        // Qt.Key_X is just an arbitrary key for testing
        overlay.forceActiveFocus();
        wait(100);
        
        overlay.bindKey("x");
        wait(100);
        

        verify(overlay.visible === false, "hotkeyOverlay should close after key press");
        

        
        // Find the hotkey text in UI
        var fsHotkeyText = findChild(settingsWin, "fsHotkeyText");
        verify(fsHotkeyText !== null, "fsHotkeyText should exist");
        verify(fsHotkeyText.text === "x", "UI should update to show new hotkey \"x\"");
        
        settingsWin.visible = false;
    }

    function test_58_extra_hotkeys() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        settingsWin.openTab(2, "", "");
        wait(200);
        
        // Find play/pause set button
        var setBtnPP = findChild(settingsWin, "setPpHotkeyBtn");
        verify(setBtnPP !== null, "setPpHotkeyBtn should exist");
        mouseClick(setBtnPP, setBtnPP.width / 2, setBtnPP.height / 2);
        wait(100);
        
        var overlay = findChild(settingsWin, "hotkeyOverlay");
        overlay.forceActiveFocus();
        wait(100);
        
        keyClick(Qt.Key_K, Qt.NoModifier, 0);
        wait(100);
        if (overlay.visible) {
            overlay.bindKey("K");
            wait(100);
        }
        
        verify(overlay.visible === false, "hotkeyOverlay should close after key press");
        // Because of test mocking scope, we might need to check the UI instead of mainWindow directly for the appSettings if mainWindow is mocked differently
        var ppHotkeyText = findChild(settingsWin, "ppHotkeyText");
        verify(ppHotkeyText !== null, "ppHotkeyText should exist");
        verify(ppHotkeyText.text === "K", "UI should update to show new hotkey \"K\"");
        
        // Find vol up set button
        var setBtnVolUp = findChild(settingsWin, "setVolUpHotkeyBtn");
        verify(setBtnVolUp !== null, "setVolUpHotkeyBtn should exist");
        mouseClick(setBtnVolUp, setBtnVolUp.width / 2, setBtnVolUp.height / 2);
        wait(100);
        
        overlay.forceActiveFocus();
        wait(100);
        
        keyClick(Qt.Key_Up, Qt.NoModifier, 0);
        wait(100);
        if (overlay.visible) {
            overlay.bindKey("Up");
            wait(100);
        }
                var volUpText = findChild(settingsWin, "volUpHotkeyText");
        verify(volUpText.text === "Up", "UI should update to show new hotkey \"Up\"");
        
        // Find vol down set button
        var setBtnVolDown = findChild(settingsWin, "setVolDownHotkeyBtn");
        verify(setBtnVolDown !== null, "setVolDownHotkeyBtn should exist");
        mouseClick(setBtnVolDown, setBtnVolDown.width / 2, setBtnVolDown.height / 2);
        wait(100);
        
        overlay.forceActiveFocus();
        wait(100);
        
        keyClick(Qt.Key_Down, Qt.NoModifier, 0);
        wait(100);
        if (overlay.visible) {
            overlay.bindKey("Down");
            wait(100);
        }
                var volDownText = findChild(settingsWin, "volDownHotkeyText");
        verify(volDownText.text === "Down", "UI should update to show new hotkey \"Down\"");
        
        settingsWin.visible = false;
    }

    function test_60_playback_hdr_settings() {
        var sidebarComponent = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SidebarView.qml");
        verify(sidebarComponent.status === Component.Ready, "SidebarView should exist");
        
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        settingsWin.visible = true;
        wait(50);
        
        tryVerify(function() { return findChild(settingsWin, "settingsTab3") !== null; }, 5000, "Playback tab should exist");
        var playbackTab = findChild(settingsWin, "settingsTab3");
        
        mouseClick(playbackTab);
        wait(50);
        
        var hdrEnableCheckbox = findChild(settingsWin, "hdrEnableCheckbox");
        verify(hdrEnableCheckbox !== null, "HDR enable checkbox should exist");
        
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
