import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "LibraryFiltersCollectionsTest"

    function openMovieLibraryTab(tabName) {
        mainWindow.testAppSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.testAppSettings.serverUrl = "https://127.0.0.1:32400"
        mainWindow.controller.connectionManager.setIsTestMode(true)
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.testAppSettings.token = "test_token"

        mainWindow.startupLogic()
        mainWindow.loadLibraryContent("1", "Test Movies", "movie", "https://127.0.0.1:32400", "Mock Server_1")
        mainWindow.currentTab = 1

        var recommendView = findChild(mainWindow, "libraryView")
        verify(recommendView !== null, "Library view should be visible")
        var targetBtn = findChild(recommendView, tabName)
        verify(targetBtn !== null, tabName + " button should exist")
        tryVerify(function() { return recommendView.visible && targetBtn.visible; }, 5000, tabName + " should be visible")
        waitForRendering(recommendView)
        mouseClick(targetBtn, targetBtn.width / 2, targetBtn.height / 2)
        var expectedTab = (tabName === "collectionsTab") ? 1 : 2
        tryCompare(recommendView, "libraryTab", expectedTab, 5000, "Should switch to " + tabName)
        waitForRendering(recommendView)
        return recommendView
    }

    function test_78_library_tab_dovi_filter() {
        var recommendView = openMovieLibraryTab("libraryTab")

        var doviChip = findChild(recommendView, "doviFilterChip")
        verify(doviChip !== null, "DOVI filter chip should exist")

        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        verify(libraryBrowserModel !== null, "Library all items model should exist")
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")

        mouseClick(doviChip, doviChip.width / 2, doviChip.height / 2)
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 DOVI movie")

        mouseClick(doviChip, doviChip.width / 2, doviChip.height / 2)
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after deselecting filter")
    }

    function test_79_library_tab_value_filter() {
        var recommendView = openMovieLibraryTab("libraryTab")

        var addFilterBtn = findChild(recommendView, "addFilterBtn")
        verify(addFilterBtn !== null, "Add Filter button should exist")

        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")

        mouseClick(addFilterBtn, addFilterBtn.width / 2, addFilterBtn.height / 2)
        var browserView = findChild(recommendView, "libraryBrowserView")
        browserView.setValueFilterAdded("genre", true)

        var genreChip = null
        tryVerify(function() {
            genreChip = findChild(recommendView, "genreFilterChip")
            return genreChip !== null && genreChip.visible === true
        }, 5000, "Genre filter chip should exist and be visible")

        mouseClick(genreChip, genreChip.width / 2, genreChip.height / 2)
        genreChip.valueSelected("action")

        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 Action movie")

        browserView.setValueFilterAdded("genre", false)
        genreChip.valueSelected("")
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after removing filter")
    }

    function test_80_library_tab_all_value_filters() {
        var recommendView = openMovieLibraryTab("libraryTab")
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
            tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")

            browserView.setValueFilterAdded(filter.propKey, true)
            var chip = null
            tryVerify(function() {
                chip = findChild(recommendView, filter.chipName)
                return chip !== null && chip.visible === true
            }, 5000, filter.chipName + " should exist and be visible")

            var chipClickArea = findChild(chip, "chipClickArea")
            verify(chipClickArea !== null, "chipClickArea should exist")
            waitForRendering(chipClickArea)
            mouseClick(chipClickArea, chipClickArea.width/2, chipClickArea.height/2)

            var filterListView = null
            tryVerify(function() {
                filterListView = findChild(chip, "filterListView")
                return filterListView !== null && filterListView.visible && filterListView.count > 0
            }, 5000, "Filter list should populate with API values for " + filter.propKey)

            var firstOption = null
            tryVerify(function() {
                firstOption = findChild(filterListView, "filterOption_0")
                return firstOption !== null
            }, 5000, "First option should exist for " + filter.propKey)
            firstOption.clicked()

            tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for " + filter.propKey)

            var chipRemoveArea = findChild(chip, "chipRemoveArea")
            verify(chipRemoveArea !== null, "chipRemoveArea should exist")
            mouseClick(chipRemoveArea, chipRemoveArea.width/2, chipRemoveArea.height/2)
            tryCompare(chip, "visible", false, 5000, filter.chipName + " should hide after removal")
        }

        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after all filters removed")
    }

    function test_81_advanced_filters() {
        var recommendView = openMovieLibraryTab("libraryTab")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")

        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        verify(addAdvMouse !== null, "addAdvancedFilterMouse should exist")
        mouseClick(addAdvMouse)

        var valInput = null
        tryVerify(function() {
            valInput = findChild(recommendView, "advValueInput")
            return valInput !== null
        }, 5000, "advValueInput should exist")

        var fieldSelector = findChild(recommendView, "advFieldSelector")

        // String Filter: Title contains Matrix
        valInput.text = "Matrix"
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for advanced Title filter")

        // Number Filter: Year
        valInput.text = ""
        mouseClick(fieldSelector, fieldSelector.width/2, fieldSelector.height/2)
        var fieldListView = null
        tryVerify(function() {
            fieldListView = findChild(fieldSelector, "advFieldListView")
            return fieldListView !== null
        }, 5000, "Wait for advFieldListView")
        fieldListView.positionViewAtEnd()
        var optYear = null
        tryVerify(function() {
            optYear = findChild(fieldListView, "advOption_year")
            return optYear !== null
        }, 5000, "Wait for advOption_year")
        optYear.clicked()

        var valSelector = null
        tryVerify(function() {
            valSelector = findChild(recommendView, "advValueSelector")
            return valSelector !== null
        }, 5000, "advValueSelector should exist")
        mouseClick(valSelector, valSelector.width/2, valSelector.height/2)

        var valListView = null
        tryVerify(function() {
            valListView = findChild(valSelector, "advValueListView")
            return valListView !== null
        }, 5000, "Wait for advValueListView")
        var valOption = null
        tryVerify(function() {
            valOption = findChild(valListView, "advValueOption_0")
            return valOption !== null
        }, 5000, "Wait for advValueOption_0 to load from mock API")
        valOption.clicked()

        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for advanced Year filter")

        // Boolean Filter: Unwatched is true
        mouseClick(fieldSelector, fieldSelector.width/2, fieldSelector.height/2)
        var fieldListView2 = null
        tryVerify(function() {
            fieldListView2 = findChild(fieldSelector, "advFieldListView")
            return fieldListView2 !== null
        }, 5000, "Wait for advFieldListView")
        fieldListView2.positionViewAtEnd()
        var optUnwatched = null
        tryVerify(function() {
            optUnwatched = findChild(fieldListView2, "advOption_unwatched")
            return optUnwatched !== null
        }, 5000, "Wait for advOption_unwatched")
        optUnwatched.clicked()

        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down for advanced boolean Unwatched filter")
        tryVerify(function() { return !fieldListView2.visible; }, 5000, "Wait for field popup to close")

        var removeBtn = findChild(recommendView, "advRemoveArea")
        verify(removeBtn !== null, "advRemoveArea should exist")
        waitForRendering(removeBtn)
        mouseClick(removeBtn, removeBtn.width/2, removeBtn.height/2)
        tryVerify(function() { return findChild(recommendView, "advRemoveArea") === null; }, 5000, "Advanced filter chip should be removed")
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after advanced filter removed")
    }

    function test_82_advanced_filters_all_permutations() {
        var recommendView = openMovieLibraryTab("libraryTab")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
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
            var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
            verify(addAdvMouse !== null, "addAdvancedFilterMouse should exist")
            mouseClick(addAdvMouse)

            var fieldSelector = null
            tryVerify(function() {
                fieldSelector = findChild(recommendView, "advFieldSelector")
                return fieldSelector !== null && fieldSelector.visible
            }, 5000, "advFieldSelector should exist")
            waitForRendering(fieldSelector)
            mouseClick(fieldSelector, fieldSelector.width/2, fieldSelector.height/2)

            var fieldListView = null
            tryVerify(function() {
                fieldListView = findChild(fieldSelector, "advFieldListView")
                return fieldListView !== null && fieldListView.visible
            }, 5000, "Wait for advFieldListView")

            var optName = "advOption_" + f;
            var opt = null
            tryVerify(function() {
                opt = findChild(fieldListView, optName)
                return opt !== null
            }, 5000, "Wait for " + optName)
            opt.clicked()

            if (f === "title") {
                var valInput = null
                tryVerify(function() {
                    valInput = findChild(recommendView, "advValueInput")
                    return valInput !== null
                }, 5000, "advValueInput should exist")
                valInput.text = "Matrix"
            } else if (f === "unwatched" || f === "inProgress" || f === "hdr" || f === "dovi" || f === "atmos" || f === "unmatched" || f === "duplicate") {
                // Boolean default is "=1" (is true)
            } else {
                var valSelector = null
                tryVerify(function() {
                    valSelector = findChild(recommendView, "advValueSelector")
                    return valSelector !== null && valSelector.visible
                }, 5000, "advValueSelector should exist")
                waitForRendering(valSelector)
                mouseClick(valSelector, valSelector.width/2, valSelector.height/2)

                var valListView = null
                tryVerify(function() {
                    valListView = findChild(valSelector, "advValueListView")
                    return valListView !== null && valListView.visible
                }, 5000, "Wait for advValueListView")
                var valOption = null
                tryVerify(function() {
                    valOption = findChild(valListView, "advValueOption_0")
                    return valOption !== null
                }, 5000, "Wait for mock API dropdown items")
                valOption.clicked()
            }

            tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie for advanced filter: " + f)

            var removeBtn = findChild(recommendView, "advRemoveArea")
            verify(removeBtn !== null, "advRemoveArea should exist")
            mouseClick(removeBtn, removeBtn.width/2, removeBtn.height/2)
            tryVerify(function() { return findChild(recommendView, "advRemoveArea") === null; }, 5000, "Advanced filter chip should be removed")
            tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Grid should restore to all movies after filter removed")
        }
    }

    function setup_save_as_test() {
        var recommendView = openMovieLibraryTab("libraryTab")
        return findChild(recommendView, "libraryBrowserView")
    }

    function test_83_save_as_collection_add_existing() {
        setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")
        var libraryBrowserModel = mainWindow.controller.libraryAllModel
        tryVerify(function() { return libraryBrowserModel.rowCount() > 1; }, 5000, "Should load all movies initially")

        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        verify(addAdvMouse !== null, "addAdvancedFilterMouse should exist")
        mouseClick(addAdvMouse)

        var valInput = null
        tryVerify(function() {
            valInput = findChild(recommendView, "advValueInput")
            return valInput !== null
        }, 5000, "advValueInput should exist")
        valInput.text = "Matrix"
        tryVerify(function() { return libraryBrowserModel.rowCount() === 1; }, 5000, "Grid should filter down to exactly 1 movie")

        var saveAsBtn = findChild(recommendView, "saveAsBtn")
        verify(saveAsBtn !== null, "saveAsBtn should exist")
        mouseClick(saveAsBtn)

        var addToColOpt = null
        tryVerify(function() {
            addToColOpt = findChild(mainWindow, "saveAsOpt_addToCollection")
            return addToColOpt !== null && addToColOpt.visible
        }, 5000, "Add to Collection option should exist")
        addToColOpt.clicked()
        var addToCollectionDialog = findChild(mainWindow, "addToCollectionDialog")
        verify(addToCollectionDialog !== null, "addToCollectionDialog should exist")
        tryCompare(addToCollectionDialog, "opened", true, 5000, "Add to Collection dialog must open from Save As menu")

        var colListView = null
        tryVerify(function() {
            colListView = findChild(mainWindow, "addToCollectionListView")
            return colListView !== null && colListView.model.rowCount() > 0
        }, 5000, "Collection model should be loaded")
        var cBaseModel = colListView.model;
        var colOpt = null
        tryVerify(function() {
            colOpt = findChild(colListView, "colOption_" + cBaseModel.get(0).ratingKey)
            return colOpt !== null
        }, 5000, "Collection should be loaded in view")
        colOpt.clicked()

        var added = false
        var inFlight = false
        tryVerify(function() {
            if (added) return true
            if (!inFlight) {
                inFlight = true
                mainWindow.controller.connectionManager.fetchJson(
                    "https://127.0.0.1:32400/library/collections/300/children",
                    "test_token",
                    function(body, status) {
                        inFlight = false
                        if (status !== 200 || !body) return
                        try {
                            var items = JSON.parse(body).MediaContainer.Metadata || []
                            if (items.length > 1 && items.some(function(it) { return String(it.ratingKey) === "905" })) {
                                added = true
                            }
                        } catch (e) {}
                    }
                )
            }
            return added
        }, 5000, "Collection 300 should contain existing item plus added movie 905")
    }

    function test_84_save_as_collection_search() {
        setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")

        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        mouseClick(addAdvMouse)
        var valInput = null
        tryVerify(function() {
            valInput = findChild(recommendView, "advValueInput")
            return valInput !== null
        }, 5000)
        valInput.text = "Matrix"
        tryVerify(function() {
            var allModel = mainWindow.controller.libraryAllModel
            for (var j = 0; j < allModel.rowCount(); j++) {
                if (String(allModel.get(j).ratingKey) === "905") return true
            }
            return false
        }, 5000, "Filtered Matrix movie (905) should load before adding to collection")

        var saveAsBtn = findChild(recommendView, "saveAsBtn")
        verify(saveAsBtn !== null, "saveAsBtn should exist")
        tryVerify(function() { return saveAsBtn.visible; }, 5000)
        waitForRendering(saveAsBtn)
        mouseClick(saveAsBtn)

        var addToColOpt = null
        tryVerify(function() {
            addToColOpt = findChild(mainWindow, "saveAsOpt_addToCollection")
            return addToColOpt !== null && addToColOpt.visible
        }, 5000)
        addToColOpt.clicked()
        var addToCollectionDialog = findChild(mainWindow, "addToCollectionDialog")
        verify(addToCollectionDialog !== null, "addToCollectionDialog should exist")
        tryCompare(addToCollectionDialog, "opened", true, 5000, "Add to Collection dialog must open from Save As menu")

        var searchInput = null
        tryVerify(function() {
            searchInput = findChild(mainWindow, "collectionSearchInput")
            return searchInput !== null
        }, 5000, "collectionSearchInput should exist")
        searchInput.text = "Mock Col"

        var colListView = findChild(mainWindow, "addToCollectionListView")
        var cBaseModel = colListView.model;
        tryVerify(function() {
            return cBaseModel.rowCount() > 0 && String(cBaseModel.get(0).title).indexOf("Mock Col") !== -1;
        }, 5000, "Search filtered collection model should contain 'Mock Col'");
        var targetCol = cBaseModel.get(0)

        var colOpt = null
        tryVerify(function() {
            colOpt = findChild(colListView, "colOption_" + targetCol.ratingKey)
            return colOpt !== null
        }, 5000, "Matching collection option delegate should render")
        colOpt.clicked()
        tryCompare(addToCollectionDialog, "opened", false, 5000, "Add to Collection dialog should close after selection")

        var added84 = false
        var inFlight84 = false
        tryVerify(function() {
            if (added84) return true
            if (!inFlight84) {
                inFlight84 = true
                mainWindow.controller.connectionManager.fetchJson(
                    "https://127.0.0.1:32400/library/collections/" + targetCol.ratingKey + "/children",
                    "test_token",
                    function(body, status) {
                        inFlight84 = false
                        if (status !== 200 || !body) return
                        try {
                            var items = JSON.parse(body).MediaContainer.Metadata || []
                            if (items.length > 1 && items.some(function(it) { return String(it.ratingKey) === "905" })) {
                                added84 = true
                            }
                        } catch (e) {}
                    }
                )
            }
            return added84
        }, 5000, "Selected collection should contain existing item plus added movie 905")
    }

    function test_85_save_as_collection_create_new() {
        setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")

        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        mouseClick(addAdvMouse)
        var valInput = null
        tryVerify(function() {
            valInput = findChild(recommendView, "advValueInput")
            return valInput !== null
        }, 5000)
        valInput.text = "Matrix"
        tryVerify(function() {
            var allModel = mainWindow.controller.libraryAllModel
            for (var j = 0; j < allModel.rowCount(); j++) {
                if (String(allModel.get(j).ratingKey) === "905") return true
            }
            return false
        }, 5000, "Filtered Matrix movie (905) should load before saving as a new collection")

        var saveAsBtn = findChild(recommendView, "saveAsBtn")
        verify(saveAsBtn !== null, "saveAsBtn should exist")
        tryVerify(function() { return saveAsBtn.visible; }, 5000)
        waitForRendering(saveAsBtn)
        mouseClick(saveAsBtn)

        var addToColOpt = null
        tryVerify(function() {
            addToColOpt = findChild(mainWindow, "saveAsOpt_addToCollection")
            return addToColOpt !== null && addToColOpt.visible
        }, 5000)
        addToColOpt.clicked()
        var addToCollectionDialog = findChild(mainWindow, "addToCollectionDialog")
        verify(addToCollectionDialog !== null, "addToCollectionDialog should exist")
        tryCompare(addToCollectionDialog, "opened", true, 5000, "Add to Collection dialog must open from Save As menu")

        var searchInput = null
        tryVerify(function() {
            searchInput = findChild(mainWindow, "collectionSearchInput")
            return searchInput !== null
        }, 5000, "collectionSearchInput should exist")
        searchInput.text = "Brand New Collection"

        var createBtn = null
        tryVerify(function() {
            createBtn = findChild(mainWindow, "createCollectionBtn")
            return createBtn !== null && createBtn.visible
        }, 5000, "createCollectionBtn should exist")
        mouseClick(createBtn)

        var createdId = ""
        var sawSmart301 = false
        var listInFlight = false
        tryVerify(function() {
            if (createdId !== "" && sawSmart301) return true
            if (!listInFlight) {
                listInFlight = true
                mainWindow.controller.connectionManager.fetchJson(
                    "https://127.0.0.1:32400/library/sections/1/collections",
                    "test_token",
                    function(body, status) {
                        listInFlight = false
                        if (status !== 200 || !body) return
                        try {
                            var rows = JSON.parse(body).MediaContainer.Metadata || []
                            var foundId = ""
                            var found301 = false
                            for (var i = 0; i < rows.length; i++) {
                                if (String(rows[i].ratingKey) === "301" && rows[i].title === "Smart Mock Collection") {
                                    found301 = true
                                }
                                if (rows[i].title === "Brand New Collection") {
                                    foundId = String(rows[i].ratingKey)
                                }
                            }
                            if (foundId !== "" && found301) {
                                createdId = foundId
                                sawSmart301 = true
                            }
                        } catch (e) {}
                    }
                )
            }
            return createdId !== "" && sawSmart301
        }, 5000, "New collection should be listed without colliding with smart collection 301")
        verify(createdId !== "301", "New collection ID must not overwrite existing smart collection 301")

        var mockChildrenModel = Qt.createQmlObject('import flex.plex 1.0; PlexModel { connectionManager: mainWindow.controller.connectionManager }', mainWindow, "mockChildren")
        try {
            mockChildrenModel.fetchEndpoint("https://127.0.0.1:32400", "test_token", "/library/collections/" + createdId + "/children")
            tryVerify(function() {
                for (var k = 0; k < mockChildrenModel.rowCount(); k++) {
                    if (String(mockChildrenModel.get(k).ratingKey) === "905") return true
                }
                return false
            }, 5000, "Newly created collection should contain filtered movie 905")
        } finally {
            mockChildrenModel.destroy()
        }
    }

    function test_86_save_as_smart_collection() {
        setup_save_as_test()
        var recommendView = findChild(mainWindow, "libraryView")

        var addAdvMouse = findChild(recommendView, "addAdvancedFilterMouse")
        mouseClick(addAdvMouse)
        var valInput = null
        tryVerify(function() {
            valInput = findChild(recommendView, "advValueInput")
            return valInput !== null
        }, 5000)
        valInput.text = "Matrix"

        var saveAsBtn = findChild(recommendView, "saveAsBtn")
        verify(saveAsBtn !== null, "saveAsBtn should exist")
        tryVerify(function() { return saveAsBtn.visible; }, 5000)
        waitForRendering(saveAsBtn)
        mouseClick(saveAsBtn)

        var smartColOpt = null
        tryVerify(function() {
            smartColOpt = findChild(mainWindow, "saveAsOpt_saveSmartCollection")
            return smartColOpt !== null && smartColOpt.visible
        }, 5000, "Save as Smart Collection option should exist")
        smartColOpt.clicked()
        var saveSmartCollectionDialog = findChild(mainWindow, "saveSmartCollectionDialog")
        verify(saveSmartCollectionDialog !== null, "saveSmartCollectionDialog should exist")
        tryCompare(saveSmartCollectionDialog, "opened", true, 5000, "Save Smart Collection dialog must open from Save As menu")

        var smartInput = null
        tryVerify(function() {
            smartInput = findChild(mainWindow, "smartCollectionNameInput")
            return smartInput !== null
        }, 5000, "smartCollectionNameInput should exist")
        smartInput.text = "My Smart Matrix Collection"

        var saveSmartBtn = findChild(mainWindow, "saveSmartBtn")
        verify(saveSmartBtn !== null, "saveSmartBtn should exist")

        var createSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "smartCollectionCreated" }', mainWindow, "createSmartColSpy")
        createSpy.target = mainWindow.controller.apiClient
        try {
            mouseClick(saveSmartBtn)
            tryCompare(createSpy, "count", 1, 5000, "Saving smart collection must emit smartCollectionCreated")
            tryCompare(saveSmartCollectionDialog, "opened", false, 5000, "Save Smart Collection dialog should close after saving")
        } finally {
            createSpy.destroy()
        }
    }

    function test_87_delete_collection() {
        var recommendView = openMovieLibraryTab("collectionsTab")

        var collectionsGrid = findChild(recommendView, "collectionsGrid")
        verify(collectionsGrid !== null, "collectionsGrid should exist")

        var initialCount = 0;
        tryVerify(function() {
            initialCount = collectionsGrid.model.rowCount();
            return initialCount > 0;
        }, 5000, "Should have collections loaded")

        var firstItem = null;
        tryVerify(function() {
            for (var i = 0; i < collectionsGrid.contentItem.children.length; i++) {
                if (collectionsGrid.contentItem.children[i].objectName === "movieItem") {
                    firstItem = collectionsGrid.contentItem.children[i];
                    return true;
                }
            }
            return false;
        }, 5000, "First collection item should exist")

        var contextMenu = findChild(firstItem, "contextMenu")
        verify(contextMenu !== null, "contextMenu should exist")

        var deleteOpt = findChild(contextMenu, "deleteCollectionMenuItem")
        verify(deleteOpt !== null, "Delete option should exist in menu")
        deleteOpt.triggered()

        tryVerify(function() {
            return collectionsGrid.model.rowCount() === initialCount - 1;
        }, 5000, "Collection count should decrease by 1")
    }

    function test_88_advanced_filters_match_toggle() {
        var recommendView = openMovieLibraryTab("libraryTab")
        var grid = findChild(recommendView, "browserGrid")

        var addBtn = findChild(recommendView, "addAdvancedFilterBtn")
        verify(addBtn !== null, "addAdvancedFilterBtn should exist")
        tryVerify(function() { return addBtn.visible; }, 5000)
        waitForRendering(addBtn)
        mouseClick(addBtn, addBtn.width/2, addBtn.height/2)
        var chip1 = null
        tryVerify(function() {
            chip1 = findChild(recommendView, "advancedFilterChip_0")
            return chip1 !== null
        }, 5000, "First advanced filter should exist")
        waitForRendering(addBtn)
        mouseClick(addBtn, addBtn.width/2, addBtn.height/2)
        var chip2 = null
        tryVerify(function() {
            chip2 = findChild(recommendView, "advancedFilterChip_1")
            return chip2 !== null
        }, 5000, "Second advanced filter should exist")

        var val1 = findChild(chip1, "advValueInput")
        var val2 = findChild(chip2, "advValueInput")

        val1.text = "action"
        val1.editingFinished()
        val2.text = "2024"
        val2.editingFinished()

        tryVerify(function() {
            return grid.model.rowCount() === 1;
        }, 5000, "Should match 1 item with ALL")

        var toggleBtn = findChild(recommendView, "matchToggleBtn")
        verify(toggleBtn !== null, "matchToggleBtn should exist")
        mouseClick(toggleBtn, toggleBtn.width/2, toggleBtn.height/2)

        var matchMenu = findChild(toggleBtn, "matchMenu")
        verify(matchMenu !== null, "matchMenu should exist")
        tryCompare(matchMenu, "opened", true, 5000, "matchMenu should open")

        var anyOpt = matchMenu.itemAt(1)
        verify(anyOpt !== null, "matchAnyOption should exist")
        anyOpt.triggered()

        tryVerify(function() { return grid.model.rowCount() === 2; }, 5000, "Should match 2 items with ANY")
    }

    function test_90_edit_smart_collection() {
        var recommendView = openMovieLibraryTab("collectionsTab")

        var collectionsGrid = findChild(recommendView, "collectionsGrid")
        verify(collectionsGrid !== null, "collectionsGrid should exist")

        tryVerify(function() { return collectionsGrid.model.rowCount() >= 2; }, 5000, "Should have collections loaded")
        tryVerify(function() { return collectionsGrid.contentItem.children.length >= 2; }, 5000, "Collection items should be rendered")

        var targetItem = collectionsGrid.contentItem.children[1];
        verify(targetItem !== null, "Smart collection item should exist")
        waitForRendering(targetItem)

        var threeDotsArea = findChild(targetItem, "threeDotsMouseArea")
        verify(threeDotsArea !== null, "threeDotsMouseArea should exist")
        threeDotsArea.clicked(null)

        var contextMenu = findChild(targetItem, "contextMenu")
        verify(contextMenu !== null, "contextMenu should exist")
        tryCompare(contextMenu, "opened", true, 5000, "contextMenu should open")

        var editOpt = findChild(targetItem, "editFilterMenuItem")
        verify(editOpt !== null, "Edit option should exist in menu")
        editOpt.triggered()

        tryVerify(function() { return recommendView.libraryTab === 2; }, 5000, "Should switch to library tab")

        var browserView = findChild(mainWindow, "libraryBrowserView")
        verify(browserView !== null, "browserView should exist")

        var chip0 = null;
        var chip1 = null;
        tryVerify(function() {
            chip0 = findChild(browserView, "advancedFilterChip_0");
            chip1 = findChild(browserView, "advancedFilterChip_1");
            return chip0 !== null && chip1 !== null;
        }, 5000, "Filters should be loaded")

        var saveAsBtn = findChild(browserView, "saveAsBtn")
        verify(saveAsBtn !== null, "Save As button should exist")
        compare(saveAsBtn.text, "Update Collection", "Button should be Update Collection")

        browserView.advancedMatchAny = true
        var params = browserView.buildFilterParams()
        var orCount = 0
        for (var pi = 0; pi < params.length; pi++) {
            if (params[pi] === "or=1") orCount++
        }
        compare(orCount, 1, "buildFilterParams must emit or=1 exactly once when advancedMatchAny is true")

        var updateSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "smartCollectionUpdated" }', mainWindow, "updateColSpy")
        updateSpy.target = mainWindow.controller.apiClient
        try {
            saveAsBtn.clicked()
            tryCompare(updateSpy, "count", 1, 5000, "Updating smart collection must emit smartCollectionUpdated (no ReferenceError)")
            compare(browserView.editingCollectionId, "", "Editing mode should clear after updating smart collection")
            compare(saveAsBtn.text, "Save As ▾", "Button label should revert to Save As after updating")
        } finally {
            updateSpy.destroy()
        }
    }
}
