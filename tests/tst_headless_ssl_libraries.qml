import QtQuick
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    name: "HeadlessSslLibrariesTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            width: 1280
            height: 720
        }
    }

    property var app

    function initTestCase() {
        app = createTemporaryObject(appComponent, null)
        verify(app !== null, "Main application should be created")
        
        var cm = app.controller.connectionManager
        verify(cm !== null, "Connection manager should exist")
        
        // Force the appSettings.serverList so openTab parses it successfully
        app.appSettings.serverList = JSON.stringify([{
            "name": "mockserver",
            "product": "Plex Media Server",
            "enabled": true,
            "connections": [
                { "address": "127.0.0.1", "port": 32400, "protocol": "https", "uri": "https://127.0.0.1:32400", "local": true }
            ]
        }]);
        
        // Force the connection resolution (primary node + server node)
        cm.syncServers(app.appSettings.serverList, "mocktoken")
        cm.startExhaustiveProbe([{ "address": "127.0.0.1", "port": 32400, "local": true, "protocol": "https", "uri": "https://127.0.0.1:32400" }])
        tryCompare(cm, "isResolving", false, 10000)
        tryVerify(function() {
            var node = cm.getServer("mockserver")
            return node !== null && node.isOnline
        }, 10000, "mockserver node should be online")
    }

    function test_ssl_library_flow() {
        var settingsWindow = findChild(app, "settingsWindow")
        verify(settingsWindow !== null)
        
        app.appSettings.token = "mocktoken"
        
        settingsWindow.visible = true
        tryCompare(settingsWindow, "visible", true, 2000)
        
        settingsWindow.openTab(1)
        
        var allLibsModel = app.controller.allLibrariesModel
        allLibsModel.fetchEndpoint("https://127.0.0.1:32400", "mocktoken", "/library/sections")
        
        console.log("Waiting for libraries to fetch from Mock HTTPS Server...")
        tryVerify(function() { return allLibsModel.rowCount() > 0; }, 10000, "Libraries should be fetched despite invalid SSL certificate")
        
        // Verify the real libraryCheckbox delegate renders and toggles state on click
        var movieCheckbox = null
        tryVerify(function() {
            movieCheckbox = findChild(settingsWindow, "libraryCheckbox")
            return movieCheckbox !== null && movieCheckbox.visible && movieCheckbox.enabled
        }, 10000, "Movies libraryCheckbox must render in headless SSL settings")
        mouseClick(movieCheckbox)
        tryCompare(movieCheckbox, "checked", true, 2000, "Checkbox should be checked after click")
        
        console.log("Saving libraries...")
        var saveBtn = findChild(settingsWindow, "saveLibrariesButton")
        verify(saveBtn !== null)
        mouseClick(saveBtn)
        tryCompare(settingsWindow, "visible", false, 5000, "Settings should close after saving libraries")
        
        app.controller.startupLogic()
        
        var mainContent = findChild(app, "homeView")
        verify(mainContent !== null, "homeView should exist")
        
        var homeCol = findChild(mainContent, "homeContentColumn")
        verify(homeCol !== null)
        
        var rep = findChild(homeCol, "libraryRepeater")
        verify(rep !== null)
        
        tryVerify(function() { return rep.count > 0; }, 10000, "Library repeater should create a rail")
        
        var rail = rep.itemAt(0)
        verify(rail !== null, "Rail should exist")
        
        var delegateRecentModel = findChild(rail, "delegateRecentModel")
        verify(delegateRecentModel !== null, "Rail should have its own recent model")
        
        console.log("Waiting for rail to fetch its movies...")
        tryVerify(function() { return delegateRecentModel.rowCount() > 0; }, 10000, "Rail should fetch its movies using the active URL and bypass SSL")
        
        console.log("SSL and Libraries logic verified in headless suite!")
    }

    function cleanupTestCase() {
        if (app) app.destroy()
    }
}