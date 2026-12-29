import QtQuick
import QtCore
import QtTest
import "../src"

TestCase {
    name: "PlaylistTrackTitlesTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    property var app

    function init() {
        app = createTemporaryObject(appComponent, null)
        verify(app !== null, "Main app should instantiate")
        app.appSettings.serverList = JSON.stringify([
            { name: "omv", enabled: true, connections: [{ address: "127.0.0.1", port: 32400, local: true }] }
        ])
        app.appSettings.enabledLibraries = JSON.stringify({
            "omv_3": { id: "3", title: "Test Music", type: "artist", serverName: "omv", serverUrl: "https://127.0.0.1:32400" }
        })
        app.controller.connectionManager.setMockResponse("https://127.0.0.1:32400", true)
        app.controller.currentServerUrl = "https://127.0.0.1:32400"
        app.controller.currentServerToken = "mocktoken"
        app.serverUrl = "https://127.0.0.1:32400"
        app.token = "mocktoken"
    }

    function cleanup() {
        if (app && app.appSettings) {
            app.appSettings.enabledLibraries = "{}"
            app.appSettings.serverList = "[]"
        }
        app = null
    }

    function findTextInItem(item, needle) {
        if (!item) return false
        if (item.text !== undefined && String(item.text).indexOf(needle) !== -1) return true
        var children = item.children || []
        for (var i = 0; i < children.length; i++) {
            if (findTextInItem(children[i], needle)) return true
        }
        return false
    }

    function test_parse_track_metadata_filename_and_edge_cases() {
        var musicView = findChild(app, "musicBrowserView")
        var queue = findChild(musicView, "playlistQueueView")
        verify(queue !== null, "playlistQueueView should exist")

        var r1 = queue.parseTrackMetadata({
            title: "",
            Media: [{ Part: [{ file: "/media/Music/Electro/TranceNova mixes/TranceNova Mix 01.mp3" }] }]
        })
        compare(r1.title, "TranceNova Mix 01")
        compare(r1.album, "TranceNova mixes")
        compare(r1.artist, "Electro")

        var r2 = queue.parseTrackMetadata({
            title: "   ",
            Media: [{ Part: [{ file: "/media/Music/Electro/TranceNova mixes/TranceNova.Vol.2.flac" }] }]
        })
        compare(r2.title, "TranceNova.Vol.2")

        var r3 = queue.parseTrackMetadata({
            title: "",
            Media: [{ Part: [{ file: "/music/Live Set" }] }]
        })
        compare(r3.title, "Live Set")

        var r4 = queue.parseTrackMetadata({
            title: "",
            Media: [{ Part: [{ file: "/music/.hidden" }] }]
        })
        compare(r4.title, ".hidden")

        var r5 = queue.parseTrackMetadata({
            title: "",
            Media: [{ Part: [{ file: "C:\\Music\\ELECTRO\\2024 - TranceNova mixes!\\Mix 05.mp3" }] }]
        })
        compare(r5.title, "Mix 05")
        compare(r5.album, "TranceNova mixes")
        compare(r5.artist, "Electro")

        var r6 = queue.parseTrackMetadata({
            title: "Custom",
            grandparentTitle: "  ",
            originalTitle: "DJ Nova",
            Media: [{ Part: [{ file: "/a/b/c.mp3" }] }]
        })
        compare(r6.title, "Custom")
        compare(r6.artist, "DJ Nova")

        var r7 = queue.parseTrackMetadata({
            title: "Tagged Title",
            parentTitle: "Tagged Album",
            grandparentTitle: "Tagged Artist",
            Media: [{ Part: [{ file: "/media/Music/Wrong/Folder/Wrong File.mp3" }] }]
        })
        compare(r7.title, "Tagged Title")
        compare(r7.album, "Tagged Album")
        compare(r7.artist, "Tagged Artist")

        var r8 = queue.parseTrackMetadata({
            title: "",
            Media: [{ Part: [{ file: "/media/Music/Wrong/Folder/Mix Cut.mp3" }] }]
        }, "Fallback Album", "Fallback Artist")
        compare(r8.title, "Mix Cut")
        compare(r8.album, "Fallback Album")
        compare(r8.artist, "Fallback Artist")

        var r9 = queue.parseTrackMetadata({
            title: "DB Title",
            parentTitle: "DB Album",
            grandparentTitle: "DB Artist",
            Media: [{ Part: [{ file: "/a/b/c.mp3" }] }]
        }, "Fallback Album", "Fallback Artist")
        compare(r9.title, "DB Title")
        compare(r9.album, "DB Album")
        compare(r9.artist, "DB Artist")
    }

    function test_add_plex_playlist_deduces_missing_titles_from_filename() {
        app.currentTab = 7
        var musicView = findChild(app, "musicBrowserView")
        verify(musicView !== null, "musicBrowserView should exist")
        var queue = findChild(musicView, "playlistQueueView")
        verify(queue !== null, "playlistQueueView should exist")

        queue._isLoadingPlaylist = true
        queue.playlistModel.clear()
        queue._isLoadingPlaylist = false

        queue.addPlexPlaylist("p_untagged", 0)
        tryVerify(function() { return queue.playlistModel.count === 3 }, 5000, "p_untagged should populate 3 tracks in queue")

        compare(queue.playlistModel.get(0).title, "TranceNova Mix 01")
        compare(queue.playlistModel.get(0).album, "TranceNova mixes")
        compare(queue.playlistModel.get(0).artist, "Electro")
        compare(queue.playlistModel.get(1).title, "TranceNova.Vol.2")
        compare(queue.playlistModel.get(2).title, "Tagged Playlist Track")
        compare(queue.playlistModel.get(2).album, "Tagged Album")
        compare(queue.playlistModel.get(2).artist, "Tagged Artist")

        var listView = findChild(queue, "musicPlaylistView")
        verify(listView !== null, "musicPlaylistView should exist")
        listView.forceLayout()
        waitForRendering(queue)
        var row0 = listView.itemAtIndex(0)
        verify(row0 !== null, "row 0 delegate should exist")
        verify(findTextInItem(row0, "TranceNova Mix 01"), "Rendered queue row should display deduced filename title")
    }

    function test_playlist_details_deduces_missing_titles_and_track_metadata() {
        var playlistView = findChild(app, "playlistDetailsView")
        verify(playlistView !== null, "playlistDetailsView should exist")

        app.openPlaylist("p_untagged", "https://127.0.0.1:32400", "mocktoken")
        var queue = findChild(playlistView, "playlistQueueView")
        verify(queue !== null, "playlistDetailsView playlistQueueView should exist")

        tryVerify(function() {
            return app.currentTab === 10 && queue.playlistModel.count === 3
        }, 5000, "Playlist details should load all 3 tracks for p_untagged")

        compare(queue.playlistModel.get(0).title, "TranceNova Mix 01")
        compare(queue.playlistModel.get(0).album, "TranceNova mixes")
        compare(queue.playlistModel.get(0).artist, "Electro")
        verify(String(queue.playlistModel.get(0).mediaUrl).indexOf("/library/parts/ut1/file.mp3") !== -1, "mediaUrl should use part key")
        verify(String(queue.playlistModel.get(0).mediaUrl).indexOf("undefined") === -1, "mediaUrl must not contain undefined")
        compare(queue.playlistModel.get(1).title, "TranceNova.Vol.2")
        compare(queue.playlistModel.get(1).album, "TranceNova mixes")
        compare(queue.playlistModel.get(1).artist, "Electro")
        compare(queue.playlistModel.get(2).title, "Tagged Playlist Track")
        compare(queue.playlistModel.get(2).album, "Tagged Album")
        compare(queue.playlistModel.get(2).artist, "Tagged Artist")

        var listView = findChild(queue, "musicPlaylistView")
        verify(listView !== null, "musicPlaylistView should exist")
        listView.forceLayout()
        waitForRendering(queue)
        var row0 = listView.itemAtIndex(0)
        verify(row0 !== null, "Playlist details row 0 delegate should exist")
        verify(findTextInItem(row0, "TranceNova Mix 01"), "Rendered playlist details row should display deduced filename title")
    }

    function test_album_details_deduces_missing_titles_from_filename() {
        var albumView = findChild(app, "albumDetailsView")
        verify(albumView !== null, "albumDetailsView should exist")

        app.openAlbum("al_untagged", "https://127.0.0.1:32400", "mocktoken")
        var queue = findChild(albumView, "playlistQueueView")
        verify(queue !== null, "albumDetailsView playlistQueueView should exist")

        tryVerify(function() {
            return app.currentTab === 9 && queue.playlistModel.count === 2
        }, 5000, "Album details should load 2 tracks for al_untagged")

        compare(queue.playlistModel.get(0).title, "TranceNova Album Cut")
        compare(queue.playlistModel.get(0).album, "TranceNova Anthology")
        compare(queue.playlistModel.get(0).artist, "DJ Electro")
        verify(String(queue.playlistModel.get(0).mediaUrl).indexOf("/library/parts/at1/file.mp3") !== -1, "album mediaUrl should use part key")
        compare(queue.playlistModel.get(1).title, "Named Album Track")
        compare(queue.playlistModel.get(1).album, "TranceNova Anthology")
        compare(queue.playlistModel.get(1).artist, "DJ Electro")
    }
}
