// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Horizontal slider wrapper delegating to ChannelSlider while preserving PillSlider's public API.
Item {
    id: root

    property real value: 0.5
    property real from: 0.0
    property real to: 1.0
    property string iconText: ""
    property string label: ""
    property bool interactive: true
    property alias dragging: inner.dragging
    property alias dragValue: inner.dragValue

    signal moved(real nextValue)

    readonly property real displayValue: inner.displayValue
    readonly property real normalizedValue: inner.normalizedValue

    implicitWidth: 260
    implicitHeight: 44

    ChannelSlider {
        id: inner
        anchors.fill: parent
        orientation: Qt.Horizontal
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
