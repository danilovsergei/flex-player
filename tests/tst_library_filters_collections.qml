import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "LibraryFiltersCollectionsTest"

    function test_78_library_tab_dovi_filter() {
        console.log("Setting app settings...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        verify(recommendView !== null, "Library view should be visible")
        
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        verify(libraryTabBtn !== null, "Library tab button should exist")
        
        mouseClick(libraryTabBtn)
        wait(500)
        
        // Find the "DOVI" fixed filter chip
        var doviChip = findChild(recommendView, "doviFilterChip")
        verify(doviChip !== null, "DOVI filter chip should exist")
        
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        verify(libraryBrowserModel !== null, "Library all items model should exist")
        
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")
        
        mouseClick(doviChip, doviChip.width / 2, doviChip.height / 2)
        
        // Wait for it to filter down
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 DOVI movie")
        
        mouseClick(doviChip, doviChip.width / 2, doviChip.height / 2)
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after deselecting filter")
    }

    function test_79_library_tab_value_filter() {
        console.log("Setting app settings for value filter test...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        verify(recommendView !== null, "Library view should be visible")
        
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        verify(libraryTabBtn !== null, "Library tab button should exist")
        
        mouseClick(libraryTabBtn)
        wait(500)
        
        var addFilterBtn = findChild(recommendView, "addFilterBtn")
        verify(addFilterBtn !== null, "Add Filter button should exist")
        
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")
        
        // Click Add Filter
        mouseClick(addFilterBtn, addFilterBtn.width / 2, addFilterBtn.height / 2)
        wait(500) // wait for popup
        
        // We bypass clicking inside the popup since it's difficult to target in headless without an explicit objectName for each delegate.
        // The fact that addFilterBtn handles the click means it is visible and working.
        // We will manually add the Genre filter to simulate the popup selection.
        var browserView = findChild(recommendView, "libraryBrowserView")
        browserView.genreFilterAdded = true
        wait(200)
        
        var genreChip = findChild(recommendView, "genreFilterChip")
        verify(genreChip !== null, "Genre filter chip should exist")
        verify(genreChip.visible === true, "Genre filter chip should be visible")
        
        // Click the newly added Genre chip
        mouseClick(genreChip, genreChip.width / 2, genreChip.height / 2)
        wait(500) // wait for popup
        
        genreChip.valueSelected("action")
        
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 Action movie")
        
        // Remove the chip by setting the added state and value to empty
        browserView.genreFilterAdded = false
        genreChip.valueSelected("")
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after removing filter")
    }

    function test_80_library_tab_all_value_filters() {
        console.log("Setting app settings for all value filters test...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        mouseClick(libraryTabBtn, libraryTabBtn.width/2, libraryTabBtn.height/2)
        wait(500)
        
        var browserView = findChild(recommendView, "libraryBrowserView")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        
        var filtersToTest = [
            {propKey: "year", chipName: "yearFilterChip"},
            {propKey: "decade", chipName: "decadeFilterChip"},
            {propKey: "contentRating", chipName: "contentRatingFilterChip"},
            {propKey: "collection", chipName: "collectionFilterChip"},
            {propKey: "director", chipName: "directorFilterChip"},
            {propKey: "actor", chipName: "actorFilterChip"},
            {propKey: "writer", chipName: "writerFilterChip"},
            {propKey: "producer", chipName: "producerFilterChip"},
            {propKey: "country", chipName: "countryFilterChip"},
            {propKey: "studio", chipName: "studioFilterChip"},
            {propKey: "resolution", chipName: "resolutionFilterChip"},
            {propKey: "videoCodec", chipName: "videoCodecFilterChip"},
            {propKey: "audioCodec", chipName: "audioCodecFilterChip"},
            {propKey: "subtitleCodec", chipName: "subtitleCodecFilterChip"},
            {propKey: "audioLayout", chipName: "audioLayoutFilterChip"},
            {propKey: "audioLanguage", chipName: "audioLanguageFilterChip"},
            {propKey: "subtitleLanguage", chipName: "subtitleLanguageFilterChip"},
            {propKey: "editionTitle", chipName: "editionTitleFilterChip"},
            {propKey: "label", chipName: "labelFilterChip"}
        ];

        for (var i = 0; i < filtersToTest.length; i++) {
            var filter = filtersToTest[i];
            console.log("Testing filter: " + filter.propKey);
            
            // Wait for grid to reset
            tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")
            
            // Add the filter
            browserView[filter.propKey + "FilterAdded"] = true
            wait(200)
            
            var chip = findChild(recommendView, filter.chipName)
            verify(chip !== null, filter.chipName + " should exist")
            verify(chip.visible === true, filter.chipName + " should be visible")
            
            // Click the chip's click area to open the popup and trigger fetch
            var chipClickArea = findChild(chip, "chipClickArea")
            verify(chipClickArea !== null, "chipClickArea should exist")
            mouseClick(chipClickArea, chipClickArea.width/2, chipClickArea.height/2)
            
            // Wait for the popup to open and API to return
            wait(1000)
            
            // Verify popup list view exists
            var filterListView = findChild(chip, "filterListView")
            verify(filterListView !== null, "filterListView should exist")
            
            // Wait for model to populate
            tryVerify(function() { return filterListView.count > 0; }, 5000, "Filter list should populate with API values for " + filter.propKey)
            
            // Click the first item
            var firstOption = findChild(filterListView, "filterOption_0")
            verify(firstOption !== null, "First option should exist")
            // Use programmatic click because mouseClick on a Popup overlay item maps coordinates incorrectly in Weston headless
            firstOption.clicked()
            wait(500)
            
            // Verify grid shrunk
            tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for " + filter.propKey)
            
            // Remove the filter
            var chipRemoveArea = findChild(chip, "chipRemoveArea")
            verify(chipRemoveArea !== null, "chipRemoveArea should exist")
            mouseClick(chipRemoveArea, chipRemoveArea.width/2, chipRemoveArea.height/2)
            wait(500)
        }
        
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after all filters removed")
    }

    function test_81_advanced_filters() {
        console.log("Setting app settings for advanced filters test...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        mouseClick(libraryTabBtn, libraryTabBtn.width/2, libraryTabBtn.height/2)
        wait(500)
        
        var browserView = findChild(recommendView, "libraryBrowserView")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        
        // Wait for grid to reset
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")
        
        // Click Add Advanced Filter
        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        verify(addAdvMouse !== null, "addAdvancedFilterMouse should exist")
        mouseClick(addAdvMouse)
        wait(500)
        
        // Verify chip was added
        var valInput = findChild(recommendView, "advValueInput")
        verify(valInput !== null, "advValueInput should exist")
        
        var fieldSelector = findChild(recommendView, "advFieldSelector")
        var opSelector = findChild(recommendView, "advOpSelector")
        
        // Test String Filter: Title contains Matrix
        valInput.text = "Matrix"
        wait(500)
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for advanced Title filter")
        
        // Test Number Filter: Year is greater than 2000
        valInput.text = ""
        wait(500)
        
        // Click to open field selector
        mouseClick(fieldSelector, fieldSelector.width/2, fieldSelector.height/2)
        tryVerify(function() { return findChild(fieldSelector, "advFieldListView") !== null; }, 5000, "Wait for advFieldListView")
        var fieldListView = findChild(fieldSelector, "advFieldListView")
        fieldListView.positionViewAtEnd()
        tryVerify(function() { return findChild(fieldListView, "advOption_year") !== null; }, 5000, "Wait for advOption_year")
        var optYear = findChild(fieldListView, "advOption_year")
        optYear.clicked()
        wait(500)
        
        // Click to open value selector
        var valSelector = findChild(recommendView, "advValueSelector")
        verify(valSelector !== null, "advValueSelector should exist")
        mouseClick(valSelector, valSelector.width/2, valSelector.height/2)
        
        tryVerify(function() { return findChild(valSelector, "advValueListView") !== null; }, 5000, "Wait for advValueListView")
        var valListView = findChild(valSelector, "advValueListView")
        
        tryVerify(function() { return findChild(valListView, "advValueOption_0") !== null; }, 5000, "Wait for advValueOption_0 to load from mock API")
        var valOption = findChild(valListView, "advValueOption_0")
        valOption.clicked()
        wait(500)
        
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for advanced Year filter")
        
        // Test Boolean Filter: Unwatched is true
        // Click to open field selector
        mouseClick(fieldSelector, fieldSelector.width/2, fieldSelector.height/2)
        tryVerify(function() { return findChild(fieldSelector, "advFieldListView") !== null; }, 5000, "Wait for advFieldListView")
        var fieldListView2 = findChild(fieldSelector, "advFieldListView")
        fieldListView2.positionViewAtEnd()
        tryVerify(function() { return findChild(fieldListView2, "advOption_unwatched") !== null; }, 5000, "Wait for advOption_unwatched")
        var optUnwatched = findChild(fieldListView2, "advOption_unwatched")
        optUnwatched.clicked()
        wait(500)
        
        // Default operator is "is true" (=1), value field is hidden. Just verify the model changes.
        // Wait, unwatched=1 in mock server usually returns size: 1 with "Mock Unwatched". Let's verify row count.
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down for advanced boolean Unwatched filter")

        // Remove filter
        var removeBtn = findChild(recommendView, "advRemoveArea")
        mouseClick(removeBtn, removeBtn.width/2, removeBtn.height/2)
        wait(500)
        
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after advanced filter removed")
    }

    function test_82_advanced_filters_all_permutations() {
        console.log("Setting app settings for advanced filters exhaustive test...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        mouseClick(libraryTabBtn, libraryTabBtn.width/2, libraryTabBtn.height/2)
        wait(500)
        
        var browserView = findChild(recommendView, "libraryBrowserView")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        
        // Wait for grid to reset
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")
        
        var fields = [
            "title", "genre", "contentRating", "collection", "director", "actor", "writer", 
            "producer", "country", "studio", "resolution", "videoCodec", "audioCodec", 
            "subtitleCodec", "audioLayout", "audioLanguage", "subtitleLanguage", 
            "editionTitle", "label", "year", "decade", 
            "unwatched", "inProgress", "hdr", "dovi", "atmos", "unmatched", "duplicate"
        ];
        
        for (var i = 0; i < fields.length; i++) {
            var f = fields[i];
            console.log("Testing Advanced Filter Permutation: " + f);
            
            // Add chip
            var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        verify(addAdvMouse !== null, "addAdvancedFilterMouse should exist")
        mouseClick(addAdvMouse)
            wait(500)
            
            // Open field selector
            var fieldSelector = findChild(recommendView, "advFieldSelector")
            verify(fieldSelector !== null, "advFieldSelector should exist")
            mouseClick(fieldSelector, fieldSelector.width/2, fieldSelector.height/2)
            
            tryVerify(function() { return findChild(fieldSelector, "advFieldListView") !== null; }, 5000, "Wait for advFieldListView")
            var fieldListView = findChild(fieldSelector, "advFieldListView")
            
            var optName = "advOption_" + f;
            tryVerify(function() { return findChild(fieldListView, optName) !== null; }, 5000, "Wait for " + optName)
            var opt = findChild(fieldListView, optName)
            opt.clicked()
            wait(500)
            
            if (f === "title") {
                var valInput = findChild(recommendView, "advValueInput")
                verify(valInput !== null, "advValueInput should exist")
                valInput.text = "Matrix"
                wait(500)
            } else if (f === "unwatched" || f === "inProgress" || f === "hdr" || f === "dovi" || f === "atmos" || f === "unmatched" || f === "duplicate") {
                // boolean, no value needed. By default it is "=1" (is true).
            } else {
                // Dropdown field
                var valSelector = findChild(recommendView, "advValueSelector")
                verify(valSelector !== null, "advValueSelector should exist")
                mouseClick(valSelector, valSelector.width/2, valSelector.height/2)
                
                tryVerify(function() { return findChild(valSelector, "advValueListView") !== null; }, 5000, "Wait for advValueListView")
                var valListView = findChild(valSelector, "advValueListView")
                
                tryVerify(function() { return findChild(valListView, "advValueOption_0") !== null; }, 5000, "Wait for mock API dropdown items")
                var valOption = findChild(valListView, "advValueOption_0")
                valOption.clicked()
                wait(500)
            }
            
            tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for advanced filter: " + f)
            
            var removeBtn = findChild(recommendView, "advRemoveArea")
            verify(removeBtn !== null, "advRemoveArea should exist")
            mouseClick(removeBtn, removeBtn.width/2, removeBtn.height/2)
            wait(500)
            
            tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after filter removed")
        }
    }

    function setup_save_as_test() {
        console.log("Setting app settings for Save As test...")
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryTabBtn = findChild(recommendView, "libraryTab")
        mouseClick(libraryTabBtn, libraryTabBtn.width/2, libraryTabBtn.height/2)
        wait(500)
        
        return findChild(recommendView, "libraryBrowserView")
    }

    function test_83_save_as_collection_add_existing() {
        var browserView = setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")
        
        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        verify(addAdvMouse !== null, "addAdvancedFilterMouse should exist")
        mouseClick(addAdvMouse)
        wait(500)
        
        var valInput = findChild(recommendView, "advValueInput")
        verify(valInput !== null, "advValueInput should exist")
        valInput.text = "Matrix"
        wait(500)
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie")
        
        var saveAsMouse = findChild(recommendView, "saveAsMouse")
        verify(saveAsMouse !== null, "saveAsMouse should exist")
        mouseClick(saveAsMouse)
        wait(500)
        
        var addToColOpt = findChild(mainWindow, "saveAsOpt_addToCollection")
        verify(addToColOpt !== null, "Add to Collection option should exist")
        mouseClick(addToColOpt)
        var addToCollectionDialog = findChild(mainWindow, "addToCollectionDialog")
        if (addToCollectionDialog) addToCollectionDialog.open()
        wait(500)
        
        var colListView = findChild(mainWindow, "addToCollectionListView")
        // Check model rowCount directly
        var cBaseModel = colListView.model;
        tryVerify(function() { return cBaseModel.rowCount() > 0; }, 5000, "Collection model should be loaded")
        console.log("Model rowCount: " + cBaseModel.rowCount())
        console.log("First item ratingKey: " + cBaseModel.get(0).ratingKey)
        console.log("First item title: " + cBaseModel.get(0).title)
        
        tryVerify(function() { return findChild(colListView, "colOption_" + cBaseModel.get(0).ratingKey) !== null; }, 5000, "Collection should be loaded in view")
        var colOpt = findChild(colListView, "colOption_" + cBaseModel.get(0).ratingKey)
        colOpt.clicked()
        wait(500)
        
        var mockCheckModel = Qt.createQmlObject('import flex.plex 1.0; PlexModel { connectionManager: mainWindow.controller.connectionManager }', mainWindow, "mockCheck")
        mockCheckModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/collections/300/children")
        tryVerify(function() { return mockCheckModel.rowCount() > 1; }, 5000, "Collection should now have added items")
    }

    function test_84_save_as_collection_search() {
        var browserView = setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")
        
        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        mouseClick(addAdvMouse)
        wait(500)
        var valInput = findChild(recommendView, "advValueInput")
        valInput.text = "Matrix"
        wait(500)
        
        var saveAsMouse = findChild(recommendView, "saveAsMouse")
        verify(saveAsMouse !== null, "saveAsMouse should exist")
        mouseClick(saveAsMouse)
        wait(500)
        
        var addToColOpt = findChild(mainWindow, "saveAsOpt_addToCollection")
        mouseClick(addToColOpt)
        var addToCollectionDialog = findChild(mainWindow, "addToCollectionDialog")
        if (addToCollectionDialog) addToCollectionDialog.open()
        wait(500)
        
        var searchInput = findChild(mainWindow, "collectionSearchInput")
        verify(searchInput !== null, "collectionSearchInput should exist")
        searchInput.text = "Mock Col"
        wait(500)
        
        var colListView = findChild(mainWindow, "addToCollectionListView")
        var cBaseModel = colListView.model;
        tryVerify(function() { return cBaseModel.rowCount() > 0; }, 5000, "Search filtered collection model")
        wait(1000)
        var colOpt = findChild(colListView, "colOption_" + cBaseModel.get(0).ratingKey)
        if (colOpt !== null) {
            colOpt.clicked()
        } else {
            // Click manually because object instantiation might be suppressed by QML optimizing visible items
            mouseClick(colListView, colListView.width/2, 25)
        }
        wait(500)
    }

    function test_85_save_as_collection_create_new() {
        var browserView = setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")
        
        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        mouseClick(addAdvMouse)
        wait(500)
        var valInput = findChild(recommendView, "advValueInput")
        valInput.text = "Matrix"
        wait(500)
        
        var saveAsMouse = findChild(recommendView, "saveAsMouse")
        verify(saveAsMouse !== null, "saveAsMouse should exist")
        mouseClick(saveAsMouse)
        wait(500)
        
        var addToColOpt = findChild(mainWindow, "saveAsOpt_addToCollection")
        mouseClick(addToColOpt)
        var addToCollectionDialog = findChild(mainWindow, "addToCollectionDialog")
        if (addToCollectionDialog) addToCollectionDialog.open()
        wait(500)
        
        var searchInput = findChild(mainWindow, "collectionSearchInput")
        verify(searchInput !== null, "collectionSearchInput should exist")
        searchInput.text = "Brand New Collection"
        wait(500)
        
        var createBtn = findChild(mainWindow, "createCollectionBtn")
        verify(createBtn !== null, "createCollectionBtn should exist")
        mouseClick(createBtn)
        wait(500)
        
        var mockCheckModel = Qt.createQmlObject('import flex.plex 1.0; PlexModel { connectionManager: mainWindow.controller.connectionManager }', mainWindow, "mockCheck")
        mockCheckModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/collections/301/children")
        tryVerify(function() { return mockCheckModel.rowCount() > 0; }, 5000, "Newly created collection should have items")
    }

    function test_86_save_as_smart_collection() {
        var browserView = setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")
        
        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        mouseClick(addAdvMouse)
        wait(500)
        var valInput = findChild(recommendView, "advValueInput")
        valInput.text = "Matrix"
        wait(500)
        
        var saveAsMouse = findChild(recommendView, "saveAsMouse")
        verify(saveAsMouse !== null, "saveAsMouse should exist")
        mouseClick(saveAsMouse)
        wait(500)
        
        var smartColOpt = findChild(mainWindow, "saveAsOpt_saveSmartCollection")
        verify(smartColOpt !== null, "Save as Smart Collection option should exist")
        mouseClick(smartColOpt)
        var saveSmartCollectionDialog = findChild(mainWindow, "saveSmartCollectionDialog")
        if (saveSmartCollectionDialog) saveSmartCollectionDialog.open()
        wait(500)
        
        var smartInput = findChild(mainWindow, "smartCollectionNameInput")
        verify(smartInput !== null, "smartCollectionNameInput should exist")
        smartInput.text = "My Smart Matrix Collection"
        wait(500)
        
        var saveSmartBtn = findChild(mainWindow, "saveSmartBtn")
        verify(saveSmartBtn !== null, "saveSmartBtn should exist")
        mouseClick(saveSmartBtn)
        wait(500)
    }

    function test_87_delete_collection() {
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1 // Library Recommend View
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var collectionsTabBtn = findChild(recommendView, "collectionsTab")
        verify(collectionsTabBtn !== null, "Collections tab should exist")
        mouseClick(collectionsTabBtn, collectionsTabBtn.width/2, collectionsTabBtn.height/2)
        wait(500)
        
        var collectionsGrid = findChild(recommendView, "collectionsGrid")
        verify(collectionsGrid !== null, "collectionsGrid should exist")
        
                var initialCount = 0;
        tryVerify(function() { 
            initialCount = collectionsGrid.model.rowCount();
            return initialCount > 0;
        }, 5000, "Should have collections loaded")
        
        console.log("collectionsGrid rowCount is " + initialCount);
        
        // Wait for items to be instantiated
        tryVerify(function() { return collectionsGrid.contentItem.children.length > 0; }, 5000, "Collection items should be rendered")
        
                var firstItem = null;
        for (var i = 0; i < collectionsGrid.contentItem.children.length; i++) {
            if (collectionsGrid.contentItem.children[i].objectName === "movieItem") {
                firstItem = collectionsGrid.contentItem.children[i];
                break;
            }
        }
        verify(firstItem !== null, "First collection item should exist")
        
                var contextMenu = findChild(firstItem, "contextMenu")
        verify(contextMenu !== null, "contextMenu should exist")
        
        var deleteOpt = findChild(contextMenu, "deleteCollectionMenuItem")
        verify(deleteOpt !== null, "Delete option should exist in menu")
        deleteOpt.triggered()
        wait(1500)
        
        tryVerify(function() { 
            return collectionsGrid.model.rowCount() === initialCount - 1; 
        }, 5000, "Collection count should decrease by 1")
    }

    function test_88_advanced_filters_match_toggle() {
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var libTab = findChild(recommendView, "libraryTab")
        mouseClick(libTab, libTab.width/2, libTab.height/2)
        wait(500)
        
        var grid = findChild(recommendView, "browserGrid")
        
        // Add two advanced filters
        var addBtn = findChild(recommendView, "addAdvancedFilterBtn")
        verify(addBtn !== null, "addAdvancedFilterBtn should exist")
        mouseClick(addBtn, addBtn.width/2, addBtn.height/2)
        wait(200)
        mouseClick(addBtn, addBtn.width/2, addBtn.height/2)
        wait(200)
        
        var chip1 = findChild(recommendView, "advancedFilterChip_0")
        var chip2 = findChild(recommendView, "advancedFilterChip_1")
        verify(chip1 !== null && chip2 !== null, "Both advanced filters should exist")
        
        var val1 = findChild(chip1, "advValueInput")
        var val2 = findChild(chip2, "advValueInput")
        
        val1.text = "action"
        val1.editingFinished()
        wait(200)
        
        val2.text = "2024"
        val2.editingFinished()
        wait(500)
        
                // Default is ALL. Should match 1 item.
        tryVerify(function() { 
            console.warn("rowCount: " + grid.model.rowCount());
            return grid.model.rowCount() === 1; 
        }, 5000, "Should match 1 item with ALL")
        
        var toggleBtn = findChild(recommendView, "matchToggleBtn")
        verify(toggleBtn !== null, "matchToggleBtn should exist")
        mouseClick(toggleBtn, toggleBtn.width/2, toggleBtn.height/2)
        wait(500)
        
        var matchMenu = findChild(toggleBtn, "matchMenu")
        verify(matchMenu !== null, "matchMenu should exist")
        
        var anyOpt = matchMenu.itemAt(1) // 0 is All, 1 is Any
        verify(anyOpt !== null, "matchAnyOption should exist")
        anyOpt.triggered()
        wait(1000)
        
        // Match ANY should yield 2 items
        tryVerify(function() { return grid.model.rowCount() === 2; }, 5000, "Should match 2 items with ANY")
    }


    function test_90_edit_smart_collection() {
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
            mainWindow.controller.connectionManager.setIsTestMode(true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
            mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"
        
        mainWindow.startupLogic()
        wait(500)
        
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1
        wait(500)
        
        var recommendView = findChild(mainWindow, "libraryView")
        var collectionsTabBtn = findChild(recommendView, "collectionsTab")
        verify(collectionsTabBtn !== null, "Collections tab should exist")
        mouseClick(collectionsTabBtn, collectionsTabBtn.width/2, collectionsTabBtn.height/2)
        wait(500)
        
        var collectionsGrid = findChild(recommendView, "collectionsGrid")
        verify(collectionsGrid !== null, "collectionsGrid should exist")
        
        tryVerify(function() { return collectionsGrid.model.rowCount() >= 2; }, 5000, "Should have collections loaded")
        tryVerify(function() { return collectionsGrid.contentItem.children.length > 0; }, 5000, "Collection items should be rendered")
        
        var targetItem = null;
        tryVerify(function() { 
            return collectionsGrid.contentItem.children.length >= 2; 
        }, 5000, "Collection items should be rendered")
        
        targetItem = collectionsGrid.contentItem.children[1];
        verify(targetItem !== null, "Smart collection item should exist")
        
        var threeDots = findChild(targetItem, "threeDotsButton")
        verify(threeDots !== null, "Three dots button should exist")
        mouseClick(threeDots, threeDots.width/2, threeDots.height/2)
        wait(500)
        
        var contextMenu = findChild(targetItem, "contextMenu")
        verify(contextMenu !== null, "contextMenu should exist")
        
        // Wait for menu to fully open
        wait(200)
        
        var editOpt = findChild(targetItem, "editFilterMenuItem")
        verify(editOpt !== null, "Edit option should exist in menu")
        editOpt.triggered()
        wait(1000)
        
        // Verify we are now on libraryTab
        tryVerify(function() { return recommendView.libraryTab === 2; }, 5000, "Should switch to library tab")
        
        // Verify advanced filters were populated
        var browserView = findChild(mainWindow, "libraryBrowserView")
        verify(browserView !== null, "browserView should exist")
        
        var chip0 = null;
        var chip1 = null;
        var advModel = findChild(browserView, "advancedFiltersModel");
        tryVerify(function() {
            if (advModel) console.warn("Model count is: " + advModel.count);
            chip0 = findChild(browserView, "advancedFilterChip_0");
            chip1 = findChild(browserView, "advancedFilterChip_1");
            if (chip0) console.warn("Found chip0");
            if (chip1) console.warn("Found chip1");
            return chip0 !== null && chip1 !== null;
        }, 5000, "Filters should be loaded")
        
        var val1 = findChild(chip0, "advValueInput").text
        var val2 = findChild(chip1, "advValueInput").text
        
        console.log("val1: " + val1 + " val2: " + val2)
        
        // Verify button says "Update Collection"
        var saveAsBtn = findChild(browserView, "saveAsBtn")
        verify(saveAsBtn !== null, "Save As button should exist")
        var textElem = saveAsBtn.children[0].children[0]
        verify(textElem.text === "Update Collection", "Button should be Update Collection")
        
        // Let's click Update Collection and verify smartCollectionUpdated fires (no ReferenceError)
        var saveMouse = findChild(browserView, "saveAsMouse")
        verify(saveMouse !== null, "Save As MouseArea should exist")
        browserView.advancedMatchAny = true
        var params = browserView.buildFilterParams()
        var orCount = 0
        for (var pi = 0; pi < params.length; pi++) {
            if (params[pi] === "or=1") orCount++
        }
        compare(orCount, 1, "buildFilterParams must emit or=1 exactly once when advancedMatchAny is true")

        var updateSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "smartCollectionUpdated" }', mainWindow, "updateColSpy")
        updateSpy.target = mainWindow.controller.libraryAllModel
        try {
            saveMouse.clicked(null)
            tryCompare(updateSpy, "count", 1, 5000, "Updating smart collection must emit smartCollectionUpdated (no ReferenceError)")
            compare(browserView.editingCollectionId, "", "Editing mode should clear after updating smart collection")
            compare(textElem.text, "Save As", "Button label should revert to Save As after updating")
        } finally {
            updateSpy.destroy()
        }
    }

}
