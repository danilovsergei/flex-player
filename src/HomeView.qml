import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import flex.plex 1.0
import "Theme.js" as Theme

ScrollView {
    implicitWidth: 1280
    implicitHeight: 720
    id: root
    objectName: "homeView"
    clip: true
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

    property var rootApp
    property var homeLibrariesList
    property string enabledLibraries: "{}"
    property Component movieDelegate
    property color plexOrange: Theme.accent
    readonly property var scrollFlickable: root.contentItem


    property var _pendingRails: []

    signal openSettingsRequested()
    signal railRefreshCompleted()

    function notifyRailLoaded(rail, isLatest) {
        if (!isLatest || !rail) return;
        var idx = root._pendingRails.indexOf(rail);
        if (idx === -1) return;
        var next = root._pendingRails.slice();
        next.splice(idx, 1);
        root._pendingRails = next;
        if (next.length === 0) {
            root.railRefreshCompleted();
        }
    }

    Connections {
        target: rootApp && rootApp.controller ? rootApp.controller : null
        function onHomeContentRefreshRequested() {
            var pending = [];
            // qmllint disable missing-property
            for (var i = 0; i < continueWatchingRepeater.count; i++) {
                var cw = continueWatchingRepeater.itemAt(i);
                if (cw && typeof cw.refresh === "function" && cw.refresh()) pending.push(cw);
            }
            for (var j = 0; j < libraryRepeater.count; j++) {
                var lib = libraryRepeater.itemAt(j);
                if (lib && typeof lib.refresh === "function" && lib.refresh()) pending.push(lib);
            }
            // qmllint enable missing-property
            root._pendingRails = pending;
            if (pending.length === 0) {
                root.railRefreshCompleted();
            }
        }
        function onContinueWatchingRefreshRequested() {
            // qmllint disable missing-property
            for (var i = 0; i < continueWatchingRepeater.count; i++) {
                var cw = continueWatchingRepeater.itemAt(i);
                if (cw && typeof cw.refresh === "function") cw.refresh();
            }
            // qmllint enable missing-property
        }
    }

    ColumnLayout {
        objectName: "homeContentColumn"
        width: root.width
        spacing: 20

        FlexWheelHandler {
            objectName: "homeWheelHandler"
            parent: root.contentItem
            appSettings: root.rootApp ? root.rootApp.appSettings : null
        }

        Item {
            id: emptyStateView
            objectName: "emptyStateView"
            Layout.fillWidth: true
            Layout.preferredHeight: 300
            visible: {
                if (!root.enabledLibraries) return true;
                var libs = [];
                try {
                    libs = JSON.parse(root.enabledLibraries);
                } catch(e) {
                    console.warn("HomeView: failed to parse enabledLibraries:", e);
                }
                if (!libs || typeof libs !== "object") return true;
                return Object.keys(libs).length === 0;
            }

            Column {
                anchors.centerIn: parent
                spacing: 20
                Text {
                    text: "Welcome to Flex Player"
                    color: Theme.textPrimary
                    font.pixelSize: 32
                    font.bold: true
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                Text {
                    text: "Please enable some libraries in settings to get started."
                    color: Theme.textMuted
                    font.pixelSize: 18
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                FlexButton {
                    objectName: "emptyStateOpenSettingsButton"
                    variant: "primary"
                    text: "Open Settings"
                    minWidth: 160
                    anchors.horizontalCenter: parent.horizontalCenter
                    onClicked: root.openSettingsRequested()
                }
            }
        }

        // Continue Watching Section
        Repeater {
            id: continueWatchingRepeater
            objectName: "continueWatchingRepeater"
            model: rootApp && rootApp.controller ? rootApp.controller.activeServersList : []
            delegate: ContinueWatchingRail {
                id: cwRail
                serverName: modelData.serverName || ""
                serverUrl: modelData.serverUrl
                serverToken: (typeof modelData.serverToken !== 'undefined' && modelData.serverToken !== null) ? modelData.serverToken : ""
                rootApp: root.rootApp
                movieDelegate: root.movieDelegate
                Layout.fillWidth: true
                Layout.preferredHeight: hasItems ? 400 : 0
                visible: !emptyStateView.visible && hasItems
                onRailLoaded: function(isLatest) {
                    root.notifyRailLoaded(cwRail, isLatest);
                }
            }
        }

        // Individual Library Rails
        Repeater {
            id: libraryRepeater
            objectName: "libraryRepeater"
            model: root.homeLibrariesList
            delegate: LibraryRail {
                id: libRail
                libraryTitle: modelData.title + (modelData.serverName ? " (" + modelData.serverName + ")" : "")
                libraryId: modelData.id
                libraryType: modelData.type
                serverName: modelData.serverName || ""
                serverUrl: (typeof modelData.serverUrl !== 'undefined' && modelData.serverUrl !== null) ? modelData.serverUrl : ""
                serverToken: (typeof modelData.serverToken !== 'undefined' && modelData.serverToken !== null) ? modelData.serverToken : ""
                rootApp: root.rootApp
                movieDelegate: root.movieDelegate
                Layout.fillWidth: true
                Layout.preferredHeight: hasItems ? 400 : 0
                visible: !emptyStateView.visible && hasItems
                onRailLoaded: function(isLatest) {
                    root.notifyRailLoaded(libRail, isLatest);
                }
            }
        }
        
        Item { Layout.fillHeight: true }
    }
}
