import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Window
import "Theme.js" as Theme

Button {
    id: control

    property string copyText: ""
    property string tooltipText: "Copy title"
    property int feedbackDurationMs: 1500
    readonly property bool copied: copiedTimer.running

    readonly property string iconColorEncoded: {
        if (!control.enabled) return "%23666666";
        if (control.copied) return "%234CAF50";
        return control.hovered ? "%23E5A00D" : "%23CCCCCC";
    }

    signal textCopied(string copiedText)

    enabled: copyText !== ""
    hoverEnabled: true
    implicitWidth: 36
    implicitHeight: 36
    padding: 0

    Accessible.role: Accessible.Button
    Accessible.name: control.copied ? "Copied" : control.tooltipText

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    background: Rectangle {
        radius: 6
        color: {
            if (!control.enabled) return Theme.bgSurface;
            if (control.pressed) return Theme.bgSurface;
            return control.hovered ? "#363636" : "#262626";
        }
        border.width: control.visualFocus ? 2 : 1
        border.color: {
            if (control.visualFocus) return "white";
            if (!control.enabled) return Theme.borderSubtle;
            if (control.copied) return Theme.success;
            return control.hovered ? Theme.accent : Theme.borderStrong;
        }
    }

    contentItem: Item {
        Image {
            id: copyIcon
            objectName: "copyButtonIcon"
            anchors.centerIn: parent
            width: 18
            height: 18
            sourceSize.width: 18
            sourceSize.height: 18
            fillMode: Image.PreserveAspectFit
            source: control.copied
                ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18' viewBox='0 0 24 24' fill='none' stroke='" + control.iconColorEncoded + "' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><polyline points='20 6 9 17 4 12'></polyline></svg>"
                : "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18' viewBox='0 0 24 24' fill='none' stroke='" + control.iconColorEncoded + "' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'><rect x='9' y='9' width='13' height='13' rx='2' ry='2'></rect><path d='M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1'></path></svg>"
        }
    }

    Timer {
        id: copiedTimer
        interval: control.feedbackDurationMs
        repeat: false
    }

    onCopyTextChanged: copiedTimer.stop()

    onVisibleChanged: {
        if (!visible) copiedTimer.stop();
    }

    onClicked: {
        if (control.copyText === "") return;
        var win = control.Window ? control.Window.window : null;
        var copiedOk = false;
        if (win && typeof win.copyToClipboard === "function") {
            copiedOk = win.copyToClipboard(control.copyText, false);
        } else if (typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.copyToClipboard === "function") {
            copiedOk = mainWindow.copyToClipboard(control.copyText, false);
        }
        if (!copiedOk) return;
        copiedTimer.restart();
        control.textCopied(control.copyText);
    }

    ToolTip {
        id: copyTip
        visible: control.visible && control.enabled && (control.hovered || control.visualFocus || control.copied)
        delay: control.copied ? 0 : 400
        text: control.copied ? "Copied!" : control.tooltipText
        contentItem: Text {
            objectName: "passiveToolTipContent"
            text: copyTip.text
            color: control.copied ? Theme.success : Theme.accent
            font.pixelSize: 13
            font.bold: true
        }
        background: Rectangle {
            color: "#1a1a1a"
            radius: 4
            border.color: Theme.borderStrong
            border.width: 1
        }
    }
}
