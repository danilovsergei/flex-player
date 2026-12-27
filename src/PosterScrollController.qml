import QtQuick
import QtQuick.Window

Item {
    id: root
    objectName: "posterScrollController"
    visible: false

    property var targetFlickable: null
    property int speedPxPerSec: 1200
    property int minSpeedPxPerSec: 300
    property int maxSpeedPxPerSec: 4000
    property int defaultSpeedPxPerSec: 1200
    property int defaultStepPx: 330
    property int holdDelayMs: 200
    property int tickIntervalMs: 16
    property var blockedCheck: null

    readonly property int effectiveSpeedPxPerSec: {
        var raw = root.speedPxPerSec;
        if (raw <= 0) raw = root.defaultSpeedPxPerSec;
        return Math.max(root.minSpeedPxPerSec, Math.min(root.maxSpeedPxPerSec, Math.round(raw)));
    }
    readonly property int activeDirection: root._activeDirection
    readonly property bool isHolding: holdScrollTimer.running

    property int _activeDirection: 0
    property real _lastTickMs: 0

    onEnabledChanged: {
        if (!root.enabled) root.stop();
    }

    onTargetFlickableChanged: {
        root.stop();
    }

    function stop() {
        holdDelayTimer.stop();
        holdScrollTimer.stop();
        root._activeDirection = 0;
        root._lastTickMs = 0;
    }

    function isInteractiveInputItem(item) {
        if (!item || !item.visible) return false;
        if (item.readOnly !== undefined) return true;
        if (item.popup !== undefined) return true;
        if (item.from !== undefined && item.to !== undefined) return true;
        return false;
    }

    function canHandleScroll() {
        if (!root.enabled || !root.targetFlickable) return false;
        if (typeof root.blockedCheck === "function" && root.blockedCheck()) return false;
        var win = root.targetFlickable.Window ? root.targetFlickable.Window.window : null;
        if (!win) win = root.Window ? root.Window.window : null;
        if (win && root.isInteractiveInputItem(win.activeFocusItem)) return false;
        return true;
    }

    function stepSizeForTarget() {
        var flick = root.targetFlickable;
        if (flick && flick.cellHeight !== undefined && flick.cellHeight > 0) {
            return flick.cellHeight;
        }
        return root.defaultStepPx;
    }

    function scrollBy(deltaPx) {
        var flick = root.targetFlickable;
        if (!flick || !deltaPx) return;
        if (typeof flick.cancelFlick === "function") flick.cancelFlick();
        var originY = flick.originY !== undefined ? flick.originY : 0;
        var minY = originY - (flick.topMargin || 0);
        var maxY = Math.max(minY, originY + (flick.contentHeight || 0) + (flick.bottomMargin || 0) - (flick.height || 0));
        var nextY = Math.max(minY, Math.min(maxY, (flick.contentY || 0) + deltaPx));
        flick.contentY = nextY;
    }

    function handleKeyPress(event) {
        if (!event) return false;
        if (event.key !== Qt.Key_Down && event.key !== Qt.Key_Up) return false;
        if (event.modifiers !== Qt.NoModifier) return false;
        if (!root.canHandleScroll()) return false;

        var dir = event.key === Qt.Key_Down ? 1 : -1;
        event.accepted = true;
        if (event.isAutoRepeat) return true;

        root.stop();
        root._activeDirection = dir;
        root.scrollBy(dir * root.stepSizeForTarget());
        holdDelayTimer.restart();
        return true;
    }

    function handleKeyRelease(event) {
        if (!event) return false;
        if (event.key !== Qt.Key_Down && event.key !== Qt.Key_Up) return false;
        var dir = event.key === Qt.Key_Down ? 1 : -1;
        if (root._activeDirection === 0 || dir !== root._activeDirection) return false;
        if (event.isAutoRepeat) {
            event.accepted = true;
            return true;
        }
        root.stop();
        event.accepted = true;
        return true;
    }

    function advanceTick(nowMs) {
        if (root._activeDirection === 0 || !root.canHandleScroll()) {
            root.stop();
            return;
        }
        var ts = (nowMs !== undefined && nowMs !== null) ? nowMs : Date.now();
        if (root._lastTickMs <= 0 || ts <= root._lastTickMs) {
            root._lastTickMs = ts;
            return;
        }
        var dtMs = Math.min(100, ts - root._lastTickMs);
        root._lastTickMs = ts;
        root.scrollBy(root._activeDirection * root.effectiveSpeedPxPerSec * dtMs / 1000.0);
    }

    Timer {
        id: holdDelayTimer
        interval: root.holdDelayMs
        repeat: false
        onTriggered: {
            if (root._activeDirection === 0 || !root.canHandleScroll()) {
                root.stop();
                return;
            }
            root._lastTickMs = Date.now();
            holdScrollTimer.start();
        }
    }

    Timer {
        id: holdScrollTimer
        interval: root.tickIntervalMs
        repeat: true
        onTriggered: root.advanceTick(Date.now())
    }
}
