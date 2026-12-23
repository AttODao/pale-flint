// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Shapes
import Quickshell
import "../core"
import "../core/ChamferGeometry.js" as ChamferGeometry

// Architectural Mineral chamfered plate rendered via single-quad GPU SDF ShaderEffect
// (with automatic QtQuick.Shapes fallback when .frag.qsb is unavailable or
// PALE_FLINT_CHAMFER_FALLBACK=1 is set).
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

    readonly property bool forceFallback: Quickshell.env("PALE_FLINT_CHAMFER_FALLBACK") === "1"
    readonly property bool usingShader: !forceFallback && shaderPlate.status !== ShaderEffect.Error

    readonly property real _effectiveChamfer: ChamferGeometry.clampChamfer(root.chamferSize, root.width, root.height)
    readonly property real _effectiveNotch: (root.cornerNotch && root.chamferTR && root._effectiveChamfer > 0)
        ? Math.min(root.cornerNotchSize >= 0 ? root.cornerNotchSize : root._effectiveChamfer, root._effectiveChamfer)
        : 0
    readonly property bool _hasTopGap: root.topGapStart >= 0 && root.topGapEnd > root.topGapStart
    readonly property real _dpr: (Screen.devicePixelRatio > 0) ? Screen.devicePixelRatio : 1.0

    ShaderEffect {
        id: shaderPlate
        objectName: "chamferSurfaceShape"
        anchors.fill: parent
        z: -1
        visible: root.usingShader && root.width > 0 && root.height > 0
        blending: true
        supportsAtlasTextures: false
        fragmentShader: root.forceFallback ? "" : Qt.resolvedUrl("shaders/chamfer.frag.qsb")

        property vector4d uSize: Qt.vector4d(
            root.width,
            root.height,
            root._effectiveChamfer,
            root.borderWidth
        )
        property vector4d uCorners: Qt.vector4d(
            root.chamferTL ? 1.0 : 0.0,
            root.chamferTR ? 1.0 : 0.0,
            root.chamferBL ? 1.0 : 0.0,
            root.chamferBR ? 1.0 : 0.0
        )
        property vector4d uFlags: Qt.vector4d(
            root.insetHairline ? 1.0 : 0.0,
            Theme.innerInset,
            root.openBottom ? 1.0 : 0.0,
            root._effectiveNotch
        )
        property vector4d uTopGap: Qt.vector4d(
            root._hasTopGap ? root.topGapStart : 0.0,
            root._hasTopGap ? root.topGapEnd : 0.0,
            root._hasTopGap ? 1.0 : 0.0,
            root._dpr
        )
        property color uFillColor: root.fillColor
        property color uBorderColor: root.borderColor
        property color uInsetColor: root.insetColor
        property color uSparkColor: root.sparkColor
    }

    Loader {
        id: fallbackLoader
        objectName: "chamferFallbackLoader"
        anchors.fill: parent
        z: -1
        active: !root.usingShader && root.width > 0 && root.height > 0
        sourceComponent: fallbackShapeComponent
    }

    Component {
        id: fallbackShapeComponent

        Shape {
            id: plateShape
            objectName: "chamferSurfaceFallbackShape"
            anchors.fill: parent

            readonly property var cornerOpts: ({
                chamferTL: root.chamferTL,
                chamferTR: root.chamferTR,
                chamferBL: root.chamferBL,
                chamferBR: root.chamferBR,
                size: root.chamferSize
            })
            readonly property string fillPath: ChamferGeometry.pointsToSvgPath(
                ChamferGeometry.chamferPoints(root.width, root.height, cornerOpts),
                true
            )
            readonly property string borderPath: (root.borderWidth > 0 && root.borderColor.a > 0)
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
            readonly property string insetPath: root.insetHairline
                ? ((root.openBottom || root._hasTopGap)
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
                        ChamferGeometry.insetPoints(root.width, root.height, Theme.innerInset, cornerOpts),
                        true
                    ))
                : ""
            readonly property string notchPath: (root._effectiveNotch > 0)
                ? ChamferGeometry.pointsToSvgPath(
                    ChamferGeometry.cornerNotchPoints(
                        root.width,
                        root.height,
                        root._effectiveChamfer,
                        root._effectiveNotch
                    ),
                    true
                )
                : ""

            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillColor: root.fillColor

                PathSvg {
                    path: plateShape.fillPath
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeWidth: plateShape.borderPath.length > 0 ? root.borderWidth : -1
                strokeColor: plateShape.borderPath.length > 0 ? root.borderColor : "transparent"
                joinStyle: ShapePath.MiterJoin
                capStyle: ShapePath.SquareCap

                PathSvg {
                    path: plateShape.borderPath
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeWidth: plateShape.insetPath.length > 0 ? 1 : -1
                strokeColor: plateShape.insetPath.length > 0 ? root.insetColor : "transparent"
                joinStyle: ShapePath.MiterJoin
                capStyle: ShapePath.SquareCap

                PathSvg {
                    path: plateShape.insetPath
                }
            }

            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillColor: plateShape.notchPath.length > 0 ? root.sparkColor : "transparent"

                PathSvg {
                    path: plateShape.notchPath
                }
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
