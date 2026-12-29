import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"
import "../src/PlexUrlHelper.js" as PlexUrlHelper

TestCase {
    id: testRoot
    name: "MusicTokenRefreshTest"
    when: windowShown
    width: 1280
    height: 720

    property var activeApp: null

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    function sampleServerList(omvToken, sharedToken) {
        return JSON.stringify([
            {
                name: "omv",
                product: "Plex Media Server",
                enabled: true,
                accessToken: omvToken,
                connections: [{
                    uri: "https://192-0-2-10.abcdef.plex.direct:32400",
                    address: "192.0.2.10",
                    port: 32400,
                    local: true,
                    protocol: "https"
                }]
            },
            {
                name: "shared",
                product: "Plex Media Server",
                enabled: true,
                accessToken: sharedToken,
                connections: [{
                    uri: "https://203-0-113-10.shared.plex.direct:32400",
                    address: "203.0.113.10",
                    port: 32400,
                    local: false,
                    protocol: "https"
                }]
            }
        ]);
    }

    function createApp() {
        var app = createTemporaryObject(appComponent, testRoot.Window.contentItem);
        verify(app !== null, "Main app should be created");
        activeApp = app;
        app.appSettings.token = "account-token";
        app.appSettings.serverUrl = "";
        app.appSettings.enabledLibraries = "{}";
        app.appSettings.defaultPlaylist = "[]";
        app.appSettings.serverList = sampleServerList("fresh-new-token", "shared-token-123");
        return app;
    }

    function cleanup() {
        if (activeApp) {
            var player = findChild(activeApp, "playerView");
            if (player && player.mpvObject) {
                player.mpvObject.command(["stop"]);
            }
            if (activeApp.appSettings) {
                activeApp.appSettings.token = "";
                activeApp.appSettings.serverUrl = "";
                activeApp.appSettings.serverList = "[]";
                activeApp.appSettings.enabledLibraries = "{}";
                activeApp.appSettings.defaultPlaylist = "[]";
            }
        }
        activeApp = null;
    }

    function test_refresh_media_url_token_multi_server_and_non_http() {
        var serverList = sampleServerList("fresh-omv-token", "shared-secret-token");

        // Matches omv LAN IP even though conn.uri is plex.direct; preserves extra query params
        var omvUrl = "https://192.0.2.10:32400/library/parts/101567/file.opus?autoAdjustQuality=0&X-Plex-Token=expired-old-token&foo=bar";
        compare(
            PlexUrlHelper.refreshMediaUrlToken(omvUrl, serverList, "", "", null),
            "https://192.0.2.10:32400/library/parts/101567/file.opus?autoAdjustQuality=0&X-Plex-Token=fresh-omv-token&foo=bar"
        );

        // Matches shared server using shared's own token (never overwritten with omv's token)
        var sharedUrl = "https://203.0.113.10:32400/library/parts/200/track.flac?X-Plex-Token=old-shared";
        compare(
            PlexUrlHelper.refreshMediaUrlToken(sharedUrl, serverList, "https://192.0.2.10:32400", "fresh-omv-token", null),
            "https://203.0.113.10:32400/library/parts/200/track.flac?X-Plex-Token=shared-secret-token"
        );

        // Leaves local files and unknown hosts untouched
        compare(
            PlexUrlHelper.refreshMediaUrlToken("file:///tmp/song.mp3?X-Plex-Token=keep", serverList, "https://192.0.2.10:32400", "fresh-omv-token", null),
            "file:///tmp/song.mp3?X-Plex-Token=keep"
        );
        compare(
            PlexUrlHelper.refreshMediaUrlToken("https://other.example:32400/file.opus?X-Plex-Token=keep", serverList, "https://192.0.2.10:32400", "fresh-omv-token", null),
            "https://other.example:32400/file.opus?X-Plex-Token=keep"
        );
    }

    function test_playlist_queue_refreshes_stale_tokens_on_load_and_play() {
        var app = createApp();
        var pq = findChild(app, "playlistQueueView");
        var player = findChild(app, "playerView");
        verify(pq !== null && player !== null);

        app.appSettings.defaultPlaylist = JSON.stringify([{
            title: "Track One",
            album: "Album",
            artist: "Artist",
            mediaUrl: "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=expired-old-token",
            duration: 180000,
            ratingKey: ""
        }]);

        pq.loadPlaylist();
        compare(pq.playlistModel.count, 1);
        compare(
            pq.playlistModel.get(0).mediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=fresh-new-token"
        );
        var persisted = JSON.parse(app.appSettings.defaultPlaylist);
        compare(
            persisted[0].mediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=fresh-new-token"
        );

        pq.playTrackAtIndex(0);
        compare(
            player.currentMediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=fresh-new-token"
        );
        compare(
            pq.currentlyPlayingMediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=fresh-new-token"
        );
        compare(player.currentSubId, "no");

        // Rotate token in-session while track is already loaded in playlistModel
        app.appSettings.serverList = sampleServerList("rotated-live-token", "shared-token-123");
        pq.playTrackAtIndex(0);
        compare(
            pq.playlistModel.get(0).mediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=rotated-live-token"
        );
        compare(
            player.currentMediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=rotated-live-token"
        );
    }

    function test_settings_servers_received_refreshes_default_playlist_tokens_and_preview_is_isolated() {
        var app = createApp();
        var settingsWindow = findChild(app, "settingsWindow");
        var plexAuth = findChild(settingsWindow, "plexAuth");
        verify(settingsWindow !== null && plexAuth !== null);

        app.appSettings.defaultPlaylist = JSON.stringify([{
            title: "Saved Track",
            album: "",
            artist: "",
            mediaUrl: "https://192.0.2.10:32400/library/parts/55/file.opus?X-Plex-Token=stale-tok",
            duration: 60000,
            ratingKey: "55"
        }]);

        plexAuth.serversReceived([{
            name: "omv",
            product: "Plex Media Server",
            accessToken: "server-refreshed-tok",
            owned: true,
            sourceTitle: "",
            connections: [{
                uri: "https://192-0-2-10.abcdef.plex.direct:32400",
                address: "192.0.2.10",
                port: 32400,
                local: true,
                protocol: "https"
            }]
        }]);

        var updated = JSON.parse(app.appSettings.defaultPlaylist);
        compare(
            updated[0].mediaUrl,
            "https://192.0.2.10:32400/library/parts/55/file.opus?X-Plex-Token=server-refreshed-tok"
        );

        // Unsaved preview must not overwrite defaultPlaylist
        settingsWindow.requestServers("preview-tok", true, false);
        plexAuth.serversReceived([{
            name: "omv",
            product: "Plex Media Server",
            accessToken: "unsaved-preview-tok",
            owned: true,
            sourceTitle: "",
            connections: [{
                uri: "https://192-0-2-10.abcdef.plex.direct:32400",
                address: "192.0.2.10",
                port: 32400,
                local: true,
                protocol: "https"
            }]
        }]);

        var stillPersisted = JSON.parse(app.appSettings.defaultPlaylist);
        compare(
            stillPersisted[0].mediaUrl,
            "https://192.0.2.10:32400/library/parts/55/file.opus?X-Plex-Token=server-refreshed-tok"
        );
    }

    function test_player_normalizes_none_sub_id_and_toasts_background_audio_error() {
        var app = createApp();
        var player = findChild(app, "playerView");
        var toast = findChild(app, "actionErrorToast");
        verify(player !== null && toast !== null);

        player.visible = false;
        player.playMedia("https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=stale", 0, "", 10000, "auto", "none", [{ id: 0, streamType: 2, codec: "opus", displayTitle: "Audio" }]);
        compare(player.currentSubId, "no");
        compare(
            player.currentMediaUrl,
            "https://192.0.2.10:32400/library/parts/101567/file.opus?X-Plex-Token=fresh-new-token"
        );

        compare(toast.visible, false);
        player.mpvObject.endFile("error");
        tryCompare(toast, "visible", true, 3000);
    }
}
