import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0

ColumnLayout {
    id: root

    ServerOfflineOverlay {
        connectionManager: root.appCtrl ? root.appCtrl.connectionManager : null
        serverName: root.appCtrl ? root.appCtrl.currentServerName : ""
    }

    objectName: "libraryBrowserView"


    
    property var appCtrl: typeof mainWindow !== "undefined" ? mainWindow.controller : (typeof rootApp !== "undefined" ? appCtrl : null)
    property var appSet: typeof mainWindow !== "undefined" ? mainWindow.appSettings : (typeof rootApp !== "undefined" ? appSet : null)
    property bool unwatchedFilterActive: false
    property bool advancedMatchAny: false
    property bool hdrFilterActive: false
    property alias testAdvancedFiltersModel: advancedFiltersModel
    property bool doviFilterActive: false
    property bool atmosFilterActive: false
    property bool inProgressFilterActive: false
    property bool unmatchedFilterActive: false
    property bool duplicatesFilterActive: false

    property string genreFilterValue: ""
    property string yearFilterValue: ""
    property string decadeFilterValue: ""
    property string contentRatingFilterValue: ""
    property string collectionFilterValue: ""
    property string directorFilterValue: ""
    property string actorFilterValue: ""
    property string writerFilterValue: ""
    property string producerFilterValue: ""
    property string countryFilterValue: ""
    property string studioFilterValue: ""
    property string resolutionFilterValue: ""
    property string videoCodecFilterValue: ""
    property string audioCodecFilterValue: ""
    property string subtitleCodecFilterValue: ""
    property string audioLayoutFilterValue: ""
    property string audioLanguageFilterValue: ""
    property string subtitleLanguageFilterValue: ""
    property string editionTitleFilterValue: ""
    property string labelFilterValue: ""

    property string editingCollectionId: ""
    property string editingCollectionTitle: ""


    property bool genreFilterAdded: false
    property bool yearFilterAdded: false
    property bool decadeFilterAdded: false
    property bool contentRatingFilterAdded: false
    property bool collectionFilterAdded: false
    property bool directorFilterAdded: false
    property bool actorFilterAdded: false
    property bool writerFilterAdded: false
    property bool producerFilterAdded: false
    property bool countryFilterAdded: false
    property bool studioFilterAdded: false
    property bool resolutionFilterAdded: false
    property bool videoCodecFilterAdded: false
    property bool audioCodecFilterAdded: false
    property bool subtitleCodecFilterAdded: false
    property bool audioLayoutFilterAdded: false
    property bool audioLanguageFilterAdded: false
    property bool subtitleLanguageFilterAdded: false
    property bool editionTitleFilterAdded: false
    property bool labelFilterAdded: false

    ListModel {
        id: advancedFiltersModel
    }
    
    Item {
        id: internalState
        function doApply() { applyFilters() }
    }

    Connections {
        target: mainWindow
        function onGlobalRefreshTriggered() {
            if (mainWindow.currentTab === 1) {
                console.warn("LibraryBrowserView: Responding to global refresh via F5");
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
                    border.color: "#555"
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
                            color: "#222"
                            border.color: "#555"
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
                                ScrollBar.vertical: ScrollBar {
                                    active: parent.hovered || parent.moving
                                    policy: ScrollBar.AsNeeded
                                }
                                    model: ListModel {
                                        id: availableFiltersModel
                                        ListElement { name: "Genre"; propKey: "genre" }
                                        ListElement { name: "Year"; propKey: "year" }
                                        ListElement { name: "Decade"; propKey: "decade" }
                                        ListElement { name: "Content Rating"; propKey: "contentRating" }
                                        ListElement { name: "Collection"; propKey: "collection" }
                                        ListElement { name: "Director"; propKey: "director" }
                                        ListElement { name: "Actor"; propKey: "actor" }
                                        ListElement { name: "Writer"; propKey: "writer" }
                                        ListElement { name: "Producer"; propKey: "producer" }
                                        ListElement { name: "Country"; propKey: "country" }
                                        ListElement { name: "Studio"; propKey: "studio" }
                                        ListElement { name: "Resolution"; propKey: "resolution" }
                                        ListElement { name: "Video Codec"; propKey: "videoCodec" }
                                        ListElement { name: "Audio Codec"; propKey: "audioCodec" }
                                        ListElement { name: "Subtitle Codec"; propKey: "subtitleCodec" }
                                        ListElement { name: "Audio Layout"; propKey: "audioLayout" }
                                        ListElement { name: "Audio Language"; propKey: "audioLanguage" }
                                        ListElement { name: "Subtitle Language"; propKey: "subtitleLanguage" }
                                        ListElement { name: "Edition"; propKey: "editionTitle" }
                                        ListElement { name: "Labels"; propKey: "label" }
                                    }
                                    
                                    delegate: ItemDelegate {
                                        width: implicitWidth
                                        height: visible ? 40 : 0
                                        visible: !root[model.propKey + "FilterAdded"]
                                        text: model.name
                                        
                                        contentItem: Text {
                                            text: parent.text
                                            color: "white"
                                            verticalAlignment: Text.AlignVCenter
                                            rightPadding: 10
                                        }
                                        background: Rectangle {
                                            width: ListView.view ? ListView.view.width : 0
                                            height: visible ? 40 : 0
                                            color: parent.hovered ? "#444" : "transparent"
                                        }
                                        onClicked: {
                                            root[model.propKey + "FilterAdded"] = true;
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
                    border.color: "#555"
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

                ValueFilterChip { objectName: "genreFilterChip"; text: "Genre"; filterType: "genre"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.genreFilterAdded; selectedValue: root.genreFilterValue; onValueSelected: function(val) { root.genreFilterValue = val; applyFilters() }; onRemoveClicked: { root.genreFilterAdded = false; root.genreFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "yearFilterChip"; text: "Year"; filterType: "year"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.yearFilterAdded; selectedValue: root.yearFilterValue; onValueSelected: function(val) { root.yearFilterValue = val; applyFilters() }; onRemoveClicked: { root.yearFilterAdded = false; root.yearFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "decadeFilterChip"; text: "Decade"; filterType: "decade"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.decadeFilterAdded; selectedValue: root.decadeFilterValue; onValueSelected: function(val) { root.decadeFilterValue = val; applyFilters() }; onRemoveClicked: { root.decadeFilterAdded = false; root.decadeFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "contentRatingFilterChip"; text: "Content Rating"; filterType: "contentRating"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.contentRatingFilterAdded; selectedValue: root.contentRatingFilterValue; onValueSelected: function(val) { root.contentRatingFilterValue = val; applyFilters() }; onRemoveClicked: { root.contentRatingFilterAdded = false; root.contentRatingFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "collectionFilterChip"; text: "Collection"; filterType: "collection"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.collectionFilterAdded; selectedValue: root.collectionFilterValue; onValueSelected: function(val) { root.collectionFilterValue = val; applyFilters() }; onRemoveClicked: { root.collectionFilterAdded = false; root.collectionFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "directorFilterChip"; text: "Director"; filterType: "director"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.directorFilterAdded; selectedValue: root.directorFilterValue; onValueSelected: function(val) { root.directorFilterValue = val; applyFilters() }; onRemoveClicked: { root.directorFilterAdded = false; root.directorFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "actorFilterChip"; text: "Actor"; filterType: "actor"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.actorFilterAdded; selectedValue: root.actorFilterValue; onValueSelected: function(val) { root.actorFilterValue = val; applyFilters() }; onRemoveClicked: { root.actorFilterAdded = false; root.actorFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "writerFilterChip"; text: "Writer"; filterType: "writer"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.writerFilterAdded; selectedValue: root.writerFilterValue; onValueSelected: function(val) { root.writerFilterValue = val; applyFilters() }; onRemoveClicked: { root.writerFilterAdded = false; root.writerFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "producerFilterChip"; text: "Producer"; filterType: "producer"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.producerFilterAdded; selectedValue: root.producerFilterValue; onValueSelected: function(val) { root.producerFilterValue = val; applyFilters() }; onRemoveClicked: { root.producerFilterAdded = false; root.producerFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "countryFilterChip"; text: "Country"; filterType: "country"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.countryFilterAdded; selectedValue: root.countryFilterValue; onValueSelected: function(val) { root.countryFilterValue = val; applyFilters() }; onRemoveClicked: { root.countryFilterAdded = false; root.countryFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "studioFilterChip"; text: "Studio"; filterType: "studio"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.studioFilterAdded; selectedValue: root.studioFilterValue; onValueSelected: function(val) { root.studioFilterValue = val; applyFilters() }; onRemoveClicked: { root.studioFilterAdded = false; root.studioFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "resolutionFilterChip"; text: "Resolution"; filterType: "resolution"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.resolutionFilterAdded; selectedValue: root.resolutionFilterValue; onValueSelected: function(val) { root.resolutionFilterValue = val; applyFilters() }; onRemoveClicked: { root.resolutionFilterAdded = false; root.resolutionFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "videoCodecFilterChip"; text: "Video Codec"; filterType: "videoCodec"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.videoCodecFilterAdded; selectedValue: root.videoCodecFilterValue; onValueSelected: function(val) { root.videoCodecFilterValue = val; applyFilters() }; onRemoveClicked: { root.videoCodecFilterAdded = false; root.videoCodecFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "audioCodecFilterChip"; text: "Audio Codec"; filterType: "audioCodec"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.audioCodecFilterAdded; selectedValue: root.audioCodecFilterValue; onValueSelected: function(val) { root.audioCodecFilterValue = val; applyFilters() }; onRemoveClicked: { root.audioCodecFilterAdded = false; root.audioCodecFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "subtitleCodecFilterChip"; text: "Subtitle Codec"; filterType: "subtitleCodec"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.subtitleCodecFilterAdded; selectedValue: root.subtitleCodecFilterValue; onValueSelected: function(val) { root.subtitleCodecFilterValue = val; applyFilters() }; onRemoveClicked: { root.subtitleCodecFilterAdded = false; root.subtitleCodecFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "audioLayoutFilterChip"; text: "Audio Layout"; filterType: "audioLayout"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.audioLayoutFilterAdded; selectedValue: root.audioLayoutFilterValue; onValueSelected: function(val) { root.audioLayoutFilterValue = val; applyFilters() }; onRemoveClicked: { root.audioLayoutFilterAdded = false; root.audioLayoutFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "audioLanguageFilterChip"; text: "Audio Language"; filterType: "audioLanguage"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.audioLanguageFilterAdded; selectedValue: root.audioLanguageFilterValue; onValueSelected: function(val) { root.audioLanguageFilterValue = val; applyFilters() }; onRemoveClicked: { root.audioLanguageFilterAdded = false; root.audioLanguageFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "subtitleLanguageFilterChip"; text: "Subtitle Language"; filterType: "subtitleLanguage"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.subtitleLanguageFilterAdded; selectedValue: root.subtitleLanguageFilterValue; onValueSelected: function(val) { root.subtitleLanguageFilterValue = val; applyFilters() }; onRemoveClicked: { root.subtitleLanguageFilterAdded = false; root.subtitleLanguageFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "editionTitleFilterChip"; text: "Edition"; filterType: "editionTitle"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.editionTitleFilterAdded; selectedValue: root.editionTitleFilterValue; onValueSelected: function(val) { root.editionTitleFilterValue = val; applyFilters() }; onRemoveClicked: { root.editionTitleFilterAdded = false; root.editionTitleFilterValue = ""; applyFilters() } }
                ValueFilterChip { objectName: "labelFilterChip"; text: "Labels"; filterType: "label"; appCtrl: root.appCtrl; appSet: root.appSet; isAdded: root.labelFilterAdded; selectedValue: root.labelFilterValue; onValueSelected: function(val) { root.labelFilterValue = val; applyFilters() }; onRemoveClicked: { root.labelFilterAdded = false; root.labelFilterValue = ""; applyFilters() } }

            } // End valueFilterRow



            Flow {
                id: advancedFilterRow
                width: parent.width
                property bool hasValidAdvancedFilter: false
                function requestApply() { 
                    var valid = false;
                    for (var i = 0; i < advancedFilterRepeater.count; i++) {
                        var chip = advancedFilterRepeater.itemAt(i)
                        if (chip && (chip.currentVal !== "" || chip.isBoolean)) {
                            valid = true;
                            break;
                        }
                    }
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
                    color: matchToggleMouse.containsMouse ? "#444" : "#333"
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
                            color: "#E5A00D"
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            text: "▾"
                            color: "#E5A00D"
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
                    Menu {
                        id: matchMenu
                        objectName: "matchMenu"
                        background: Rectangle {
                            color: "#222"
                            radius: 4
                            border.color: "#444"
                            border.width: 1
                        }
                        MenuItem {
                            text: "All"
                            objectName: "matchAllOption"
                            contentItem: Text {
                                text: "All"
                                color: !root.advancedMatchAny ? "#E5A00D" : "white"
                                font.bold: !root.advancedMatchAny
                                font.pixelSize: 16
                            }
                            background: Rectangle { color: parent.highlighted ? "#444" : "transparent"; radius: 4 }
                            onTriggered: {
                                root.advancedMatchAny = false;
                                advancedFilterRow.requestApply();
                            }
                        }
                        MenuItem {
                            text: "Any"
                            objectName: "matchAnyOption"
                            contentItem: Text {
                                text: "Any"
                                color: root.advancedMatchAny ? "#E5A00D" : "white"
                                font.bold: root.advancedMatchAny
                                font.pixelSize: 16
                            }
                            background: Rectangle { color: parent.highlighted ? "#444" : "transparent"; radius: 4 }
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
                            var p = parent
                            advancedFiltersModel.remove(index)
                            p.requestApply()
                        }
                    }
                }
                Rectangle {
                    id: saveAsBtn
                    objectName: "saveAsBtn"
                    visible: advancedFilterRow.hasValidAdvancedFilter && (root.appCtrl.currentServerToken === "" || root.appCtrl.currentServerToken === root.appSet.token)
                    height: 40
                    width: saveAsRow.implicitWidth + 40
                    radius: 8
                    color: saveAsMouse.containsMouse ? Qt.lighter("#E5A00D", 1.1) : "#E5A00D"
                    
                    RowLayout {
                        id: saveAsRow
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            text: root.editingCollectionId !== "" ? "Update Collection" : "Save As"
                            color: "white"
                            font.pixelSize: 16
                            font.bold: true
                            verticalAlignment: Text.AlignVCenter
                        }
                        Text {
                            text: "▾"
                            color: "white"
                            font.pixelSize: 16
                            verticalAlignment: Text.AlignVCenter
                            visible: root.editingCollectionId === ""
                        }
                        Text {
                            text: "▾"
                            color: "white"
                            font.pixelSize: 16
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    
                    MouseArea {
                        id: saveAsMouse
                        objectName: "saveAsMouse"
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.editingCollectionId !== "") {
                                // Update collection directly
                                var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : root.appCtrl.connectionManager.activeUrl;
                                var q = buildQueryString();
                                root.appCtrl.libraryAllModel.updateSmartCollection(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : appSet.token, root.editingCollectionId, root.appCtrl.currentLibraryId, q);
                                // Exit editing mode
                                root.editingCollectionId = "";
                                root.editingCollectionTitle = "";
                            } else {
                                saveAsPopup.open()
                            }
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
                            color: "#222"
                            border.color: "#555"
                            radius: 8
                        }
                        
                        Column {
                            anchors.fill: parent
                            
                        ItemDelegate {
                            objectName: "saveAsOpt_addToCollection"
                            width: parent.width
                            height: 40
                            text: "Add to Collection"
                            contentItem: Text {
                                text: parent.text
                                color: "white"
                                verticalAlignment: Text.AlignVCenter
                                leftPadding: 10
                            }
                            background: Rectangle {
                                color: parent.hovered ? "#444" : "transparent"
                                radius: 8
                            }
                            onClicked: {
                                saveAsPopup.close()
                                addToCollectionDialog.open()
                            }
                        }
                        
                        ItemDelegate {
                            objectName: "saveAsOpt_saveSmartCollection"
                            width: parent.width
                            height: 40
                            text: "Save as Smart Collection"
                            contentItem: Text {
                                text: parent.text
                                color: "white"
                                verticalAlignment: Text.AlignVCenter
                                leftPadding: 10
                            }
                            background: Rectangle {
                                color: parent.hovered ? "#444" : "transparent"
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
                Rectangle {
                    id: cancelEditBtn
                    objectName: "cancelEditBtn"
                    visible: root.editingCollectionId !== ""
                    height: 40
                    width: cancelEditRow.implicitWidth + 40
                    radius: 8
                    color: cancelEditMouse.containsMouse ? "#555" : "#444"
                    
                    RowLayout {
                        id: cancelEditRow
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            text: "Cancel"
                            color: "white"
                            font.pixelSize: 16
                            font.bold: true
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    
                    MouseArea {
                        id: cancelEditMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cancelEditState();
                        }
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
        
        model: appCtrl ? appCtrl.libraryAllModel : null
        
        delegate: MoviePosterDelegate {
            width: 200
            height: 300
            onPosterClicked: {
                if (appCtrl.currentLibraryType === "movie") {
                    typeof mainWindow !== 'undefined' ? mainWindow.openDetails(model.ratingKey) : rootApp.openDetails(model.ratingKey)
                } else if (appCtrl.currentLibraryType === "show") {
                    typeof mainWindow !== 'undefined' ? mainWindow.openShow(model.ratingKey) : rootApp.openShow(model.ratingKey)
                }
            }
        }
        
        ScrollBar.vertical: ScrollBar {
            active: hovered || browserGrid.moving
            policy: ScrollBar.AsNeeded
            background: Rectangle { color: "transparent" }
            contentItem: Rectangle {
                implicitWidth: 6
                radius: 3
                color: parent.active ? "#80ffffff" : "#40ffffff"
            }
        }
    }

    
    function cancelEditState() {
        if (editingCollectionId === "") return;
        editingCollectionId = "";
        editingCollectionTitle = "";
        
        advancedFiltersModel.clear();
        unwatchedFilterActive = false;
        hdrFilterActive = false;
        doviFilterActive = false;
        atmosFilterActive = false;
        inProgressFilterActive = false;
        unmatchedFilterActive = false;
        duplicatesFilterActive = false;
        
        genreFilterValue = ""; genreFilterAdded = false;
        yearFilterValue = ""; yearFilterAdded = false;
        decadeFilterValue = ""; decadeFilterAdded = false;
        contentRatingFilterValue = ""; contentRatingFilterAdded = false;
        collectionFilterValue = ""; collectionFilterAdded = false;
        directorFilterValue = ""; directorFilterAdded = false;
        actorFilterValue = ""; actorFilterAdded = false;
        writerFilterValue = ""; writerFilterAdded = false;
        producerFilterValue = ""; producerFilterAdded = false;
        countryFilterValue = ""; countryFilterAdded = false;
        studioFilterValue = ""; studioFilterAdded = false;
        resolutionFilterValue = ""; resolutionFilterAdded = false;
        videoCodecFilterValue = ""; videoCodecFilterAdded = false;
        audioCodecFilterValue = ""; audioCodecFilterAdded = false;
        subtitleCodecFilterValue = ""; subtitleCodecFilterAdded = false;
        audioLayoutFilterValue = ""; audioLayoutFilterAdded = false;
        audioLanguageFilterValue = ""; audioLanguageFilterAdded = false;
        subtitleLanguageFilterValue = ""; subtitleLanguageFilterAdded = false;
        editionTitleFilterValue = ""; editionTitleFilterAdded = false;
        labelFilterValue = ""; labelFilterAdded = false;
        
        advancedMatchAny = false;
        applyFilters();
    }

    function loadSmartCollection(ratingKey, title, contentUri) {
        editingCollectionId = ratingKey;
        editingCollectionTitle = title;
        
        // Reset existing
        advancedFiltersModel.clear();
        unwatchedFilterActive = false;
        hdrFilterActive = false;
        doviFilterActive = false;
        atmosFilterActive = false;
        inProgressFilterActive = false;
        unmatchedFilterActive = false;
        duplicatesFilterActive = false;
        
        genreFilterValue = ""; genreFilterAdded = false;
        yearFilterValue = ""; yearFilterAdded = false;
        decadeFilterValue = ""; decadeFilterAdded = false;
        contentRatingFilterValue = ""; contentRatingFilterAdded = false;
        collectionFilterValue = ""; collectionFilterAdded = false;
        directorFilterValue = ""; directorFilterAdded = false;
        actorFilterValue = ""; actorFilterAdded = false;
        writerFilterValue = ""; writerFilterAdded = false;
        producerFilterValue = ""; producerFilterAdded = false;
        countryFilterValue = ""; countryFilterAdded = false;
        studioFilterValue = ""; studioFilterAdded = false;
        resolutionFilterValue = ""; resolutionFilterAdded = false;
        videoCodecFilterValue = ""; videoCodecFilterAdded = false;
        audioCodecFilterValue = ""; audioCodecFilterAdded = false;
        subtitleCodecFilterValue = ""; subtitleCodecFilterAdded = false;
        audioLayoutFilterValue = ""; audioLayoutFilterAdded = false;
        audioLanguageFilterValue = ""; audioLanguageFilterAdded = false;
        subtitleLanguageFilterValue = ""; subtitleLanguageFilterAdded = false;
        editionTitleFilterValue = ""; editionTitleFilterAdded = false;
        labelFilterValue = ""; labelFilterAdded = false;
        
        advancedMatchAny = false;
        
        var queryStr = "";
        var qMark = contentUri.indexOf("?");
        if (qMark !== -1) {
            queryStr = contentUri.substring(qMark + 1);
        }
        
        if (queryStr !== "") {
            var params = queryStr.split("&");
            for (var i = 0; i < params.length; i++) {
                var param = params[i];
                var match = param.match(/^([^=!<>&]+)([=!<>&]+)(.*)$/);
                if (match) {
                    var k = decodeURIComponent(match[1]);
                    var op = match[2];
                    var v = decodeURIComponent(match[3]);
                    console.warn("Parsed key: " + k + " op: " + op + " val: " + v);
                    
                    if (k === "or" && v === "1") advancedMatchAny = true;
                    else if (k === "unwatched") advancedFiltersModel.append({"fieldKey": "unwatched", "operatorModifier": op + v, "label": "Unwatched", "filterValue": ""});
                    else if (k === "hdr") advancedFiltersModel.append({"fieldKey": "hdr", "operatorModifier": op + v, "label": "HDR", "filterValue": ""});
                    else if (k === "dovi") advancedFiltersModel.append({"fieldKey": "dovi", "operatorModifier": op + v, "label": "DOVI", "filterValue": ""});
                    else if (k === "atmos") advancedFiltersModel.append({"fieldKey": "atmos", "operatorModifier": op + v, "label": "Atmos", "filterValue": ""});
                    else if (k === "inProgress") advancedFiltersModel.append({"fieldKey": "inProgress", "operatorModifier": op + v, "label": "In Progress", "filterValue": ""});
                    else if (k === "unmatched") advancedFiltersModel.append({"fieldKey": "unmatched", "operatorModifier": op + v, "label": "Unmatched", "filterValue": ""});
                    else if (k === "duplicate") advancedFiltersModel.append({"fieldKey": "duplicate", "operatorModifier": op + v, "label": "Duplicates", "filterValue": ""});
                    else if (k === "genre") advancedFiltersModel.append({"fieldKey": "genre", "operatorModifier": op, "label": "Genre", "filterValue": v}); 
                    else if (k === "year") advancedFiltersModel.append({"fieldKey": "year", "operatorModifier": op, "label": "Year", "filterValue": v}); 
                    else if (k === "decade") advancedFiltersModel.append({"fieldKey": "decade", "operatorModifier": op, "label": "Decade", "filterValue": v}); 
                    else if (k === "contentRating") advancedFiltersModel.append({"fieldKey": "contentRating", "operatorModifier": op, "label": "Content Rating", "filterValue": v}); 
                    else if (k === "collection") advancedFiltersModel.append({"fieldKey": "collection", "operatorModifier": op, "label": "Collection", "filterValue": v}); 
                    else if (k === "director") advancedFiltersModel.append({"fieldKey": "director", "operatorModifier": op, "label": "Director", "filterValue": v}); 
                    else if (k === "actor") advancedFiltersModel.append({"fieldKey": "actor", "operatorModifier": op, "label": "Actor", "filterValue": v}); 
                    else if (k === "writer") advancedFiltersModel.append({"fieldKey": "writer", "operatorModifier": op, "label": "Writer", "filterValue": v}); 
                    else if (k === "producer") advancedFiltersModel.append({"fieldKey": "producer", "operatorModifier": op, "label": "Producer", "filterValue": v}); 
                    else if (k === "country") advancedFiltersModel.append({"fieldKey": "country", "operatorModifier": op, "label": "Country", "filterValue": v}); 
                    else if (k === "studio") advancedFiltersModel.append({"fieldKey": "studio", "operatorModifier": op, "label": "Studio", "filterValue": v}); 
                    else if (k === "resolution") advancedFiltersModel.append({"fieldKey": "resolution", "operatorModifier": op, "label": "Resolution", "filterValue": v}); 
                    else if (k === "videoCodec") advancedFiltersModel.append({"fieldKey": "videoCodec", "operatorModifier": op, "label": "Video Codec", "filterValue": v}); 
                    else if (k === "audioCodec") advancedFiltersModel.append({"fieldKey": "audioCodec", "operatorModifier": op, "label": "Audio Codec", "filterValue": v}); 
                    else if (k === "subtitleCodec") advancedFiltersModel.append({"fieldKey": "subtitleCodec", "operatorModifier": op, "label": "Subtitle Codec", "filterValue": v}); 
                    else if (k === "audioLayout") advancedFiltersModel.append({"fieldKey": "audioLayout", "operatorModifier": op, "label": "Audio Layout", "filterValue": v}); 
                    else if (k === "audioLanguage") advancedFiltersModel.append({"fieldKey": "audioLanguage", "operatorModifier": op, "label": "Audio Language", "filterValue": v}); 
                    else if (k === "subtitleLanguage") advancedFiltersModel.append({"fieldKey": "subtitleLanguage", "operatorModifier": op, "label": "Subtitle Language", "filterValue": v}); 
                    else if (k === "editionTitle") advancedFiltersModel.append({"fieldKey": "editionTitle", "operatorModifier": op, "label": "Edition Title", "filterValue": v}); 
                    else if (k === "label") advancedFiltersModel.append({"fieldKey": "label", "operatorModifier": op, "label": "Label", "filterValue": v}); 
                }
            }
        }
        
        console.warn("advancedFiltersModel count is now: " + advancedFiltersModel.count);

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
            var decoded = rawVal;
            try {
                var prev = "";
                while (decoded !== prev) {
                    prev = decoded;
                    decoded = decodeURIComponent(decoded);
                }
            } catch(e) {}
            return key + "=" + encodeURIComponent(decoded);
        }
        
        if (root.genreFilterValue !== "") params.push(_safeEncode("genre", root.genreFilterValue))
        if (root.yearFilterValue !== "") params.push(_safeEncode("year", root.yearFilterValue))
        if (root.decadeFilterValue !== "") params.push(_safeEncode("decade", root.decadeFilterValue))
        if (root.contentRatingFilterValue !== "") params.push(_safeEncode("contentRating", root.contentRatingFilterValue))
        if (root.collectionFilterValue !== "") params.push(_safeEncode("collection", root.collectionFilterValue))
        if (root.directorFilterValue !== "") params.push(_safeEncode("director", root.directorFilterValue))
        if (root.actorFilterValue !== "") params.push(_safeEncode("actor", root.actorFilterValue))
        if (root.writerFilterValue !== "") params.push(_safeEncode("writer", root.writerFilterValue))
        if (root.producerFilterValue !== "") params.push(_safeEncode("producer", root.producerFilterValue))
        if (root.countryFilterValue !== "") params.push(_safeEncode("country", root.countryFilterValue))
        if (root.studioFilterValue !== "") params.push(_safeEncode("studio", root.studioFilterValue))
        if (root.resolutionFilterValue !== "") params.push(_safeEncode("resolution", root.resolutionFilterValue))
        if (root.videoCodecFilterValue !== "") params.push(_safeEncode("videoCodec", root.videoCodecFilterValue))
        if (root.audioCodecFilterValue !== "") params.push(_safeEncode("audioCodec", root.audioCodecFilterValue))
        if (root.subtitleCodecFilterValue !== "") params.push(_safeEncode("subtitleCodec", root.subtitleCodecFilterValue))
        if (root.audioLayoutFilterValue !== "") params.push(_safeEncode("audioLayout", root.audioLayoutFilterValue))
        if (root.audioLanguageFilterValue !== "") params.push(_safeEncode("audioLanguage", root.audioLanguageFilterValue))
        if (root.subtitleLanguageFilterValue !== "") params.push(_safeEncode("subtitleLanguage", root.subtitleLanguageFilterValue))
        if (root.editionTitleFilterValue !== "") params.push(_safeEncode("editionTitle", root.editionTitleFilterValue))
        if (root.labelFilterValue !== "") params.push(_safeEncode("label", root.labelFilterValue))

        for (var i = 0; i < advancedFilterRepeater.count; i++) {
            var chip = advancedFilterRepeater.itemAt(i)
            if (chip && (chip.currentVal !== "" || chip.isBoolean)) {
                var cv = chip.currentVal;
                try {
                    var prev = "";
                    while (cv !== prev) {
                        prev = cv;
                        cv = decodeURIComponent(cv);
                    }
                } catch(e) {}
                var valPart = chip.isBoolean ? "" : encodeURIComponent(cv)
                var p = encodeURIComponent(chip.currentField) + chip.currentOp + valPart
                params.push(p)
            }
        }
        return params;
    }

    function getFilteredIds() {
        var ids = [];
        for (var i = 0; i < root.appCtrl.libraryAllModel.rowCount(); i++) {
            ids.push(root.appCtrl.libraryAllModel.get(i).ratingKey);
        }
        return ids.join(",");
    }

    PlexModel {
        id: collectionsBaseModel
        connectionManager: root.appCtrl ? root.appCtrl.connectionManager : null
    }

    Popup {
        id: addToCollectionDialog
        anchors.centerIn: parent
        width: 400
        height: 500
        modal: true
        focus: true
        padding: 0
        background: Rectangle {
            color: "#111"
            border.color: "#444"
            radius: 8
        }
        
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 15
            
            Text {
                text: "Add to Collection"
                color: "white"
                font.pixelSize: 18
                font.bold: true
            }
            
            Rectangle {
                Layout.fillWidth: true
                height: 40
                color: "#222"
                radius: 4
                border.color: "#444"
                
                TextInput {
                    id: collectionSearchInput
                    objectName: "collectionSearchInput"
                    anchors.fill: parent
                    anchors.margins: 10
                    color: "white"
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: 14
                    clip: true
                    
                    Text {
                        text: "Search or create new..."
                        color: "#888"
                        font.pixelSize: 14
                        visible: parent.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            
            ListView {
                id: addToCollectionListView
                objectName: "addToCollectionListView"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: collectionsBaseModel
                
                delegate: ItemDelegate {
                    objectName: "colOption_" + model.ratingKey
                    property bool match: !model.smart && (collectionSearchInput.text === "" || (model.title !== undefined && model.title.toLowerCase().indexOf(collectionSearchInput.text.toLowerCase()) !== -1))
                    width: ListView.view.width
                    height: match ? 50 : 0
                    visible: match
                    text: model.title !== undefined ? model.title : ""
                    
                    contentItem: Text {
                        text: parent.text
                        color: "white"
                        font.pixelSize: 14
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 10
                    }
                    background: Rectangle {
                        color: parent.hovered ? "#333" : "transparent"
                        radius: 4
                    }
                    onClicked: {
                        var ids = getFilteredIds();
                        var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
                        root.appCtrl.libraryAllModel.addToCollection(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, model.ratingKey, ids)
                        addToCollectionDialog.close()
                        reloadTimer.start()
                    }
                }
            }
            
            Rectangle {
                id: createCollectionBtn
                objectName: "createCollectionBtn"
                Layout.fillWidth: true
                height: 40
                radius: 4
                color: createColMouse.containsMouse ? "#E5A00D" : "#444"
                visible: collectionSearchInput.text !== ""
                
                Text {
                    anchors.centerIn: parent
                    text: "Create Collection: " + collectionSearchInput.text
                    color: "white"
                    font.pixelSize: 14
                    font.bold: true
                }
                
                MouseArea {
                    id: createColMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var ids = getFilteredIds();
                        var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
                        root.appCtrl.libraryAllModel.putEndpoint(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/all?type=" + (root.appCtrl.currentLibraryType === "show" ? "2" : "1") + "&id=" + ids + "&collection[0].tag.tag=" + encodeURIComponent(collectionSearchInput.text))
                        addToCollectionDialog.close()
                        reloadTimer.start()
                    }
                }
            }
        }
        
        Timer {
            id: reloadTimer
            interval: 1500
            onTriggered: {
                var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
                root.appCtrl.libraryCollectionsModel.fetchEndpoint(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections")
            }
        }
        
        Connections {
            target: root.appCtrl ? root.appCtrl.libraryAllModel : null
            function onSmartCollectionCreated() {
                console.log("Smart collection created! Triggering immediate reload...")
                var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
                root.appCtrl.libraryCollectionsModel.fetchEndpoint(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections")
            }
            function onSmartCollectionUpdated() {
                console.log("Smart collection updated! Triggering immediate reload...")
                var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
                root.appCtrl.libraryCollectionsModel.fetchEndpoint(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections")
            }
        }
        
        onOpened: {
            collectionSearchInput.text = "";
            var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
            collectionsBaseModel.fetchEndpoint(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, "/library/sections/" + root.appCtrl.currentLibraryId + "/collections")
        }
    }

    Popup {
        id: saveSmartCollectionDialog
        objectName: "saveSmartCollectionDialog"
        anchors.centerIn: parent
        width: 400
        height: 200
        modal: true
        focus: true
        padding: 0
        background: Rectangle {
            color: "#111"
            border.color: "#444"
            radius: 8
        }
        
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 15
            
            Text {
                text: "Save as Smart Collection"
                color: "white"
                font.pixelSize: 18
                font.bold: true
            }
            
            Rectangle {
                Layout.fillWidth: true
                height: 40
                color: "#222"
                radius: 4
                border.color: "#444"
                
                TextInput {
                    id: smartCollectionNameInput
                    objectName: "smartCollectionNameInput"
                    anchors.fill: parent
                    anchors.margins: 10
                    color: "white"
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: 14
                    clip: true
                    
                    Text {
                        text: "Smart Collection Name..."
                        color: "#888"
                        font.pixelSize: 14
                        visible: parent.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            
            Rectangle {
                id: saveSmartBtn
                objectName: "saveSmartBtn"
                Layout.fillWidth: true
                height: 40
                radius: 4
                color: saveSmartMouse.containsMouse ? "#E5A00D" : "#444"
                visible: smartCollectionNameInput.text !== ""
                
                Text {
                    anchors.centerIn: parent
                    text: "Save"
                    color: "white"
                    font.pixelSize: 14
                    font.bold: true
                }
                
                MouseArea {
                    id: saveSmartMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var url = root.appCtrl.currentServerUrl !== "" ? root.appCtrl.currentServerUrl : (root.appCtrl.connectionManager.activeUrl !== "" ? root.appCtrl.connectionManager.activeUrl : root.appSet.serverUrl);
                        
                        var params = root.buildFilterParams();
                        params.push("sort=addedAt:desc"); // Match standard smart collection sorting
        if (root.advancedMatchAny) {
            params.push("or=1")
        }
        
        var typeStr = root.appCtrl.currentLibraryType === "show" ? "2" : "1"
;
                        var queryString = params.join("&");
                        
                        root.appCtrl.libraryAllModel.createSmartCollection(url, root.appCtrl.currentServerToken !== "" ? root.appCtrl.currentServerToken : root.appSet.token, smartCollectionNameInput.text, typeStr, root.appCtrl.currentLibraryId, queryString)
                        saveSmartCollectionDialog.close()
                    }
                }
            }
        }
        
        onOpened: {
            smartCollectionNameInput.text = "";
        }
    }

    function applyFilters() {
        if (!appCtrl || !appCtrl.libraryAllModel) return;

        var fullEndpoint = "/library/sections/" + appCtrl.currentLibraryId + "/all"
        var params = root.buildFilterParams()
        params.push("sort=addedAt:desc")
        
        console.warn("LibraryBrowserView applyFilters -> url: " + appCtrl.currentServerUrl + " token: " + (appCtrl.currentServerToken ? "provided" : "empty"));

        if (params.length > 0) {
            fullEndpoint += "?" + params.join("&")
        }

        var url = appCtrl.currentServerUrl !== "" ? appCtrl.currentServerUrl : (appCtrl.connectionManager.activeUrl !== "" ? appCtrl.connectionManager.activeUrl : appSet.serverUrl);
        
        if (appCtrl.libraryAllModel) {
            appCtrl.libraryAllModel.fetchEndpoint(url, appCtrl.currentServerToken !== "" ? appCtrl.currentServerToken : appSet.token, fullEndpoint)
        }
    }
}
