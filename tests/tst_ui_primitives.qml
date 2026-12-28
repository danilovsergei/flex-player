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
            PlexUrlHelper.sanitizePlexDirectUrl("http://example.com:32400", "1.2.3.4", 32400),
            "http://example.com:32400"
        );
        compare(PlexUrlHelper.sanitizePlexDirectUrl("", "1.2.3.4", 32400), "");
        compare(PlexUrlHelper.sanitizePlexDirectUrl(null, "1.2.3.4", 32400), "");
        compare(PlexUrlHelper.sanitizePlexDirectUrl(12345, "1.2.3.4", 32400), "");

        // isPrivateIpv4
        verify(PlexUrlHelper.isPrivateIpv4("10.0.0.1"));
        verify(PlexUrlHelper.isPrivateIpv4("192.168.1.2"));
        verify(PlexUrlHelper.isPrivateIpv4("172.16.0.1"));
        verify(PlexUrlHelper.isPrivateIpv4("172.31.255.254"));
        verify(!PlexUrlHelper.isPrivateIpv4("172.15.0.1"));
        verify(!PlexUrlHelper.isPrivateIpv4("172.32.0.1"));
        verify(!PlexUrlHelper.isPrivateIpv4("8.8.8.8"));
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
            Media: [{ Part: [{ file: "/export/Storage/Music/TRANCENOVA/2026 - Live Mix!/01 - Opening Set.flac" }] }]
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
                libraryAllModel: {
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

    function test_sse_refresh_coordinator_helpers() {
        var coordComponent = Qt.createComponent("../src/SseRefreshCoordinator.qml");
        verify(coordComponent.status === Component.Ready, "SseRefreshCoordinator should load");
        var coord = createTemporaryObject(coordComponent, testRoot.Window.contentItem, {
            hostWindow: {
                controller: {
                    connectionManager: { activeUrl: "https://192.0.2.5:32400/" }
                }
            }
        });
        verify(coord !== null);

        verify(coord.sseTabMatchesType(AppTabs.SeriesDetails, "show"));
        verify(!coord.sseTabMatchesType(AppTabs.SeriesDetails, "movie"));
        verify(coord.sseTabMatchesType(AppTabs.SeasonDetails, "season"));
        verify(coord.sseTabMatchesType(AppTabs.PlaylistDetails, "playlist"));
        verify(coord.sseTabMatchesType(AppTabs.MovieDetails, "movie"));
        verify(!coord.sseTabMatchesType(AppTabs.MovieDetails, "artist"));
        verify(!coord.sseTabMatchesType(AppTabs.MovieDetails, "album"));
        verify(!coord.sseTabMatchesType(AppTabs.Home, "movie"));

        verify(coord.isPrimaryServer(""));
        verify(coord.isPrimaryServer("https://192.0.2.5:32400"));
        verify(coord.isPrimaryServer("https://192.0.2.5:32400///"));
        verify(!coord.isPrimaryServer("https://other.invalid:32400"));

        // Null-view safety: calling with all view refs null (and invoking async callback) must not throw
        var tabTypes = {};
        tabTypes[AppTabs.MovieDetails] = "movie";
        tabTypes[AppTabs.SeriesDetails] = "show";
        tabTypes[AppTabs.SeasonDetails] = "season";
        tabTypes[AppTabs.PlaylistDetails] = "playlist";
        var tabs = [AppTabs.Library, AppTabs.MovieDetails, AppTabs.SeriesDetails, AppTabs.SeasonDetails, AppTabs.PlaylistDetails, AppTabs.Music];
        var nullCbCount = 0;
        for (var ti = 0; ti < tabs.length; ti++) {
            var curTab = tabs[ti];
            var curType = tabTypes[curTab] || "movie";
            var nullCoord = createTemporaryObject(coordComponent, testRoot.Window.contentItem, {
                hostWindow: {
                    currentTab: curTab,
                    currentCollectionId: "",
                    appSettings: mockAppSet,
                    resolveDetailsServerUrl: function() { return "https://192.0.2.5:32400"; },
                    resolveDetailsServerToken: function() { return "tok"; },
                    controller: {
                        currentLibraryId: "1",
                        currentLibraryType: "movie",
                        currentServerUrl: "https://192.0.2.5:32400",
                        currentServerToken: "tok",
                        connectionManager: {
                            activeUrl: "https://192.0.2.5:32400",
                            fetchJson: function(url, tok, cb) {
                                if (tabTypes[curTab]) {
                                    nullCbCount++;
                                    cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "100", type: curType }] } }));
                                }
                            }
                        },
                        libraryDeckModel: { fetchEndpoint: function() {} },
                        libraryRecentModel: { fetchEndpoint: function() {} },
                        libraryCollectionsModel: { fetchEndpoint: function() {} }
                    }
                }
            });
            nullCoord.handleRealtimeUpdate("timeline");
            nullCoord.startSseDetailsRefresh(curTab, "100");
        }
        compare(nullCbCount, 4, "Null-view safety test must execute startSseDetailsRefresh callback for all 4 details tabs");

        // Stale-gen invalidation: clearPendingSseDetailsRefresh must discard in-flight response
        var capturedCb = null;
        var fakeMovieView = Qt.createQmlObject('import QtQuick; QtObject { property bool isMutating: false; property string unmatchError: ""; property string rawJson: "initial" }', testRoot);
        try {
            var genCoord = createTemporaryObject(coordComponent, testRoot.Window.contentItem, {
                movieDetailsView: fakeMovieView,
                hostWindow: {
                    currentTab: AppTabs.MovieDetails,
                    playerView: { visible: false },
                    resolveDetailsServerUrl: function() { return "https://192.0.2.5:32400"; },
                    resolveDetailsServerToken: function() { return "tok"; },
                    controller: {
                        connectionManager: {
                            activeUrl: "https://192.0.2.5:32400",
                            fetchJson: function(url, tok, cb) { capturedCb = cb; }
                        }
                    }
                }
            });
            var moviePayload = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "100", type: "movie" }] } });
            genCoord.startSseDetailsRefresh(AppTabs.MovieDetails, "100");
            verify(capturedCb !== null, "fetchJson callback should be captured");
            genCoord.clearPendingSseDetailsRefresh();
            capturedCb(moviePayload);
            compare(fakeMovieView.rawJson, "initial", "Stale SSE response must be ignored after clearPendingSseDetailsRefresh");

            // Positive control: non-cancelled callback updates movieDetailsView.rawJson
            capturedCb = null;
            genCoord.startSseDetailsRefresh(AppTabs.MovieDetails, "100");
            verify(capturedCb !== null, "Second fetchJson callback should be captured");
            capturedCb(moviePayload);
            compare(fakeMovieView.rawJson, moviePayload, "Active SSE response must update movieDetailsView.rawJson when not cancelled");
        } finally {
            fakeMovieView.destroy();
        }
    }

    function test_playlist_queue_recursively_add_folder_dfs_order_and_cycle_guard() {
        var pqvComponent = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/PlaylistQueueView.qml");
        compare(pqvComponent.status, Component.Ready, "PlaylistQueueView.qml must load cleanly");

        var requestOrder = [];
        var folderResponses = {
            "root": {
                MediaContainer: {
                    Directory: [
                        { type: "folder", ratingKey: "subA" },
                        { type: "folder", ratingKey: "subB" }
                    ]
                }
            },
            "subA": {
                MediaContainer: {
                    Metadata: [
                        { type: "track", ratingKey: "t_a1", title: "A1", Media: [{ Part: [{ key: "/a1.flac" }] }] },
                        { type: "folder", ratingKey: "subA_child" },
                        { type: "folder", ratingKey: "root" }
                    ]
                }
            },
            "subA_child": {
                MediaContainer: {
                    Metadata: [
                        { type: "track", ratingKey: "t_a2", title: "A2", Media: [{ Part: [{ key: "/a2.flac" }] }] }
                    ]
                }
            },
            "subB": {
                MediaContainer: {
                    Metadata: [
                        { type: "track", ratingKey: "t_b1", title: "B1", Media: [{ Part: [{ key: "/b1.flac" }] }] }
                    ]
                }
            }
        };

        var fakeSettings = { serverUrl: "https://192.0.2.5:32400", token: "tok", defaultPlaylist: "[]" };
        var fakeCtrl = {
            currentLibraryId: "2",
            currentServerUrl: "https://192.0.2.5:32400",
            currentServerToken: "tok",
            connectionManager: {
                activeUrl: "https://192.0.2.5:32400",
                requestJson: function(method, url, token, cb) {
                    var m = url.match(/parent=([^&]+)/);
                    var key = m ? decodeURIComponent(m[1]) : "";
                    requestOrder.push(key);
                    var payload = JSON.stringify(folderResponses[key] || { MediaContainer: { Metadata: [] } });
                    Qt.callLater(function() { cb(payload, 200, ""); });
                }
            }
        };

        var pqv = createTemporaryObject(pqvComponent, testRoot.Window.contentItem, {
            width: 600,
            height: 400,
            appCtrl: fakeCtrl,
            appSettings: fakeSettings
        });
        verify(pqv !== null, "PlaylistQueueView instance should be created");

        pqv.recursivelyAddFolder("root");
        tryVerify(function() { return pqv.playlistModel.count === 3; }, 3000, "All 3 non-cyclic tracks should be appended");

        // Give any accidental cycle re-entry a turn on the event loop
        wait(50);
        compare(requestOrder.length, 4, "Each folder must be requested exactly once (cycle back-edge skipped)");
        compare(requestOrder[0], "root");
        compare(requestOrder[1], "subA");
        compare(requestOrder[2], "subA_child");
        compare(requestOrder[3], "subB");

        var titles = [];
        for (var i = 0; i < pqv.playlistModel.count; i++) {
            titles.push(pqv.playlistModel.get(i).title);
        }
        compare(titles.join(","), "A1,A2,B1", "Tracks must arrive in strict depth-first order");
    }

    function test_music_browser_load_folder_discards_stale_and_collapsed_inserts() {
        var mbvComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/MusicBrowserView.qml");
        compare(mbvComp.status, Component.Ready, "MusicBrowserView.qml must load cleanly");

        var pendingCallbacks = [];
        var fakeConnMgr = {
            activeUrl: "https://192.0.2.5:32400",
            requestJson: function(method, url, token, cb) {
                pendingCallbacks.push({ url: url, cb: cb });
            }
        };
        var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentLibraryId: "2"; property string currentLibraryTitle: "Music"; property string currentLibraryType: "artist"; property string currentServerUrl: "https://192.0.2.5:32400"; property string currentServerToken: "tok"; property var connectionManager: null }', testRoot);
        fakeCtrl.connectionManager = fakeConnMgr;
        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://192.0.2.5:32400"; property string token: "tok"; property string defaultPlaylist: "[]"; property bool singleClickToPlaylist: false; property int musicRepeatMode: 0 }', testRoot);
        var fakeApp = Qt.createQmlObject('import QtQuick; QtObject { property var controller: null; property var appSettings: null; property int currentTab: 7 }', testRoot);
        fakeApp.controller = fakeCtrl;
        fakeApp.appSettings = fakeSettings;

        try {
            var mbv = createTemporaryObject(mbvComp, testRoot.Window.contentItem, {
                width: 800,
                height: 600,
                rootApp: fakeApp
            });
            verify(mbv !== null, "MusicBrowserView instance should be created");
            var treeView = findChild(mbv, "musicTreeView");
            verify(treeView !== null, "musicTreeView should exist");
            var treeModel = treeView.model;

            // (a) Library switch before async root load completes must discard stale response
            pendingCallbacks = [];
            mbv.loadFolder("2", "", 0, -1, "");
            compare(pendingCallbacks.length, 1);
            var staleRootCb = pendingCallbacks[0].cb;

            fakeCtrl.currentLibraryId = "3";
            compare(pendingCallbacks.length, 2, "onCurrentLibraryIdChanged should automatically trigger reload for library 3");
            var freshRootCb = pendingCallbacks[1].cb;

            staleRootCb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "stale_dir", title: "Stale Folder" }] } }), 200, "");
            compare(treeModel.count, 0, "Stale root response from previous library must be discarded");

            freshRootCb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "fresh_dir", title: "Fresh Folder" }] } }), 200, "");
            compare(treeModel.count, 1, "Fresh root response for current library must be inserted");
            compare(treeModel.get(0).nodeId, "fresh_dir");

            // (b) Collapsing parent folder before child response returns must discard child rows
            treeModel.setProperty(0, "expanded", true);
            pendingCallbacks = [];
            mbv.loadFolder("3", "fresh_dir", 1, 1, "fresh_dir");
            compare(pendingCallbacks.length, 1);
            var collapsedChildCb = pendingCallbacks[0].cb;

            treeModel.setProperty(0, "expanded", false);
            collapsedChildCb(JSON.stringify({ MediaContainer: { Metadata: [{ type: "track", ratingKey: "t1", title: "Should Not Insert" }] } }), 200, "");
            compare(treeModel.count, 1, "Child response for collapsed folder must be discarded");

            // (c) Same-library overlapping root loads must discard the older response via _treeLoadGen
            treeModel.clear();
            pendingCallbacks = [];
            mbv.loadFolder("3", "", 0, -1, "");
            mbv.loadFolder("3", "", 0, -1, "");
            compare(pendingCallbacks.length, 2);
            pendingCallbacks[0].cb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "old_dir", title: "Old Root" }] } }), 200, "");
            compare(treeModel.count, 0, "Superseded same-library root response must be discarded");
            pendingCallbacks[1].cb(JSON.stringify({ MediaContainer: { Directory: [{ type: "folder", ratingKey: "fresh_dir", title: "Fresh Folder" }] } }), 200, "");
            compare(treeModel.count, 1, "Latest same-library root response must be inserted");
            compare(treeModel.get(0).nodeId, "fresh_dir");

            // (d) Collapse + immediate re-expand (and concurrent child loads) must not insert duplicate children
            treeModel.setProperty(0, "expanded", true);
            pendingCallbacks = [];
            mbv.loadFolder("3", "fresh_dir", 1, 1, "fresh_dir");
            mbv.collapseNode(0);
            treeModel.setProperty(0, "expanded", true);
            mbv.loadFolder("3", "fresh_dir", 1, 1, "fresh_dir");
            compare(pendingCallbacks.length, 2);
            pendingCallbacks[0].cb(JSON.stringify({ MediaContainer: { Metadata: [{ type: "track", ratingKey: "t_stale", title: "Stale Child" }] } }), 200, "");
            compare(treeModel.count, 1, "Child response from before collapse/re-expand must be discarded");
            pendingCallbacks[1].cb(JSON.stringify({ MediaContainer: { Metadata: [{ type: "track", ratingKey: "t2", title: "Inserted Child" }] } }), 200, "");
            compare(treeModel.count, 2, "Latest child response for re-expanded folder must insert once");
            compare(treeModel.get(1).title, "Inserted Child");
        } finally {
            fakeApp.destroy();
            fakeSettings.destroy();
            fakeCtrl.destroy();
        }
    }

    function test_settings_libraries_tab_hides_rows_when_server_goes_offline() {
        var tabComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsLibrariesTab.qml");
        compare(tabComp.status, Component.Ready, "SettingsLibrariesTab.qml must load cleanly");

        var cm = Qt.createQmlObject('import flex.plex 1.0; PlexConnectionManager {}', testRoot, "libTabCm");
        cm.setIsTestMode(true);
        cm.setMockResponse("https://127.0.0.1:32400", true);
        var servers = [{
            name: "OfflineTestServer",
            enabled: true,
            accessToken: "mocktoken",
            connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, uri: "https://127.0.0.1:32400", local: true }]
        }];
        cm.syncServers(JSON.stringify(servers), "mocktoken");

        var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string token: "mocktoken"; property string enabledLibraries: "{}" }', testRoot, "libTabSettings");
        var tab = createTemporaryObject(tabComp, testRoot.Window.contentItem, {
            width: 800,
            height: 600,
            visible: true,
            connectionManager: cm,
            appSettings: fakeSettings,
            localServersList: servers
        });
        verify(tab !== null, "SettingsLibrariesTab should instantiate");
        try {
            var row = null;
            tryVerify(function() {
                row = findChild(tab, "libraryRow");
                return row !== null && row.visible === true;
            }, 5000, "Library rows should render visibly while server is online");

            var node = cm.getServer("OfflineTestServer");
            verify(node !== null);
            cm.setMockResponse("https://127.0.0.1:32400", false);
            node.forceProbe();
            tryCompare(node, "isOnline", false, 5000, "Server node should transition offline");
            tryCompare(row, "visible", false, 2000, "Instantiated library rows must hide when server goes offline");

            cm.setMockResponse("https://127.0.0.1:32400", true);
            node.forceProbe();
            tryCompare(node, "isOnline", true, 5000, "Server node should transition back online");
            tryCompare(row, "visible", true, 2000, "Library rows must reappear when server returns online");
        } finally {
            tab.connectionManager = null;
            tab.appSettings = null;
            fakeSettings.destroy();
            cm.destroy();
        }
    }

    function test_playlist_api_and_locate_track_stale_session_guards() {
        var ep = { url: "https://127.0.0.1:32400", token: "tok" };
        var stale = false;
        var pending = [];
        var requestCount = 0;
        var fakeConn = {
            requestJson: function(method, url, token, cb) {
                requestCount++;
                pending.push({ url: url, cb: cb });
            }
        };
        var model = Qt.createQmlObject('import QtQuick; ListModel {}', testRoot, "staleApiModel");
        var plModel = Qt.createQmlObject('import QtQuick; ListModel {}', testRoot, "stalePlModel");

        try {
            // (a) crawlFolderTracksDfs stops issuing further requests and appends nothing once stale
            PlaylistApiHelper.crawlFolderTracksDfs(fakeConn, ep, "lib1", "root", model, 0, function() { return stale; });
            compare(requestCount, 1, "Initial DFS request should start");
            var firstCb = pending.shift().cb;
            firstCb(JSON.stringify({
                MediaContainer: {
                    Metadata: [
                        { ratingKey: "sub1", title: "Sub1", type: "folder" },
                        { ratingKey: "t1", title: "Track1", type: "track", duration: 1000, Media: [{ Part: [{ key: "/t1" }] }] }
                    ]
                }
            }), 200, "");
            compare(model.count, 1, "Fresh DFS response should insert Track1");
            compare(requestCount, 2, "DFS should advance to child folder while fresh");
            stale = true;
            var secondCb = pending.shift().cb;
            secondCb(JSON.stringify({
                MediaContainer: {
                    Metadata: [
                        { ratingKey: "sub2", title: "Sub2", type: "folder" },
                        { ratingKey: "t2", title: "Track2", type: "track", duration: 1000, Media: [{ Part: [{ key: "/t2" }] }] }
                    ]
                }
            }), 200, "");
            compare(model.count, 1, "Stale DFS callback must not append Track2");
            compare(requestCount, 2, "Stale DFS must not issue follow-up requests");

            // (b) fetchLatestAudioPlaylist, fetchAudioPlaylists, fetchPlexPlaylistTracks drop stale callbacks
            var latestCalled = false;
            PlaylistApiHelper.fetchLatestAudioPlaylist(fakeConn, ep, function() { latestCalled = true; }, function() { return true; });
            pending.shift().cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "p1", title: "PL" }] } }), 200, "");
            compare(latestCalled, false, "Stale fetchLatestAudioPlaylist must not invoke callback");

            PlaylistApiHelper.fetchAudioPlaylists(fakeConn, ep, plModel, function() { return true; });
            pending.shift().cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "p1", title: "PL", playlistType: "audio" }] } }), 200, "");
            compare(plModel.count, 0, "Stale fetchAudioPlaylists must not populate plexPlaylistsModel");

            PlaylistApiHelper.fetchPlexPlaylistTracks(fakeConn, ep, "p1", model, 0, function() { return true; });
            pending.shift().cb(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "t3", title: "Track3", type: "track", duration: 1000, Media: [{ Part: [{ key: "/t3" }] }] }] } }), 200, "");
            compare(model.count, 1, "Stale fetchPlexPlaylistTracks must not append Track3");

            // (c) MusicBrowserView.locateTrackInTree drops in-flight callbacks after resetSession()
            var locatePending = [];
            var fakeSettings = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://127.0.0.1:32400"; property string token: "tok" }', testRoot, "locateSettings");
            var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentLibraryId: "3"; property string currentServerUrl: "https://127.0.0.1:32400"; property string currentServerToken: "tok"; property var connectionManager: null; property var detailsModel: null; property var homeLibrariesList: [] }', testRoot, "locateCtrl");
            fakeCtrl.connectionManager = {
                activeUrl: "https://127.0.0.1:32400",
                token: "tok",
                requestJson: function(method, url, token, cb) { locatePending.push({ url: url, cb: cb }); },
                getServer: function() { return null; }
            };
            var musicComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/MusicBrowserView.qml");
            compare(musicComp.status, Component.Ready, "MusicBrowserView.qml must load cleanly");
            var musicView = createTemporaryObject(musicComp, testRoot.Window.contentItem, {
                width: 1000,
                height: 600,
                visible: true,
                appCtrl: fakeCtrl,
                appSettings: fakeSettings
            });
            verify(musicView !== null, "MusicBrowserView should instantiate");
            try {
                musicView.locateTrackInTree("trk1");
                compare(locatePending.length, 1, "locateTrackInTree should issue metadata request");
                musicView.resetSession();
                locatePending.shift().cb(JSON.stringify({
                    MediaContainer: { Metadata: [{ ratingKey: "trk1", Media: [{ Part: [{ file: "/Music/Artist/Track.mp3" }] }] }] }
                }), 200, "");
                compare(locatePending.length, 0, "Stale locateTrackInTree callback must not issue folder request");
                compare(musicView._pathToExpand.length, 0, "Stale locateTrackInTree must leave _pathToExpand empty");

                // Overlapping locateTrackInTree calls drop the earlier call via _locateGen
                musicView.locateTrackInTree("trkA");
                musicView.locateTrackInTree("trkB");
                compare(locatePending.length, 2, "Two overlapping locateTrackInTree calls issue two metadata requests");
                locatePending.shift().cb(JSON.stringify({
                    MediaContainer: { Metadata: [{ ratingKey: "trkA", Media: [{ Part: [{ file: "/Music/Artist/A.mp3" }] }] }] }
                }), 200, "");
                compare(locatePending.length, 1, "Superseded locateTrackInTree callback must not issue folder request");
            } finally {
                musicView.appCtrl = null;
                musicView.appSettings = null;
                fakeCtrl.destroy();
                fakeSettings.destroy();
            }

            // (d) PlexDetailsHelper.fetchMetadataList drops callbacks on sessionGen change or isStale()
            var detailsCbs = [];
            var detailsResults = [];
            var detailsApp = {
                appSettings: { serverUrl: "https://127.0.0.1:32400", token: "tok" },
                currentServerUrl: "https://127.0.0.1:32400",
                currentServerToken: "tok",
                controller: {
                    sessionGen: 1,
                    currentServerUrl: "https://127.0.0.1:32400",
                    currentServerToken: "tok",
                    connectionManager: {
                        activeUrl: "https://127.0.0.1:32400",
                        token: "tok",
                        fetchJson: function(url, token, cb) { detailsCbs.push(cb); }
                    }
                }
            };
            PlexDetailsHelper.fetchMetadataList(detailsApp, "/library/metadata/1/children", "testFresh", function(items) { detailsResults.push(items.length); });
            detailsCbs.shift()(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "e1" }] } }));
            compare(detailsResults.length, 1, "Fresh fetchMetadataList callback should fire");

            PlexDetailsHelper.fetchMetadataList(detailsApp, "/library/metadata/1/children", "testStaleSess", function(items) { detailsResults.push(items.length); });
            detailsApp.controller.sessionGen = 2;
            detailsCbs.shift()(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "e2" }] } }));
            compare(detailsResults.length, 1, "fetchMetadataList callback must drop after sessionGen change");

            PlexDetailsHelper.fetchMetadataList(detailsApp, "/library/metadata/1/children", "testStaleFn", function(items) { detailsResults.push(items.length); }, function() { return true; });
            detailsCbs.shift()(JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "e3" }] } }));
            compare(detailsResults.length, 1, "fetchMetadataList callback must drop when isStale() returns true");
        } finally {
            model.destroy();
            plModel.destroy();
        }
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
}
