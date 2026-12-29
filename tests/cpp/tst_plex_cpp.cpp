#include <QtTest/QtTest>
#include <QJsonArray>
#include <QJsonObject>
#include <QSignalSpy>

#include "PlexAuth.h"
#include "PlexJson.h"
#include "PlexModel.h"
#include "ScreenSaverInhibitor.h"

class PlexCppTest : public QObject {
    Q_OBJECT

private slots:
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
        // Latin-1 byte 0xe9 and raw 0xff inside string values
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

    void plexModel_flatpakPermissionTrueWhenNotFlatpak() {
        if (qEnvironmentVariableIsSet("FLATPAK_ID")) {
            QSKIP("Test requires non-Flatpak environment");
        }
        PlexModel model;
        QVERIFY(!model.isFlatpak());
        QVERIFY(model.hasFlatpakSpawnPermission());
    }
};

QTEST_MAIN(PlexCppTest)
#include "tst_plex_cpp.moc"
