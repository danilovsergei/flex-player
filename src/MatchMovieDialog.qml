import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: matchDialog
    objectName: "matchMovieDialog"
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: 680
    height: 580
    modal: true
    focus: true
    padding: 0

    property var connectionManager: null
    property string serverUrl: ""
    property string serverToken: ""
    property string ratingKey: ""
    property bool isSearching: false
    property string errorMessage: ""
    property var results: []
    property int searchGeneration: 0

    signal matchSelected(string guid, string name, string year)

    function resolveThumbUrl(thumb) {
        if (!thumb || thumb === "") return "";
        var s = thumb.toString();
        if (s.indexOf("http://") === 0 || s.indexOf("https://") === 0) {
            return s;
        }
        var sep = s.indexOf("?") === -1 ? "?" : "&";
        return serverUrl + s + sep + "X-Plex-Token=" + encodeURIComponent(serverToken);
    }

    function openForMovie(sUrl, sToken, rk, initialTitle, initialYear) {
        serverUrl = sUrl || "";
        serverToken = sToken || "";
        ratingKey = rk || "";
        titleInput.text = initialTitle || "";
        yearInput.text = initialYear || "";
        results = [];
        errorMessage = "";
        open();
        // Query ?manual=1 without title/year on initial open so Plex's own auto-match hints appear first.
        searchMatches(false);
    }

    function searchMatches(useCustomQuery) {
        searchGeneration++;
        var gen = searchGeneration;
        if (!connectionManager || serverUrl === "" || ratingKey === "") {
            isSearching = false;
            errorMessage = "Missing connection or movie ID.";
            results = [];
            return;
        }

        var queryParts = ["manual=1"];
        if (useCustomQuery) {
            var qTitle = titleInput.text.trim();
            var qYear = yearInput.text.trim();
            if (qTitle !== "") queryParts.push("title=" + encodeURIComponent(qTitle));
            if (qYear !== "") queryParts.push("year=" + encodeURIComponent(qYear));
        }

        var url = serverUrl + "/library/metadata/" + encodeURIComponent(ratingKey) + "/matches?" + queryParts.join("&");
        results = [];
        isSearching = true;
        errorMessage = "";

        connectionManager.fetchJson(url, serverToken, function(responseText) {
            if (matchDialog.searchGeneration !== gen || !matchDialog.opened) {
                return;
            }
            matchDialog.isSearching = false;
            if (!responseText) {
                matchDialog.results = [];
                matchDialog.errorMessage = "Failed to fetch match candidates.";
                return;
            }
            try {
                var parsed = JSON.parse(responseText);
                var list = (parsed.MediaContainer && Array.isArray(parsed.MediaContainer.SearchResult))
                    ? parsed.MediaContainer.SearchResult
                    : [];
                matchDialog.results = list;
                if (list.length === 0) {
                    matchDialog.errorMessage = "No matches found.";
                }
            } catch (e) {
                matchDialog.results = [];
                matchDialog.errorMessage = "Failed to parse match candidates.";
            }
        });
    }

    onClosed: {
        searchGeneration++;
        isSearching = false;
    }

    background: Rectangle {
        color: "#111"
        border.color: "#444"
        radius: 8
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: "Match Movie"
                color: "white"
                font.pixelSize: 20
                font.bold: true
                Layout.fillWidth: true
            }

            Button {
                id: closeBtn
                objectName: "matchDialogCloseButton"
                text: "✕"
                implicitWidth: 32
                implicitHeight: 32
                contentItem: Text {
                    text: closeBtn.text
                    color: closeBtn.hovered ? "#E5A00D" : "#cccccc"
                    font.pixelSize: 16
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    color: closeBtn.hovered ? "#333" : "transparent"
                    radius: 4
                }
                onClicked: matchDialog.close()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                height: 40
                color: "#222"
                radius: 4
                border.color: titleInput.activeFocus ? "#E5A00D" : "#444"

                TextInput {
                    id: titleInput
                    objectName: "matchTitleInput"
                    anchors.fill: parent
                    anchors.margins: 10
                    color: "white"
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: 14
                    clip: true
                    onAccepted: matchDialog.searchMatches(true)

                    Text {
                        text: "Title"
                        color: "#888"
                        font.pixelSize: 14
                        visible: parent.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 100
                height: 40
                color: "#222"
                radius: 4
                border.color: yearInput.activeFocus ? "#E5A00D" : "#444"

                TextInput {
                    id: yearInput
                    objectName: "matchYearInput"
                    anchors.fill: parent
                    anchors.margins: 10
                    color: "white"
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: 14
                    clip: true
                    onAccepted: matchDialog.searchMatches(true)

                    Text {
                        text: "Year"
                        color: "#888"
                        font.pixelSize: 14
                        visible: parent.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Button {
                id: searchBtn
                objectName: "matchSearchButton"
                text: "Search"
                enabled: !matchDialog.isSearching
                implicitWidth: 96
                implicitHeight: 40
                contentItem: Text {
                    text: searchBtn.text
                    color: "black"
                    font.pixelSize: 14
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    color: searchBtn.enabled ? (searchBtn.hovered ? "#f0b429" : "#E5A00D") : "#666"
                    radius: 6
                }
                onClicked: matchDialog.searchMatches(true)
            }
        }

        Text {
            id: statusText
            objectName: "matchStatusText"
            Layout.fillWidth: true
            visible: matchDialog.isSearching || matchDialog.errorMessage !== ""
            text: matchDialog.isSearching ? "Searching..." : matchDialog.errorMessage
            color: matchDialog.isSearching ? "#aaaaaa" : "#ff6b6b"
            font.pixelSize: 14
            wrapMode: Text.WordWrap
        }

        ListView {
            id: resultsList
            objectName: "matchResultsList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: matchDialog.results

            delegate: ItemDelegate {
                objectName: "matchCandidate_" + index
                width: ListView.view ? ListView.view.width : 0
                height: 92
                padding: 8

                background: Rectangle {
                    color: parent.hovered ? "#333" : "#1b1b1b"
                    border.color: parent.hovered ? "#E5A00D" : "#333"
                    radius: 6
                }

                contentItem: RowLayout {
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 76
                        color: "#2a2a2a"
                        radius: 4
                        clip: true

                        Image {
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: matchDialog.resolveThumbUrl(modelData.thumb)
                            asynchronous: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 4

                        Text {
                            objectName: "matchCandidateTitle_" + index
                            Layout.fillWidth: true
                            text: {
                                var name = modelData.name ? modelData.name.toString() : "";
                                var yr = (modelData.year !== undefined && modelData.year !== null && modelData.year.toString() !== "")
                                    ? " (" + modelData.year.toString() + ")"
                                    : "";
                                return name + yr;
                            }
                            color: "white"
                            font.pixelSize: 15
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            text: modelData.summary ? modelData.summary.toString() : ""
                            color: "#aaaaaa"
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                }

                onClicked: {
                    var guid = modelData.guid ? modelData.guid.toString() : "";
                    if (guid === "") {
                        matchDialog.errorMessage = "Selected candidate is missing a Plex GUID.";
                        return;
                    }
                    var name = modelData.name ? modelData.name.toString() : "";
                    var yr = (modelData.year !== undefined && modelData.year !== null) ? modelData.year.toString() : "";
                    matchDialog.close();
                    matchDialog.matchSelected(guid, name, yr);
                }
            }
        }
    }
}
