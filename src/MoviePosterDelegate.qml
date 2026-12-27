import QtQuick
import QtQuick.Controls.Basic

Item {
    component PosterMenuItem: MenuItem {
        id: menuItemRoot
        property color textColor: "#E5A00D"
        property bool isDimmed: false
        leftPadding: 12
        rightPadding: 12
        height: visible ? implicitHeight : 0
        Accessible.name: text
        HoverHandler {
            cursorShape: menuItemRoot.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
        contentItem: Text {
            text: menuItemRoot.text
            color: menuItemRoot.isDimmed ? "#777777" : menuItemRoot.textColor
            font.pixelSize: 16
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            color: (menuItemRoot.enabled && menuItemRoot.down) ? "#111111"
                 : ((menuItemRoot.enabled && menuItemRoot.highlighted) ? "#333333" : "transparent")
            radius: 4
        }
    }
    // When true, UI elements sensitive to mouse hover (like the Three-Dots button)
    // are forced to be visible. This is essential for headless testing where
    // mouse movements are not always reliably processed by the compositor.
    property bool isTestMode: false
    property bool mIsWatched: (typeof model !== "undefined" && model !== null && model.isWatched !== undefined) ? model.isWatched : ((typeof isWatched !== "undefined") ? isWatched : false)
    property int mLeafCount: (typeof model !== "undefined" && model !== null && model.leafCount !== undefined) ? model.leafCount : ((typeof leafCount !== "undefined") ? leafCount : 0)
    property int mViewedLeafCount: (typeof model !== "undefined" && model !== null && model.viewedLeafCount !== undefined) ? model.viewedLeafCount : ((typeof viewedLeafCount !== "undefined") ? viewedLeafCount : 0)
    readonly property string mType: (typeof model !== "undefined" && model !== null && model.type !== undefined && model.type !== null) ? model.type : ((typeof type !== "undefined" && type !== null) ? type : "")
    readonly property string mRatingKey: (typeof model !== "undefined" && model !== null && model.ratingKey !== undefined && model.ratingKey !== null) ? model.ratingKey.toString() : ((typeof ratingKey !== "undefined" && ratingKey !== null) ? ratingKey.toString() : "")
    readonly property string mGuid: (typeof model !== "undefined" && model !== null && model.guid !== undefined && model.guid !== null) ? model.guid.toString() : ((typeof guid !== "undefined" && guid !== null) ? guid.toString() : "")
    readonly property string mTitle: (typeof model !== "undefined" && model !== null && model.title !== undefined && model.title !== null) ? model.title.toString() : ((typeof title !== "undefined" && title !== null) ? title.toString() : "")
    readonly property string mYear: (typeof model !== "undefined" && model !== null && model.year !== undefined && model.year > 0) ? model.year.toString() : ((typeof year !== "undefined" && year > 0) ? year.toString() : "")
    readonly property string mServerUrl: (typeof model !== "undefined" && model !== null && model.serverUrl !== undefined && model.serverUrl !== null) ? model.serverUrl.toString() : ((typeof serverUrl !== "undefined" && serverUrl !== null) ? serverUrl.toString() : "")
    readonly property string mServerToken: (typeof model !== "undefined" && model !== null && model.serverToken !== undefined && model.serverToken !== null) ? model.serverToken.toString() : ((typeof serverToken !== "undefined" && serverToken !== null) ? serverToken.toString() : "")
    readonly property string mThumbUrl: (typeof model !== "undefined" && model !== null && model.thumbUrl !== undefined && model.thumbUrl !== null) ? model.thumbUrl.toString() : ((typeof thumbUrl !== "undefined" && thumbUrl !== null) ? thumbUrl.toString() : "")
    readonly property bool mIsWatchable: root.mRatingKey !== "" && (root.mType === "movie" || root.mType === "episode" || root.mType === "show" || root.mType === "season")
    readonly property bool mIsMovie: root.mRatingKey !== "" && root.mType === "movie"
    readonly property bool mIsUnmatched: (typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.isUnmatchedGuid === "function")
        ? mainWindow.isUnmatchedGuid(root.mGuid)
        : (root.mGuid.indexOf("local://") === 0 || root.mGuid.indexOf("tv.plex.agents.none://") === 0 || root.mGuid.indexOf("com.plexapp.agents.none://") === 0)
    readonly property string mPendingKind: (typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.pendingMutationKind === "function")
        ? mainWindow.pendingMutationKind(root.mServerUrl, root.mRatingKey)
        : ""
    readonly property bool mIsMutating: root.mPendingKind !== ""

    id: root
    width: 200
    height: 300
    objectName: "movieItem"

    property color plexOrange: "#E5A00D"
    property alias contextMenu: contextMenu

    signal posterClicked()
    signal openCollection(string ratingKey, string serverUrl, string serverToken)
    signal openShow(string ratingKey, string serverUrl, string serverToken)
    signal playMedia(string title, string mediaUrl, int viewOffset, string ratingKey, int duration)
    signal openDetails(string ratingKey, string serverUrl, string serverToken)
    signal deleteCollectionRequested(string ratingKey, string serverUrl)
    signal editSmartCollectionRequested(string ratingKey, string title, string content, string serverUrl)
    signal openAlbum(string ratingKey, string serverUrl, string serverToken)
    signal openArtist(string ratingKey, string serverUrl, string serverToken)
    signal openPlaylist(string ratingKey, string serverUrl, string serverToken)
    signal setWatchedRequested(string ratingKey, bool watched, string serverUrl, string serverToken)
    signal unmatchRequested(string ratingKey, string serverUrl, string serverToken)
    signal matchDialogRequested(string ratingKey, string title, string year, string serverUrl, string serverToken, string thumbUrl)

    Rectangle {
        anchors.fill: parent
        color: "#2e2e2e"
        radius: 8
        clip: true

        Image {
            anchors.fill: parent
            property string rawUrl: (typeof model !== "undefined" && model.thumbUrl) !== undefined ? (typeof model !== "undefined" && model.thumbUrl) : thumbUrl
            source: rawUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: root.mIsMutating ? 0.65 : 1.0
        }

        TextMetrics {
            id: mutatingTextMetrics
            font: mutatingLabel.font
            text: mutatingLabel.text
        }

        Rectangle {
            id: posterMutatingOverlay
            objectName: "posterMutatingOverlay"
            anchors.centerIn: parent
            visible: root.mIsMutating
            z: 5
            color: "#CC141414"
            border.color: "#757575"
            border.width: 1
            radius: 8
            width: Math.min(root.width - 20, 46 + mutatingLabel.width)
            height: 34
            Accessible.role: Accessible.StaticText
            Accessible.name: root.mIsMutating ? mutatingLabel.text : ""

            Row {
                id: mutatingRow
                anchors.centerIn: parent
                spacing: 8

                BusyIndicator {
                    id: mutatingSpinner
                    objectName: "posterMutatingSpinner"
                    width: 18
                    height: 18
                    padding: 0
                    running: root.mIsMutating
                    anchors.verticalCenter: parent.verticalCenter

                    contentItem: Item {
                        implicitWidth: 18
                        implicitHeight: 18

                        Image {
                            id: mutatingSpinnerIcon
                            anchors.fill: parent
                            sourceSize.width: 18
                            sourceSize.height: 18
                            fillMode: Image.PreserveAspectFit
                            source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18' viewBox='0 0 18 18' fill='none'><path d='M9 2.5A6.5 6.5 0 1 1 2.5 9' stroke='%23E5A00D' stroke-width='2.4' stroke-linecap='round'/></svg>"
                        }

                        RotationAnimation {
                            target: mutatingSpinnerIcon
                            from: 0
                            to: 360
                            duration: 900
                            running: mutatingSpinner.running
                            loops: Animation.Infinite
                        }
                    }
                }

                Text {
                    id: mutatingLabel
                    objectName: "posterMutatingLabel"
                    text: root.mPendingKind === "watched" ? "Updating..." : (root.mPendingKind === "unmatch" ? "Unmatching..." : (root.mPendingKind === "match" ? "Matching..." : ""))
                    width: Math.min(Math.ceil(Math.max(mutatingTextMetrics.boundingRect.width, mutatingTextMetrics.advanceWidth)) + 2, Math.max(0, root.width - 66))
                    elide: Text.ElideRight
                    color: "#E5A00D"
                    font.pixelSize: 13
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        Rectangle {
            id: titleRect
            anchors.bottom: parent.bottom
            width: parent.width
            height: {
                var mType = (typeof model !== "undefined" && model.type !== undefined) ? model.type : type
                return (mType === "show" || mType === "season" || mType === "album") ? 50 : 40
            }
            color: "#cc000000"

            Column {
                anchors.centerIn: parent
                width: parent.width - 10
                
                Text {
                    id: posterTitleText
                    objectName: "posterTitle"
                    width: parent.width
                    text: {
                        var mType = (typeof model !== "undefined" && model.type !== undefined) ? model.type : type
                        var mTitle = (typeof model !== "undefined" && model.title !== undefined) ? model.title : title
                        if (mType === "episode" && (typeof model !== "undefined" && model.grandparentTitle)) {
                            return (typeof model !== "undefined" && model.grandparentTitle) + " - S" + (typeof model !== "undefined" && model.parentIndex)
                        }
                        if (mType === "album") {
                            var mParentTitle = (typeof model !== "undefined" && model.parentTitle !== undefined) ? model.parentTitle : ""
                            return mParentTitle !== "" ? mParentTitle : mTitle
                        }
                        if (mType === "playlist") {
                            var mDuration = (typeof model !== "undefined" && model.duration !== undefined) ? model.duration : ((typeof duration !== "undefined") ? duration : 0)
                            if (mDuration > 0) {
                                var totalMinutes = Math.floor(mDuration / 60000);
                                var hours = Math.floor(totalMinutes / 60);
                                var minutes = totalMinutes % 60;
                                var durStr = hours > 0 ? (hours + "h" + minutes + "min") : (minutes + "min");
                                return mTitle + " - " + durStr;
                            }
                        }
                        return mType === "season" && (typeof model !== "undefined" && model.parentTitle) ? (typeof model !== "undefined" && model.parentTitle) : mTitle
                    }
                    color: "white"
                    font.pixelSize: 14
                    font.bold: true
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                    horizontalAlignment: Text.AlignHCenter
                }
                
                Text {
                    objectName: "posterSubTitle"
                    width: parent.width
                    text: {
                        var mType = (typeof model !== "undefined" && model.type !== undefined) ? model.type : type
                        var mTitle = (typeof model !== "undefined" && model.title !== undefined) ? model.title : title
                        if (mType === "episode") {
                            return mTitle + " - E" + (typeof model !== "undefined" && model.index)
                        }
                        if (mType === "album") {
                            var mParentTitle = (typeof model !== "undefined" && model.parentTitle !== undefined) ? model.parentTitle : ""
                            var mYear = (typeof model !== "undefined" && model.year !== undefined) ? model.year : 0
                            var line2 = mParentTitle !== "" ? mTitle : ""
                            if (line2 !== "" && mYear > 0) {
                                line2 += " (" + mYear + ")"
                            } else if (line2 === "" && mYear > 0) {
                                line2 = mTitle + " (" + mYear + ")"
                            }
                            return line2
                        }
                        return mType === "season" ? mTitle : (mType === "show" ? model.childCount + " Season" + (model.childCount !== 1 ? "s" : "") : "")
                    }
                    color: "gray"
                    font.pixelSize: 12
                    visible: text !== ""
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                height: 4
                width: ((typeof model !== "undefined" && model.duration) > 0 && (typeof model !== "undefined" && model.viewOffset) > 0) ? ((typeof model !== "undefined" && model.viewOffset) / (typeof model !== "undefined" && model.duration)) * parent.width : 0
                color: plexOrange
                visible: width > 0
            }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 10
            width: episodeCountText.width + 12
            height: 24
            radius: 4
            color: "#b3000000"
            visible: {
                var mType = ""
                try { if (model && model.type !== undefined) mType = model.type; else mType = type; } catch(e) { mType = type; }
                return ((mType === "show" || mType === "season") || mType === "playlist") && root.mLeafCount > 0
            }

            Text {
                id: episodeCountText
                objectName: "episodeCountText"
                anchors.centerIn: parent
                text: {
                    var mType = ""
                    try { if (model && model.type !== undefined) mType = model.type; else mType = type; } catch(e) { mType = type; }
                    if (mType === "playlist") return root.mLeafCount.toString()
                    return root.mViewedLeafCount + "/" + root.mLeafCount
                }
                color: "white"
                font.pixelSize: 14
                font.bold: true
            }
        }

        Rectangle {
            objectName: "watchedCheckmark"
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 10
            width: 24
            height: 24
            radius: 12
            color: plexOrange
            visible: root.mIsWatched

            Text {
                anchors.centerIn: parent
                text: "✓"
                color: "white"
                font.pixelSize: 16
                font.bold: true
            }
        }


    }
    
    function resolvedCopyTitle() {
        var mType = (typeof model !== "undefined" && model.type !== undefined) ? model.type : type;
        var mTitle = (typeof model !== "undefined" && model.title !== undefined) ? model.title : title;
        var mParentTitle = (typeof model !== "undefined" && model.parentTitle !== undefined) ? model.parentTitle : "";
        var mGrandparentTitle = (typeof model !== "undefined" && model.grandparentTitle !== undefined) ? model.grandparentTitle : "";
        if (mType === "episode" && mGrandparentTitle) {
            var mParentIdx = (typeof model !== "undefined" && model.parentIndex !== undefined) ? model.parentIndex : "";
            var mIdx = (typeof model !== "undefined" && model.index !== undefined) ? model.index : "";
            if (mParentIdx !== null && mParentIdx !== "" && mIdx !== null && mIdx !== "") {
                return mGrandparentTitle + " - S" + mParentIdx + " E" + mIdx + " - " + mTitle;
            }
            return mGrandparentTitle + " - " + mTitle;
        }
        if (mType === "season" && mParentTitle) {
            return mParentTitle + " - " + mTitle;
        }
        return mTitle;
    }

    Menu {
        id: contextMenu
        objectName: "contextMenu"
        background: Rectangle {
            implicitWidth: 200
            color: "#222222"
            radius: 4
            border.color: "#757575"
        }


        PosterMenuItem {
            id: detailsMenuItem
            text: "Details"
            objectName: "detailsMenuItem"
            visible: root.mType !== "collection"
            enabled: visible
            onTriggered: {
                root.openDetails(root.mRatingKey, root.mServerUrl, root.mServerToken)
            }
        }

        PosterMenuItem {
            id: toggleWatchedMenuItem
            objectName: "toggleWatchedMenuItem"
            text: root.mPendingKind === "watched" ? "Updating..." : (root.mIsWatched ? "Mark Unwatched" : "Mark Watched")
            visible: root.mIsWatchable
            enabled: visible && !root.mIsMutating
            isDimmed: root.mIsMutating
            Accessible.name: root.mPendingKind === "watched" ? "Updating watched status" : toggleWatchedMenuItem.text
            onTriggered: {
                root.setWatchedRequested(root.mRatingKey, !root.mIsWatched, root.mServerUrl, root.mServerToken)
            }
        }
        
        PosterMenuItem {
            id: editFilterMenuItem
            text: "Edit Filter"
            objectName: "editFilterMenuItem"
            visible: {
                var mSmart = (typeof model !== "undefined" && model !== null && model.smart !== undefined) ? model.smart : ((typeof smart !== "undefined") ? smart : false)
                var isGlobal = (root.mServerToken === "" || (typeof appSettings !== "undefined" && root.mServerToken === appSettings.token))
                return root.mType === "collection" && mSmart && isGlobal
            }
            enabled: visible
            onTriggered: {
                var mContent = (typeof model !== "undefined" && model !== null && model.content !== undefined) ? model.content : ((typeof content !== "undefined") ? content : "")
                console.warn('Firing editSmartCollectionRequested for ' + root.mRatingKey + ' with content ' + mContent);
                root.editSmartCollectionRequested(root.mRatingKey, root.mTitle, mContent, root.mServerUrl)
            }
        }
        
        PosterMenuItem {
            id: copyTitleMenuItem
            objectName: "copyTitleMenuItem"
            text: "Copy Title"
            onTriggered: {
                if (typeof mainWindow !== "undefined" && mainWindow && mainWindow.copyToClipboard) {
                    mainWindow.copyToClipboard(root.resolvedCopyTitle());
                }
            }
        }

        MenuSeparator {
            id: destructiveMenuSeparator
            objectName: "destructiveMenuSeparator"
            visible: toggleMatchMenuItem.visible || deleteCollectionMenuItem.visible
            enabled: false
            height: visible ? 9 : 0
            topPadding: visible ? 4 : 0
            bottomPadding: visible ? 4 : 0
            leftPadding: 8
            rightPadding: 8
            contentItem: Rectangle {
                implicitHeight: 1
                color: "#444444"
            }
        }

        PosterMenuItem {
            id: toggleMatchMenuItem
            objectName: "toggleMatchMenuItem"
            text: root.mPendingKind === "unmatch" ? "Unmatching..." : (root.mPendingKind === "match" ? "Matching..." : (root.mIsUnmatched ? "Match" : "Unmatch"))
            visible: root.mIsMovie
            enabled: visible && !root.mIsMutating
            isDimmed: root.mIsMutating
            textColor: root.mIsUnmatched ? "#E5A00D" : "#FF6B6B"
            Accessible.name: root.mPendingKind === "unmatch" ? "Unmatching movie" : (root.mPendingKind === "match" ? "Matching movie" : toggleMatchMenuItem.text)
            onTriggered: {
                if (root.mIsUnmatched) {
                    root.matchDialogRequested(root.mRatingKey, root.mTitle, root.mYear, root.mServerUrl, root.mServerToken, root.mThumbUrl)
                } else {
                    root.unmatchRequested(root.mRatingKey, root.mServerUrl, root.mServerToken)
                }
            }
        }

        PosterMenuItem {
            id: deleteCollectionMenuItem
            text: "Delete Collection"
            objectName: "deleteCollectionMenuItem"
            visible: {
                var isGlobal = (root.mServerToken === "" || (typeof appSettings !== "undefined" && root.mServerToken === appSettings.token))
                return root.mType === "collection" && isGlobal
            }
            enabled: visible
            textColor: "#FF6B6B"
            onTriggered: {
                root.deleteCollectionRequested(root.mRatingKey, root.mServerUrl)
            }
        }
    }

    ToolTip {
        id: posterToolTip
        objectName: "posterToolTip"
        parent: Overlay.overlay
        z: 1000
        x: posterMouseArea.mapToItem(null, posterMouseArea.mouseX, posterMouseArea.mouseY).x + 15
        y: posterMouseArea.mapToItem(null, posterMouseArea.mouseX, posterMouseArea.mouseY).y + 15
        visible: posterMouseArea.containsMouse && posterMouseArea.mouseY >= (root.height - titleRect.height)
        delay: 500
        text: posterTitleText.text
        
        padding: 10
        width: toolTipText.implicitWidth + leftPadding + rightPadding
        height: toolTipText.implicitHeight + topPadding + bottomPadding

        contentItem: Text {
            id: toolTipText
            objectName: "posterToolTipContent"
            text: posterToolTip.text
            color: plexOrange
            font.pixelSize: 14
            font.bold: true
            wrapMode: Text.NoWrap
        }
        
        background: Rectangle {
            anchors.fill: parent
            color: "black"
            radius: 4
            border.color: "#444444"
            border.width: 1
        }
    }

    MouseArea {
        id: posterMouseArea
        objectName: "posterMouseArea"
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: parent.scale = 1.05
        onExited: parent.scale = 1.0
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
                contextMenu.popup(posterMouseArea, mouse.x, mouse.y)
                return
            }
            root.posterClicked()
            
            try {
                var mType = ""
                if (typeof model !== "undefined" && (typeof model !== "undefined" && model.type !== undefined)) mType = model.type
                else if (typeof type !== "undefined") mType = type
                console.warn("MoviePosterDelegate clicked! Resolved mType is: " + mType);
                
                var mRatingKey = ""
                if (typeof model !== "undefined" && (typeof model !== "undefined" && model.ratingKey) !== undefined) mRatingKey = (typeof model !== "undefined" && model.ratingKey)
                else if (typeof ratingKey !== "undefined") mRatingKey = ratingKey
                
                var mTitle = ""
                if (typeof model !== "undefined" && (typeof model !== "undefined" && model.title !== undefined)) mTitle = model.title
                else if (typeof title !== "undefined") mTitle = title
                
                var mMediaUrl = ""
                if (typeof model !== "undefined" && model.mediaUrl !== undefined) mMediaUrl = model.mediaUrl
                else if (typeof mediaUrl !== "undefined") mMediaUrl = mediaUrl
                
                var mViewOffset = 0
                if (typeof model !== "undefined" && (typeof model !== "undefined" && model.viewOffset) !== undefined) mViewOffset = (typeof model !== "undefined" && model.viewOffset)
                else if (typeof viewOffset !== "undefined") mViewOffset = viewOffset
                
                var mServerUrl = ""
                if (typeof model !== "undefined" && model.serverUrl !== undefined) mServerUrl = model.serverUrl
                else if (typeof serverUrl !== "undefined") mServerUrl = serverUrl
                
                var mServerToken = ""
                if (typeof model !== "undefined" && model.serverToken !== undefined) mServerToken = model.serverToken
                else if (typeof serverToken !== "undefined") mServerToken = serverToken
                
                console.log("MoviePoster clicked! mType=" + mType + " mRatingKey=" + mRatingKey + " mServerUrl=" + mServerUrl + " token: " + (mServerToken ? "custom" : "none"))
                
                if (mType === "collection") {
                    root.openCollection(mRatingKey, mServerUrl, mServerToken)
                } else if (mType === "show" || mType === "season") {
                    root.openShow(mRatingKey, mServerUrl, mServerToken)
                } else if (mType === "artist") {
                    root.openArtist(mRatingKey, mServerUrl, mServerToken)
                } else if (mType === "album") {
                    root.openAlbum(mRatingKey, mServerUrl, mServerToken)
                } else if (mType === "playlist") {
                    root.openPlaylist(mRatingKey, mServerUrl, mServerToken)
                } else {
                    root.openDetails(mRatingKey, mServerUrl, mServerToken)
                }
            } catch(e) {
                console.log("Error in poster click:", e)
            }
        }
    }

    Rectangle {
        id: threeDotsButton
        objectName: "threeDotsButton"
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: 10
        width: 32
        height: 32
        radius: 16
        color: "#88000000"
        border.color: "transparent"
        visible: isTestMode ? true : (posterMouseArea.containsMouse || contextMenu.opened || threeDotsMouseArea.containsMouse)
        
        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -3
            text: "⋮"
            color: "white"
            font.pixelSize: 20
            font.bold: true
        }

        MouseArea {
            id: threeDotsMouseArea
            objectName: "threeDotsMouseArea"
            anchors.fill: parent
            hoverEnabled: true
            onEntered: parent.color = "#E5A00D"
            onExited: parent.color = "#88000000"
            onClicked: function(mouse) {
                contextMenu.popup(threeDotsButton, 0, threeDotsButton.height)
            }
        }
    }
    
    Behavior on scale {
        NumberAnimation { duration: 150 }
    }
}
