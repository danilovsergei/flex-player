/*
 * FlexButton.qml
 *
 * Centralized action button styling for Flex Player.
 * Inherits from QtQuick.Controls.Basic (same rationale as FlexComboBox.qml)
 * so OS/KDE theme engines cannot override button colors or text contrast.
 */
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import "Theme.js" as Theme

Button {
    id: control

    // Variant: "primary" (yellow CTA) or "secondary" (outlined dark)
    property string variant: "secondary"
    property url iconSource: ""
    property int iconSize: 20
    property string iconObjectName: ""
    property string iconEffectObjectName: ""
    property int minWidth: 0
    property int buttonRadius: 8

    // Single source of truth for Primary & Secondary button tokens
    readonly property color primaryColor: Theme.accent
    readonly property color primaryHoverColor: Theme.accentHover
    readonly property color primaryPressedColor: Theme.accentPressed
    readonly property color primaryDisabledColor: Theme.bgHover
    readonly property color primaryTextColor: Theme.textOnAccent

    readonly property color secondaryColor: Theme.bgElevated
    readonly property color secondaryHoverColor: Theme.bgHover
    readonly property color secondaryPressedColor: Theme.bgSurface
    readonly property color secondaryDisabledColor: Theme.bgSurface
    readonly property color secondaryBorderColor: Theme.borderStrong
    readonly property color secondaryHoverBorderColor: Theme.accent
    readonly property color secondaryDisabledBorderColor: Theme.borderSubtle
    readonly property color secondaryTextColor: Theme.textPrimary

    readonly property color disabledTextColor: Theme.textDisabled

    readonly property bool isPrimary: control.variant === "primary"
    readonly property bool hasIcon: control.iconSource.toString() !== ""

    readonly property color resolvedTextColor: {
        if (!control.enabled)
            return control.disabledTextColor
        return control.isPrimary ? control.primaryTextColor : control.secondaryTextColor
    }

    readonly property color resolvedFillColor: {
        if (control.isPrimary) {
            if (!control.enabled)
                return control.primaryDisabledColor
            if (control.pressed)
                return control.primaryPressedColor
            return control.hovered ? control.primaryHoverColor : control.primaryColor
        }
        if (!control.enabled)
            return control.secondaryDisabledColor
        if (control.pressed)
            return control.secondaryPressedColor
        return control.hovered ? control.secondaryHoverColor : control.secondaryColor
    }

    readonly property color resolvedBorderColor: {
        if (control.visualFocus)
            return control.isPrimary ? Theme.textPrimary : Theme.accent
        if (control.isPrimary)
            return "transparent"
        if (!control.enabled)
            return control.secondaryDisabledBorderColor
        return control.hovered ? control.secondaryHoverBorderColor : control.secondaryBorderColor
    }

    hoverEnabled: true
    font.pixelSize: 16
    font.bold: true
    leftPadding: 16
    rightPadding: 16
    topPadding: 0
    bottomPadding: 0

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    background: Rectangle {
        implicitWidth: control.minWidth
        implicitHeight: 40
        radius: control.buttonRadius
        color: control.resolvedFillColor
        border.width: control.visualFocus ? 2 : (control.isPrimary ? 0 : 1)
        border.color: control.resolvedBorderColor
    }

    contentItem: Item {
        implicitWidth: contentRow.implicitWidth
        implicitHeight: contentRow.implicitHeight

        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            width: parent.width > 0 ? Math.min(implicitWidth, parent.width) : implicitWidth
            spacing: 6

            Loader {
                active: control.hasIcon
                visible: active
                Layout.preferredWidth: control.iconSize
                Layout.preferredHeight: control.iconSize

                sourceComponent: Item {
                    implicitWidth: control.iconSize
                    implicitHeight: control.iconSize

                    Image {
                        id: btnIcon
                        objectName: control.iconObjectName
                        anchors.fill: parent
                        source: control.iconSource
                        sourceSize.width: control.iconSize
                        sourceSize.height: control.iconSize
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: true
                        visible: false
                    }

                    MultiEffect {
                        objectName: control.iconEffectObjectName
                        anchors.fill: btnIcon
                        source: btnIcon
                        colorization: 1.0
                        colorizationColor: control.resolvedTextColor
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: control.text
                color: control.resolvedTextColor
                font: control.font
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
