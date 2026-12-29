/*
 * FlexCheckBox.qml
 *
 * Centralized dark-mode checkbox styling for Flex Player.
 * Inherits from QtQuick.Controls.Basic (same rationale as FlexComboBox.qml
 * and FlexButton.qml) so OS/KDE theme engines cannot override indicator contrast.
 */
import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

CheckBox {
    id: control

    readonly property color uncheckedFillColor: Theme.bgElevated
    readonly property color uncheckedHoverFillColor: Theme.bgHover
    readonly property color uncheckedPressedFillColor: Theme.bgSurface
    readonly property color uncheckedBorderColor: Theme.textMuted
    readonly property color checkedFillColor: Theme.accent
    readonly property color checkedHoverFillColor: Theme.accentHover
    readonly property color checkedPressedFillColor: Theme.accentPressed
    readonly property color accentBorderColor: Theme.accent
    readonly property color checkedMarkColor: Theme.textOnAccent
    readonly property color disabledFillColor: Theme.bgSurface
    readonly property color disabledCheckedFillColor: Theme.bgHover
    readonly property color disabledBorderColor: Theme.border
    readonly property color disabledTextColor: Theme.textDisabled

    // Basic.CheckBox omits implicitIndicatorWidth from implicitWidth, which collapses
    // textless checkboxes (text === "") to width 0 inside RowLayouts.
    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset,
                            Math.max(implicitContentWidth, implicitIndicatorWidth) + leftPadding + rightPadding)
    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset,
                             Math.max(implicitContentHeight, implicitIndicatorHeight) + topPadding + bottomPadding)

    hoverEnabled: true
    font.pixelSize: 16
    padding: 0
    spacing: control.text !== "" ? 10 : 0

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    indicator: Rectangle {
        id: box
        implicitWidth: 22
        implicitHeight: 22
        x: control.leftPadding
        y: (control.height - height) / 2
        radius: 4
        border.width: control.visualFocus ? 2 : 1.5
        color: {
            if (!control.enabled)
                return control.checked ? control.disabledCheckedFillColor : control.disabledFillColor
            if (control.checked) {
                if (control.pressed)
                    return control.checkedPressedFillColor
                return control.hovered ? control.checkedHoverFillColor : control.checkedFillColor
            }
            if (control.pressed)
                return control.uncheckedPressedFillColor
            return control.hovered ? control.uncheckedHoverFillColor : control.uncheckedFillColor
        }
        border.color: {
            if (!control.enabled)
                return control.disabledBorderColor
            if (control.checked || control.hovered || control.visualFocus)
                return control.accentBorderColor
            return control.uncheckedBorderColor
        }

        Canvas {
            id: checkMark
            anchors.fill: parent
            visible: control.checked

            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = control.enabled ? control.checkedMarkColor : control.disabledTextColor
                ctx.lineWidth = 2.5
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(width * 0.24, height * 0.52)
                ctx.lineTo(width * 0.43, height * 0.72)
                ctx.lineTo(width * 0.77, height * 0.30)
                ctx.stroke()
            }

            onVisibleChanged: {
                if (visible)
                    requestPaint()
            }

            Connections {
                target: control
                function onCheckedChanged() {
                    if (control.checked)
                        checkMark.requestPaint()
                }
                function onEnabledChanged() {
                    if (control.checked)
                        checkMark.requestPaint()
                }
            }
        }
    }

    contentItem: Text {
        visible: control.text !== ""
        text: control.text
        font: control.font
        color: control.enabled ? Theme.textPrimary : control.disabledTextColor
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        leftPadding: control.text !== "" ? (control.indicator.width + control.spacing) : 0
    }
}
