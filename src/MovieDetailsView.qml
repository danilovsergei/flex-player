import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Item {
    implicitWidth: 1280
    implicitHeight: 720
    id: root
    objectName: "movieDetailsView"


    property var rootApp: null
    property string rawJson: "{}"
    property var detailsData: null
    property bool isUnmatching: false
    property bool isMatching: false
    property bool isUpdatingWatched: false
    property string unmatchError: ""
    function isUnmatchedGuid(guid) {
        if (rootApp && typeof rootApp.isUnmatchedGuid === "function") {
            return rootApp.isUnmatchedGuid(guid);
        }
        return typeof guid === "string" && (
            guid.indexOf("local://") === 0 ||
            guid.indexOf("tv.plex.agents.none://") === 0 ||
            guid.indexOf("com.plexapp.agents.none://") === 0
        );
    }

    readonly property bool isMovieItem: detailsData !== null && detailsData !== undefined && Boolean(detailsData.ratingKey) && (!detailsData.type || detailsData.type === "movie")
    readonly property bool isAlreadyUnmatched: detailsData !== null && detailsData !== undefined && isUnmatchedGuid(detailsData.guid)
    readonly property bool isWatched: detailsData !== null && detailsData !== undefined && Number(detailsData.viewCount || 0) > 0
    readonly property string externalPendingKind: (rootApp && typeof rootApp.pendingMutationKind === "function" && detailsData && detailsData.ratingKey)
        ? rootApp.pendingMutationKind(
            (typeof rootApp.resolveDetailsServerUrl === "function") ? rootApp.resolveDetailsServerUrl() : "",
            detailsData.ratingKey.toString()
        )
        : ""
    readonly property bool effectiveUpdatingWatched: isUpdatingWatched || externalPendingKind === "watched"
    readonly property bool effectiveUnmatching: isUnmatching || externalPendingKind === "unmatch"
    readonly property bool effectiveMatching: isMatching || externalPendingKind === "match"
    readonly property bool isMutating: effectiveUnmatching || effectiveMatching || effectiveUpdatingWatched

    property int mediaRefreshNonce: 0
    property int maxComboWidth: 250

    TextMetrics {
        id: comboTextMetrics
        font.pixelSize: 16
    }

    function updateMaxComboWidth() {
        var maxWidth = 250;
        var padding = 70;
        
        var vModel = videoComboControl.model || [];
        var aModel = audioComboControl.model || [];
        var sModel = subtitleComboControl.model || [];
        
        var allItems = [];
        for(var i=0; i<vModel.length; i++) allItems.push(vModel[i]);
        for(var i=0; i<aModel.length; i++) allItems.push(aModel[i]);
        for(var i=0; i<sModel.length; i++) allItems.push(sModel[i]);
        
        for(var j=0; j<allItems.length; j++) {
            comboTextMetrics.text = allItems[j];
            var w = comboTextMetrics.width + padding;
            if (w > maxWidth) maxWidth = w;
        }
        maxComboWidth = maxWidth;
    }

    signal backRequested()
    signal playMediaRequested(string title, string mediaUrl, int viewOffset, string ratingKey, int duration, string audioId, string subId, var streams)
    signal unmatchRequested(string ratingKey)
    signal matchDialogRequested(string ratingKey, string title, string year)
    signal setWatchedRequested(string ratingKey, bool watched)

    function resetUnmatchState() {
        isUnmatching = false
        isMatching = false
        isUpdatingWatched = false
        unmatchError = ""
    }

    function parseRawJson() {
        console.log("rawJson string length:", rawJson ? rawJson.length : 0)
        if (rawJson !== "{}" && rawJson !== "undefined" && rawJson !== "") {
            try {
                var parsed = JSON.parse(rawJson)
                if (parsed.MediaContainer && parsed.MediaContainer.Metadata) {
                    detailsData = parsed.MediaContainer.Metadata[0]
                    console.log("Assigned detailsData for:", detailsData ? detailsData.title : "null")
                } else {
                    console.log("No Metadata found in JSON!")
                }
            } catch(e) {
                console.log("Parse error details view:", e)
                detailsData = null
            }
        }
    }

    onRawJsonChanged: {
        resetUnmatchState()
        parseRawJson()
    }
    
    onVisibleChanged: {
        if (visible) parseRawJson()
    }

    function formatMins(ms) {
        if (!ms) return 0;
        return Math.floor(ms / 60000);
    }


    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 40
        spacing: 30


        RowLayout {
            Layout.fillWidth: true
            spacing: 20
            z: 10

            Button {
                id: backBtn
                objectName: "detailsBackButton"
                text: "←"
                font.pixelSize: 24
                contentItem: Text {
                    text: backBtn.text
                    font: backBtn.font
                    color: backBtn.hovered ? Theme.accent : "white"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle { color: "transparent" }
                onClicked: root.backRequested()
            }

            CopyableHeading {
                Layout.fillWidth: true
                elided: true
                titleObjectName: "detailsTitle"
                editorObjectName: "detailsTitleEditor"
                buttonObjectName: "detailsCopyTitleButton"
                text: {
                    if (!detailsData) return "";
                    if (detailsData.type === "episode" && detailsData.grandparentTitle) {
                        return detailsData.grandparentTitle + " - S" + detailsData.parentIndex + " E" + detailsData.index + " - " + detailsData.title;
                    }
                    return detailsData.title;
                }
            }
        }


        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 40


            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 300
                spacing: 15

                Rectangle {
                    Layout.preferredWidth: 300
                    Layout.preferredHeight: 450
                    color: "#2e2e2e"
                    radius: 8
                    clip: true

                    Image {
                        id: posterImage
                        objectName: "detailsPoster"
                        anchors.fill: parent
                        source: detailsData && detailsData.thumb ? (rootApp ? (rootApp && rootApp.controller && rootApp.controller.detailsModel && rootApp.controller.detailsModel.currentServerUrl !== "" ? rootApp.controller.detailsModel.currentServerUrl : (rootApp ? rootApp.serverUrl : "")) + detailsData.thumb + "?X-Plex-Token=" + (rootApp.controller.detailsModel.currentServerToken !== "" ? rootApp.controller.detailsModel.currentServerToken : rootApp.token) + (root.mediaRefreshNonce > 0 ? "&_r=" + root.mediaRefreshNonce : "") : "") : ""
                        fillMode: Image.PreserveAspectCrop
                    }

                    Rectangle {
                        id: detailsWatchedCheckmark
                        objectName: "detailsWatchedCheckmark"
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 12
                        width: 30
                        height: 30
                        radius: 15
                        color: Theme.accent
                        border.width: 1
                        border.color: "#33000000"
                        visible: root.isWatched
                        Accessible.role: Accessible.Indicator
                        Accessible.name: "Watched"

                        HoverHandler {
                            id: watchedBadgeHover
                        }

                        ToolTip {
                            visible: watchedBadgeHover.hovered
                            delay: 150
                            text: "Watched"
                            contentItem: Text {
                                text: "Watched"
                                color: Theme.accent
                                font.pixelSize: 13
                            }
                            background: Rectangle {
                                color: "#222222"
                                radius: 4
                                border.color: "#444444"
                                border.width: 1
                            }
                        }

                        Canvas {
                            id: detailsWatchedCheckmarkCanvas
                            objectName: "detailsWatchedCheckmarkCanvas"
                            anchors.fill: parent
                            onVisibleChanged: {
                                if (visible) requestPaint()
                            }
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = "black"
                                ctx.lineWidth = 3
                                ctx.lineCap = "round"
                                ctx.lineJoin = "round"
                                ctx.beginPath()
                                ctx.moveTo(width * 0.27, height * 0.52)
                                ctx.lineTo(width * 0.43, height * 0.68)
                                ctx.lineTo(width * 0.74, height * 0.34)
                                ctx.stroke()
                            }
                        }
                    }
                }


                Rectangle {
                    Layout.preferredWidth: 300
                    Layout.preferredHeight: 6
                    color: "#444444"
                    radius: 3
                    visible: detailsData && detailsData.viewOffset > 0
                    Rectangle {
                        width: detailsData && detailsData.duration ? (detailsData.viewOffset / detailsData.duration) * parent.width : 0
                        height: parent.height
                        color: Theme.accent
                        radius: 3
                    }
                }

                Text {
                    objectName: "detailsMinsLeft"
                    text: detailsData && detailsData.duration && detailsData.viewOffset ? formatMins(detailsData.duration - detailsData.viewOffset) + " mins left" : ""
                    color: "white"
                    font.pixelSize: 14
                    visible: detailsData && detailsData.viewOffset > 0
                }
            }


            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.fillWidth: true
                spacing: 20


                RowLayout {
                    spacing: 20
                    visible: detailsYearText.text !== "" || detailsDurationText.text !== "" || detailsContentRatingText.text !== "" || ratingsRepeater.count > 0
                    Text { id: detailsYearText; objectName: "detailsYear"; text: detailsData && detailsData.year ? detailsData.year : ""; visible: text !== ""; color: "#aaaaaa"; font.pixelSize: 18 }
                    Text { id: detailsDurationText; objectName: "detailsDuration"; text: detailsData && detailsData.duration ? formatMins(detailsData.duration) + " mins" : ""; visible: text !== ""; color: "#aaaaaa"; font.pixelSize: 18 }
                    Text { id: detailsContentRatingText; objectName: "detailsContentRating"; text: detailsData && detailsData.contentRating ? detailsData.contentRating : ""; visible: text !== ""; color: "#aaaaaa"; font.pixelSize: 18 }
                    RowLayout {
                        spacing: 15
                        Repeater {
                            id: ratingsRepeater
                            model: {
                                if (!detailsData) return [];
                                var ratings = [];
                                if (detailsData.rating) ratings.push({ "val": detailsData.rating, "img": detailsData.ratingImage || "" });
                                if (detailsData.audienceRating) ratings.push({ "val": detailsData.audienceRating, "img": detailsData.audienceRatingImage || "" });
                                return ratings;
                            }
                            delegate: RowLayout {
                                spacing: 4
                                HoverHandler { id: ratingHover }
                                
                                Item {
                                    implicitWidth: imdbImage.visible ? 43 : iconText.implicitWidth
                                    implicitHeight: imdbImage.visible ? 17 : iconText.implicitHeight
                                    Layout.preferredWidth: implicitWidth
                                    Layout.preferredHeight: implicitHeight
                                    
                                    Image {
                                        id: imdbImage
                                        objectName: "detailsRatingIconImdb" + index
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 43
                                        height: 17
                                        source: "../assets/imdb_logo.svg"
                                        sourceSize.width: 43
                                        sourceSize.height: 17
                                        fillMode: Image.PreserveAspectFit
                                        visible: modelData.img && modelData.img.indexOf("imdb") !== -1
                                    }
                                    
                                    Text {
                                        id: iconText
                                        objectName: "detailsRatingIcon" + index
                                        anchors.centerIn: parent
                                        visible: !imdbImage.visible
                                        text: {
                                            var img = modelData.img;
                                            if (!img) return "★";
                                            if (img.indexOf("rottentomatoes://image.rating.ripe") !== -1) return "🍅";
                                            if (img.indexOf("rottentomatoes://image.rating.rotten") !== -1) return "🤢";
                                            if (img.indexOf("rottentomatoes://image.rating.upright") !== -1) return "🍿";
                                            if (img.indexOf("rottentomatoes://image.rating.spilled") !== -1) return "🍿";
                                            if (img.indexOf("themoviedb") !== -1) return "★";
                                            return "★";
                                        }
                                        color: {
                                            var img = modelData.img;
                                            if (!img) return "#aaaaaa";
                                            if (img.indexOf("rottentomatoes") !== -1) return "white"; 
                                            return "#aaaaaa"; 
                                        }
                                        font.pixelSize: 18
                                    }
                                }
                                
                                Text {
                                    id: ratingText
                                    objectName: "detailsRating" + index
                                    text: modelData.val
                                    color: "#aaaaaa"
                                    font.pixelSize: 18
                                    
                                    property string tooltipText: {
                                        var img = modelData.img;
                                        if (!img) return "Rating Source: Unknown";
                                        if (img.indexOf("imdb") !== -1) return "IMDb";
                                        if (img.indexOf("rottentomatoes") !== -1 && img.indexOf("upright") !== -1) return "Rotten Tomatoes Audience";
                                        if (img.indexOf("rottentomatoes") !== -1 && img.indexOf("spilled") !== -1) return "Rotten Tomatoes Audience";
                                        if (img.indexOf("rottentomatoes") !== -1) return "Rotten Tomatoes";
                                        if (img.indexOf("themoviedb") !== -1) return "TMDB";
                                        return "Rating Source: " + img;
                                    }
                                    
                                    ToolTip {
                                        id: ratingTip
                                        visible: ratingHover.hovered
                                        delay: 100
                                        text: ratingText.tooltipText
                                        contentItem: Text {
                                            text: ratingTip.text
                                            color: Theme.accent
                                            font.pixelSize: 14
                                        }
                                        background: Rectangle {
                                            color: "#222222"
                                            radius: 4
                                            border.color: "#444444"
                                            border.width: 1
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    objectName: "detailsGenres"
                    text: {
                        if (!detailsData || !detailsData.Genre) return "";
                        var g = [];
                        for (var i=0; i<detailsData.Genre.length; i++) g.push(detailsData.Genre[i].tag);
                        return g.join(", ");
                    }
                    visible: text !== ""
                    color: "white"
                    font.pixelSize: 18
                    font.italic: true
                }

                CopyableText {
                    id: detailsSummaryText
                    objectName: "detailsSummary"
                    readonly property bool showingUnmatchedNotice: (!detailsData || !detailsData.summary || detailsData.summary === "") && root.isMovieItem && root.isAlreadyUnmatched
                    text: {
                        if (detailsData && detailsData.summary && detailsData.summary !== "") return detailsData.summary;
                        if (showingUnmatchedNotice) return "Movie is not matched";
                        return "";
                    }
                    visible: text !== ""
                    copyEnabled: !showingUnmatchedNotice
                    color: showingUnmatchedNotice ? "#aaaaaa" : "white"
                    font.italic: showingUnmatchedNotice
                    font.pixelSize: 16
                    wrapMode: TextEdit.WordWrap
                    Layout.fillWidth: true
                    Layout.maximumWidth: 800
                }


                ColumnLayout {
                    objectName: "detailsStreamsColumn"
                    spacing: 15
                    Layout.topMargin: detailsSummaryText.showingUnmatchedNotice ? 4 : 20

                    RowLayout {
                        spacing: 20
                        Text { text: "Video Stream:"; color: "white"; font.pixelSize: 16; Layout.preferredWidth: 120 }
                                                                        FlexComboBox {
                            id: videoComboControl
                            onModelChanged: updateMaxComboWidth()
                            objectName: "detailsVideoCombo"
                            Layout.fillWidth: false
                            Layout.preferredWidth: maxComboWidth
                            Layout.preferredHeight: 40
                            model: {
                                if (!detailsData || !detailsData.Media || detailsData.Media.length === 0) return [];
                                var streams = detailsData.Media[0].Part[0].Stream;
                                var v = [];
                                for (var i=0; i<streams.length; i++) {
                                    if (streams[i].streamType === 1) {
                                        v.push(streams[i].extendedDisplayTitle || streams[i].displayTitle || streams[i].title || streams[i].codec);
                                    }
                                }
                                return v;
                            }
                        }
                    }

                    RowLayout {
                        spacing: 20
                        Text { text: "Audio Track:"; color: "white"; font.pixelSize: 16; Layout.preferredWidth: 120 }
                                                                        FlexComboBox {
                            id: audioComboControl
                            onModelChanged: updateMaxComboWidth()
                            objectName: "detailsAudioCombo"
                            Layout.fillWidth: false
                            Layout.preferredWidth: maxComboWidth
                            Layout.preferredHeight: 40
                            model: {
                                if (!detailsData || !detailsData.Media || detailsData.Media.length === 0) return [];
                                var streams = detailsData.Media[0].Part[0].Stream;
                                var a = [];
                                for (var i=0; i<streams.length; i++) {
                                    if (streams[i].streamType === 2) {
                                        a.push(streams[i].extendedDisplayTitle || streams[i].displayTitle || streams[i].title || streams[i].language);
                                    }
                                }
                                return a;
                            }
                        }
                    }

                    RowLayout {
                        spacing: 20
                        Text { text: "Subtitles:"; color: "white"; font.pixelSize: 16; Layout.preferredWidth: 120 }
                                                                        FlexComboBox {
                            id: subtitleComboControl
                            onModelChanged: updateMaxComboWidth()
                            objectName: "detailsSubtitleCombo"
                            Layout.fillWidth: false
                            Layout.preferredWidth: maxComboWidth
                            Layout.preferredHeight: 40
                            model: {
                                if (!detailsData || !detailsData.Media || detailsData.Media.length === 0) return ["None"];
                                var streams = detailsData.Media[0].Part[0].Stream;
                                var s = ["None"];
                                for (var i=0; i<streams.length; i++) {
                                    if (streams[i].streamType === 3) {
                                        var title = streams[i].extendedDisplayTitle || streams[i].displayTitle || streams[i].title || streams[i].language;
                                        if (streams[i].forced && title.indexOf("Forced") === -1 && title.indexOf("forced") === -1) {
                                            title += " Forced";
                                        }
                                        s.push(title);
                                    }
                                }
                                return s;
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 20
                    spacing: 15

                    FlexButton {
                        id: playBtn
                        objectName: "detailsPlayButton"
                        variant: "primary"
                        iconSource: "../assets/play.svg"
                        iconObjectName: "detailsPlayButtonIcon"
                        minWidth: 120
                        text: detailsData && detailsData.viewOffset > 0 ? "Resume" : "Play"
                        onClicked: {
                            try {
                                if (detailsData && detailsData.Media && detailsData.Media.length > 0) {
                                    var part = detailsData.Media[0].Part[0];
                                    var url = rootApp ? (rootApp && rootApp.controller && rootApp.controller.detailsModel && rootApp.controller.detailsModel.currentServerUrl !== "" ? rootApp.controller.detailsModel.currentServerUrl : (rootApp ? rootApp.serverUrl : "")) + part.key + "?X-Plex-Token=" + (rootApp.controller.detailsModel.currentServerToken !== "" ? rootApp.controller.detailsModel.currentServerToken : rootApp.token) : "";
                                    
                                    var audioId = "auto";
                                    if (audioComboControl.currentIndex >= 0) {
                                        audioId = (audioComboControl.currentIndex + 1).toString();
                                    }
                                    
                                    var subId = "no";
                                    if (subtitleComboControl.currentIndex > 0) {
                                        subId = subtitleComboControl.currentIndex.toString();
                                    }
                                    
                                    root.playMediaRequested(detailsData.title, url, detailsData.viewOffset || 0, detailsData.ratingKey, detailsData.duration || 0, audioId, subId, detailsData.Media[0].Part[0].Stream || []);
                                }
                            } catch(e) { console.log("ERROR IN PLAYBTN:", e); }
                        }
                    }

                    FlexButton {
                        id: watchedBtn
                        objectName: "detailsWatchedButton"
                        variant: "secondary"
                        minWidth: 160
                        enabled: !root.isMutating && detailsData !== null && detailsData !== undefined && Boolean(detailsData.ratingKey)
                        text: root.effectiveUpdatingWatched ? "Updating..." : (root.isWatched ? "Mark Unwatched" : "Mark Watched")
                        onClicked: {
                            if (!detailsData || !detailsData.ratingKey || root.isMutating) {
                                return
                            }
                            root.unmatchError = ""
                            root.isUpdatingWatched = true
                            root.setWatchedRequested(detailsData.ratingKey.toString(), !root.isWatched)
                        }
                    }

                    FlexButton {
                        id: unmatchBtn
                        objectName: "detailsUnmatchButton"
                        variant: "secondary"
                        minWidth: 120
                        visible: root.isMovieItem
                        enabled: !root.isMutating
                        text: root.effectiveUnmatching ? "Unmatching..." : (root.effectiveMatching ? "Matching..." : (root.isAlreadyUnmatched ? "Match" : "Unmatch"))
                        onClicked: {
                            if (!detailsData || !detailsData.ratingKey || root.isMutating) {
                                return
                            }
                            root.unmatchError = ""
                            if (root.isAlreadyUnmatched) {
                                var initTitle = detailsData.title ? detailsData.title.toString() : ""
                                var initYear = (detailsData.year !== undefined && detailsData.year !== null) ? detailsData.year.toString() : ""
                                root.matchDialogRequested(detailsData.ratingKey.toString(), initTitle, initYear)
                            } else {
                                root.isUnmatching = true
                                root.unmatchRequested(detailsData.ratingKey.toString())
                            }
                        }
                    }
                }

                Text {
                    id: unmatchErrorText
                    objectName: "detailsUnmatchError"
                    visible: root.unmatchError !== ""
                    text: root.unmatchError
                    color: Theme.danger
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }


                DetailsCastList {
                    detailsData: root.detailsData
                    rootApp: root.rootApp
                }

        Item {
            Layout.fillHeight: true
        }
    }
}
