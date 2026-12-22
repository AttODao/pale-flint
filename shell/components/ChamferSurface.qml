// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Shapes
import "../core"
import "../core/ChamferGeometry.js" as ChamferGeometry

// Architectural Mineral chamfered plate rendered via QtQuick.Shapes.
// Supports per-corner 45-degree chamfers, inset bevel hairline, top spark bar,
// top-right amber corner notch, open bottom (folder tabs), and top border gap (drawer frame).
Item {
    id: root

    property bool chamferTL: true
    property bool chamferTR: true
    property bool chamferBL: true
    property bool chamferBR: true
    property real chamferSize: Theme.chamferMd

    property color fillColor: Theme.flintBase
    property color borderColor: Theme.hairlineOuter
    property real borderWidth: Theme.borderWidth

    property bool insetHairline: false
    property color insetColor: Theme.hairlineInner
    property bool topSparkActive: false
    property bool cornerNotch: false
    property real cornerNotchSize: -1
    property color sparkColor: Theme.sparkAmber

    property bool openBottom: false
    property real topGapStart: -1
    property real topGapEnd: -1

    readonly property real _effectiveChamfer: ChamferGeometry.clampChamfer(root.chamferSize, root.width, root.height)
    readonly property var _cornerOpts: ({
        chamferTL: root.chamferTL,
        chamferTR: root.chamferTR,
        chamferBL: root.chamferBL,
        chamferBR: root.chamferBR,
        size: root.chamferSize
    })
    readonly property string _fillPath: ChamferGeometry.pointsToSvgPath(
        ChamferGeometry.chamferPoints(root.width, root.height, root._cornerOpts),
        true
    )
    readonly property string _borderPath: (root.borderWidth > 0 && root.borderColor.a > 0)
        ? ChamferGeometry.segmentsToSvgPath(
            ChamferGeometry.openBorderSegments(root.width, root.height, {
                chamferTL: root.chamferTL,
                chamferTR: root.chamferTR,
                chamferBL: root.chamferBL,
                chamferBR: root.chamferBR,
                size: root.chamferSize,
                inset: root.borderWidth * 0.5,
                openBottom: root.openBottom,
                topGapStart: root.topGapStart,
                topGapEnd: root.topGapEnd
            })
        )
        : ""
    readonly property string _insetPath: root.insetHairline
        ? ((root.openBottom || (root.topGapStart >= 0 && root.topGapEnd > root.topGapStart))
            ? ChamferGeometry.segmentsToSvgPath(
                ChamferGeometry.openBorderSegments(root.width, root.height, {
                    chamferTL: root.chamferTL,
                    chamferTR: root.chamferTR,
                    chamferBL: root.chamferBL,
                    chamferBR: root.chamferBR,
                    size: root.chamferSize,
                    inset: Theme.innerInset,
                    openBottom: root.openBottom,
                    topGapStart: root.topGapStart,
                    topGapEnd: root.topGapEnd
                })
            )
            : ChamferGeometry.pointsToSvgPath(
                ChamferGeometry.insetPoints(root.width, root.height, Theme.innerInset, root._cornerOpts),
                true
            ))
        : ""
    readonly property string _notchPath: (root.cornerNotch && root.chamferTR && root._effectiveChamfer > 0)
        ? ChamferGeometry.pointsToSvgPath(
            ChamferGeometry.cornerNotchPoints(
                root.width,
                root.height,
                root._effectiveChamfer,
                root.cornerNotchSize >= 0 ? root.cornerNotchSize : root._effectiveChamfer
            ),
            true
        )
        : ""

    Shape {
        id: plateShape
        objectName: "chamferSurfaceShape"
        anchors.fill: parent
        z: -1
        visible: root.width > 0 && root.height > 0

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.fillColor

            PathSvg {
                path: root._fillPath
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeWidth: root._borderPath.length > 0 ? root.borderWidth : -1
            strokeColor: root._borderPath.length > 0 ? root.borderColor : "transparent"
            joinStyle: ShapePath.MiterJoin
            capStyle: ShapePath.SquareCap

            PathSvg {
                path: root._borderPath
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeWidth: root._insetPath.length > 0 ? 1 : -1
            strokeColor: root._insetPath.length > 0 ? root.insetColor : "transparent"
            joinStyle: ShapePath.MiterJoin
            capStyle: ShapePath.SquareCap

            PathSvg {
                path: root._insetPath
            }
        }

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root._notchPath.length > 0 ? root.sparkColor : "transparent"

            PathSvg {
                path: root._notchPath
            }
        }
    }

    Rectangle {
        id: topSparkBar
        objectName: "chamferTopSpark"
        visible: root.topSparkActive && root.width > 0 && root.height > 0
        z: 0
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.chamferTL ? root._effectiveChamfer : 0
        anchors.rightMargin: root.chamferTR ? root._effectiveChamfer : 0
        height: Theme.sparkLineWidth
        color: root.sparkColor
    }
}
