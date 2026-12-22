pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"

// Precision recessed mineral slider channel for both horizontal and vertical orientations.
// Features ruler ticks, solid Pale Chalk fill bar, and 2px Amber Spark cap at current value.
// Dragging tracks at 0ms; programmatic value jumps animate at Theme.sliderJumpMs.
Item {
    id: root

    property int orientation: Qt.Horizontal
    property real value: 0.5
    property real from: 0.0
    property real to: 1.0
    property string iconText: ""
    property string label: ""
    property bool interactive: true
    property bool dragging: false
    property real dragValue: value
    property real overshootPx: 0.0
    readonly property real maxOvershootPx: 6.0
    property int tickCount: 9
    property bool showTicks: true
    property bool showCap: true
    property int cornerChamfer: 0
    property real markerRatio: -1.0
    property color fillColorOverride: "transparent"
    property color capColorOverride: "transparent"
    property bool mutedStyle: false

    signal moved(real nextValue)

    readonly property bool isVertical: orientation === Qt.Vertical
    readonly property real displayValue: dragging ? dragValue : value
    readonly property real normalizedValue: {
        const span = to - from;
        if (span <= 0) return 0;
        return Math.max(0, Math.min(1, (displayValue - from) / span));
    }

    property real animatedRatio: normalizedValue

    Behavior on animatedRatio {
        enabled: !root.dragging
        NumberAnimation {
            duration: Theme.sliderJumpMs
            easing.type: Easing.OutCubic
        }
    }

    Behavior on overshootPx {
        enabled: !root.dragging
        NumberAnimation {
            duration: Theme.elasticReboundMs
            easing.type: Easing.OutQuint
        }
    }

    implicitWidth: isVertical ? 68 : 260
    implicitHeight: isVertical ? 152 : 44

    activeFocusOnTab: root.interactive && root.enabled && root.visible
    Accessible.role: Accessible.Slider
    Accessible.name: root.label.length > 0 ? root.label : "Slider"

    function _stepValue(fraction) {
        if (!root.interactive) return;
        const span = root.to - root.from;
        if (span <= 0) return;
        const next = Math.max(root.from, Math.min(root.to, root.displayValue + span * fraction));
        root.dragValue = next;
        root.moved(next);
    }

    Keys.onLeftPressed: function(event) {
        if (root.interactive) {
            root._stepValue(-0.05);
            event.accepted = true;
        }
    }
    Keys.onDownPressed: function(event) {
        if (root.interactive) {
            root._stepValue(-0.05);
            event.accepted = true;
        }
    }
    Keys.onRightPressed: function(event) {
        if (root.interactive) {
            root._stepValue(0.05);
            event.accepted = true;
        }
    }
    Keys.onUpPressed: function(event) {
        if (root.interactive) {
            root._stepValue(0.05);
            event.accepted = true;
        }
    }
    Keys.onPressed: function(event) {
        if (!root.interactive) return;
        if (event.key === Qt.Key_Home) {
            root.dragValue = root.from;
            root.moved(root.from);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.dragValue = root.to;
            root.moved(root.to);
            event.accepted = true;
        }
    }

    Item {
        id: trackContainer
        anchors.fill: parent

        transform: Scale {
            origin.x: trackContainer.width / 2
            origin.y: root.isVertical ? (root.overshootPx >= 0 ? trackContainer.height : 0) : trackContainer.height / 2
            yScale: root.isVertical ? (1.0 + Math.abs(root.overshootPx) / Math.max(1, trackContainer.height)) : 1.0
        }

        RecessedWell {
            id: well
            objectName: "channelSliderTrack"
            anchors.fill: parent
            chamferTL: root.cornerChamfer > 0
            chamferTR: root.cornerChamfer > 0
            chamferBL: root.cornerChamfer > 0
            chamferBR: root.cornerChamfer > 0
            chamferSize: root.cornerChamfer
            fillColor: Theme.flintWell
            topBorderColor: root.activeFocus ? Theme.sparkAmber : Theme.wellBorder
            bottomBorderColor: root.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight
            borderWidth: root.activeFocus ? 2 : Theme.borderWidth
        }

        // Solid Pale Chalk fill bar inside the well.
        Rectangle {
            id: fillBar
            objectName: "channelSliderFill"
            readonly property real pad: 2
            x: pad
            y: root.isVertical
                ? Math.max(pad, Math.round(parent.height - pad - Math.max(0, (parent.height - pad * 2) * root.animatedRatio)))
                : pad
            width: root.isVertical
                ? Math.max(0, parent.width - pad * 2)
                : Math.max(0, Math.round((parent.width - pad * 2) * root.animatedRatio))
            height: root.isVertical
                ? Math.max(0, Math.round((parent.height - pad * 2) * root.animatedRatio))
                : Math.max(0, parent.height - pad * 2)
            radius: 0
            color: root.mutedStyle
                ? Theme.dangerBg
                : (root.fillColorOverride.a > 0 ? root.fillColorOverride : Theme.chalkSurface)
        }

        // Optional threshold marker notch (e.g., 100% mark when audio overdrive is active).
        Rectangle {
            id: markerNotch
            objectName: "channelSliderMarker"
            visible: root.markerRatio > 0.0 && root.markerRatio < 1.0 && root.width > 8 && root.height > 8
            color: Theme.sparkAmber
            radius: 0
            x: root.isVertical
                ? 2
                : Math.round(2 + Math.max(0, trackContainer.width - 4) * root.markerRatio - 1)
            y: root.isVertical
                ? Math.round(2 + Math.max(0, trackContainer.height - 4) * (1.0 - root.markerRatio) - 1)
                : 2
            width: root.isVertical ? Math.max(0, trackContainer.width - 4) : 2
            height: root.isVertical ? 2 : Math.max(0, trackContainer.height - 4)
        }

        // 1px ruler tick marks along side edges.
        Repeater {
            model: root.showTicks ? Math.max(2, root.tickCount) : 0

            delegate: Item {
                id: tickItem
                required property int index
                readonly property real frac: (root.tickCount > 1) ? (index / (Math.max(2, root.tickCount) - 1)) : 0
                readonly property bool isMajor: (index === 0 || index === Math.max(2, root.tickCount) - 1 || index === Math.floor((Math.max(2, root.tickCount) - 1) / 2))
                readonly property int tickLen: isMajor ? 7 : 4

                visible: root.showTicks

                Rectangle {
                    visible: !root.isVertical
                    x: Math.round(4 + tickItem.frac * Math.max(0, trackContainer.width - 9))
                    y: 2
                    width: 1
                    height: tickItem.tickLen
                    color: (tickItem.frac <= root.animatedRatio) ? Theme.inkOnChalk : Theme.hairlineOuter
                    opacity: (tickItem.frac <= root.animatedRatio) ? 0.36 : 0.9
                }

                Rectangle {
                    visible: !root.isVertical
                    x: Math.round(4 + tickItem.frac * Math.max(0, trackContainer.width - 9))
                    y: Math.max(0, trackContainer.height - 2 - tickItem.tickLen)
                    width: 1
                    height: tickItem.tickLen
                    color: (tickItem.frac <= root.animatedRatio) ? Theme.inkOnChalk : Theme.hairlineOuter
                    opacity: (tickItem.frac <= root.animatedRatio) ? 0.36 : 0.9
                }

                Rectangle {
                    visible: root.isVertical
                    x: 2
                    y: Math.round(4 + (1.0 - tickItem.frac) * Math.max(0, trackContainer.height - 9))
                    width: tickItem.tickLen
                    height: 1
                    color: (tickItem.frac <= root.animatedRatio) ? Theme.inkOnChalk : Theme.hairlineOuter
                    opacity: (tickItem.frac <= root.animatedRatio) ? 0.36 : 0.9
                }

                Rectangle {
                    visible: root.isVertical
                    x: Math.max(0, trackContainer.width - 2 - tickItem.tickLen)
                    y: Math.round(4 + (1.0 - tickItem.frac) * Math.max(0, trackContainer.height - 9))
                    width: tickItem.tickLen
                    height: 1
                    color: (tickItem.frac <= root.animatedRatio) ? Theme.inkOnChalk : Theme.hairlineOuter
                    opacity: (tickItem.frac <= root.animatedRatio) ? 0.36 : 0.9
                }
            }
        }

        // 2px Spark Amber indicator cap line at the current value edge.
        Rectangle {
            id: capLine
            objectName: "channelSliderCap"
            visible: root.showCap && root.width > 4 && root.height > 4
            color: root.mutedStyle
                ? Theme.dangerOxide
                : (root.capColorOverride.a > 0 ? root.capColorOverride : Theme.sparkAmber)
            radius: 0
            x: root.isVertical
                ? 2
                : Math.max(2, Math.min(trackContainer.width - 4, fillBar.x + fillBar.width - (root.animatedRatio > 0.02 ? 2 : 0)))
            y: root.isVertical
                ? Math.max(2, Math.min(trackContainer.height - 4, fillBar.y))
                : 2
            width: root.isVertical ? Math.max(0, trackContainer.width - 4) : Theme.sparkLineWidth
            height: root.isVertical ? Theme.sparkLineWidth : Math.max(0, trackContainer.height - 4)
        }

        // Embedded icon & optional uppercase mono label backed by high-contrast flintWell plate.
        Rectangle {
            visible: root.iconText.length > 0 || (!root.isVertical && root.label.length > 0)
            anchors.left: root.isVertical ? undefined : parent.left
            anchors.leftMargin: root.isVertical ? 0 : 8
            anchors.verticalCenter: root.isVertical ? undefined : parent.verticalCenter
            anchors.horizontalCenter: root.isVertical ? parent.horizontalCenter : undefined
            anchors.bottom: root.isVertical ? parent.bottom : undefined
            anchors.bottomMargin: root.isVertical ? 10 : 0
            width: overlayRow.implicitWidth + 10
            height: root.isVertical ? 26 : 22
            radius: 0
            color: Theme.flintWell
            border.width: 1
            border.color: Theme.hairlineInner

            Row {
                id: overlayRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    objectName: "channelSliderIcon"
                    visible: root.iconText.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.iconText
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: root.isVertical ? 18 : 15
                }

                Text {
                    visible: !root.isVertical && root.label.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(root.label || "").toUpperCase()
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                }
            }
        }
    }

    MouseArea {
        id: dragArea
        objectName: "channelSliderMouseArea"
        anchors.fill: parent
        enabled: root.interactive

        function _emitValue(nextVal) {
            root.dragValue = nextVal;
            root.moved(nextVal);
        }

        function _updateFromPos(px, py) {
            if (root.isVertical) {
                if (height <= 0) return;
                const rawRatio = 1.0 - (py / height);
                const clampedRatio = Math.max(0, Math.min(1, rawRatio));
                let stretch = 0;
                if (!Theme.reducedMotion) {
                    if (rawRatio > 1.0) {
                        stretch = Math.min(root.maxOvershootPx, (rawRatio - 1.0) * height * 0.25);
                    } else if (rawRatio < 0.0) {
                        stretch = Math.max(-root.maxOvershootPx, rawRatio * height * 0.25);
                    }
                }
                root.overshootPx = stretch;
                _emitValue(root.from + clampedRatio * (root.to - root.from));
            } else {
                if (width <= 0) return;
                const clampedRatio = Math.max(0, Math.min(1, px / width));
                _emitValue(root.from + clampedRatio * (root.to - root.from));
            }
        }

        onPressed: function(mouse) {
            root.dragging = true;
            _updateFromPos(mouse.x, mouse.y);
        }
        onPositionChanged: function(mouse) {
            if (pressed) _updateFromPos(mouse.x, mouse.y);
        }
        onReleased: {
            root.dragging = false;
            root.overshootPx = 0;
        }
        onCanceled: {
            root.dragging = false;
            root.overshootPx = 0;
        }
        onWheel: function(wheel) {
            const span = root.to - root.from;
            if (span <= 0) return;
            const deltaSteps = wheel.angleDelta.y / 120.0;
            const next = Math.max(root.from, Math.min(root.to, root.displayValue + deltaSteps * span * 0.05));
            _emitValue(next);
            wheel.accepted = true;
        }
    }
}
