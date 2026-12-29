import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"

TestCase {
    id: testRoot
    name: "PlaybackAuthErrorTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    property var activeApp: null

    function createApp() {
        var app = createTemporaryObject(appComponent, testRoot.Window.contentItem);
        verify(app !== null, "Main app should be created");
        activeApp = app;
        app.appSettings.token = "";
        app.appSettings.enabledLibraries = "{}";
        app.appSettings.connectionVersion = 5;
        app.appSettings.serverList = JSON.stringify([{
            name: "omv",
            product: "Plex Media Server",
            enabled: true,
            accessToken: "fresh-token-999",
            connections: [{ address: "127.0.0.1", port: 32400, local: true, protocol: "https" }]
        }]);
        var settingsWin = findChild(app, "settingsWindow");
        verify(settingsWin !== null, "settingsWindow should exist");
        var cm = findChild(app, "connectionManager");
        if (cm) {
            cm.setIsTestMode(true);
            cm.setMockResponse("https://127.0.0.1:32400", true);
        }
        settingsWin.closeSettings();
        return app;
    }

    function cleanup() {
        if (activeApp && activeApp.appSettings) {
            activeApp.appSettings.token = "";
            activeApp.appSettings.serverList = "[]";
            activeApp.appSettings.enabledLibraries = "{}";
        }
        activeApp = null;
    }

    function test_mpv_disables_ytdl() {
        var app = createApp();
        var mpv = findChild(app, "mpvObject");
        verify(mpv !== null, "mpvObject should exist");
        compare(mpv.getProperty("ytdl"), false);
        compare(mpv.getProperty("terminal"), false);
    }

    function test_playback_error_stops_spinner_and_shows_overlay() {
        var app = createApp();
        var topToolbar = findChild(app, "topToolbar");
        var player = findChild(app, "playerView");
        var spinner = findChild(player, "loadingSpinner");
        var topControls = findChild(player, "topControls");
        var errorOverlay = findChild(player, "playerErrorOverlay");
        var errorMsg = findChild(player, "playerErrorMessage");
        var backBtn = findChild(player, "playerErrorPrimaryBackButton");
        var timelineTimer = findChild(player, "timelineTimer");
        var hideControlsTimer = findChild(player, "hideControlsTimer");
        var screensaver = findChild(player, "screensaverInhibitor");
        var blackout = findChild(player, "videoBlackout");
        var bottomControls = findChild(player, "bottomControls");

        verify(topToolbar !== null && player !== null && spinner !== null && topControls !== null);
        verify(errorOverlay !== null, "playerErrorOverlay should exist");
        verify(errorMsg !== null, "playerErrorMessage should exist");
        verify(backBtn !== null, "playerErrorPrimaryBackButton should exist");
        verify(timelineTimer !== null, "timelineTimer should exist");
        verify(hideControlsTimer !== null, "hideControlsTimer should exist");
        verify(screensaver !== null && blackout !== null && bottomControls !== null);

        var stoppedTimes = [];
        player.playbackStopped.connect(function(t) { stoppedTimes.push(t); });

        player.currentRatingKey = "49189";
        player.isFullScreenMode = true;
        player.visible = true;
        player.mpvObject.buffering = true;
        tryCompare(spinner, "visible", true, 3000);
        verify(spinner.running);

        player.mpvObject.endFile("error");
        tryCompare(player, "hasPlaybackError", true, 3000);
        compare(spinner.running, false);
        compare(spinner.visible, false);
        compare(timelineTimer.running, false);
        compare(hideControlsTimer.running, false);
        compare(screensaver.active, false);
        compare(blackout.visible, true);
        compare(bottomControls.visible, false);
        compare(errorOverlay.visible, true);
        compare(topControls.visible, true);
        verify(errorMsg.text.indexOf("Cannot play video") !== -1, "Unexpected error text: " + errorMsg.text);

        // Non-auth error: secondary Login button sits left of primary Back button
        var loginBtn = findChild(player, "playerErrorLoginButton");
        verify(loginBtn !== null && loginBtn.visible);
        compare(loginBtn.variant, "secondary");
        compare(backBtn.variant, "primary");
        waitForRendering(errorOverlay);
        verify(backBtn.x > loginBtn.x, "Primary Back button should sit right of secondary Login button");

        mouseClick(backBtn);
        tryCompare(player, "visible", false, 3000);
        compare(player.hasPlaybackError, false);
        compare(player.currentRatingKey, "");
        compare(stoppedTimes.length, 1);
        compare(stoppedTimes[0], -1);
        compare(topToolbar.visible, true);

        // Escape shortcut also dismisses the error overlay with -1 sentinel
        var toast = findChild(app, "actionErrorToast");
        verify(toast !== null);
        var escapeShortcut = findChild(player, "playerErrorEscapeShortcut");
        verify(escapeShortcut !== null, "playerErrorEscapeShortcut should exist");
        compare(escapeShortcut.enabled, false);
        player.currentRatingKey = "49190";
        player.visible = true;
        player.mpvObject.endFile("error");
        tryCompare(player, "hasPlaybackError", true, 3000);
        compare(escapeShortcut.sequence, "Escape");
        compare(escapeShortcut.enabled, true);
        escapeShortcut.activated();
        tryCompare(player, "visible", false, 3000);
        compare(escapeShortcut.enabled, false);
        compare(player.hasPlaybackError, false);
        compare(player.currentRatingKey, "");
        compare(stoppedTimes.length, 2);
        compare(stoppedTimes[1], -1);

        // Stale endFile("error") after exiting video player must not pop an audio error toast
        player.mpvObject.endFile("error");
        compare(player.hasPlaybackError, false);
        compare(toast.visible, false);
    }

    function test_auth_token_expired_shows_banner_toast_and_player_login_error() {
        var app = createApp();
        var settingsWindow = findChild(app, "settingsWindow");
        var plexAuth = findChild(settingsWindow, "plexAuth");
        var banner = findChild(app, "authErrorBanner");
        var toast = findChild(app, "actionErrorToast");
        var player = findChild(app, "playerView");
        var errorOverlay = findChild(player, "playerErrorOverlay");
        var errorMsg = findChild(player, "playerErrorMessage");
        var loginBtn = findChild(player, "playerErrorLoginButton");

        verify(settingsWindow !== null && plexAuth !== null);
        verify(banner !== null, "authErrorBanner should exist");
        verify(toast !== null, "actionErrorToast should exist");
        verify(loginBtn !== null, "playerErrorLoginButton should exist");

        compare(app.authTokenExpired, false);
        compare(banner.visible, false);

        var msg = "Cannot log in to Plex: your session token is expired or invalid. Please sign in again.";
        var failedCount = 0;
        settingsWindow.authLoginFailed.connect(function() { failedCount++; });
        plexAuth.authTokenExpired(msg);

        tryCompare(app, "authTokenExpired", true, 3000);
        compare(banner.visible, true);
        compare(settingsWindow.connectionState, -1);
        verify(settingsWindow.connectionError.indexOf("Cannot log in") !== -1);
        compare(toast.visible, true);
        compare(failedCount, 1);

        // Duplicate 401 while already expired must not re-fire toast
        plexAuth.authTokenExpired(msg);
        compare(failedCount, 1);

        player.visible = true;
        player.mpvObject.endFile("error");
        tryCompare(errorOverlay, "visible", true, 3000);
        verify(errorMsg.text.indexOf("Plex login failed") !== -1, "Expected login error text, got: " + errorMsg.text);

        // Secondary ("Back") on left, Primary ("Open Login Settings") on right
        var backBtn = findChild(player, "playerErrorBackButton");
        verify(backBtn !== null && backBtn.visible);
        compare(loginBtn.variant, "primary");
        waitForRendering(errorOverlay);
        verify(loginBtn.x > backBtn.x, "Primary Login button should sit right of secondary Back button");

        mouseClick(loginBtn);
        tryCompare(player, "visible", false, 3000);
        compare(settingsWindow.visible, true);
        compare(settingsWindow.connectionState, -1);
        verify(settingsWindow.connectionError.indexOf("Cannot log in") !== -1);

        plexAuth.tokenReceived("fresh-valid-token");
        tryCompare(app, "authTokenExpired", false, 3000);
        compare(banner.visible, false);
        compare(settingsWindow.connectionState, 0);
        compare(settingsWindow.connectionError, "");

        // Saving a changed token via Save & Apply also clears expired auth state
        plexAuth.authTokenExpired(msg);
        tryCompare(app, "authTokenExpired", true, 3000);
        settingsWindow.openTab(0);
        var tokenField = findChild(settingsWindow, "tokenField");
        var saveBtn = findChild(settingsWindow, "saveSettingsButton");
        verify(tokenField !== null && saveBtn !== null);
        tokenField.text = "manually-pasted-token";
        mouseClick(saveBtn);
        tryCompare(app, "authTokenExpired", false, 3000);
        compare(settingsWindow.connectionState, 0);
        compare(settingsWindow.connectionError, "");
        compare(app.appSettings.token, "manually-pasted-token");
    }

    function test_startup_logic_prefers_fresh_server_list_token_over_stale_library_token() {
        var app = createApp();
        var settingsWindow = findChild(app, "settingsWindow");
        var plexAuth = findChild(settingsWindow, "plexAuth");

        app.appSettings.token = "account-token-123";
        app.appSettings.enabledLibraries = JSON.stringify({
            "omv_1": {
                id: "1",
                type: "movie",
                title: "Movies",
                serverName: "omv",
                serverUrl: "https://127.0.0.1:32400",
                serverToken: "expired-token-000"
            }
        });
        app.controller.startupLogic();

        compare(app.controller.homeLibrariesList.length, 1);
        compare(app.controller.homeLibrariesList[0].serverToken, "fresh-token-999");
        compare(app.controller.activeServersList.length, 1);
        compare(app.controller.activeServersList[0].serverToken, "fresh-token-999");

        plexAuth.serversReceived([{
            name: "omv",
            product: "Plex Media Server",
            accessToken: "rotated-token-222",
            owned: true,
            sourceTitle: "",
            connections: []
        }]);

        var updatedLibs = JSON.parse(app.appSettings.enabledLibraries);
        compare(updatedLibs["omv_1"].serverToken, "rotated-token-222");

        // Unsaved preview refresh must not overwrite persisted serverList or enabledLibraries tokens
        settingsWindow.requestServers("unsaved-preview-token", true, false);
        plexAuth.serversReceived([{
            name: "omv",
            product: "Plex Media Server",
            accessToken: "unsaved-server-token-333",
            owned: true,
            sourceTitle: "",
            connections: []
        }]);

        var persistedLibs = JSON.parse(app.appSettings.enabledLibraries);
        compare(persistedLibs["omv_1"].serverToken, "rotated-token-222");
        var persistedServers = JSON.parse(app.appSettings.serverList);
        compare(persistedServers[0].accessToken, "rotated-token-222");
        compare(settingsWindow.localServersList[0].accessToken, "unsaved-server-token-333");

        // Unsaved preview 401 must not flip global authTokenExpired or emit authLoginFailed
        var banner = findChild(app, "authErrorBanner");
        var failedCount = 0;
        settingsWindow.authLoginFailed.connect(function() { failedCount++; });
        compare(app.authTokenExpired, false);
        settingsWindow.requestServers("bad-preview-token", true, false);
        plexAuth.authTokenExpired("Cannot log in to Plex: preview token invalid.");
        compare(app.authTokenExpired, false);
        compare(banner.visible, false);
        compare(failedCount, 0);
        compare(settingsWindow.connectionState, -1);

        // Unsaved preview success must not clear global authTokenExpired or its Tab 0 error state
        plexAuth.authTokenExpired("Cannot log in to Plex: saved token expired.");
        compare(app.authTokenExpired, true);
        compare(banner.visible, true);
        compare(settingsWindow.connectionState, -1);
        settingsWindow.requestServers("good-preview-token", true, false);
        plexAuth.serversReceived([{
            name: "omv",
            product: "Plex Media Server",
            accessToken: "preview-only-token",
            owned: true,
            sourceTitle: "",
            connections: []
        }]);
        compare(app.authTokenExpired, true);
        compare(banner.visible, true);
        compare(settingsWindow.connectionState, -1);

        // Unsaved preview while a post-save refresh is pending must preserve and re-arm the saved refresh
        app.appSettings.token = "saved-token-t2";
        settingsWindow.requestServers("saved-token-t2", false, true);
        compare(settingsWindow._refreshPendingStartup, true);
        settingsWindow.requestServers("preview-token-t3", true, false);
        compare(settingsWindow._refreshPendingStartup, true);
        compare(settingsWindow._fetchIsUnsavedPreview, true);
        plexAuth.serversReceived([{
            name: "omv",
            product: "Plex Media Server",
            accessToken: "preview-t3-token",
            owned: true,
            sourceTitle: "",
            connections: []
        }]);
        compare(settingsWindow._fetchIsUnsavedPreview, false);
        compare(settingsWindow._refreshPendingStartup, true);

        // Unrelated PIN/login authError must NOT clobber preview or pending-startup flags
        settingsWindow.requestServers("preview-token-t4", true, false);
        compare(settingsWindow._fetchIsUnsavedPreview, true);
        compare(settingsWindow._refreshPendingStartup, true);
        plexAuth.authError("Plex login timed out. Please try again.");
        compare(settingsWindow._fetchIsUnsavedPreview, true);
        compare(settingsWindow._refreshPendingStartup, true);

        // Non-401 server-fetch error on a pending post-save refresh must emit authLoginFailed instead of failing silently
        var errors = [];
        settingsWindow.authLoginFailed.connect(function(msg) { errors.push(msg); });
        settingsWindow.requestServers("saved-token-offline", false, true);
        plexAuth.serversFetchError("Failed to fetch servers: Connection refused");
        compare(errors.length, 1);
        verify(errors[0].indexOf("Connection refused") !== -1);
    }
}
