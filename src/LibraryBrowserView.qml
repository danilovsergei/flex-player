import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "PlexUrlHelper.js" as PlexUrlHelper
import "PlexDetailsHelper.js" as PlexDetailsHelper
import "Theme.js" as Theme
import "AppTabs.js" as AppTabs
import "LibraryFilterHelper.js" as LibraryFilterHelper

Item {
    id: root
    implicitWidth: contentColumn.implicitWidth
    implicitHeight: contentColumn.implicitHeight

    ServerOfflineOverlay {
        connectionManager: root.appCtrl ? root.appCtrl.connectionManager : null
        serverName: root.appCtrl ? root.appCtrl.currentServerName : ""
    }

    objectName: "libraryBrowserView"


    
    property var rootApp: null
    property var appCtrl: root.rootApp ? root.rootApp.controller : null
    property var appSet: root.rootApp ? root.rootApp.appSettings : null
    property Component movieDelegate: null
    property bool unwatchedFilterActive: false
    property bool advancedMatchAny: false
    property bool hdrFilterActive: false
    property alias advancedFiltersModel: advancedFiltersModel
    property alias scrollGrid: browserGrid

    FlexWheelHandler {
        objectName: "browserWheelHandler"
        parent: browserGrid
        appSettings: root.appSet
    }
    property bool doviFilterActive: false
    property bool atmosFilterActive: false
    property bool inProgressFilterActive: false
    property bool unmatchedFilterActive: false
    property bool duplicatesFilterActive: false

    ListModel {
        id: valueFiltersModel
        ListElement { name: "Genre"; propKey: "genre"; added: false; selectedValue: "" }
        ListElement { name: "Year"; propKey: "year"; added: false; selectedValue: "" }
        ListElement { name: "Decade"; propKey: "decade"; added: false; selectedValue: "" }
        ListElement { name: "Content Rating"; propKey: "contentRating"; added: false; selectedValue: "" }
        ListElement { name: "Collection"; propKey: "collection"; added: false; selectedValue: "" }
        ListElement { name: "Director"; propKey: "director"; added: false; selectedValue: "" }
        ListElement { name: "Actor"; propKey: "actor"; added: false; selectedValue: "" }
        ListElement { name: "Writer"; propKey: "writer"; added: false; selectedValue: "" }
        ListElement { name: "Producer"; propKey: "producer"; added: false; selectedValue: "" }
        ListElement { name: "Country"; propKey: "country"; added: false; selectedValue: "" }
        ListElement { name: "Studio"; propKey: "studio"; added: false; selectedValue: "" }
        ListElement { name: "Resolution"; propKey: "resolution"; added: false; selectedValue: "" }
        ListElement { name: "Video Codec"; propKey: "videoCodec"; added: false; selectedValue: "" }
        ListElement { name: "Audio Codec"; propKey: "audioCodec"; added: false; selectedValue: "" }
        ListElement { name: "Subtitle Codec"; propKey: "subtitleCodec"; added: false; selectedValue: "" }
        ListElement { name: "Audio Layout"; propKey: "audioLayout"; added: false; selectedValue: "" }
        ListElement { name: "Audio Language"; propKey: "audioLanguage"; added: false; selectedValue: "" }
        ListElement { name: "Subtitle Language"; propKey: "subtitleLanguage"; added: false; selectedValue: "" }
        ListElement { name: "Edition"; propKey: "editionTitle"; added: false; selectedValue: "" }
        ListElement { name: "Labels"; propKey: "label"; added: false; selectedValue: "" }
    }

    function findValueFilterIndex(propKey) {
        for (var i = 0; i < valueFiltersModel.count; i++) {
            if (valueFiltersModel.get(i).propKey === propKey) return i;
        }
        return -1;
    }

    function setValueFilterAdded(propKey, added) {
        var idx = findValueFilterIndex(propKey);
        if (idx === -1) return;
        valueFiltersModel.setProperty(idx, "added", !!added);
        if (!added) {
            valueFiltersModel.setProperty(idx, "selectedValue", "");
        }
    }

    function clearAllValueFilters() {
        for (var i = 0; i < valueFiltersModel.count; i++) {
            valueFiltersModel.setProperty(i, "added", false);
            valueFiltersModel.setProperty(i, "selectedValue", "");
        }
    }

    function resetAllFilters() {
        advancedFiltersModel.clear();
        unwatchedFilterActive = false;
        hdrFilterActive = false;
        doviFilterActive = false;
        atmosFilterActive = false;
        inProgressFilterActive = false;
        unmatchedFilterActive = false;
        duplicatesFilterActive = false;
        advancedMatchAny = false;
        clearAllValueFilters();
    }

    property string editingCollectionId: ""
    property string editingCollectionTitle: ""

    ListModel {
        id: advancedFiltersModel
    }
    
    Item {
        id: internalState
        function doApply() { applyFilters() }
    }

    Connections {
        target: root.rootApp
        function onGlobalRefreshTriggered() {
            if (root.rootApp && root.rootApp.currentTab === AppTabs.Library) {
                applyFilters();
            }
        }
    }

    Connections {
        target: appCtrl
        function onCurrentLibraryIdChanged() {
            if (root.visible) {
                applyFilters()
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            applyFilters()
        } else {
            cancelEditState();
        }
    }

    ColumnLayout {
        id: contentColumn
        anchors.fill: parent
        spacing: 15

    // Top Filter Bar
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: filterColumn.implicitHeight
        Layout.margins: 20
        color: "transparent"
        clip: true

        Column {
            id: filterColumn
            width: parent.width
            spacing: 15

            Flow {
                id: fixedFilterRow
                width: parent.width
                spacing: 10

                FixedFilterChip {
                    objectName: "unwatchedFilterChip"
                    text: "Unwatched"
                    active: root.unwatchedFilterActive
                    onClicked: { root.unwatchedFilterActive = !root.unwatchedFilterActive; applyFilters() }
                }
                FixedFilterChip {
                    objectName: "inProgressFilterChip"
                    text: "In Progress"
                    active: root.inProgressFilterActive
                    onClicked: { root.inProgressFilterActive = !root.inProgressFilterActive; applyFilters() }
                }
                FixedFilterChip {
                    objectName: "hdrFilterChip"
                    text: "HDR"
                    active: root.hdrFilterActive
                    onClicked: { root.hdrFilterActive = !root.hdrFilterActive; applyFilters() }
                }
                FixedFilterChip {
                    objectName: "doviFilterChip"
                    text: "DOVI"
                    active: root.doviFilterActive
                    onClicked: { root.doviFilterActive = !root.doviFilterActive; applyFilters() }
                }
                FixedFilterChip {
                    objectName: "atmosFilterChip"
                    text: "Atmos"
                    active: root.atmosFilterActive
                    onClicked: { root.atmosFilterActive = !root.atmosFilterActive; applyFilters() }
                }
                FixedFilterChip {
                    objectName: "unmatchedFilterChip"
                    text: "Unmatched"
                    active: root.unmatchedFilterActive
                    onClicked: { root.unmatchedFilterActive = !root.unmatchedFilterActive; applyFilters() }
                }
                FixedFilterChip {
                    objectName: "duplicatesFilterChip"
                    text: "Duplicates"
                    active: root.duplicatesFilterActive
                    onClicked: { root.duplicatesFilterActive = !root.duplicatesFilterActive; applyFilters() }
                }

                Rectangle {
                    id: addFilterBtn
                    objectName: "addFilterBtn"
                    height: 32
                    width: addFilterRow.width + 30
                    radius: 16
                    color: "transparent"
                    border.color: Theme.borderStrong
                    border.width: 1
                    
                    RowLayout {
                        id: addFilterRow
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            text: "Add Filter"
                            color: "white"
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            text: "➕"
                            color: "white"
                            font.pixelSize: 14
                        }
                    }
                    
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: addFilterPopup.open()
                    }
                    
                    Popup {
                        id: addFilterPopup
                        y: addFilterBtn.height + 5
                        width: Math.max(200, availableFiltersList.contentItem.childrenRect.width + 20)
                        height: Math.min(420, addFilterContentLayout.implicitHeight + 20)
                        padding: 0
                        background: Rectangle {
                            color: Theme.bgElevated
                            border.color: Theme.borderStrong
                            radius: 8
                        }
                        
                        ColumnLayout {
                            id: addFilterContentLayout
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 0
                            
                            ListView {
                                id: availableFiltersList
                                Layout.fillWidth: true
                                Layout.preferredHeight: contentHeight > 0 ? Math.min(contentHeight, 400) : 0
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: FlexScrollBar {
                                    targetActive: availableFiltersList.moving
                                }
                                    model: valueFiltersModel
                                    
                                    delegate: ItemDelegate {
                                        id: availFilterDel
                                        width: implicitWidth
                                        height: visible ? 40 : 0
                                        visible: !model.added
                                        text: model.name
                                        
                                        contentItem: Text {
                                            text: availFilterDel.text
                                            color: "white"
                                            verticalAlignment: Text.AlignVCenter
                                            rightPadding: 10
                                        }
                                        background: Rectangle {
                                            width: ListView.view ? ListView.view.width : 0
                                            height: visible ? 40 : 0
                                            color: availFilterDel.hovered ? Theme.bgSelected : "transparent"
                                        }
                                        onClicked: {
                                            valueFiltersModel.setProperty(index, "added", true);
                                            addFilterPopup.close();
                                        }
                                    }
                                }
                        }
                    }
                }
                Rectangle {
                    id: addAdvancedFilterBtn
                    objectName: "addAdvancedFilterBtn"
                    height: 32
                    width: addAdvancedFilterRow.implicitWidth + 30
                    radius: 16
                    color: "transparent"
                    border.color: Theme.borderStrong
                    border.width: 1
                    
                    RowLayout {
                        id: addAdvancedFilterRow
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            text: "Advanced"
                            color: "white"
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            text: "➕"
                            color: "white"
                            font.pixelSize: 14
                        }
                    }
                    
                    MouseArea {
                        objectName: "addAdvancedFilterMouse"
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: advancedFiltersModel.append({fieldKey: "title", operatorModifier: "=", filterValue: ""})
                    }
                }
            } // End fixedFilterRow

            Flow {
                id: valueFilterRow
                width: parent.width
                spacing: 10
                visible: childrenRect.height > 0

                Repeater {
                    id: valueFilterRepeater
                    model: valueFiltersModel
                    delegate: ValueFilterChip {
                        objectName: model.propKey + "FilterChip"
                        text: model.name
                        filterType: model.propKey
                        appCtrl: root.appCtrl
                        appSet: root.appSet
                        isAdded: model.added
                        selectedValue: model.selectedValue
                        onValueSelected: function(val) {
                            valueFiltersModel.setProperty(index, "selectedValue", val);
                            root.applyFilters();
                        }
                        onRemoveClicked: {
                            valueFiltersModel.setProperty(index, "added", false);
                            valueFiltersModel.setProperty(index, "selectedValue", "");
                            root.applyFilters();
                        }
                    }
                }

            } // End valueFilterRow



            Flow {
                id: advancedFilterRow
                width: parent.width
                property bool hasValidAdvancedFilter: false
                function requestApply() { 
                    var valid = false;
                    // qmllint disable missing-property
                    for (var i = 0; i < advancedFilterRepeater.count; i++) {
                        var chip = advancedFilterRepeater.itemAt(i)
                        if (chip && (chip.currentVal !== "" || chip.isBoolean)) {
                            valid = true;
                            break;
                        }
                    }
                    // qmllint enable missing-property
                    hasValidAdvancedFilter = valid;
                    root.applyFilters() 
                }
                spacing: 10
                visible: advancedFiltersModel.count > 0

                Rectangle {
                    id: matchToggleBtn
                    objectName: "matchToggleBtn"
                    height: 32
                    width: matchToggleRow.implicitWidth + 20
                    radius: 16
                    color: matchToggleMouse.containsMouse ? Theme.bgSelected : Theme.bgHover
                    visible: true
                    
                    RowLayout {
                        id: matchToggleRow
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: "Match:"
                            color: "white"
                            font.pixelSize: 14
                        }
                        Text {
                            text: root.advancedMatchAny ? "Any" : "All"
                            color: Theme.accent
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            text: "▾"
                            color: Theme.accent
                            font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: matchToggleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            matchMenu.popup(matchToggleBtn, 0, matchToggleBtn.height)
                        }
                    }
                    FlexMenu {
                        id: matchMenu
                        objectName: "matchMenu"
                        menuMinWidth: 0
                        FlexMenuItem {
                            text: "All"
                            objectName: "matchAllOption"
                            textColor: !root.advancedMatchAny ? Theme.accent : Theme.textPrimary
                            font.bold: !root.advancedMatchAny
                            highlightColor: Theme.bgSelected
                            onTriggered: {
                                root.advancedMatchAny = false;
                                advancedFilterRow.requestApply();
                            }
                        }
                        FlexMenuItem {
                            text: "Any"
                            objectName: "matchAnyOption"
                            textColor: root.advancedMatchAny ? Theme.accent : Theme.textPrimary
                            font.bold: root.advancedMatchAny
                            highlightColor: Theme.bgSelected
                            onTriggered: {
                                root.advancedMatchAny = true;
                                advancedFilterRow.requestApply();
                            }
                        }
                    }
                }

                Repeater {
                    id: advancedFilterRepeater
                    model: advancedFiltersModel
                    delegate: AdvancedFilterChip {
                        objectName: "advancedFilterChip_" + index
                        appCtrl: root.appCtrl
                        appSet: root.appSet
                        initialField: model.fieldKey !== undefined ? model.fieldKey : "title"
                        initialOp: model.operatorModifier !== undefined ? model.operatorModifier : "="
                        initialVal: model.filterValue !== undefined ? model.filterValue : ""
                        onFilterChanged: function(fField, fOp, fVal, fLabel) {
                            advancedFilterRow.requestApply()
                        }
                        onRemoveClicked: {
                            var row = advancedFilterRow
                            advancedFiltersModel.remove(index)
                            row.requestApply()
                        }
                    }
                }
                FlexButton {
                    id: saveAsBtn
                    objectName: "saveAsBtn"
                    variant: "primary"
                    visible: advancedFilterRow.hasValidAdvancedFilter && !!(root.appCtrl && (root.appCtrl.currentServerToken === "" || (root.appCtrl.primaryToken !== "" && root.appCtrl.currentServerToken === root.appCtrl.primaryToken)))
                    minWidth: 120
                    text: root.editingCollectionId !== "" ? "Update Collection" : "Save As ▾"
                    Accessible.name: root.editingCollectionId !== "" ? "Update Collection" : "Save As"
                    onClicked: {
                        if (root.editingCollectionId !== "") {
                            var ep = PlexDetailsHelper.resolveLibraryEndpoint(root.appCtrl, root.appSet);
                            if (!ep) return;
                            var params = root.buildFilterParams();
                            params.push("sort=addedAt:desc");
                            var q = params.join("&");
                            root.appCtrl.apiClient.updateSmartCollection(ep.url, ep.token, root.editingCollectionId, root.appCtrl.currentLibraryId, q);
                            root.editingCollectionId = "";
                            root.editingCollectionTitle = "";
                        } else {
                            saveAsPopup.open();
                        }
                    }

                    Popup {
                        id: saveAsPopup
                        objectName: "saveAsPopup"
                        y: saveAsBtn.height + 5
                        width: 200
                        height: 80
                        padding: 0
                        background: Rectangle {
                            color: Theme.bgElevated
                            border.color: Theme.border
                            radius: 8
                        }

                        Column {
                            anchors.fill: parent

                        ItemDelegate {
                            id: addToColOpt
                            objectName: "saveAsOpt_addToCollection"
                            width: parent.width
                            height: 40
                            text: "Add to Collection"
                            contentItem: Text {
                                text: addToColOpt.text
                                color: Theme.textPrimary
                                verticalAlignment: Text.AlignVCenter
                                leftPadding: 10
                            }
                            background: Rectangle {
                                color: addToColOpt.hovered ? Theme.bgSelected : "transparent"
                                radius: 8
                            }
                            onClicked: {
                                saveAsPopup.close()
                                addToCollectionDialog.open()
                            }
                        }

                        ItemDelegate {
                            id: saveSmartOpt
                            objectName: "saveAsOpt_saveSmartCollection"
                            width: parent.width
                            height: 40
                            text: "Save as Smart Collection"
                            contentItem: Text {
                                text: saveSmartOpt.text
                                color: Theme.textPrimary
                                verticalAlignment: Text.AlignVCenter
                                leftPadding: 10
                            }
                            background: Rectangle {
                                color: saveSmartOpt.hovered ? Theme.bgSelected : "transparent"
                                radius: 8
                            }
                            onClicked: {
                                saveAsPopup.close()
                                saveSmartCollectionDialog.open()
                            }
                        }
                        }
                    }
                }
                FlexButton {
                    id: cancelEditBtn
                    objectName: "cancelEditBtn"
                    variant: "secondary"
                    text: "Cancel"
                    visible: root.editingCollectionId !== ""
                    minWidth: 100
                    onClicked: {
                        root.cancelEditState();
                    }
                }
            } // End advancedFilterRow
        } // End filterColumn
    }

    // Grid View
    GridView {
        id: browserGrid
        objectName: "browserGrid"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.margins: 20
        cellWidth: 220
        cellHeight: 330
        clip: true
        keyNavigationEnabled: false
        
        model: appCtrl ? appCtrl.libraryAllModel : null
        
        delegate: root.movieDelegate
        
        ScrollBar.vertical: FlexScrollBar {
            targetActive: browserGrid.moving
        }
    }
    }

    
    function cancelEditState() {
        if (editingCollectionId === "") return;
        editingCollectionId = "";
        editingCollectionTitle = "";
        resetAllFilters();
        applyFilters();
    }

    function loadSmartCollection(ratingKey, title, contentUri) {
        editingCollectionId = ratingKey;
        editingCollectionTitle = title;
        resetAllFilters();

        var parsed = LibraryFilterHelper.parseSmartCollectionUri(contentUri);
        advancedMatchAny = parsed.matchAny;
        for (var i = 0; i < parsed.filters.length; i++) {
            advancedFiltersModel.append(parsed.filters[i]);
        }

        applyFilters();
    }

    function buildFilterParams() {
        var params = []
        if (root.advancedMatchAny) {
            params.push("or=1")
        }
        
        var typeStr = root.appCtrl.currentLibraryType === "show" ? "2" : "1"

        params.push("type=" + typeStr)
        
        if (root.unwatchedFilterActive) params.push("unwatched=1")
        if (root.hdrFilterActive) params.push("hdr=1")
        if (root.doviFilterActive) params.push("dovi=1")
        if (root.atmosFilterActive) params.push("atmos=1")
        if (root.inProgressFilterActive) params.push("inProgress=1")
        if (root.unmatchedFilterActive) params.push("unmatched=1")
        if (root.duplicatesFilterActive) params.push("duplicate=1")
        
        var _safeEncode = function(key, rawVal) {
            return key + "=" + encodeURIComponent(LibraryFilterHelper.safeDecode(rawVal));
        }
        
        for (var vf = 0; vf < valueFiltersModel.count; vf++) {
            var f = valueFiltersModel.get(vf);
            if (f.selectedValue !== "") {
                params.push(_safeEncode(f.propKey, f.selectedValue));
            }
        }

        // qmllint disable missing-property
        for (var i = 0; i < advancedFilterRepeater.count; i++) {
            var chip = advancedFilterRepeater.itemAt(i)
            if (chip && (chip.currentVal !== "" || chip.isBoolean)) {
                var cv = LibraryFilterHelper.safeDecode(chip.currentVal);
                var valPart = chip.isBoolean ? "" : encodeURIComponent(cv)
                var p = encodeURIComponent(chip.currentField) + chip.currentOp + valPart
                params.push(p)
            }
        }
        // qmllint enable missing-property
        return params;
    }

    function getFilteredIds() {
        var ids = [];
        for (var i = 0; i < root.appCtrl.libraryAllModel.rowCount(); i++) {
            ids.push(root.appCtrl.libraryAllModel.get(i).ratingKey);
        }
        return ids.join(",");
    }

    AddToCollectionDialog {
        id: addToCollectionDialog
        appCtrl: root.appCtrl
        appSet: root.appSet
        getFilteredIdsFn: root.getFilteredIds
    }

    SaveSmartCollectionDialog {
        id: saveSmartCollectionDialog
        anchors.centerIn: parent
        appCtrl: root.appCtrl
        appSet: root.appSet
        buildFilterParamsFn: root.buildFilterParams
    }

    function applyFilters() {
        if (!appCtrl || !appCtrl.libraryAllModel) return;

        var fullEndpoint = "/library/sections/" + appCtrl.currentLibraryId + "/all"
        var params = root.buildFilterParams()
        params.push("sort=addedAt:desc")
        

        if (params.length > 0) {
            fullEndpoint += "?" + params.join("&")
        }

        var ep = PlexDetailsHelper.resolveLibraryEndpoint(appCtrl, appSet);
        if (!ep) return;
        appCtrl.libraryAllModel.fetchEndpoint(ep.url, ep.token, fullEndpoint);
    }
}
