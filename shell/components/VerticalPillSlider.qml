import QtQuick
import "../core"

// Thick iPadOS-style vertical pill slider with embedded bottom-anchored icon
// and subtle elastic vertical stretch (+/- 6px) on over-drag past 0% / 100%.
Item {
    id: root

    property real value: 0.5
    property real from: 0.0
    property real to: 1.0
    property int radius: 22
    property string iconText: ""
    property bool interactive: true
    property bool dragging: false
    property real dragValue: value
    property real overshootPx: 0.0
    readonly property real maxOvershootPx: 6.0

    signal moved(real nextValue)

    readonly property real displayValue: dragging ? dragValue : value

    readonly property real normalizedValue: {
        const span = to - from;
        if (span <= 0) return 0;
        return Math.max(0, Math.min(1, (displayValue - from) / span));
    }

    implicitWidth: 68
    implicitHeight: 152

    Behavior on overshootPx {
        enabled: !root.dragging
        NumberAnimation {
            duration: Theme.elasticReboundMs
            easing.type: Easing.OutQuint
        }
    }

    Rectangle {
        id: track
        objectName: "verticalSliderTrack"
        anchors.fill: parent
        radius: root.radius
        color: Theme.trackBg
        border.width: 1
        border.color: Theme.hairline
        clip: true

        transform: Scale {
            origin.x: track.width / 2
            origin.y: root.overshootPx >= 0 ? track.height : 0
            yScale: 1.0 + Math.abs(root.overshootPx) / Math.max(1, track.height)
        }

        Rectangle {
            id: fill
            objectName: "verticalSliderFill"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.normalizedValue <= 0
                ? 0
                : Math.min(parent.height, Math.max(0, Math.round(parent.height * root.normalizedValue)))
            radius: Math.min(parent.radius, Math.round(height / 2))
            color: Theme.trackFill
        }

        Text {
            objectName: "verticalSliderIcon"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            text: root.iconText
            color: root.normalizedValue >= 0.22 ? Theme.trackFillFg : Theme.inkHi
            font.family: Theme.fontMono
            font.pixelSize: 20
        }
    }

    MouseArea {
        id: dragArea
        objectName: "verticalSliderMouseArea"
        anchors.fill: parent
        enabled: root.interactive

        function _updateFromY(py) {
            if (height <= 0) return;
            const rawRatio = 1.0 - (py / height);
            const clampedRatio = Math.max(0, Math.min(1, rawRatio));
            let stretch = 0;
            if (rawRatio > 1.0) {
                stretch = Math.min(root.maxOvershootPx, (rawRatio - 1.0) * height * 0.25);
            } else if (rawRatio < 0.0) {
                stretch = Math.max(-root.maxOvershootPx, rawRatio * height * 0.25);
            }
            root.overshootPx = stretch;
            const next = root.from + clampedRatio * (root.to - root.from);
            root.dragValue = next;
            root.moved(next);
        }

        onPressed: function(mouse) {
            root.dragging = true;
            _updateFromY(mouse.y);
        }
        onPositionChanged: function(mouse) {
            if (pressed) _updateFromY(mouse.y);
        }
        onReleased: {
            root.dragging = false;
            root.overshootPx = 0;
        }
        onCanceled: {
            root.dragging = false;
            root.overshootPx = 0;
        }
    }
}
