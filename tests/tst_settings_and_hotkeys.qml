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
            settingsWindow.testAndSetBestConnection({
                name: "Mock Server",
                enabled: true,
                connections: [{ local: true, uri: "https://127.0.0.1:32400", address: "127.0.0.1", port: 32400 }]
            });
            tryCompare(settingsWindow, "connectionState", 2, 5000, "Mocked probe against mock server should succeed");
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
        var cm = mainWindow.controller.connectionManager;
        try {
            cm.setMockResponse("https://127.0.0.1:32400", false);
            settingsWindow.openTab(0);
            settingsWindow.visible = true;
            settingsWindow.testAndSetBestConnection({
                name: "Mock Server",
                enabled: true,
                connections: [{ local: true, uri: "https://127.0.0.1:32400", address: "127.0.0.1", port: 32400 }]
            });
            tryCompare(settingsWindow, "connectionState", 3, 5000, "Failing probe on registered Mock Server should hit state 3");
            var statusRow = findChild(settingsWindow, "connectionStatusRow");
            var statusText = findChild(settingsWindow, "connectionStatusText");
            verify(statusRow !== null, "connectionStatusRow should exist");
            verify(statusText !== null, "connectionStatusText should exist");
            compare(statusRow.visible, true, "Connection status row should be visible for state 3");
            verify(settingsWindow.connectionError.length > 0, "connectionError must be non-empty on probe failure");
            verify(statusText.text.indexOf("Connection Failed: ") === 0 && statusText.text.length > "Connection Failed: ".length,
                   "Status text must include a failure reason, got: " + statusText.text);
        } finally {
            cm.setMockResponse("https://127.0.0.1:32400", true);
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
        var sidebarCol = findChild(settingsWindow, "settingsSidebarColumn");
        try {
            settingsWindow.openTab(0);
            settingsWindow.visible = true;
            waitForRendering(settingsWindow);
            for (var i = 0; i < 5; i++) {
                var tab = findChild(settingsWindow, "settingsTab" + i);
                verify(tab !== null, "settingsTab" + i + " should exist");
            }
            var tab1 = findChild(settingsWindow, "settingsTab1");
            mouseClick(tab1, tab1.width / 2, tab1.height / 2);
            tryCompare(sidebarCol, "settingsTab", 1, 2000, "Clicking Libraries tab switches to tab 1");
            var tab2 = findChild(settingsWindow, "settingsTab2");
            mouseClick(tab2, tab2.width / 2, tab2.height / 2);
            tryCompare(sidebarCol, "settingsTab", 2, 2000, "Clicking Hotkeys tab switches to tab 2");
        } finally {
            settingsWindow.visible = false;
        }
    }

    function test_28_settings_save_button_validation() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        var origToken = mainWindow.appSettings.token;
        try {
            settingsWindow.openTab(0);
            settingsWindow.visible = true;
            waitForRendering(settingsWindow);
            var saveBtn = findChild(settingsWindow, "saveSettingsButton");
            var tokenField = findChild(settingsWindow, "tokenField");
            verify(saveBtn !== null && tokenField !== null, "Save button and token field should exist");
            compare(saveBtn.enabled, true, "Save button should be enabled");
            compare(saveBtn.text, "Save & Apply");
            tokenField.text = "  trimmed-token-28  ";
            mouseClick(saveBtn, saveBtn.width / 2, saveBtn.height / 2);
            tryCompare(settingsWindow, "visible", false, 3000, "Saving a valid token closes settings");
            compare(mainWindow.appSettings.token, "trimmed-token-28", "Token should be trimmed and persisted on save");
        } finally {
            mainWindow.appSettings.token = origToken;
            settingsWindow.visible = false;
        }
    }

    function test_29_settings_libraries_save() {
        var settingsWindow = findChild(mainWindow, "settingsWindow");
        var origEnabledLibs = mainWindow.appSettings.enabledLibraries;
        try {
            settingsWindow.openTab(1);
            settingsWindow.visible = true;
            var libsTab = findChild(settingsWindow, "librariesTabCol");
            verify(libsTab !== null, "librariesTabCol should exist");
            libsTab.localLibrariesMap = {
                "Mock Server_99": { id: "99", type: "movie", title: "Saved Test Movies", serverName: "Mock Server" }
            };
            var saveLibsButton = null;
            tryVerify(function() {
                saveLibsButton = findChild(settingsWindow, "saveLibrariesButton");
                return saveLibsButton !== null && saveLibsButton.visible && saveLibsButton.width > 0;
            }, 5000, "Save button on Libraries tab should be visible");
            waitForRendering(settingsWindow);
            mouseClick(saveLibsButton, saveLibsButton.width / 2, saveLibsButton.height / 2);
            tryCompare(settingsWindow, "visible", false, 3000, "Clicking Save Libraries closes settings");
            var parsed = JSON.parse(mainWindow.appSettings.enabledLibraries || "{}");
            verify(parsed.hasOwnProperty("Mock Server_99"), "Save Libraries must persist selected library map");
            compare(parsed["Mock Server_99"].title, "Saved Test Movies");
        } finally {
            mainWindow.appSettings.enabledLibraries = origEnabledLibs;
            settingsWindow.visible = false;
        }
    }

    function test_57_hotkey_settings() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        var origFsHotkey = mainWindow.appSettings.fullscreenHotkey;
        try {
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
        } finally {
            mainWindow.appSettings.fullscreenHotkey = origFsHotkey;
            settingsWin.visible = false;
        }
    }

    function test_60_playback_hdr_settings() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        
        settingsWin.visible = true;
        tryVerify(function() { return findChild(settingsWin, "settingsTab3") !== null; }, 5000, "Playback tab should exist");
        var playbackTab = findChild(settingsWin, "settingsTab3");
        
        mouseClick(playbackTab);
        tryVerify(function() { return findChild(settingsWin, "hdrEnableCheckbox") !== null; }, 5000, "HDR enable checkbox should exist");
        var hdrEnableCheckbox = findChild(settingsWin, "hdrEnableCheckbox");
        
        var hdrEnableCommand = findChild(settingsWin, "hdrEnableCommand");
        verify(hdrEnableCommand !== null, "HDR enable command input should exist");
        
        var hdrDisableCommand = findChild(settingsWin, "hdrDisableCommand");
        verify(hdrDisableCommand !== null, "HDR disable command input should exist");
        
        var testHdrEnableButton = findChild(settingsWin, "testHdrEnableButton");
        verify(testHdrEnableButton !== null, "Test HDR Enable button should exist");
        
        var testHdrDisableButton = findChild(settingsWin, "testHdrDisableButton");
        verify(testHdrDisableButton !== null, "Test HDR Disable button should exist");

        var prevAutoHdr = mainWindow.appSettings.autoToggleHdr;
        try {
            var expected = !prevAutoHdr;
            hdrEnableCheckbox.checked = expected;
            compare(mainWindow.appSettings.autoToggleHdr, expected, "Toggling hdrEnableCheckbox should update autoToggleHdr");
        } finally {
            mainWindow.appSettings.autoToggleHdr = prevAutoHdr;
            hdrEnableCheckbox.checked = Qt.binding(function() { return mainWindow.appSettings ? mainWindow.appSettings.autoToggleHdr : false; });
            settingsWin.visible = false;
        }
    }

    function test_67_auto_fetch_servers_on_start() {
        var settingsWin = findChild(mainWindow, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        var plexAuth = findChild(settingsWin, "plexAuth");
        verify(plexAuth !== null, "plexAuth should exist");

        var prevBaseUrl = plexAuth.apiBaseUrl;
        try {
            plexAuth.apiBaseUrl = "https://127.0.0.1:32400";
            settingsWin.connectionState = 0;
            mainWindow.appSettings.token = "expired_test_token";
            settingsWin.openTab(1, "", "");
            tryVerify(function() { return settingsWin.connectionState === -1; }, 10000, "Settings window should auto-fetch servers from mock /api/v2/resources and handle 401 auth error");
        } finally {
            plexAuth.apiBaseUrl = prevBaseUrl;
            settingsWin.visible = false;
            mainWindow.appSettings.token = "";
            settingsWin.connectionState = 0;
        }
    }

}
