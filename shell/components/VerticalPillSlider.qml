// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Vertical slider wrapper delegating to ChannelSlider while preserving VerticalPillSlider's public API.
Item {
    id: root

    property real value: 0.5
    property real from: 0.0
    property real to: 1.0
    property int radius: Theme.chamferMd
    property string iconText: ""
    property string label: ""
    property bool interactive: true
    property alias dragging: inner.dragging
    property alias dragValue: inner.dragValue
    property alias overshootPx: inner.overshootPx
    readonly property real maxOvershootPx: inner.maxOvershootPx

    signal moved(real nextValue)

    readonly property real displayValue: inner.displayValue
    readonly property real normalizedValue: inner.normalizedValue

    implicitWidth: 68
    implicitHeight: 152

    ChannelSlider {
        id: inner
        anchors.fill: parent
        orientation: Qt.Vertical
        value: root.value
        from: root.from
        to: root.to
        iconText: root.iconText
        label: root.label
        interactive: root.interactive
        onMoved: function(nextValue) {
            root.moved(nextValue);
        }
    }
}
