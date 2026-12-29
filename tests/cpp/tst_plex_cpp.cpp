#include <QtTest/QtTest>
#include <QJsonArray>
#include <QJsonObject>
#include <QSignalSpy>

#include "PlexApiClient.h"
#include "PlexAuth.h"
#include "PlexJson.h"
#include "PlexModel.h"
#include "PlexNetwork.h"
#include "ScreenSaverInhibitor.h"
#include "SystemIntegration.h"

class PlexCppTest : public QObject {
    Q_OBJECT

private slots:
    void sharedNetworkManagerAndUrlNormalization() {
        QNetworkAccessManager *namA = sharedPlexNetworkManager();
        QNetworkAccessManager *namB = sharedPlexNetworkManager();
        QVERIFY(namA != nullptr);
        QCOMPARE(namA, namB);
        QCOMPARE(normalizeServerUrl(QStringLiteral("  https://127.0.0.1:32400///  ")), QStringLiteral("https://127.0.0.1:32400"));
        QCOMPARE(normalizeServerUrl(QString()), QString());
    }

    void parsePlexJson_validObject() {
        QJsonParseError err;
        const QByteArray raw = "{\"MediaContainer\":{\"size\":1,\"title\":\"Inception\"}}";
        const QJsonDocument doc = parsePlexJson(raw, &err, QStringLiteral("/library/sections"));
        QCOMPARE(err.error, QJsonParseError::NoError);
        QVERIFY(doc.isObject());
        QCOMPARE(doc.object()["MediaContainer"].toObject()["title"].toString(), QStringLiteral("Inception"));
    }

    void parsePlexJson_sanitizesInvalidUtf8() {
        QJsonParseError err;
        const QByteArray raw =
            "{\"MediaContainer\":{\"Metadata\":[{\"title\":\"Caf\xe9"
            " Movie\",\"file\":\"/media/bad_\xff"
            "_name.mkv\"}]}}";
        const QJsonDocument doc = parsePlexJson(raw, &err, QStringLiteral("/tests/invalid_utf8_json"));
        QCOMPARE(err.error, QJsonParseError::NoError);
        QVERIFY(doc.isObject());
        const QJsonObject item = doc.object()["MediaContainer"].toObject()["Metadata"].toArray().at(0).toObject();
        QCOMPARE(item["title"].toString(), QStringLiteral("Caf\uFFFD Movie"));
        QCOMPARE(item["file"].toString(), QStringLiteral("/media/bad_\uFFFD_name.mkv"));
    }

    void parsePlexJson_corruptJsonStillFails() {
        QJsonParseError err;
        const QByteArray raw = "{\"MediaContainer\":{\"Metadata\":[{\"title\":\"Caf\xe9";
        const QJsonDocument doc = parsePlexJson(raw, &err, QStringLiteral("/tests/corrupt"));
        QVERIFY(err.error != QJsonParseError::NoError);
        QVERIFY(doc.isNull());
    }

    void plexAuth_apiBaseUrlDefaultAndNormalization() {
        PlexAuth auth;
        QSignalSpy spy(&auth, &PlexAuth::apiBaseUrlChanged);
        const QString expectedDefault = qEnvironmentVariableIsSet("PLEX_API_BASE_URL")
            ? normalizeServerUrl(qEnvironmentVariable("PLEX_API_BASE_URL"))
            : QStringLiteral("https://plex.tv");
        QCOMPARE(auth.apiBaseUrl(), expectedDefault);

        auth.setApiBaseUrl(QStringLiteral("  https://127.0.0.1:32400/// "));
        QCOMPARE(auth.apiBaseUrl(), QStringLiteral("https://127.0.0.1:32400"));
        QCOMPARE(spy.count(), 1);

        auth.setApiBaseUrl(QStringLiteral("https://127.0.0.1:32400/"));
        QCOMPARE(spy.count(), 1);

        auth.setApiBaseUrl(QString());
        QCOMPARE(auth.apiBaseUrl(), QString());
        QCOMPARE(spy.count(), 2);

        auth.setApiBaseUrl(QStringLiteral("ftp://example.com"));
        QCOMPARE(auth.apiBaseUrl(), QString());
        QCOMPARE(spy.count(), 2);
    }

