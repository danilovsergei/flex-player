import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

Item {
    id: toastRoot
    property Item overlayParent: null
    property real windowWidth: 1280
    property bool anchorTop: false
    property bool hideRefreshToast: false
    property color refreshAccentColor: Theme.accent
    property alias refreshToast: refreshToast
    property string actionErrorToastMessage: ""

    function showRefreshToast() {
        refreshToast.show();
    }

    function showCopyToast() {
        copyToastTimer.restart();
    }

    function showActionErrorToast(msg) {
        toastRoot.actionErrorToastMessage = msg || "Action failed.";
        console.warn("[ActionError]", toastRoot.actionErrorToastMessage);
        actionErrorToastTimer.restart();
    }

    function dismissActionErrorToast() {
        actionErrorToastTimer.stop();
    }

    Timer {
        id: copyToastTimer
        interval: 1500
        repeat: false
    }

    Timer {
        id: actionErrorToastTimer
        interval: 5500
        repeat: false
        onTriggered: {
            if (errorToastHover.hovered || errorToastDismissBtn.activeFocus) {
                actionErrorToastTimer.restart();
            }
        }
    }

    TextMetrics {
        id: errorTextMetrics
        font: actionErrorToastText.font
        text: toastRoot.actionErrorToastMessage
    }

    Column {
        id: toastStack
        objectName: "toastStack"
        parent: toastRoot.overlayParent ? toastRoot.overlayParent : toastRoot.parent
        z: 10001
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        y: toastRoot.anchorTop
            ? 8
            : (parent ? Math.max(8, parent.height - height - Math.max(32, refreshToast.yOffset + refreshToast.height + 8)) : 0)
        spacing: 8

        Rectangle {
            id: actionErrorToast
            objectName: "actionErrorToast"
            readonly property real maxToastWidth: Math.min(Math.max(0, toastRoot.windowWidth - 80), 620)
            anchors.horizontalCenter: parent.horizontalCenter
            visible: actionErrorToastTimer.running
            width: Math.min(maxToastWidth, actionErrorToastRow.implicitWidth + 28)
            height: Math.max(40, actionErrorToastRow.implicitHeight + 14)
            radius: 8
            color: Theme.bgSurface
            border.color: Theme.danger
            border.width: 1
            Accessible.role: Accessible.AlertMessage
            Accessible.name: actionErrorToastTimer.running ? toastRoot.actionErrorToastMessage : ""

            HoverHandler {
                id: errorToastHover
            }

            ToolTip {
                visible: actionErrorToast.visible && errorToastHover.hovered && actionErrorToastText.truncated && !errorToastDismissBtn.hovered
                delay: 400
                text: toastRoot.actionErrorToastMessage
                contentItem: Text {
                    objectName: "passiveToolTipContent"
                    text: toastRoot.actionErrorToastMessage
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    width: Math.min(implicitWidth, 520)
                }
                background: Rectangle {
                    color: Theme.bgSurface
                    border.color: Theme.borderStrong
                    border.width: 1
                    radius: 4
                }
            }

            Row {
                id: actionErrorToastRow
                anchors.centerIn: parent
                spacing: 10

                Image {
                    width: 16
                    height: 16
                    sourceSize.width: 16
                    sourceSize.height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    fillMode: Image.PreserveAspectFit
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='%23FF6B6B' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><circle cx='12' cy='12' r='10'></circle><line x1='12' y1='8' x2='12' y2='12'></line><line x1='12' y1='16' x2='12.01' y2='16'></line></svg>"
                }

                Text {
                    id: actionErrorToastText
                    text: toastRoot.actionErrorToastMessage
                    textFormat: Text.PlainText
                    color: Theme.danger
                    font.pixelSize: 14
                    font.bold: true
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    width: Math.max(0, Math.min(Math.ceil(Math.max(errorTextMetrics.boundingRect.width, errorTextMetrics.advanceWidth)) + 2, Math.max(0, actionErrorToast.maxToastWidth - 98)))
                    anchors.verticalCenter: parent.verticalCenter
                }

                Button {
                    id: errorToastDismissBtn
                    objectName: "actionErrorToastDismiss"
                    implicitWidth: 28
                    implicitHeight: 28
                    width: 28
                    height: 28
                    padding: 0
                    focusPolicy: Qt.StrongFocus
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.role: Accessible.Button
                    Accessible.name: "Dismiss error"
                    onClicked: toastRoot.dismissActionErrorToast()

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }

                    contentItem: Item {
                        Image {
                            anchors.centerIn: parent
                            width: 12
                            height: 12
                            sourceSize.width: 12
                            sourceSize.height: 12
                            fillMode: Image.PreserveAspectFit
                            source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='12' height='12' viewBox='0 0 24 24' fill='none' stroke='%23FF6B6B' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><line x1='18' y1='6' x2='6' y2='18'></line><line x1='6' y1='6' x2='18' y2='18'></line></svg>"
                        }
                    }

                    background: Rectangle {
                        radius: 4
                        color: errorToastDismissBtn.down ? Theme.bgBase : (errorToastDismissBtn.hovered ? Theme.bgHover : "transparent")
                        border.color: errorToastDismissBtn.visualFocus ? Theme.accent : "transparent"
                        border.width: errorToastDismissBtn.visualFocus ? 2 : 0
                    }

                    ToolTip {
                        visible: errorToastDismissBtn.hovered
                        delay: 400
                        text: "Dismiss"
                        contentItem: Text {
                            objectName: "passiveToolTipContent"
                            text: "Dismiss"
                            color: Theme.textPrimary
                            font.pixelSize: 12
                        }
                        background: Rectangle {
                            color: Theme.bgSurface
                            border.color: Theme.borderStrong
                            border.width: 1
                            radius: 4
                        }
                    }
                }
            }
        }

        Rectangle {
            id: copyToast
            objectName: "copyToast"
            anchors.horizontalCenter: parent.horizontalCenter
            visible: copyToastTimer.running && !toastRoot.anchorTop
            width: copyToastRow.implicitWidth + 28
            height: 38
            radius: 8
            color: Theme.bgSurface
            border.color: Theme.borderStrong
            border.width: 1
            Accessible.role: Accessible.StaticText
            Accessible.name: copyToastTimer.running ? "Copied!" : ""

            Row {
                id: copyToastRow
                anchors.centerIn: parent
                spacing: 8

                Image {
                    width: 16
                    height: 16
                    sourceSize.width: 16
                    sourceSize.height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    fillMode: Image.PreserveAspectFit
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='%234CAF50' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><polyline points='20 6 9 17 4 12'></polyline></svg>"
                }

                Text {
                    text: "Copied!"
                    color: Theme.success
                    font.pixelSize: 14
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    Rectangle {
        id: refreshToast
        objectName: "refreshToast"
        parent: toastRoot.overlayParent ? toastRoot.overlayParent : toastRoot.parent
        visible: !toastRoot.hideRefreshToast
        width: toastText.width + 40
        height: 40
        color: Theme.bgHover
        radius: 20
        anchors.bottom: parent ? parent.bottom : undefined
        anchors.bottomMargin: yOffset
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        property real yOffset: -50 // hidden by default
        z: 10000

        Behavior on yOffset {
            NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
        }

        Text {
            id: toastText
            anchors.centerIn: parent
            text: qsTr("Refreshing...")
            color: toastRoot.refreshAccentColor
            font.pixelSize: 16
            font.bold: true
        }

        Timer {
            id: hideToastTimer
            interval: 2000
            onTriggered: refreshToast.yOffset = -50
        }

        function show() {
            yOffset = 30
            hideToastTimer.restart()
        }
    }
}
