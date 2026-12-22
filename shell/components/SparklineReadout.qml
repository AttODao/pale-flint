// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/ChamferGeometry.js" as ChamferGeometry

// Compact telemetry readout: uppercase label + tabular mono value + amber sparkline Canvas.
Item {
    id: root

    property string label: ""
    property string valueText: ""
    property var values: []
    property int maxSamples: 24
    property color lineColor: Theme.sparkAmber
    property real lineWidth: 1.2
    property color labelColor: Theme.flintTextMuted
    property color valueColor: Theme.chalkText
    property int sparkWidth: 44
    property int sparkHeight: 16

    implicitWidth: contentRow.implicitWidth
    implicitHeight: Math.max(contentRow.implicitHeight, sparkHeight)

    onValuesChanged: sparkCanvas.requestPaint()
    onMaxSamplesChanged: sparkCanvas.requestPaint()
    onLineColorChanged: sparkCanvas.requestPaint()
    onLineWidthChanged: sparkCanvas.requestPaint()

    Row {
        id: contentRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            Text {
                objectName: "sparklineLabel"
                visible: root.label.length > 0
                text: String(root.label || "").toUpperCase()
                color: root.labelColor
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.letterSpacing: 0.8
                font.weight: Font.Medium
            }

            Text {
                objectName: "sparklineValue"
                visible: root.valueText.length > 0
                text: root.valueText
                color: root.valueColor
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
        }

        Canvas {
            id: sparkCanvas
            objectName: "sparklineCanvas"
            anchors.verticalCenter: parent.verticalCenter
            width: root.sparkWidth
            height: root.sparkHeight
            antialiasing: true

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const pad = 1;
                const innerW = Math.max(0, width - pad * 2);
                const innerH = Math.max(0, height - pad * 2);
                const pts = ChamferGeometry.sparklinePoints(root.values, innerW, innerH, root.maxSamples);
                if (pts.length === 0) {
                    return;
                }
                ctx.strokeStyle = root.lineColor;
                ctx.fillStyle = root.lineColor;
                ctx.lineWidth = root.lineWidth;
                ctx.lineJoin = "miter";
                ctx.lineCap = "square";
                if (pts.length === 1) {
                    ctx.fillRect(pts[0].x + pad - 1, pts[0].y + pad - 1, 2, 2);
                    return;
                }
                ctx.beginPath();
                ctx.moveTo(pts[0].x + pad, pts[0].y + pad);
                for (let i = 1; i < pts.length; i++) {
                    ctx.lineTo(pts[i].x + pad, pts[i].y + pad);
                }
                ctx.stroke();
            }
        }
    }
}