    void plexAuth_parseServersResponse_validAndOwnedVariants() {
        const QByteArray raw =
            "["
            "{\"name\":\"OwnedBool\",\"product\":\"Plex Media Server\",\"provides\":\"server\","
            "\"accessToken\":\"tok-1\",\"owned\":true,\"sourceTitle\":\"\","
            "\"connections\":[{\"address\":\"127.0.0.1\",\"port\":32400,\"local\":true,\"protocol\":\"https\",\"uri\":\"https://127.0.0.1:32400\"}]},"
            "{\"name\":\"OwnedInt\",\"product\":\"Plex Media Server\",\"provides\":\"server\","
            "\"accessToken\":\"tok-2\",\"owned\":1,\"sourceTitle\":\"\",\"connections\":[]},"
            "{\"name\":\"SharedStr\",\"product\":\"Plex Media Server\",\"provides\":\"server\","
            "\"accessToken\":\"tok-3\",\"owned\":\"0\",\"sourceTitle\":\"Friend\",\"connections\":[]},"
            "{\"name\":\"WebClient\",\"product\":\"Plex Web\",\"provides\":\"client\","
            "\"accessToken\":\"ignored\",\"owned\":true,\"connections\":[]}"
            "]";

        QVariantList servers;
        QString errMsg;
        QVERIFY(PlexAuth::parseServersResponse(raw, &servers, &errMsg));
        QVERIFY(errMsg.isEmpty());
        QCOMPARE(servers.size(), 3);

        const QVariantMap s0 = servers[0].toMap();
        QCOMPARE(s0["name"].toString(), QStringLiteral("OwnedBool"));
        QCOMPARE(s0["owned"].toBool(), true);
        QCOMPARE(s0["connections"].toList().size(), 1);
        QCOMPARE(s0["connections"].toList().at(0).toMap()["port"].toInt(), 32400);

        QCOMPARE(servers[1].toMap()["owned"].toBool(), true);
        QCOMPARE(servers[2].toMap()["owned"].toBool(), false);
        QCOMPARE(servers[2].toMap()["sourceTitle"].toString(), QStringLiteral("Friend"));
    }

    void plexAuth_parseServersResponse_sanitizesInvalidUtf8() {
        const QByteArray raw =
            "[{\"name\":\"Caf\xe9 Server\",\"product\":\"Plex Media Server\",\"provides\":\"server\","
            "\"accessToken\":\"tok\",\"owned\":true,\"sourceTitle\":\"Bob\xff\",\"connections\":[]}]";

        QVariantList servers;
        QString errMsg;
        QVERIFY(PlexAuth::parseServersResponse(raw, &servers, &errMsg));
        QCOMPARE(servers.size(), 1);
        QCOMPARE(servers[0].toMap()["name"].toString(), QStringLiteral("Caf\uFFFD Server"));
        QCOMPARE(servers[0].toMap()["sourceTitle"].toString(), QStringLiteral("Bob\uFFFD"));
    }

    void plexAuth_parseServersResponse_rejectsNonArrayAndCorruptJson() {
        QVariantList servers;
        QString errMsg;
        QVERIFY(!PlexAuth::parseServersResponse("{\"error\":\"nope\"}", &servers, &errMsg));
        QVERIFY(!errMsg.isEmpty());

        errMsg.clear();
        QVERIFY(!PlexAuth::parseServersResponse("[{\"broken\":", &servers, &errMsg));
        QVERIFY(!errMsg.isEmpty());
    }

    void screenSaverInhibitor_togglesAndRapidLifecycle() {
        ScreenSaverInhibitor inhibitor;
        QSignalSpy spy(&inhibitor, &ScreenSaverInhibitor::activeChanged);
        QVERIFY(!inhibitor.isActive());

        inhibitor.setActive(false);
        QCOMPARE(spy.count(), 0);

        inhibitor.setActive(true);
        QVERIFY(inhibitor.isActive());
        QCOMPARE(spy.count(), 1);

        inhibitor.setActive(true);
        QCOMPARE(spy.count(), 1);

        inhibitor.setActive(false);
        QVERIFY(!inhibitor.isActive());
        QCOMPARE(spy.count(), 2);

        // Smoke-test state transitions and activeChanged emissions across rapid toggles and destruction
        inhibitor.setActive(true);
        inhibitor.setActive(false);
        inhibitor.setActive(true);
        QCOMPARE(spy.count(), 5);
    }

