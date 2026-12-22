pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ChamferGeometry.js" as ChamferGeometry

// Discrete N-segment horizontal block gauge rendered with flat mineral blocks.
Item {
    id: root

    property int segments: 5
    property real value: 0.0
    property int gap: 2
    property color fillColor: Theme.chalkSurface
    property color emptyColor: Qt.rgba(Theme.flintTextMuted.r, Theme.flintTextMuted.g, Theme.flintTextMuted.b, 0.78)
    property bool low: false
    property color lowColor: Theme.dangerOxide

    readonly property var _rects: ChamferGeometry.segmentRects(
        Math.max(1, root.segments),
        root.value,
        root.width,
        root.height,
        root.gap
    )
    readonly property int filledCount: {
        let count = 0;
        for (let i = 0; i < _rects.length; i++) {
            if (_rects[i].filled) count += 1;
        }
        return count;
    }

    implicitWidth: 42
    implicitHeight: 6

    Repeater {
        model: Math.max(1, root.segments)

        delegate: Rectangle {
            required property int index
            readonly property var seg: (index >= 0 && index < root._rects.length)
                ? root._rects[index]
                : ({ x: 0, y: 0, width: 0, height: 0, filled: false })

            objectName: "meterSegment_" + index
            x: seg.x
            y: seg.y
            width: Math.max(0, seg.width)
            height: Math.max(0, seg.height)
            radius: 0
            color: seg.filled
                ? (root.low ? root.lowColor : root.fillColor)
                : root.emptyColor
        }
    }
}
