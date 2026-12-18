import QtQuick
import "../core"

// Thick 44px Material 3 / iPadOS pill slider with embedded icon inside the active fill.
Item {
    id: root

    property real value: 0.5
    property real from: 0.0
    property real to: 1.0
    property string iconText: ""
    property bool interactive: true
    property bool dragging: false
    property real dragValue: value

    signal moved(real nextValue)

    readonly property real displayValue: dragging ? dragValue : value

    readonly property real normalizedValue: {
        var span = to - from;
        if (span <= 0) return 0;
        return Math.max(0, Math.min(1, (displayValue - from) / span));
    }

    implicitWidth: 260
    implicitHeight: 44

    Rectangle {
        id: track
        anchors.fill: parent
        radius: Math.round(height / 2)
        color: Theme.trackBg
        border.width: 1
        border.color: Theme.hairline
        clip: true

        Rectangle {
            id: fill
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(parent.height, Math.round(parent.width * root.normalizedValue))
            radius: parent.radius
            color: Theme.trackFill

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: Theme.trackFillFg
                font.family: Theme.fontMono
                font.pixelSize: 16
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive

        function _updateFromX(px) {
            if (width <= 0) return;
            var ratio = Math.max(0, Math.min(1, px / width));
            var next = root.from + ratio * (root.to - root.from);
            root.dragValue = next;
            root.moved(next);
        }

        onPressed: function(mouse) {
            root.dragging = true;
            _updateFromX(mouse.x);
        }
        onPositionChanged: function(mouse) {
            if (pressed) _updateFromX(mouse.x);
        }
        onReleased: root.dragging = false
        onCanceled: root.dragging = false
    }
}
