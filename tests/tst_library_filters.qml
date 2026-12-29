import QtQuick
import QtQuick.Window
import QtTest
import flex_player_test_module 1.0

FlexMainTestCase {
    name: "LibraryFiltersTest"

    function openMovieLibraryTab(tabName) {
        mainWindow.appSettings.enabledLibraries = JSON.stringify({
            "Mock Server_1": { "id": "1", "title": "Test Movies", "type": "movie", "serverName": "Mock Server", "serverUrl": "https://127.0.0.1:32400" }
        })
        mainWindow.appSettings.serverUrl = "https://127.0.0.1:32400"
        mainWindow.controller.connectionManager.setIsTestMode(true)
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
        mainWindow.controller.connectionManager.setMockResponse("https://127.0.0.1:9999", false)
        mainWindow.appSettings.token = "test_token"

        mainWindow.controller.startupLogic()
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
}
