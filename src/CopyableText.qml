import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Window
import "Theme.js" as Theme

TextEdit {
    id: root

    property bool copyEnabled: true
    property string copyText: ""

    readOnly: true
    textFormat: TextEdit.PlainText
    selectByMouse: root.copyEnabled
    activeFocusOnTab: root.copyEnabled && root.text !== ""
    selectionColor: Theme.accent
    selectedTextColor: "#111111"
    wrapMode: TextEdit.WordWrap
    topPadding: 0
    bottomPadding: 0
    leftPadding: 0
    rightPadding: 0

    Accessible.role: Accessible.StaticText
    Accessible.name: root.text

    property bool _menuOpening: false
    property int _menuSelStart: 0
    property int _menuSelEnd: 0
    property string _menuSelectedSnapshot: ""

    signal textCopied(string copiedText)

    function resetSelectionAndMenu() {
        root._menuOpening = false;
        if (copyContextMenu.opened) copyContextMenu.close();
        root.deselect();
        root._menuSelStart = 0;
        root._menuSelEnd = 0;
        root._menuSelectedSnapshot = "";
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        color: "transparent"
        radius: 4
        border.width: 1
        border.color: Theme.accent
        visible: root.activeFocus && root.activeFocusOnTab && root.copyEnabled && root.text !== ""
    }

    HoverHandler {
        enabled: root.copyEnabled && root.text !== ""
        cursorShape: Qt.IBeamCursor
    }

    onTextChanged: root.resetSelectionAndMenu()

    onCopyTextChanged: root.resetSelectionAndMenu()

    onCopyEnabledChanged: {
        if (!copyEnabled) root.resetSelectionAndMenu();
    }

    onVisibleChanged: {
        if (!visible) root.resetSelectionAndMenu();
    }

    Keys.onEscapePressed: {
        root.deselect();
        root.focus = false;
    }

    Keys.onPressed: function(event) {
        if (event.matches(StandardKey.Copy)) {
            if (root.copySelectionOrAll()) {
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            if (root.copyEnabled && root.text !== "") {
                root._menuSelStart = root.selectionStart;
                root._menuSelEnd = root.selectionEnd;
                root._menuSelectedSnapshot = root.selectedText;
                root._menuOpening = true;
                copyContextMenu.popup(0, root.height);
                event.accepted = true;
            }
        }
    }

    onActiveFocusChanged: {
        if (!activeFocus && !copyContextMenu.opened && !root._menuOpening) {
            root.deselect();
        }
    }

    function copySelectionOrAll(overrideText) {
        if (!root.copyEnabled || !root.text || root.text === "") return false;
        var hasOverride = typeof overrideText === "string" && overrideText !== "";
        var hadSelection = root.selectedText !== "";
        var fallbackText = root.copyText !== "" ? root.copyText : root.text;
        var copied = hasOverride ? overrideText : (hadSelection ? root.selectedText : fallbackText);
        var win = root.Window ? root.Window.window : null;
        var copiedOk = false;
        if (win && typeof win.copyToClipboard === "function") {
            copiedOk = win.copyToClipboard(copied, true);
        } else if (typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.copyToClipboard === "function") {
            copiedOk = mainWindow.copyToClipboard(copied, true);
        } else if (copied === root.text || hadSelection) {
            if (hadSelection) {
                root.copy();
            } else {
                root.selectAll();
                root.copy();
                root.deselect();
            }
            copiedOk = true;
        }
        if (!copiedOk) return false;
        root.textCopied(copied);
        return true;
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.copyEnabled && root.text !== ""
        acceptedButtons: Qt.RightButton
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
                root._menuSelStart = root.selectionStart;
                root._menuSelEnd = root.selectionEnd;
                root._menuSelectedSnapshot = root.selectedText;
                root._menuOpening = true;
                copyContextMenu.popup();
            }
        }
    }

    Menu {
        id: copyContextMenu
        objectName: "copyContextMenu"

        onOpened: {
            root._menuOpening = false;
            if (root._menuSelStart !== root._menuSelEnd && root.selectedText === "") {
                root.select(root._menuSelStart, root._menuSelEnd);
            }
        }

        onClosed: {
            root._menuOpening = false;
            if (!root.activeFocus) {
                root.deselect();
            }
            root._menuSelStart = 0;
            root._menuSelEnd = 0;
        }

        background: Rectangle {
            implicitWidth: 140
            implicitHeight: 36
            color: "#222222"
            radius: 4
            border.color: "#757575"
            border.width: 1
        }

        MenuItem {
            objectName: "copyTextMenuItem"
            text: "Copy"
            contentItem: Text {
                text: parent.text
                color: Theme.accent
                font.pixelSize: 16
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: parent.highlighted ? "#333333" : "transparent"
                radius: 4
            }
            onTriggered: {
                var snap = root._menuSelectedSnapshot;
                root._menuSelectedSnapshot = "";
                if (root.selectedText === "" && snap !== "") {
                    root.copySelectionOrAll(snap);
                } else {
                    if (root.selectedText === "" && root._menuSelStart !== root._menuSelEnd) {
                        root.select(root._menuSelStart, root._menuSelEnd);
                    }
                    root.copySelectionOrAll();
                }
            }
        }
    }
}
