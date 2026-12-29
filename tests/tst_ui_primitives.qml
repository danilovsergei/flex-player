import QtQuick
import QtQuick.Controls
import QtTest
import flex.plex 1.0
import "../src"
import "../src/Theme.js" as Theme
import "../src/AppTabs.js" as AppTabs
import "../src/LibraryFilterHelper.js" as LibraryFilterHelper
import "../src/PlaylistQueueHelper.js" as PlaylistQueueHelper
import "../src/PlaylistApiHelper.js" as PlaylistApiHelper
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper
import "../src/PlexUrlHelper.js" as PlexUrlHelper

TestCase {
    id: testRoot
    name: "UiPrimitivesTest"
    when: windowShown
    width: 1280
    height: 720

    function findByObjectName(obj, name) {
        if (!obj) return null;
        if (obj.objectName === name) return obj;
        var i;
        if (obj.children) {
            for (i = 0; i < obj.children.length; i++) {
                var c = findByObjectName(obj.children[i], name);
                if (c) return c;
            }
        }
        if (obj.contentItem && obj.contentItem !== obj) {
            var ci = findByObjectName(obj.contentItem, name);
            if (ci) return ci;
        }
        if (obj.data) {
            for (i = 0; i < obj.data.length; i++) {
                var d = obj.data[i];
                if (d && d !== obj && d !== obj.contentItem) {
                    var found = findByObjectName(d, name);
                    if (found) return found;
                }
            }
        }
        return null;
    }

    ListModel {
        id: samplePlaylistsModel
        ListElement { ratingKey: "p1"; title: "Road Trip" }
        ListElement { ratingKey: "p2"; title: "Chill Mix" }
    }

    SavePlaylistDialog {
        id: saveDialog
        playlistsModel: samplePlaylistsModel
    }

    SignalSpy { id: createSpy; target: saveDialog; signalName: "createPlaylistRequested" }
    SignalSpy { id: replaceSpy; target: saveDialog; signalName: "replacePlaylistRequested" }
    SignalSpy { id: appendSpy; target: saveDialog; signalName: "appendPlaylistRequested" }

    TrackDetailsDialog {
        id: detailsDlg
    }

    QtObject {
        id: hotkeySettingsStub
        property string refreshHotkey: "F5"
        property string fullscreenHotkey: "F11"
        property string playPauseHotkey: "Space"
        property string volumeUpHotkey: "Up"
        property string volumeDownHotkey: "Down"
        property string musicUpHotkey: "K"
        property string musicDownHotkey: "J"
        property string musicSelectAllHotkey: "Ctrl+A"
        property string musicDeleteHotkey: "Delete"
        property string musicShiftDownHotkey: "Shift+Down"
        property string musicShiftUpHotkey: "Shift+Up"
        property string musicPlayPauseHotkey: "P"
    }

    Component {
        id: hotkeysTabComponent
        SettingsHotkeysTab {
            width: 900
            height: 600
            appSettings: hotkeySettingsStub
        }
    }

    QtObject {
        id: mockAppCtrl
        property string currentServerUrl: ""
        property string currentServerToken: ""
        property var connectionManager: QtObject { property string activeUrl: "" }
    }

    QtObject {
        id: mockAppSet
        property string serverUrl: "http://fallback:32400/"
        property string token: "tok-fallback"
    }

    AddToCollectionDialog {
        id: addColDlg
        appCtrl: mockAppCtrl
        appSet: mockAppSet
    }

    Menu {
        id: menuHost
        FlexMenuItem {
            id: defaultMenuItem
            objectName: "defaultMenuItem"
            text: "Details"
        }
        FlexMenuItem {
            id: dangerMenuItem
            objectName: "dangerMenuItem"
            text: "Delete"
            danger: true
        }
        FlexMenuItem {
            id: hiddenMenuItem
            objectName: "hiddenMenuItem"
            text: "Hidden"
            visible: false
        }
    }

    SignalSpy { id: defaultTriggerSpy; target: defaultMenuItem; signalName: "triggered" }
    SignalSpy { id: dangerTriggerSpy; target: dangerMenuItem; signalName: "triggered" }

    FlexMenu {
        id: testFlexMenu
    }

    PlexConnectionManager {
        id: overlayConnManager
    }

    Component {
        id: offlineOverlayComponent
        ServerOfflineOverlay {
            serverName: "Server A"
            connectionManager: null
        }
    }

    function test_plex_url_helper_sanitize_and_private_ipv4() {
        // sanitizePlexDirectUrl
        compare(
            PlexUrlHelper.sanitizePlexDirectUrl("https://192-168-1-20.abc123.plex.direct:32400", "10.0.0.5", 32401),
            "http://192.168.1.20:32401"
        );
        compare(
            PlexUrlHelper.sanitizePlexDirectUrl("https://10-0-0-8.xyz.plex.direct", "", ""),
            "http://10.0.0.8:32400"
        );
        compare(
            PlexUrlHelper.sanitizePlexDirectUrl("https://nodashes.plex.direct:32400", "192.168.1.50", 32400),
            "http://192.168.1.50:32400"
        );
        compare(
            PlexUrlHelper.sanitizePlexDirectUrl("https://nodashes.plex.direct:32400", "", 32400),
            ""
        );
        compare(
            PlexUrlHelper.sanitizePlexDirectUrl("http://example.com:32400", "203.0.113.4", 32400),
            "http://example.com:32400"
        );
        compare(PlexUrlHelper.sanitizePlexDirectUrl("", "203.0.113.4", 32400), "");
        compare(PlexUrlHelper.sanitizePlexDirectUrl(null, "203.0.113.4", 32400), "");
        compare(PlexUrlHelper.sanitizePlexDirectUrl(12345, "203.0.113.4", 32400), "");

        // isPrivateIpv4
        verify(PlexUrlHelper.isPrivateIpv4("10.0.0.1"));
        verify(PlexUrlHelper.isPrivateIpv4("192.168.1.2"));
        verify(PlexUrlHelper.isPrivateIpv4("172.16.0.1"));
        verify(PlexUrlHelper.isPrivateIpv4("172.31.255.254"));
        verify(!PlexUrlHelper.isPrivateIpv4("172.15.0.1"));
        verify(!PlexUrlHelper.isPrivateIpv4("172.32.0.1"));
        verify(!PlexUrlHelper.isPrivateIpv4("203.0.113.8"));
        verify(!PlexUrlHelper.isPrivateIpv4(""));

        // resolveServerEndpoint
        var epOverride = PlexUrlHelper.resolveServerEndpoint("http://other:32400///", "tok-other", "http://primary:32400/", "tok-prim");
        verify(epOverride !== null);
        compare(epOverride.url, "http://other:32400");
        compare(epOverride.token, "tok-other");

        var epPrimary = PlexUrlHelper.resolveServerEndpoint("", "", "http://primary:32400///", "tok-prim");
        verify(epPrimary !== null);
        compare(epPrimary.url, "http://primary:32400");
        compare(epPrimary.token, "tok-prim");

        // Cross-server token isolation: never leak primary token to another server
        var epCross = PlexUrlHelper.resolveServerEndpoint("http://other:32400", "", "http://primary:32400", "tok-prim");
        compare(epCross, null);

        // extractEndpointFromMediaUrl
        var epHttp = PlexUrlHelper.extractEndpointFromMediaUrl("http://192.0.2.5:32400/library/parts/1/file.mkv?X-Plex-Token=abc%2B123&other=1");
        verify(epHttp !== null);
        compare(epHttp.url, "http://192.0.2.5:32400");
        compare(epHttp.token, "abc+123");

        var epHttps = PlexUrlHelper.extractEndpointFromMediaUrl("https://plex.example:32400/music/track.mp3?foo=bar&x-plex-token=tok99");
        verify(epHttps !== null);
        compare(epHttps.url, "https://plex.example:32400");
        compare(epHttps.token, "tok99");

        compare(PlexUrlHelper.extractEndpointFromMediaUrl("/app/tests/dummy1.mkv"), null);
        compare(PlexUrlHelper.extractEndpointFromMediaUrl("https://plex.example:32400/no-token.mkv"), null);
        compare(PlexUrlHelper.extractEndpointFromMediaUrl(""), null);

        // Whitespace-only overrides should fall back to primary
        var epWhitespace = PlexUrlHelper.resolveServerEndpoint("   ", "   ", "http://primary:32400/", "tok-prim");
        verify(epWhitespace !== null);
        compare(epWhitespace.url, "http://primary:32400");
        compare(epWhitespace.token, "tok-prim");

        // AddToCollectionDialog falls back to appSet.serverUrl when currentServerUrl and activeUrl are empty
        var epCol = addColDlg.resolveEndpoint();
        verify(epCol !== null);
        compare(epCol.url, "http://fallback:32400");
        compare(epCol.token, "tok-fallback");
    }

    function test_save_playlist_dialog_signals_and_modes() {
        createSpy.clear();
        replaceSpy.clear();
        appendSpy.clear();

        // Create mode
        saveDialog.isSelectionMode = false;
        saveDialog.targetKeys = "101,102";
        saveDialog.open();
        tryCompare(saveDialog, "opened", true, 3000);

        var nameInput = findByObjectName(saveDialog, "playlistNameInput");
        var createBtn = findByObjectName(saveDialog, "createPlaylistBtn");
        var replaceBtn = findByObjectName(saveDialog, "replacePlaylistBtn");
        var appendBtn = findByObjectName(saveDialog, "appendPlaylistBtn");
        verify(nameInput !== null);
        verify(createBtn !== null);
        verify(replaceBtn !== null);
        verify(appendBtn !== null);

        nameInput.text = "New Mix";
        waitForRendering(testRoot);
        verify(createBtn.visible);
        verify(!replaceBtn.visible);
        verify(!appendBtn.visible);

        mouseClick(createBtn);
        compare(createSpy.count, 1);
        compare(createSpy.signalArguments[0][0], "New Mix");
        compare(createSpy.signalArguments[0][1], "101,102");
        tryCompare(saveDialog, "opened", false, 3000);

        // Replace mode (non-selection mode with existing playlist selected)
        saveDialog.isSelectionMode = false;
        saveDialog.targetKeys = "201";
        saveDialog.open();
        tryCompare(saveDialog, "opened", true, 3000);
        saveDialog.selectedPlaylistId = "p1";
        saveDialog.selectedPlaylistTitle = "Road Trip";
        nameInput.text = "Road Trip";
        waitForRendering(testRoot);
        verify(!createBtn.visible);
        verify(replaceBtn.visible);
        verify(appendBtn.visible);

        mouseClick(replaceBtn);
        compare(replaceSpy.count, 1);
        compare(replaceSpy.signalArguments[0][0], "p1");
        compare(replaceSpy.signalArguments[0][1], "201");
        tryCompare(saveDialog, "opened", false, 3000);

        // Selection mode (replace hidden, append visible)
        saveDialog.isSelectionMode = true;
        saveDialog.targetKeys = "301";
        saveDialog.open();
        tryCompare(saveDialog, "opened", true, 3000);
        saveDialog.selectedPlaylistId = "p2";
        saveDialog.selectedPlaylistTitle = "Chill Mix";
        nameInput.text = "Chill Mix";
        waitForRendering(testRoot);
        verify(!createBtn.visible);
        verify(!replaceBtn.visible);
        verify(appendBtn.visible);

        mouseClick(appendBtn);
        compare(appendSpy.count, 1);
        compare(appendSpy.signalArguments[0][0], "p2");
        compare(appendSpy.signalArguments[0][1], "301");
        tryCompare(saveDialog, "opened", false, 3000);
    }

    function test_track_details_dialog_fields_and_close() {
        detailsDlg.trackPath = "/music/album/track01.flac";
        detailsDlg.trackSize = "42.5 MB";
        detailsDlg.trackBitrate = "980 kbps";
        detailsDlg.open();
        tryCompare(detailsDlg, "opened", true, 3000);

        var pathEdit = findByObjectName(detailsDlg, "pathEdit");
        var sizeEdit = findByObjectName(detailsDlg, "sizeEdit");
        var bitrateEdit = findByObjectName(detailsDlg, "bitrateEdit");
        var closeBtn = findByObjectName(detailsDlg, "trackDetailsCloseButton");

        verify(pathEdit !== null);
        verify(sizeEdit !== null);
        verify(bitrateEdit !== null);
        verify(closeBtn !== null);

        compare(pathEdit.text, "/music/album/track01.flac");
        compare(sizeEdit.text, "42.5 MB");
        compare(bitrateEdit.text, "980 kbps");

        mouseClick(closeBtn);
        tryCompare(detailsDlg, "opened", false, 3000);
    }

    function test_settings_hotkeys_tab_object_names_and_bind_signal() {
        var host = testRoot.Window.contentItem;
        var hotkeysTab = createTemporaryObject(hotkeysTabComponent, host);
        verify(hotkeysTab !== null);
        var received = [];
        hotkeysTab.bindActionRequested.connect(function(actionId) {
            received.push(actionId);
        });
        waitForRendering(hotkeysTab);

        var expectedNames = [
            "refreshHotkeyText", "setRefreshHotkeyBtn",
            "fsHotkeyText", "setFsHotkeyBtn",
            "ppHotkeyText", "setPpHotkeyBtn",
            "volUpHotkeyText", "setVolUpHotkeyBtn",
            "volDownHotkeyText", "setVolDownHotkeyBtn"
        ];
        for (var i = 0; i < expectedNames.length; i++) {
            verify(findByObjectName(hotkeysTab, expectedNames[i]) !== null, "Missing objectName: " + expectedNames[i]);
        }

        compare(findByObjectName(hotkeysTab, "refreshHotkeyText").text, "F5");
        compare(findByObjectName(hotkeysTab, "fsHotkeyText").text, "F11");
        compare(findByObjectName(hotkeysTab, "ppHotkeyText").text, "Space");
        compare(findByObjectName(hotkeysTab, "volUpHotkeyText").text, "Up");
        compare(findByObjectName(hotkeysTab, "volDownHotkeyText").text, "Down");

        var refreshBtn = findByObjectName(hotkeysTab, "setRefreshHotkeyBtn");
        var fsBtn = findByObjectName(hotkeysTab, "setFsHotkeyBtn");
        mouseClick(refreshBtn);
        mouseClick(fsBtn);

        compare(received.length, 2);
        compare(received[0], "refresh");
        compare(received[1], "fullscreen");
    }

    function test_flex_menu_item_theme_and_trigger() {
        defaultTriggerSpy.clear();
        dangerTriggerSpy.clear();

        compare(defaultMenuItem.textColor, Qt.color(Theme.accent));
        compare(dangerMenuItem.textColor, Qt.color(Theme.danger));
        compare(hiddenMenuItem.height, 0);

        defaultMenuItem.isDimmed = true;
        compare(defaultMenuItem.contentItem.color, Qt.color("#777777"));
        defaultMenuItem.isDimmed = false;

        defaultMenuItem.triggered();
        dangerMenuItem.triggered();
        compare(defaultTriggerSpy.count, 1);
        compare(dangerTriggerSpy.count, 1);
    }

    function test_app_tabs_helpers() {
        verify(AppTabs.isRootTab(AppTabs.Home));
        verify(AppTabs.isRootTab(AppTabs.Library));
        verify(AppTabs.isRootTab(AppTabs.Music));
        verify(!AppTabs.isRootTab(AppTabs.Collection));
        verify(!AppTabs.isRootTab(AppTabs.MovieDetails));
        verify(!AppTabs.isRootTab(AppTabs.SeriesDetails));
        verify(!AppTabs.isRootTab(AppTabs.SeasonDetails));
        verify(!AppTabs.isRootTab(AppTabs.Search));
        verify(!AppTabs.isRootTab(AppTabs.ArtistDetails));
        verify(!AppTabs.isRootTab(AppTabs.AlbumDetails));
        verify(!AppTabs.isRootTab(AppTabs.PlaylistDetails));

        verify(!AppTabs.isLibrarySectionTab(AppTabs.Home));
        verify(AppTabs.isLibrarySectionTab(AppTabs.Library));
        verify(AppTabs.isLibrarySectionTab(AppTabs.Collection));
        verify(AppTabs.isLibrarySectionTab(AppTabs.MovieDetails));
        verify(AppTabs.isLibrarySectionTab(AppTabs.SeriesDetails));
        verify(AppTabs.isLibrarySectionTab(AppTabs.SeasonDetails));
        verify(!AppTabs.isLibrarySectionTab(AppTabs.Search));
        verify(AppTabs.isLibrarySectionTab(AppTabs.Music));
        verify(!AppTabs.isLibrarySectionTab(AppTabs.ArtistDetails));
        verify(!AppTabs.isLibrarySectionTab(AppTabs.AlbumDetails));
        verify(!AppTabs.isLibrarySectionTab(AppTabs.PlaylistDetails));
    }

    function test_flex_menu_dynamic_bindings() {
        compare(testFlexMenu.padding, 1);
        compare(testFlexMenu.menuMinWidth, 200);
        compare(testFlexMenu.background.implicitWidth, 200);
        compare(testFlexMenu.background.border.color, Qt.color(Theme.borderStrong));
        compare(testFlexMenu.background.color, Qt.color(Theme.bgElevated));

        try {
            testFlexMenu.menuMinWidth = 320;
            compare(testFlexMenu.background.implicitWidth, 320);

            testFlexMenu.menuMinWidth = 0;
            compare(testFlexMenu.background.implicitWidth, 0);

            testFlexMenu.menuMinWidth = -10;
            compare(testFlexMenu.background.implicitWidth, 0);

            testFlexMenu.borderColor = "#ff00aa";
            compare(testFlexMenu.background.border.color, Qt.color("#ff00aa"));
        } finally {
            testFlexMenu.menuMinWidth = 200;
            testFlexMenu.borderColor = Theme.borderStrong;
        }
    }

    function test_server_offline_overlay_reactive_connection_manager() {
        var testOfflineOverlay = createTemporaryObject(offlineOverlayComponent, testRoot.Window.contentItem);
        verify(testOfflineOverlay !== null, "testOfflineOverlay should be created");
        var overlayRect = findByObjectName(testOfflineOverlay, "serverOfflineOverlayRect");
        verify(overlayRect !== null, "serverOfflineOverlayRect should exist");

        testOfflineOverlay.connectionManager = null;
        testOfflineOverlay.serverName = "Server A";
        compare(testOfflineOverlay.serverNode, null, "No connectionManager means serverNode must stay null");
        compare(overlayRect.visible, false, "Overlay must be hidden when connectionManager is null");

        overlayConnManager.setIsTestMode(true);
        overlayConnManager.setMockResponse("https://192.0.2.50:32400", false);
        overlayConnManager.syncServers(JSON.stringify([{
            name: "Server A",
            enabled: true,
            accessToken: "tok-a",
            connections: [{ address: "192.0.2.50", port: 32400, local: true }]
        }]), "global-tok");

        testOfflineOverlay.connectionManager = overlayConnManager;
        verify(testOfflineOverlay.serverNode !== null, "Assigning connectionManager must resolve serverNode reactively");
        compare(testOfflineOverlay.serverNode.isOnline, false, "Offline server node should report isOnline=false");
        compare(overlayRect.visible, true, "Overlay rectangle must be visible when bound to an offline server");

        overlayConnManager.setMockResponse("https://192.0.2.50:32400", true);
        overlayConnManager.syncServers(JSON.stringify([{
            name: "Server A",
            enabled: true,
            accessToken: "tok-a",
            connections: [{ address: "192.0.2.50", port: 32400, local: true }]
        }]), "global-tok");
        verify(testOfflineOverlay.serverNode !== null, "Online server node must remain resolved");
        compare(testOfflineOverlay.serverNode.isOnline, true, "Online server node should report isOnline=true");
        compare(overlayRect.visible, false, "Overlay rectangle must be hidden when server is online");

        testOfflineOverlay.serverName = "";
        compare(testOfflineOverlay.serverNode, null, "Clearing serverName must clear stale serverNode");
        compare(overlayRect.visible, false, "Overlay rectangle must be hidden when serverName is cleared");
    }

    function test_library_filter_helper_parse_and_safe_decode() {
        compare(LibraryFilterHelper.safeDecode("Sci%2520Fi"), "Sci Fi");
        compare(LibraryFilterHelper.safeDecode("%E0%A4%A"), "%E0%A4%A");

        var emptyParsed = LibraryFilterHelper.parseSmartCollectionUri("");
        compare(emptyParsed.matchAny, false);
        compare(emptyParsed.filters.length, 0);

        var querylessParsed = LibraryFilterHelper.parseSmartCollectionUri("library://abc/directory");
        compare(querylessParsed.matchAny, false);
        compare(querylessParsed.filters.length, 0);

        var parsed = LibraryFilterHelper.parseSmartCollectionUri("library://abc/directory?or=1&unwatched=1&hdr=1&genre=Sci%2520Fi&year>=2020&bad=%E0%A4%A");
        compare(parsed.matchAny, true);
        compare(parsed.filters.length, 4);
        compare(parsed.filters[0].fieldKey, "unwatched");
        compare(parsed.filters[0].operatorModifier, "=1");
        compare(parsed.filters[1].fieldKey, "hdr");
        compare(parsed.filters[2].fieldKey, "genre");
        compare(parsed.filters[2].filterValue, "Sci Fi");
        compare(parsed.filters[3].fieldKey, "year");
        compare(parsed.filters[3].operatorModifier, ">=");
        compare(parsed.filters[3].filterValue, "2020");
    }

    function test_playlist_queue_helper_parse_track_metadata() {
        var direct = PlaylistQueueHelper.parseTrackMetadata({
            title: "My Track",
            parentTitle: "My Album",
            grandparentTitle: "My Artist"
        });
        compare(direct.title, "My Track");
        compare(direct.album, "My Album");
        compare(direct.artist, "My Artist");

        var derived = PlaylistQueueHelper.parseTrackMetadata({
            title: "",
            Media: [{ Part: [{ file: "/media/Music/TRANCENOVA/2026 - Live Mix!/01 - Opening Set.flac" }] }]
        });
        compare(derived.title, "01 - Opening Set");
        compare(derived.album, "Live Mix");
        compare(derived.artist, "Trancenova");

        var fallback = PlaylistQueueHelper.parseTrackMetadata({ title: "Track 2" }, "Fallback Album", "Fallback Artist");
        compare(fallback.title, "Track 2");
        compare(fallback.album, "Fallback Album");
        compare(fallback.artist, "Fallback Artist");
    }

    function test_save_smart_collection_dialog_no_duplicate_or_param() {
        var capturedQuery = "";
        var dlgComponent = Qt.createComponent("../src/SaveSmartCollectionDialog.qml");
        verify(dlgComponent.status === Component.Ready, "SaveSmartCollectionDialog should load");
        var host = testRoot.Window.contentItem;
        var dlg = createTemporaryObject(dlgComponent, host, {
            appCtrl: {
                currentServerUrl: "https://192.0.2.20:32400",
                currentServerToken: "tok-s",
                currentLibraryType: "movie",
                currentLibraryId: "1",
                connectionManager: { activeUrl: "" },
                apiClient: {
                    createSmartCollection: function(url, token, title, typeStr, libId, qs) {
                        capturedQuery = qs;
                    }
                }
            },
            appSet: mockAppSet,
            buildFilterParamsFn: function() { return ["or=1", "type=1"]; }
        });
        verify(dlg !== null);
        dlg.open();
        tryCompare(dlg, "opened", true, 3000);
        var nameInput = findByObjectName(dlg, "smartCollectionNameInput");
        var saveBtn = findByObjectName(dlg, "saveSmartBtn");
        verify(nameInput !== null && saveBtn !== null);
        nameInput.text = "Any Match Smart";
        waitForRendering(testRoot);
        mouseClick(saveBtn);
        tryCompare(dlg, "opened", false, 3000);
        var parts = capturedQuery.split("&");
        var orCount = 0;
        for (var i = 0; i < parts.length; i++) {
            if (parts[i] === "or=1") orCount++;
        }
        compare(orCount, 1, "SaveSmartCollectionDialog must not duplicate or=1: " + capturedQuery);
    }

    function test_advanced_filter_chip_distinct_string_operators() {
        var chipComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/AdvancedFilterChip.qml");
        compare(chipComp.status, Component.Ready, "AdvancedFilterChip.qml must load cleanly");
        var chip = createTemporaryObject(chipComp, testRoot.Window.contentItem, {
            initialField: "title",
            initialOp: "=",
            initialVal: "Matrix",
            visible: true
        });
        verify(chip !== null, "AdvancedFilterChip should instantiate");

        // All stringOperators must have unique value strings
        var seen = {};
        for (var i = 0; i < chip.stringOperators.length; i++) {
            var val = chip.stringOperators[i].value;
            verify(!seen.hasOwnProperty(val), "Duplicate stringOperator value: " + val);
            seen[val] = true;
        }
        compare(chip.getOpText("!="), "does not contain", "'!=' must map to 'does not contain'");
        compare(chip.getOpText("!%3D="), "is not", "'!%3D=' must map to 'is not'");

        // Clicking 'is not' in the operator popup sets currentOp to '!%3D=' and keeps label 'is not'
        var opSelector = findByObjectName(chip, "advOpSelector");
        verify(opSelector !== null, "advOpSelector should exist");
        mouseClick(opSelector, opSelector.width / 2, opSelector.height / 2);
        var isNotOption = null;
        tryVerify(function() {
            isNotOption = findByObjectName(chip, "advOption_!%3D=");
            return isNotOption !== null && isNotOption.visible;
        }, 5000, "advOption_!%3D= option should be visible in operator popup");
        mouseClick(isNotOption, isNotOption.width / 2, isNotOption.height / 2);
        compare(chip.currentOp, "!%3D=", "Selecting 'is not' must set currentOp to '!%3D='");
        compare(chip.getOpText(chip.currentOp), "is not", "Selected 'is not' operator must not snap back to 'does not contain'");

        // Switching fields resets maxValuePopupWidth to 250
        chip.maxValuePopupWidth = 420;
        var fieldSelector = findByObjectName(chip, "advFieldSelector");
        verify(fieldSelector !== null, "advFieldSelector should exist");
        mouseClick(fieldSelector, fieldSelector.width / 2, fieldSelector.height / 2);
        var genreOpt = null;
        tryVerify(function() {
            genreOpt = findByObjectName(chip, "advOption_genre");
            return genreOpt !== null && genreOpt.visible;
        }, 5000, "advOption_genre should be visible in field popup");
        mouseClick(genreOpt, genreOpt.width / 2, genreOpt.height / 2);
        compare(chip.maxValuePopupWidth, 250, "Switching field must reset maxValuePopupWidth to 250");
    }

    Component {
        id: starRatingHostComponent
        Item {
            width: 300
            height: 40
            property real serverRating: 4.0
            property alias ratingControl: ratingCtrl
            StarRatingControl {
                id: ratingCtrl
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                ratingVal: parent.serverRating
            }
        }
    }

    function test_star_rating_control_preserves_binding_after_drag() {
        var host = createTemporaryObject(starRatingHostComponent, testRoot.Window.contentItem);
        verify(host !== null, "StarRatingControl host should instantiate");
        var ctrl = host.ratingControl;
        var spy = createTemporaryQmlObject('import QtTest; SignalSpy { signalName: "ratingCommitted" }', testRoot);
        spy.target = ctrl;
        compare(ctrl.displayedRating, 4.0, "Initial displayedRating should match bound ratingVal");

        var starMouse = null;
        function findStarArea(node) {
            if (!node) return;
            if (node.cursorShape === Qt.PointingHandCursor) {
                starMouse = node;
                return;
            }
            if (node.children) {
                for (var i = 0; i < node.children.length && !starMouse; i++) findStarArea(node.children[i]);
            }
        }
        tryVerify(function() {
            starMouse = null;
            findStarArea(ctrl);
            return starMouse !== null && starMouse.width > 0 && starMouse.height > 0;
        }, 3000, "StarRatingControl interactive MouseArea should be laid out");
        waitForRendering(host);
        mouseClick(starMouse, starMouse.width * 0.8, starMouse.height / 2);
        tryCompare(spy, "count", 1, 2000, "ratingCommitted must fire once on click/release");
        var committed = spy.signalArguments[0][0];
        verify(committed >= 7.0, "Expected high rating after clicking 80% across stars, got " + committed);
        compare(ctrl.displayedRating, committed, "Optimistic displayedRating matches committed rating");

        // Simulate navigating to another album/artist with a different server rating
        host.serverRating = 2.5;
        compare(ctrl.ratingVal, 2.5, "Declarative binding on ratingVal must survive drag");
        compare(ctrl.displayedRating, 2.5, "displayedRating must update when bound ratingVal changes");
    }

    function test_playlist_column_header_splitters_positioned_at_right_edge() {
        var containerStub = Qt.createQmlObject(
            'import QtQuick; QtObject { property real width: 800; property real colTitleWidth: 0.4; property real colAlbumWidth: 0.25; property real colArtistWidth: 0.25; property real colTimeWidth: 0.1; property bool userHasResizedColumns: false }',
            testRoot
        );
        var headerComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/PlaylistColumnHeader.qml");
        verify(headerComp.status === Component.Ready, "PlaylistColumnHeader should load");
        var header = headerComp.createObject(testRoot, { width: 800, height: 30, container: containerStub });
        verify(header !== null, "PlaylistColumnHeader should instantiate");
        try {
            waitForRendering(header);
            var splitters = [];
            function collectSplitters(node) {
                if (!node) return;
                if (node.cursorShape === Qt.SplitHCursor && node.parent) {
                    splitters.push(node.parent);
                }
                if (node.children) {
                    for (var i = 0; i < node.children.length; i++) collectSplitters(node.children[i]);
                }
            }
            collectSplitters(header);
            compare(splitters.length, 3, "PlaylistColumnHeader must have 3 ColumnSplitter handles");
            for (var s = 0; s < splitters.length; s++) {
                compare(splitters[s].width, 12, "Splitter " + s + " must have width 12");
                compare(splitters[s].height, 30, "Splitter " + s + " must span full header height");
                var center = splitters[s].x + splitters[s].width / 2;
                verify(Math.abs(center - splitters[s].parent.width) <= 1,
                       "Splitter " + s + " center (" + center + ") must align with cell right edge (" + splitters[s].parent.width + ")");
            }
        } finally {
            header.destroy();
            containerStub.destroy();
        }
    }
}
