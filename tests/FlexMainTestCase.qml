/****************************************************************************
 * Flex Player - UI Logic Test Suite
 * 
 * GOLD STANDARDS FOR HEADLESS TESTING:
 * 
 * 1. libmpv & Docker: Headless environments lack a real display context.
 *    We use 'vo=null' in MpvItem.cpp when FLEX_PLAYER_TEST_MODE is set.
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
 *    STRATEGY: Use waitForRendering() and tryCompare() with explicit
 *    hover/focus coordinates or signal verification instead of test flags.
 ****************************************************************************/

import QtQuick
import QtCore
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
        waitForRendering(view);
    }

    
    function initTestCase() {
        try {
            console.log("Creating main window...")
            mainWindow = mainComponent.createObject(container, {configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"})
            verify(mainWindow !== null, "Main window should be created")
            

            
            console.log("Setting app settings...")
            mainWindow.appSettings.enabledLibraries = JSON.stringify({
                "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" },
                "Mock Server_2": { "id": "2", "title": "Test Series", "type": "show", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
            })
            mainWindow.appSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.clearSession()
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
            mainWindow.appSettings.token = "test_token"
            mainWindow.appSettings.connectionVersion = 4;
            mainWindow.appSettings.serverList = JSON.stringify([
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
            mainWindow.controller.startupLogic()
            var sw = findChild(mainWindow, "settingsWindow")
            if (sw) sw.closeSettings()
            
            // In case startup logic aborted, fetch manually
            mainWindow.controller.allLibrariesModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/sections")

            tryVerify(function() {
                var homeView = findChild(mainWindow, "homeView")
                var rail = homeView ? findChild(homeView, "libraryRail_1") : null
                var m = rail ? findChild(rail, "delegateRecentModel") : null
                return m !== null && m.rowCount() > 0
            }, 10000, "Wait for Home library rail to load")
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