    void systemIntegration_nonFlatpakDefaultsAndNoOpCommand() {
        if (qEnvironmentVariableIsSet("FLATPAK_ID")) {
            QSKIP("Test requires non-Flatpak environment");
        }
        SystemIntegration sys;
        QSignalSpy spy(&sys, &SystemIntegration::permissionStatusChanged);
        QVERIFY(!sys.isFlatpak());
        QVERIFY(sys.hasFlatpakSpawnPermission());
        sys.checkPermissions();
        QCOMPARE(spy.count(), 0);
        sys.executeSystemCommand(QString());
    }

    void plexApiClient_validationErrorsAndReset() {
        PlexApiClient api;
        QSignalSpy reqFailed(&api, &PlexApiClient::requestFailed);
        QSignalSpy playlistMut(&api, &PlexApiClient::playlistMutated);
        QSignalSpy unmatched(&api, &PlexApiClient::itemUnmatched);
        QSignalSpy matched(&api, &PlexApiClient::itemMatched);
        QSignalSpy watched(&api, &PlexApiClient::itemWatchedStateChanged);

        api.putEndpoint(QString(), QStringLiteral("tok"), QStringLiteral("/x"));
        api.postEndpoint(QString(), QStringLiteral("tok"), QStringLiteral("/x"));
        api.deleteEndpoint(QString(), QStringLiteral("tok"), QStringLiteral("/x"));
        api.addToCollection(QStringLiteral("https://127.0.0.1:32400"), QStringLiteral("tok"), QStringLiteral(".."), QStringLiteral("1"));
        api.createSmartCollection(QStringLiteral("https://127.0.0.1:32400"), QStringLiteral("tok"), QStringLiteral("T"), QStringLiteral("1"), QStringLiteral(".."), QStringLiteral("type=1"));
        api.updateSmartCollection(QStringLiteral("https://127.0.0.1:32400"), QStringLiteral("tok"), QStringLiteral(".."), QStringLiteral("1"), QStringLiteral("type=1"));
        QTRY_COMPARE(reqFailed.count(), 6);

        const quint64 r1 = api.createAudioPlaylist(QString(), QStringLiteral("tok"), QStringLiteral("T"), QStringLiteral("1"));
        const quint64 r2 = api.deletePlaylist(QStringLiteral("https://127.0.0.1:32400"), QStringLiteral("tok"), QStringLiteral(".."));
        QTRY_COMPARE(playlistMut.count(), 2);
        QCOMPARE(playlistMut[0][0].toULongLong(), r1);
        QCOMPARE(playlistMut[0][1].toBool(), false);
        QCOMPARE(playlistMut[1][0].toULongLong(), r2);
        QCOMPARE(playlistMut[1][1].toBool(), false);

        api.unmatchItem(QString(), QString(), QString());
        api.matchItem(QString(), QString(), QString(), QString(), QString());
        api.setWatchedState(QString(), QString(), QString(), true);
        QCOMPARE(unmatched.count(), 1);
        QCOMPARE(matched.count(), 1);
        QCOMPARE(watched.count(), 1);

        api.resetSession();
        QVERIFY(api.currentServerUrl().isEmpty());
        QVERIFY(api.currentServerToken().isEmpty());
    }

    void plexModel_listBasicsAndEmptyFetch() {
        PlexModel model;
        QSignalSpy failed(&model, &PlexModel::requestFailed);
        QSignalSpy loaded(&model, &PlexModel::endpointLoaded);

        QCOMPARE(model.rowCount(), 0);
        QVERIFY(model.get(-1).isEmpty());
        QVERIFY(model.get(0).isEmpty());

        model.fetchEndpoint(QString(), QStringLiteral("tok"), QStringLiteral("/library/sections"));
        QTRY_COMPARE(failed.count(), 1);
        QTRY_COMPARE(loaded.count(), 1);
        QCOMPARE(failed[0][0].toString(), QStringLiteral("fetchEndpoint"));
        QCOMPARE(loaded[0][0].toBool(), true);

        model.clear();
        model.resetSession();
        QCOMPARE(model.rowCount(), 0);
        QVERIFY(model.currentServerUrl().isEmpty());
        QVERIFY(model.currentServerToken().isEmpty());
    }
};

QTEST_MAIN(PlexCppTest)
#include "tst_plex_cpp.moc"
