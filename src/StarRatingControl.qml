import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

RowLayout {
    id: ratingRoot
    spacing: 10

    property real ratingVal: 0
    property bool _dragging: false
    property real _dragRating: 0
    property real _committedRating: -1
    readonly property real displayedRating: _dragging ? _dragRating : (_committedRating >= 0 ? _committedRating : ratingVal)
    signal ratingCommitted(real value)

    onRatingValChanged: _committedRating = -1

    Text {
        text: "Rating:"
        color: Theme.textMuted
        font.pixelSize: 16
        font.bold: true
    }

    Item {
        Layout.preferredWidth: emptyStars.implicitWidth
        Layout.preferredHeight: emptyStars.implicitHeight

        Text {
            id: emptyStars
            text: "★★★★★"
            color: Theme.border
            font.pixelSize: 18
        }

        Item {
            width: parent.width * (ratingRoot.displayedRating / 10.0)
            height: parent.height
            clip: true

            Text {
                text: "★★★★★"
                color: Theme.accent
                font.pixelSize: 18
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function calcRating(mouseX) {
                var newRating = (mouseX / width) * 10.0;
                newRating = Math.round(newRating * 2) / 2.0;
                return Math.max(0.0, Math.min(10.0, newRating));
            }

            onPressed: function(mouse) {
                ratingRoot._dragging = true;
                ratingRoot._dragRating = calcRating(mouse.x);
            }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    ratingRoot._dragRating = calcRating(mouse.x);
                }
            }
            onReleased: function(mouse) {
                ratingRoot._dragging = false;
                ratingRoot._committedRating = ratingRoot._dragRating;
                ratingRoot.ratingCommitted(ratingRoot._dragRating);
            }
        }
    }
}
