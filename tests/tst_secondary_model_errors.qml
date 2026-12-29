import QtQuick
import QtCore
import QtTest
import flex.plex 1.0
import "../src"
import "../src/PlexUrlHelper.js" as PlexUrlHelper
import "../src/PlexDetailsHelper.js" as PlexDetailsHelper

TestCase {
    name: "SecondaryModelErrorsTest"
    when: windowShown
    width: 1280
    height: 720

    Component {
        id: appComponent
        Main {
            configFilePath: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/flex-player-test/config.ini"
        }
    }

    property var app: null

    function init() {
        app = createTemporaryObject(appComponent, this)
        verify(app !== null, "Main should instantiate")
    }

    function test_music_details_views_and_rate_item_surface_errors_and_guard_session_gen() {
        var capturedCallbacks = []
        var mutationErrors = []
        var fakeRoot = {
            serverUrl: "https://127.0.0.1:32400",
            appSettings: {
                serverUrl: "https://127.0.0.1:32400",
                token: "mocktoken",
                albumLayoutMode: 0
            },
            controller: {
                sessionGen: 1,
                apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                connectionManager: {
                    activeUrl: "https://127.0.0.1:32400",
                    token: "mocktoken",
                    requestJson: function(method, url, token, cb) {
                        capturedCallbacks.push({ method: method, url: url, token: token, cb: cb })
                    }
                },
                mutationError: function(msg) { mutationErrors.push(msg) }
            }
        }

        var playlistView = Qt.createQmlObject('import "../src"; PlaylistDetailsView { visible: false }', this)
        var albumView = Qt.createQmlObject('import "../src"; AlbumDetailsView { visible: false }', this)
        var artistView = Qt.createQmlObject('import "../src"; ArtistDetailsView { visible: false }', this)
        var mutErrSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "mutationError" }', this)
        mutErrSpy.target = app.controller
        try {
            playlistView.rootApp = fakeRoot
            albumView.rootApp = fakeRoot
            artistView.rootApp = fakeRoot

            var playlistJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "42", type: "playlist", title: "My Playlist" }] } })
            var albumJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "42", type: "album", title: "My Album", parentTitle: "My Artist" }] } })
            var artistJson = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "42", type: "artist", title: "My Artist" }] } })

            // 1. HTTP 500 surfaces mutationError and clears models in all 3 music details views
            capturedCallbacks = []
            mutationErrors = []
            playlistView.rawJson = playlistJson
            albumView.rawJson = albumJson
            artistView.rawJson = artistJson
            compare(capturedCallbacks.length, 4, "Playlist (1) + Album (1) + Artist (2) should issue 4 GET requests")
            for (var i = 0; i < capturedCallbacks.length; i++) {
                capturedCallbacks[i].cb("", 500, "HTTP 500")
            }
            verify(mutationErrors.indexOf("Failed to load playlist tracks: HTTP 500") !== -1, "PlaylistDetailsView must surface HTTP 500")
            verify(mutationErrors.indexOf("Failed to load album tracks: HTTP 500") !== -1, "AlbumDetailsView must surface HTTP 500")
            verify(mutationErrors.indexOf("Failed to load albums: HTTP 500") !== -1, "ArtistDetailsView must surface albums HTTP 500")
            verify(mutationErrors.indexOf("Failed to load similar artists: HTTP 500") !== -1, "ArtistDetailsView must surface similar artists HTTP 500")
            compare(playlistView.tracksData.length, 0)
            compare(albumView.tracksData.length, 0)
            compare(artistView.albumsData.length, 0)
            compare(artistView.similarArtistsData.length, 0)

            // 2. Cross-session race on identical numeric ratingKey "42" must drop stale 200 payload and stale 500 error
            capturedCallbacks = []
            mutationErrors = []
            playlistView.tracksData = null
            albumView.tracksData = null
            artistView.albumsData = null
            artistView.similarArtistsData = null
            playlistView.fetchTracks()
            albumView.fetchTracks()
            artistView.fetchAlbums()
            artistView.fetchSimilarArtists()
            compare(capturedCallbacks.length, 4)

            fakeRoot.controller.sessionGen++
            var stalePayload = JSON.stringify({ MediaContainer: { Metadata: [{ ratingKey: "stale1", title: "Stale Item", type: "track" }] } })
            capturedCallbacks[0].cb(stalePayload, 200, "")
            capturedCallbacks[1].cb("", 500, "HTTP 500")
            capturedCallbacks[2].cb(stalePayload, 200, "")
            capturedCallbacks[3].cb("", 500, "HTTP 500")
            compare(playlistView.tracksData, null, "Stale session playlist response must be discarded")
            compare(albumView.tracksData, null, "Stale session album error must be discarded")
            compare(artistView.albumsData, null, "Stale session artist albums response must be discarded")
            compare(artistView.similarArtistsData, null, "Stale session similar artists error must be discarded")
            compare(mutationErrors.length, 0, "Stale session failures must not emit mutationError")

            // 3. PlexDetailsHelper.rateItem emits mutationError on live HTTP 500 and drops stale session failures
            var staleRateCallbacks = []
            var staleRateErrors = []
            var staleRateRoot = {
                serverUrl: "https://127.0.0.1:32400",
                appSettings: app.appSettings,
                controller: {
                    sessionGen: 10,
                    apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                    connectionManager: {
                        activeUrl: "https://127.0.0.1:32400",
                        token: "mocktoken",
                        requestJson: function(method, url, token, cb) { staleRateCallbacks.push(cb) }
                    },
                    mutationError: function(msg) { staleRateErrors.push(msg) }
                }
            }
            PlexDetailsHelper.rateItem(staleRateRoot, "42", 8, "ArtistDetailsView")
            staleRateRoot.controller.sessionGen++
            staleRateCallbacks[0]("", 500, "HTTP 500")
            compare(staleRateErrors.length, 0, "Stale rateItem failure after sessionGen change must not emit mutationError")

            mutErrSpy.clear()
            var liveRateRoot = {
                serverUrl: "https://127.0.0.1:32400",
                appSettings: app.appSettings,
                controller: {
                    sessionGen: app.controller.sessionGen,
                    apiClient: { currentServerUrl: "https://127.0.0.1:32400", currentServerToken: "mocktoken" },
                    connectionManager: app.controller.connectionManager,
                    mutationError: function(msg) { app.controller.mutationError(msg) }
                }
            }
            PlexDetailsHelper.rateItem(liveRateRoot, "fail_500", 8, "AlbumDetailsView")
            tryVerify(function() {
                for (var j = 0; j < mutErrSpy.count; j++) {
                    var m = mutErrSpy.signalArguments[j][0]
                    if (m.indexOf("Failed to save rating") !== -1 && m.indexOf("500") !== -1) return true
                }
                return false
            }, 5000, "rateItem must surface HTTP 500 via mutationError")
        } finally {
            mutErrSpy.destroy()
            playlistView.destroy()
            albumView.destroy()
            artistView.destroy()
        }
    }

    function test_secondary_plex_models_surface_http_500_errors() {
        var reported = []
        var fakeSet = Qt.createQmlObject('import QtQuick; QtObject { property string serverUrl: "https://127.0.0.1:32400"; property string token: "fail_500_token"; property string enabledLibraries: "{}" }', this)
        var fakeCtrl = Qt.createQmlObject('import QtQuick; QtObject { property string currentServerUrl: "https://127.0.0.1:32400"; property string currentServerToken: "fail_500_token"; property string currentLibraryId: "1"; property string currentLibraryType: "movie"; property var connectionManager: null; property var libraryAllModel: null; property var libraryCollectionsModel: null; property var onFail: null; function handleModelRequestFailed(op, status, err) { if (onFail) onFail(op, status, err) } }', this)
        fakeCtrl.onFail = function(op, status, err) { reported.push({ op: op, status: status, err: err }) }

        var tabComp = Qt.createComponent("qrc:/qt/qml/flex_player_test_module/src/SettingsLibrariesTab.qml")
        compare(tabComp.status, Component.Ready, "SettingsLibrariesTab must load")
        var libTab = tabComp.createObject(Window.contentItem, {
            width: 800,
            height: 600,
            visible: true,
            appSettings: fakeSet,
            localServersList: [{
                name: "ErrSrv",
                enabled: true,
                owned: true,
                accessToken: "fail_500_token",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
            }]
        })
        var colDlg = Qt.createQmlObject('import "../src"; AddToCollectionDialog {}', Window.contentItem)
        var vfc = Qt.createQmlObject('import "../src"; ValueFilterChip { filterType: "genre"; isAdded: true }', Window.contentItem)
        var afc = Qt.createQmlObject('import "../src"; AdvancedFilterChip { currentField: "genre" }', Window.contentItem)
        try {
            // 1. SettingsLibrariesTab shows inline error on HTTP 500 and clears it when token succeeds
            var srvList = findChild(libTab, "serverLibrariesList")
            verify(srvList !== null)
            srvList.forceLayout()
            var errText = null
            var del = null
            tryVerify(function() {
                del = srvList.itemAtIndex(0)
                errText = del ? findChild(del, "serverLibrariesErrorText") : findChild(libTab, "serverLibrariesErrorText")
                return errText !== null && errText.visible && errText.text.indexOf("500") !== -1
            }, 5000, "SettingsLibrariesTab must display inline HTTP 500 error (del=" + del + " fetchError=" + (del ? del.fetchError : "n/a") + " errText=" + errText + " vis=" + (errText ? errText.visible : "n/a") + " text=" + (errText ? errText.text : "n/a") + ")")
            libTab.localServersList = [{
                name: "ErrSrv",
                enabled: true,
                owned: true,
                accessToken: "mocktoken",
                connections: [{ protocol: "https", address: "127.0.0.1", port: 32400, local: true }]
            }]
            srvList.forceLayout()
            tryVerify(function() {
                del = srvList.itemAtIndex(0)
                errText = del ? findChild(del, "serverLibrariesErrorText") : findChild(libTab, "serverLibrariesErrorText")
                return errText !== null && !errText.visible
            }, 5000, "SettingsLibrariesTab must clear inline error on successful reload")

            // 2. AddToCollectionDialog surfaces HTTP 500 inline and forwards to handleModelRequestFailed
            reported = []
            colDlg.appSet = fakeSet
            colDlg.appCtrl = fakeCtrl
            colDlg.open()
            var colErr = findChild(colDlg, "collectionsLoadErrorText")
            verify(colErr !== null)
            tryVerify(function() {
                return colErr.visible && colErr.text.indexOf("500") !== -1 && reported.length >= 1 && reported[0].status === 500
            }, 5000, "AddToCollectionDialog must surface HTTP 500 inline and forward to controller")
            colDlg.close()

            // 3. ValueFilterChip surfaces HTTP 500 inline and forwards to handleModelRequestFailed
            reported = []
            vfc.appSet = fakeSet
            vfc.appCtrl = fakeCtrl
            var vfcClick = findChild(vfc, "chipClickArea")
            verify(vfcClick !== null)
            vfcClick.clicked(null)
            var vfcErr = findChild(vfc, "filterOptionsErrorText")
            verify(vfcErr !== null)
            tryVerify(function() {
                return vfcErr.visible && vfcErr.text.indexOf("500") !== -1 && reported.length >= 1 && reported[0].status === 500
            }, 5000, "ValueFilterChip must surface HTTP 500 inline and forward to controller")

            // 4. AdvancedFilterChip surfaces HTTP 500 inline and forwards to handleModelRequestFailed
            reported = []
            afc.appSet = fakeSet
            afc.appCtrl = fakeCtrl
            var afcClick = findChild(afc, "advValueClickArea")
            verify(afcClick !== null)
            afcClick.clicked(null)
            var afcErr = findChild(afc, "advFilterOptionsErrorText")
            verify(afcErr !== null)
            tryVerify(function() {
                return afcErr.visible && afcErr.text.indexOf("500") !== -1 && reported.length >= 1 && reported[0].status === 500
            }, 5000, "AdvancedFilterChip must surface HTTP 500 inline and forward to controller")

            // 5. GlobalController surfaces TLS/SSL fetchEndpoint error even when statusCode === 0
            var tlsSpy = Qt.createQmlObject('import QtTest; SignalSpy { signalName: "mutationError" }', this)
            tlsSpy.target = app.controller
            try {
                app.controller.handleModelRequestFailed("fetchEndpoint", 0, "SSL handshake failed")
                verify(tlsSpy.count === 1 && tlsSpy.signalArguments[0][0].indexOf("SSL handshake failed") !== -1, "TLS error with statusCode 0 must surface via mutationError")
            } finally {
                tlsSpy.destroy()
            }
        } finally {
            libTab.destroy()
            colDlg.destroy()
            vfc.destroy()
            afc.destroy()
            fakeCtrl.destroy()
            fakeSet.destroy()
        }
    }
}
