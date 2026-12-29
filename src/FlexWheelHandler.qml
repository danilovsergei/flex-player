import QtQuick

WheelHandler {
    id: root
    objectName: "flexWheelHandler"

    // Qt 6 Flickable reparents WheelHandler into contentItem, whose parent is the Flickable.
    property var targetFlickable: {
        var p = root.parent;
        // qmllint disable missing-property
        if (p && p.contentY !== undefined) return p;
        if (p && p.parent && p.parent.contentY !== undefined) return p.parent;
        // qmllint enable missing-property
        return null;
    }
    property var appSettings: null
    property int speedPxPerSec: root.appSettings ? root.appSettings.posterScrollSpeed : root.defaultSpeedPxPerSec
    property int minSpeedPxPerSec: root.appSettings ? root.appSettings.minPosterScrollSpeed : 300
    property int maxSpeedPxPerSec: root.appSettings ? root.appSettings.maxPosterScrollSpeed : 4000
    property int defaultSpeedPxPerSec: root.appSettings ? root.appSettings.defaultPosterScrollSpeed : 1200
    property real wheelNotchSeconds: root.appSettings ? root.appSettings.wheelNotchSeconds : 0.2
    property real touchpadBaselinePxPerSec: 1200.0

    readonly property int effectiveSpeedPxPerSec: {
        var raw = root.speedPxPerSec;
        if (raw <= 0) raw = root.defaultSpeedPxPerSec;
        return Math.max(root.minSpeedPxPerSec, Math.min(root.maxSpeedPxPerSec, Math.round(raw)));
    }

    orientation: Qt.Vertical
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    acceptedModifiers: Qt.NoModifier
    target: null

    function handleWheel(event) {
        if (!event) return false;
        if (event.modifiers !== Qt.NoModifier) return false;
        var flick = root.targetFlickable;
        if (!flick || flick.contentY === undefined) return false;
        var originY = flick.originY !== undefined ? flick.originY : 0;
        var minY = originY - (flick.topMargin || 0);
        var maxY = Math.max(minY, originY + (flick.contentHeight || 0) + (flick.bottomMargin || 0) - (flick.height || 0));
        if (maxY <= minY) return false;

        var deltaPx = 0;
        if (event.pixelDelta && (event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0)) {
            if (Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) || event.pixelDelta.y === 0) return false;
            deltaPx = -event.pixelDelta.y * (root.effectiveSpeedPxPerSec / root.touchpadBaselinePxPerSec);
        } else if (event.angleDelta && (event.angleDelta.x !== 0 || event.angleDelta.y !== 0)) {
            if (Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) || event.angleDelta.y === 0) return false;
            deltaPx = -(event.angleDelta.y / 120.0) * (root.effectiveSpeedPxPerSec * root.wheelNotchSeconds);
        } else {
            return false;
        }

        if (typeof flick.cancelFlick === "function") flick.cancelFlick();
        flick.contentY = Math.max(minY, Math.min(maxY, (flick.contentY || 0) + deltaPx));
        return true;
    }

    onWheel: function(event) {
        event.accepted = root.handleWheel(event);
    }
}
