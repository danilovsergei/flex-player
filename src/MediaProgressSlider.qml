import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

Slider {
    id: slider
    property var mpvObject: null
    property color accentColor: Theme.accent

    from: 0
    to: (slider.mpvObject && slider.mpvObject.duration > 0) ? slider.mpvObject.duration : 1

    Binding {
        target: slider
        property: "value"
        value: slider.mpvObject ? slider.mpvObject.position : 0
        when: !slider.pressed
    }

    onMoved: {
        if (slider.mpvObject) {
            slider.mpvObject.position = slider.value;
        }
    }

    background: Rectangle {
        x: slider.leftPadding
        y: slider.topPadding + slider.availableHeight / 2 - height / 2
        implicitWidth: 200
        implicitHeight: 6
        width: slider.availableWidth
        height: implicitHeight
        radius: 3
        color: Theme.bgSelected

        Rectangle {
            width: slider.visualPosition * parent.width
            height: parent.height
            radius: 3
            color: slider.accentColor
        }
    }

    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + slider.availableHeight / 2 - height / 2
        implicitWidth: 16
        implicitHeight: 16
        radius: 8
        color: slider.pressed ? Theme.textPrimary : slider.accentColor
    }
}
