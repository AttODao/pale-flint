pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Resources tab: Per-core CPU grid, Memory & ZRAM breakdown, Network RX/TX chart, Disk I/O, Thermal Zones.
Column {
    id: root

    property var service: null
    property string paneMode: "sidebar"

    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice
    readonly property var ui: SysmonAppModel.uiMetrics(isTabletContext)

    spacing: root.ui.sectionGap

    readonly property var _cores: root.service ? ListUtil.toArray(root.service.coreMetrics) : []
    readonly property int _coreGap: root.isTabletContext ? 10 : 8
    readonly property int _coreInnerW: Math.max(100, root.width - root.ui.cardPad * 2)
    readonly property int _coreCols: Math.floor((root._coreInnerW - 3 * root._coreGap) / 4) >= (root.isTabletContext ? 140 : 120) ? 4 : 2
    readonly property int _coreWidth: Math.max(70, Math.floor((root._coreInnerW - (root._coreCols - 1) * root._coreGap) / root._coreCols))

    readonly property real _memTotal: root.service ? Math.max(1, Number(root.service.memTotalBytes) || 0) : 1
    readonly property real _memApps: root.service ? (Number(root.service.memAppsBytes) || 0) : 0
    readonly property real _memCache: root.service ? (Number(root.service.memCacheBytes) || 0) : 0
    readonly property real _memSwap: root.service ? (Number(root.service.memSwapUsedBytes) || 0) : 0
    readonly property real _zramUsed: root.service ? (Number(root.service.zramUsedBytes) || 0) : 0

    readonly property real _netRx: root.service ? (Number(root.service.netRxRate) || 0) : 0
    readonly property real _netTx: root.service ? (Number(root.service.netTxRate) || 0) : 0
    readonly property real _netPeak: {
        const rx = root.service ? ListUtil.toArray(root.service.netRxHistory) : [];
        const tx = root.service ? ListUtil.toArray(root.service.netTxHistory) : [];
        let m = 65536;
        for (let i = 0; i < rx.length; i++) {
            const v = Number(rx[i]) || 0;
            if (v > m) m = v;
        }
        for (let j = 0; j < tx.length; j++) {
            const v2 = Number(tx[j]) || 0;
            if (v2 > m) m = v2;
        }
        return m;
    }

    readonly property var _thermals: root.service ? ListUtil.toArray(root.service.thermals) : []

    // 1. Per-Core CPU Grid
    ChamferSurface {
        width: parent.width
        implicitHeight: coreCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: coreCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: 8

            Text {
                width: parent.width
                text: Strings.t("sysmon.resources.perCore", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.sectionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Grid {
                width: parent.width
                columns: root._coreCols
                columnSpacing: root._coreGap
                rowSpacing: root._coreGap

                Repeater {
                    model: root._cores

                    delegate: RecessedWell {
                        id: coreCell
                        required property var modelData
                        width: root._coreWidth
                        implicitHeight: cellCol.implicitHeight + (root.isTabletContext ? 16 : 12)
                        height: implicitHeight
                        clip: true

                        readonly property int pct: Math.max(0, Math.min(100, Math.round(Number(coreCell.modelData.percent) || 0)))
                        readonly property int mhz: Math.round((Number(coreCell.modelData.freqKHz) || 0) / 1000)

                        Column {
                            id: cellCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: root.isTabletContext ? 8 : 6
                            spacing: root.isTabletContext ? 6 : 4

                            Row {
                                width: parent.width
                                spacing: 4

                                Text {
                                    width: Math.max(24, parent.width - (root.isTabletContext ? 50 : 38))
                                    text: String(coreCell.modelData.label || ("CPU " + coreCell.modelData.id))
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.captionPx)
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: root.isTabletContext ? 46 : 34
                                    horizontalAlignment: Text.AlignRight
                                    text: coreCell.pct + "%"
                                    color: coreCell.pct >= 85 ? Theme.dangerOxide : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.captionPx)
                                    font.weight: Font.Bold
                                    font.features: ({ "tnum": 1 })
                                    elide: Text.ElideRight
                                }
                            }

                            SegmentedMeter {
                                width: parent.width
                                height: root.ui.meterH
                                segments: 8
                                gap: 2
                                value: coreCell.pct / 100.0
                                low: coreCell.pct >= 85
                                fillColor: Theme.sparkAmber
                                lowColor: Theme.dangerOxide
                            }

                            Text {
                                width: parent.width
                                text: coreCell.mhz > 0 ? (coreCell.mhz + " MHz") : "—"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. Memory & ZRAM Breakdown
    ChamferSurface {
        width: parent.width
        implicitHeight: memBreakCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: memBreakCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: root.isTabletContext ? 10 : 8

            Text {
                width: parent.width
                text: Strings.t("sysmon.resources.memoryBreakdown", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.sectionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Repeater {
                model: [
                    { label: Strings.t("sysmon.resources.apps", Config.locale), bytes: root._memApps, ratio: Math.min(1, root._memApps / root._memTotal), col: Theme.chalkSurface },
                    { label: Strings.t("sysmon.resources.buffersCached", Config.locale), bytes: root._memCache, ratio: Math.min(1, root._memCache / root._memTotal), col: Theme.sparkAmber },
                    { label: Strings.t("sysmon.resources.swapZram", Config.locale), bytes: Math.max(root._memSwap, root._zramUsed), ratio: Math.min(1, Math.max(root._memSwap, root._zramUsed) / root._memTotal), col: Theme.flintTextMuted }
                ]

                delegate: Column {
                    id: memRow
                    required property var modelData
                    width: memBreakCol.width
                    spacing: root.isTabletContext ? 6 : 4

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: Math.max(40, parent.width - (root.isTabletContext ? 118 : 96))
                            text: String(memRow.modelData.label)
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            elide: Text.ElideRight
                        }

                        Text {
                            width: root.isTabletContext ? 112 : 90
                            horizontalAlignment: Text.AlignRight
                            text: SysmonAppModel.formatBytes(memRow.modelData.bytes)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    RecessedWell {
                        width: parent.width
                        height: Math.max(8, root.ui.meterH)
                        clip: true

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.margins: 1
                            width: Math.max(0, Math.round((parent.width - 2) * memRow.modelData.ratio))
                            radius: 0
                            color: memRow.modelData.col
                        }
                    }
                }
            }
        }
    }

    // 3. Network RX/TX Chart + Disk I/O Readout
    ChamferSurface {
        width: parent.width
        implicitHeight: ioCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: ioCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: 8

            Row {
                width: parent.width
                spacing: 8

                Text {
                    width: Math.max(60, parent.width - (root.isTabletContext ? 140 : 120))
                    text: Strings.t("sysmon.resources.network", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.sectionPx)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: root.isTabletContext ? 132 : 112
                    horizontalAlignment: Text.AlignRight
                    text: root.service ? String(root.service.netSummary || "—") : "—"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.captionPx)
                    elide: Text.ElideRight
                }
            }

            SysmonChart {
                width: parent.width
                height: root.ui.chartH
                series: root.service ? root.service.netRxHistory : []
                secondarySeries: root.service ? root.service.netTxHistory : []
                minValue: 0
                maxValue: root._netPeak
                secondaryMinValue: 0
                secondaryMaxValue: root._netPeak
                lineColor: Theme.chalkSurface
                secondaryColor: Theme.sparkAmber
                revision: root.service ? root.service.historyRevision : 0
                primaryLegend: "RX " + SysmonAppModel.formatRate(root._netRx)
                secondaryLegend: "TX " + SysmonAppModel.formatRate(root._netTx)
            }

            Row {
                width: parent.width
                spacing: 8

                Text {
                    width: Math.max(60, Math.floor(parent.width * 0.38))
                    text: Strings.t("sysmon.resources.diskIo", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.sectionPx)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: Math.max(60, parent.width - Math.floor(parent.width * 0.38) - 8)
                    horizontalAlignment: Text.AlignRight
                    text: "R " + SysmonAppModel.formatRate(root.service ? root.service.diskReadRate : 0)
                        + " · W " + SysmonAppModel.formatRate(root.service ? root.service.diskWriteRate : 0)
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.bodyPx)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }
    }

    // 4. Thermal Zones
    ChamferSurface {
        width: parent.width
        implicitHeight: thermCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: thermCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: 6

            Text {
                width: parent.width
                text: Strings.t("sysmon.resources.thermals", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.sectionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Repeater {
                model: root._thermals

                delegate: Rectangle {
                    id: thRow
                    required property var modelData
                    required property int index
                    width: thermCol.width
                    height: root.isTabletContext ? 44 : 30
                    radius: 0
                    color: index % 2 === 0 ? Theme.flintWell : "transparent"
                    clip: true

                    readonly property real tC: Number(thRow.modelData.tempCelsius) || 0
                    readonly property bool hot: !!thRow.modelData.throttling || tC >= 80
                    readonly property int _tempW: root.isTabletContext ? 72 : 56
                    readonly property int _badgeW: root.isTabletContext ? 92 : 72

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(40, parent.width - (thRow.modelData.throttling ? (thRow._badgeW + thRow._tempW + 12) : (thRow._tempW + 6)))
                            text: String(thRow.modelData.label || thRow.modelData.id || "sensor")
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            elide: Text.ElideRight
                        }

                        InlayBadge {
                            visible: !!thRow.modelData.throttling
                            anchors.verticalCenter: parent.verticalCenter
                            maxWidth: thRow._badgeW
                            text: Strings.t("sysmon.resources.throttling", Config.locale)
                            active: false
                            fontPixelSize: Theme.px(root.ui.captionPx)
                            horizontalPadding: 5
                            verticalPadding: 2
                            inactiveFillColor: Theme.dangerFill
                            inactiveTextColor: Theme.dangerFg
                            borderColor: Theme.dangerOxide
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: thRow._tempW
                            horizontalAlignment: Text.AlignRight
                            text: thRow.tC.toFixed(1) + "°C"
                            color: thRow.hot ? Theme.dangerOxide : (thRow.tC >= 65 ? Theme.sparkAmber : Theme.chalkText)
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
