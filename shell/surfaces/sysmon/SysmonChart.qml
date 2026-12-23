pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Recessed mineral line/area chart using QtQuick Canvas.
// Repaints only when revision/series/size change; zero backdrop blur or rounded pills.
RecessedWell {
    id: root

    property var series: []
    property var secondarySeries: []
    property real minValue: 0
    property real maxValue: 100
    property real secondaryMinValue: 0
    property real secondaryMaxValue: 100
    property color lineColor: Theme.chalkSurface
    property color secondaryColor: Theme.sparkAmber
    property bool fillArea: true
    property int revision: 0
    property string primaryLegend: ""
    property string secondaryLegend: ""
    property string rightLegend: ""

    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice
    readonly property var ui: SysmonAppModel.uiMetrics(isTabletContext)

    implicitHeight: root.ui.chartH
    fillColor: Theme.flintWell
    topBorderColor: Theme.wellBorder
    bottomBorderColor: Theme.wellCatchlight
    clip: true

    onRevisionChanged: chartCanvas.requestPaint()
    onSeriesChanged: chartCanvas.requestPaint()
    onSecondarySeriesChanged: chartCanvas.requestPaint()
    onWidthChanged: chartCanvas.requestPaint()
    onHeightChanged: chartCanvas.requestPaint()

    Canvas {
        id: chartCanvas
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: legendBar.visible ? legendBar.top : parent.bottom
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        anchors.topMargin: 6
        anchors.bottomMargin: 4
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (!ctx || w <= 4 || h <= 4) return;

            ctx.clearRect(0, 0, w, h);

            // Subtle horizontal grid lines (25%, 50%, 75%)
            ctx.save();
            ctx.strokeStyle = Qt.rgba(Theme.hairlineInner.r, Theme.hairlineInner.g, Theme.hairlineInner.b, 0.75);
            ctx.lineWidth = 1;
            const gridSteps = [0.25, 0.5, 0.75];
            for (let g = 0; g < gridSteps.length; g++) {
                const gy = Math.round(h * gridSteps[g]) + 0.5;
                ctx.beginPath();
                ctx.moveTo(0, gy);
                ctx.lineTo(w, gy);
                ctx.stroke();
            }
            ctx.restore();

            const pts = ListUtil.toArray(root.series);
            const secPts = ListUtil.toArray(root.secondarySeries);

            function drawLine(arr, minV, maxV, strokeCol, doFill, dashed) {
                if (arr.length < 2) return;
                const span = Math.max(0.0001, maxV - minV);
                const stepX = w / Math.max(1, arr.length - 1);

                ctx.save();
                if (doFill) {
                    ctx.beginPath();
                    for (let i = 0; i < arr.length; i++) {
                        const v = Math.max(minV, Math.min(maxV, Number(arr[i]) || 0));
                        const x = i * stepX;
                        const y = h - ((v - minV) / span) * (h - 4) - 2;
                        if (i === 0) ctx.moveTo(x, y);
                        else ctx.lineTo(x, y);
                    }
                    ctx.lineTo(w, h);
                    ctx.lineTo(0, h);
                    ctx.closePath();
                    ctx.fillStyle = Qt.rgba(strokeCol.r, strokeCol.g, strokeCol.b, 0.14);
                    ctx.fill();
                }

                ctx.beginPath();
                if (dashed && typeof ctx.setLineDash === "function") {
                    ctx.setLineDash([4, 3]);
                }
                for (let j = 0; j < arr.length; j++) {
                    const v2 = Math.max(minV, Math.min(maxV, Number(arr[j]) || 0));
                    const x2 = j * stepX;
                    const y2 = h - ((v2 - minV) / span) * (h - 4) - 2;
                    if (j === 0) ctx.moveTo(x2, y2);
                    else ctx.lineTo(x2, y2);
                }
                ctx.strokeStyle = strokeCol;
                ctx.lineWidth = dashed ? 1.5 : 1.75;
                ctx.stroke();
                ctx.restore();
            }

            drawLine(pts, root.minValue, root.maxValue, root.lineColor, root.fillArea, false);
            if (secPts.length >= 2) {
                drawLine(secPts, root.secondaryMinValue, root.secondaryMaxValue, root.secondaryColor, false, true);
            }
        }
    }

    Item {
        id: legendBar
        visible: root.primaryLegend.length > 0 || root.secondaryLegend.length > 0 || root.rightLegend.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: 5
        height: visible ? (root.isTabletContext ? 22 : 16) : 0

        Row {
            id: leftLegends
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            width: Math.max(0, parent.width - (rightLegendText.visible ? (rightLegendText.width + 8) : 0))
            clip: true

            Row {
                visible: root.primaryLegend.length > 0
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 2
                    radius: 0
                    color: root.lineColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.primaryLegend
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.captionPx)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }

            Row {
                visible: root.secondaryLegend.length > 0
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 2
                    radius: 0
                    color: root.secondaryColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.secondaryLegend
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.captionPx)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }

        Text {
            id: rightLegendText
            visible: root.rightLegend.length > 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.floor(parent.width * 0.45))
            horizontalAlignment: Text.AlignRight
            text: root.rightLegend
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(root.ui.captionPx)
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
        }
    }
}
