import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: bannerRoot
    objectName: "authErrorBanner"

    property string errorMessage: ""
    signal signInRequested()

    Layout.fillWidth: true
    Layout.preferredHeight: visible ? Math.max(48, authBannerRow.implicitHeight + 16) : 0
    color: Theme.dangerBg
    Accessible.role: Accessible.AlertMessage
    Accessible.name: visible ? authBannerText.text : ""

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.danger
    }

    RowLayout {
        id: authBannerRow
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 12

        Image {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            sourceSize.width: 18
            sourceSize.height: 18
            fillMode: Image.PreserveAspectFit
            source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18' viewBox='0 0 24 24' fill='none' stroke='%23FF6B6B' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><circle cx='12' cy='12' r='10'></circle><line x1='12' y1='8' x2='12' y2='12'></line><line x1='12' y1='16' x2='12.01' y2='16'></line></svg>"
        }

        Text {
            id: authBannerText
            Layout.fillWidth: true
            text: bannerRoot.errorMessage !== ""
                ? bannerRoot.errorMessage
                : "Cannot log in to Plex: your session token is expired or invalid. Please sign in again."
            textFormat: Text.PlainText
            color: Theme.textPrimary
            font.pixelSize: 14
            font.bold: true
            wrapMode: Text.WordWrap
        }

        FlexButton {
            id: authBannerLoginButton
            objectName: "authBannerLoginButton"
            variant: "primary"
            text: "Sign In"
            minWidth: 100
            implicitHeight: 34
            font.pixelSize: 14
            buttonRadius: 6
            onClicked: bannerRoot.signInRequested()
        }
    }
}
