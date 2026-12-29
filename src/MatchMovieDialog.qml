import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Popup {
    id: matchDialog
    objectName: "matchMovieDialog"
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: 680
    height: Math.min(580, parent ? Math.max(240, parent.height - 140) : 580)
    modal: true
    focus: true
    padding: 0

    property var connectionManager: null
    property string serverUrl: ""
    property string serverToken: ""
    property string ratingKey: ""
    property string initialThumb: ""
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

    function openForMovie(sUrl, sToken, rk, initialTitle, initialYear, initThumb) {
        serverUrl = sUrl || "";
        serverToken = sToken || "";
        ratingKey = rk || "";
        initialThumb = initThumb || "";
        titleInput.text = initialTitle || "";
        yearInput.text = initialYear || "";
        results = [];
        errorMessage = "";
        open();
        // Query ?manual=1 without title/year on initial open so Plex's own auto-match hints appear first.
        searchMatches(false);
    }

    function resetSession() {
        searchGeneration++;
        isSearching = false;
        errorMessage = "";
        results = [];
        ratingKey = "";
        initialThumb = "";
        serverUrl = "";
        serverToken = "";
        titleInput.text = "";
        yearInput.text = "";
        if (opened) {
            close();
        }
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

        connectionManager.fetchJson(url, serverToken, function(responseText, statusCode, errorString) {
            if (matchDialog.searchGeneration !== gen || !matchDialog.opened) {
                return;
            }
            matchDialog.isSearching = false;
            if ((statusCode !== undefined && statusCode !== 200) || (errorString && errorString !== "") || !responseText) {
                var detail = (errorString && errorString !== "")
                    ? errorString
                    : (statusCode > 0 ? ("HTTP " + statusCode) : "Network error");
                matchDialog.results = [];
                matchDialog.errorMessage = "Failed to fetch match candidates (" + detail + ").";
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
        results = [];
        serverUrl = "";
        serverToken = "";
        ratingKey = "";
        initialThumb = "";
        errorMessage = "";
    }

    background: Rectangle {
        color: Theme.bgBase
        border.color: Theme.border
        radius: 8
    }

    Overlay.modal: Rectangle {
        color: Theme.scrimDark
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
                text: ""
                Accessible.name: "Close"
                implicitWidth: 32
                implicitHeight: 32
                hoverEnabled: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                contentItem: Item {
                    Canvas {
                        id: closeIcon
                        objectName: "matchDialogCloseIcon"
                        width: 12
                        height: 12
                        anchors.centerIn: parent

                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            ctx.strokeStyle = (closeBtn.hovered || closeBtn.visualFocus) ? Theme.accent : Theme.textSecondary
                            ctx.lineWidth = 2
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.moveTo(1, 1)
                            ctx.lineTo(width - 1, height - 1)
                            ctx.moveTo(width - 1, 1)
                            ctx.lineTo(1, height - 1)
                            ctx.stroke()
                        }

                        Connections {
                            target: closeBtn
                            function onHoveredChanged() { closeIcon.requestPaint() }
                            function onVisualFocusChanged() { closeIcon.requestPaint() }
                        }
                    }
                }
                background: Rectangle {
                    color: closeBtn.hovered ? Theme.bgHover : "transparent"
                    border.width: closeBtn.visualFocus ? 1.5 : 0
                    border.color: Theme.accent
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
                color: Theme.bgElevated
                radius: 4
                border.color: titleInput.activeFocus ? Theme.accent : Theme.border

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
                        color: Theme.textSecondary
                        font.pixelSize: 14
                        visible: parent.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 100
                height: 40
                color: Theme.bgElevated
                radius: 4
                border.color: yearInput.activeFocus ? Theme.accent : Theme.border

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
                        color: Theme.textSecondary
                        font.pixelSize: 14
                        visible: parent.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            FlexButton {
                id: searchBtn
                objectName: "matchSearchButton"
                variant: "primary"
                text: "Search"
                enabled: !matchDialog.isSearching
                minWidth: 96
                font.pixelSize: 14
                onClicked: matchDialog.searchMatches(true)
            }
        }

        Text {
            id: statusText
            objectName: "matchStatusText"
            Layout.fillWidth: true
            visible: matchDialog.isSearching || matchDialog.errorMessage !== ""
            text: matchDialog.isSearching ? "Searching..." : matchDialog.errorMessage
            color: matchDialog.isSearching ? Theme.textSecondary : Theme.danger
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
                    color: parent.hovered ? Theme.bgHover : Theme.bgSurface
                    border.color: parent.hovered ? Theme.accent : Theme.borderSubtle
                    radius: 6
                }

                contentItem: RowLayout {
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 76
                        color: Theme.bgElevated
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
                            color: Theme.textSecondary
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
                    var dlg = matchDialog;
                    try {
                        dlg.matchSelected(guid, name, yr);
                    } finally {
                        dlg.close();
                    }
                }
            }
        }
    }
}
