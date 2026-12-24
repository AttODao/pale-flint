pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Shapes
import "../../core"

// Crisp monochrome geometric stroke glyphs (zero emoji, zero qtsvg dependency).
Item {
    id: root

    property string name: "clock"
    property color strokeColor: Theme.chalkText
    property real strokeWidth: 1.5
    property int glyphSize: 16

    implicitWidth: glyphSize
    implicitHeight: glyphSize
    width: glyphSize
    height: glyphSize

    function _pathFor(n) {
        switch (String(n || "")) {
        case "calendar":
            return "M 3 5 H 21 V 20 H 3 Z M 3 10 H 21 M 8 3 V 7 M 16 3 V 7";
        case "globe":
        case "world":
            return "M 12 3 A 9 9 0 1 0 12 21 A 9 9 0 1 0 12 3 M 3 12 H 21 M 12 3 C 8.5 7 8.5 17 12 21 M 12 3 C 15.5 7 15.5 17 12 21";
        case "alarm":
            return "M 12 5 A 8 8 0 1 0 12 21 A 8 8 0 1 0 12 5 M 12 9 V 13 L 15 15 M 4 4 L 7 2 M 20 4 L 17 2";
        case "timer":
            return "M 9 2 H 15 M 12 2 V 5 M 12 6 A 7.5 7.5 0 1 0 12 21 A 7.5 7.5 0 1 0 12 6 M 12 10 V 13.5 L 15 15";
        case "stopwatch":
            return "M 9 2 H 15 M 12 2 V 5 M 17.5 6.5 L 19.5 4.5 M 12 6 A 7.5 7.5 0 1 0 12 21 A 7.5 7.5 0 1 0 12 6 M 12 13.5 L 15.5 10";
        case "standby":
            return "M 4 5 H 20 V 19 H 4 Z M 8 10 H 10 V 14 H 8 Z M 14 10 H 16 V 14 H 14 Z M 12 10 V 10.5 M 12 13.5 V 14";
        case "plus":
            return "M 12 5 V 19 M 5 12 H 19";
        case "chevronLeft":
            return "M 15 6 L 9 12 L 15 18";
        case "chevronRight":
            return "M 9 6 L 15 12 L 9 18";
        case "sync":
            return "M 4 12 A 8 8 0 0 1 18 6.5 L 20 4 M 20 4 V 9 H 15 M 20 12 A 8 8 0 0 1 6 17.5 L 4 20 M 4 20 V 15 H 9";
        case "layers":
            return "M 12 3 L 21 8 L 12 13 L 3 8 Z M 3 13 L 12 18 L 21 13";
        case "boltOff":
            return "M 13 3 L 6 13 H 12 L 11 21 L 18 11 H 12 Z M 3 3 L 21 21";
        case "bolt":
            return "M 13 3 L 6 13 H 12 L 11 21 L 18 11 H 12 Z";
        case "close":
            return "M 6 6 L 18 18 M 18 6 L 6 18";
        case "play":
            return "M 7 5 L 19 12 L 7 19 Z";
        case "pause":
            return "M 8 5 V 19 M 16 5 V 19";
        case "stop":
            return "M 6 6 H 18 V 18 H 6 Z";
        case "focus":
            return "M 5 5 H 19 V 19 H 5 Z M 9 12 H 15 M 12 9 V 15";
        case "copy":
            return "M 8 8 H 19 V 19 H 8 Z M 5 16 H 4 V 4 H 16 V 5";
        case "alert":
            return "M 12 4 L 21 20 H 3 Z M 12 10 V 14 M 12 17 V 17.5";
        case "check":
            return "M 5 12.5 L 10 17.5 L 19 7";
        case "trash":
            return "M 4 7 H 20 M 9 7 V 4 H 15 V 7 M 6 7 L 7 20 H 17 L 18 7";
        default:
            return "M 12 4 A 8 8 0 1 0 12 20 A 8 8 0 1 0 12 4 M 12 8 V 12 L 15 14";
        }
    }

    Shape {
        id: shape
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: false

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.strokeColor
            strokeWidth: root.strokeWidth * (24.0 / Math.max(8, root.glyphSize))
            capStyle: ShapePath.SquareCap
            joinStyle: ShapePath.MiterJoin
            scale: Qt.size(root.width / 24.0, root.height / 24.0)

            PathSvg {
                path: root._pathFor(root.name)
            }
        }
    }
}
