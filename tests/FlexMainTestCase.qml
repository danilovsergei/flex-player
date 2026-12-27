/****************************************************************************
 * Flex Player - UI Logic Test Suite
 * 
 * GOLD STANDARDS FOR HEADLESS TESTING:
 * 
 * 1. libmpv & Docker: Headless environments lack a real display context.
 *    We use 'vo=null' in MpvItem.h when FLEX_PLAYER_TEST_MODE is set.
 *    This allows playback logic (position, pause) to work without a GPU.
 * 
 * 2. ListView & Lazy Loading: QML ListViews often have 0 width/height in 
 *    headless mode, or delegates are not instantiated because they are 
 *    considered "off-screen". 
 *    STRATEGY: Manually instantiate delegates using Qt.createComponent() 
 *    for unit-level logic testing (see test_40).
 * 
 * 3. Timing: Parallel Docker runs introduce high CPU load.
 *    STRATEGY: Use tryCompare() with generous 10-15s timeouts instead of 
 *    strict verify() or wait().
 * 
 * 4. Mouse Hover: Compositors in headless mode sometimes miss mouseMove 
 *    events. 
 *    STRATEGY: Add 'isTestMode' properties to components to force visibility 
 *    of hover-sensitive elements during tests.
 ****************************************************************************/

import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

TestCase {
    
    Component {
        id: mainComponent
        Main {}
    }
    
    Item {
        id: container
        width: 1280
        height: 720
    }
    
    property var mainWindow
    function waitForChild(parent, name, timeout) {
        var start = new Date().getTime();
        while (new Date().getTime() - start < timeout) {
            var child = findChild(parent, name);
            if (child) return child;
            wait(100);
        }
        return null;
    }
    function showView(view) {
        var pv = findChild(mainWindow, "playerView");
        var rl = findChild(mainWindow, "rootLayout");
        if (!pv || !rl) return;
        if (view === pv) {
            rl.visible = false;
            pv.visible = true;
            tryCompare(pv, "visible", true, 5000);
        } else {
            pv.visible = false;
            rl.visible = true;
            tryCompare(rl, "visible", true, 5000);
        }
        wait(200);
    }

    
    function initTestCase() {
        try {
            console.log("Creating main window...")
            mainWindow = mainComponent.createObject(container, {isTestMode: true})
            verify(mainWindow !== null, "Main window should be created")
            

            
            console.log("Setting app settings...")
            mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
                "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" },
                "Mock Server_2": { "id": "2", "title": "Test Series", "type": "show", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
            })
            mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
            mainWindow.testAppSettings.token = "test_token"
            mainWindow.testAppSettings.connectionVersion = 4;
            mainWindow.testAppSettings.serverList = JSON.stringify([
                {
                    "name": "Mock Server",
                    "clientIdentifier": "mock_machine",
                    "enabled": true,
                    "connections": [
                        { "address": "127.0.0.1", "port": 32400, "local": true, "uri": "https://127.0.0.1:32400" }
                    ]
                }
            ])
            
            console.log("Calling startupLogic...")
            mainWindow.startupLogic()
            
            // In case startup logic aborted, fetch manually
            mainWindow.testAllLibrariesModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/sections")
            mainWindow.testGlobalRecentModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/recentlyAdded")
            mainWindow.testGlobalDeckModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/onDeck")
            
            tryVerify(function() { return mainWindow.testGlobalRecentModel.rowCount() > 0; }, 10000, "Wait for global recent");
            console.log("initTestCase completed successfully")
        } catch(e) {
            console.warn("EXCEPTION in initTestCase: " + e + "\n" + e.stack)
            verify(false, "Exception caught")
        }
    }
    
    function cleanupTestCase() {
        if (mainWindow) {
            mainWindow.destroy()
        }
    }
}
