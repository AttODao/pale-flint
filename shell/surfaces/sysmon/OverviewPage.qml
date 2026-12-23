pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Overview tab: 4 KPI cards, Storage Cleanup suggestion banner, 60s charts, Top Consumers.
Column {
    id: root

    property var service: null
    property string paneMode: "sidebar"

    signal openCleanupRequested()
    signal selectProcessRequested(int pid)

    spacing: 12

    readonly property bool _isWide: root.width >= 600
    readonly property int _kpiCols: root._isWide ? 4 : 2
    readonly property int _kpiGap: 10
    readonly property int _kpiCardWidth: Math.max(80, Math.floor((root.width - (root._kpiCols - 1) * root._kpiGap) / root._kpiCols))
    readonly property int _chartCols: root.width >= 560 ? 2 : 1
    readonly property int _chartGap: 10
    readonly property int _chartCardWidth: Math.max(120, Math.floor((root.width - (root._chartCols - 1) * root._chartGap) / root._chartCols))

    readonly property int _cpuPct: root.service ? Math.max(0, Math.min(100, Math.round(Number(root.service.cpuPercent) || 0))) : 0
    readonly property real _tempC: root.service ? Number(root.service.tempCelsius) : -1
    readonly property int _memPct: root.service ? Math.max(0, Math.min(100, Math.round(Number(root.service.memPercent) || 0))) : 0
    readonly property real _memUsed: root.service ? (Number(root.service.memUsedBytes) || 0) : 0
    readonly property real _memTotal: root.service ? (Number(root.service.memTotalBytes) || 0) : 0
    readonly property real _zramUsed: root.service ? (Number(root.service.zramUsedBytes) || 0) : 0
    readonly property bool _gpuAvail: !!(root.service && root.service.gpuAvailable)
    readonly property int _gpuPct: root.service ? Math.max(0, Math.min(100, Math.round(Number(root.service.gpuPercent) || 0))) : 0
    readonly property var _rootFs: (root.service && root.service.rootFs) ? root.service.rootFs : ({ totalBytes: 0, usedBytes: 0, availableBytes: 0, percent: 0 })
    readonly property int _storagePct: Math.max(0, Math.min(100, Math.round(Number(root._rootFs.percent) || 0)))
    readonly property real _reclaimBytes: root.service ? (Number(root.service.reclaimableBytes) || 0) : 0
    readonly property bool _showCleanupBanner: root._reclaimBytes > (100 * 1024 * 1024) || root._storagePct >= 75

    readonly property var _topProcs: {
        const raw = root.service ? ListUtil.toArray(root.service.processes) : [];
        const sorted = SysmonAppModel.filterAndSortProcesses(raw, { kind: "all", sortBy: "cpu", query: "" });
        return sorted.slice(0, 5);
    }

    // 1. 4 Chamfered KPI Cards (4-col wide, 2x2 narrow)
    Grid {
        id: kpiGrid
        width: parent.width
        columns: root._kpiCols
        columnSpacing: root._kpiGap
        rowSpacing: root._kpiGap

        // KPI 1: CPU
        ChamferSurface {
            width: root._kpiCardWidth
            implicitHeight: cpuKpiCol.implicitHeight + 20
            height: implicitHeight
            clip: true
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintPlate
            borderColor: root._cpuPct >= 85 ? Theme.dangerOxide : Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true

            Column {
                id: cpuKpiCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                Text {
                    width: parent.width
                    text: Strings.t("sysmon.kpi.cpu", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root._cpuPct + "%"
                    color: root._cpuPct >= 85 ? Theme.dangerOxide : Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(20)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                SegmentedMeter {
                    width: parent.width
                    height: 6
                    segments: 10
                    gap: 2
                    value: root._cpuPct / 100.0
                    low: root._cpuPct >= 85
                    fillColor: Theme.sparkAmber
                    lowColor: Theme.dangerOxide
                }

                Text {
                    width: parent.width
                    text: root._tempC > 0 ? (Math.round(root._tempC) + "°C") : "—"
                    color: root._tempC >= 80 ? Theme.dangerOxide : (root._tempC >= 65 ? Theme.sparkAmber : Theme.flintTextMuted)
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }

        // KPI 2: Memory + ZRAM
        ChamferSurface {
            width: root._kpiCardWidth
            implicitHeight: memKpiCol.implicitHeight + 20
            height: implicitHeight
            clip: true
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintPlate
            borderColor: root._memPct >= 88 ? Theme.dangerOxide : Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true

            Column {
                id: memKpiCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                Text {
                    width: parent.width
                    text: Strings.t("sysmon.kpi.memory", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root._memPct + "%"
                    color: root._memPct >= 88 ? Theme.dangerOxide : Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(20)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                SegmentedMeter {
                    width: parent.width
                    height: 6
                    segments: 10
                    gap: 2
                    value: root._memPct / 100.0
                    low: root._memPct >= 88
                    fillColor: Theme.chalkSurface
                    lowColor: Theme.dangerOxide
                }

                Text {
                    width: parent.width
                    text: SysmonAppModel.formatCompactBytes(root._memUsed) + "/" + SysmonAppModel.formatCompactBytes(root._memTotal)
                        + (root._zramUsed > 0 ? (" · Z " + SysmonAppModel.formatCompactBytes(root._zramUsed)) : "")
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }

        // KPI 3: GPU
        ChamferSurface {
            width: root._kpiCardWidth
            implicitHeight: gpuKpiCol.implicitHeight + 20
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
                id: gpuKpiCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                Text {
                    width: parent.width
                    text: Strings.t("sysmon.kpi.gpu", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root._gpuAvail ? (root._gpuPct + "%") : "—"
                    color: root._gpuAvail ? Theme.chalkText : Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(20)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                SegmentedMeter {
                    width: parent.width
                    height: 6
                    segments: 10
                    gap: 2
                    value: root._gpuAvail ? (root._gpuPct / 100.0) : 0
                    low: root._gpuPct >= 90
                    fillColor: Theme.sparkAmber
                    lowColor: Theme.dangerOxide
                }

                Text {
                    width: parent.width
                    text: root._gpuAvail
                        ? (String(root.service.gpuName || "GPU")
                            + (Number(root.service.gpuFreqMHz) > 0 ? (" · " + Math.round(Number(root.service.gpuFreqMHz)) + "MHz") : ""))
                        : Strings.t("sysmon.kpi.unavailable", Config.locale)
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }

        // KPI 4: Storage
        ChamferSurface {
            width: root._kpiCardWidth
            implicitHeight: storKpiCol.implicitHeight + 20
            height: implicitHeight
            clip: true
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintPlate
            borderColor: root._storagePct >= 85 ? Theme.sparkAmber : Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true

            Column {
                id: storKpiCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                Text {
                    width: parent.width
                    text: Strings.t("sysmon.kpi.storage", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root._storagePct + "%"
                    color: root._storagePct >= 90 ? Theme.dangerOxide : (root._storagePct >= 75 ? Theme.sparkAmber : Theme.chalkText)
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(20)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                SegmentedMeter {
                    width: parent.width
                    height: 6
                    segments: 10
                    gap: 2
                    value: root._storagePct / 100.0
                    low: root._storagePct >= 90
                    fillColor: root._storagePct >= 75 ? Theme.sparkAmber : Theme.chalkSurface
                    lowColor: Theme.dangerOxide
                }

                Text {
                    width: parent.width
                    text: SysmonAppModel.formatCompactBytes(Number(root._rootFs.availableBytes) || 0) + " free"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }
    }

    // 2. Storage Cleanup Suggestion Banner (amber-notched)
    ChamferSurface {
        id: cleanupBanner
        objectName: "sysmonOverviewCleanupBanner"
        visible: root._showCleanupBanner
        width: parent.width
        implicitHeight: bannerFlow.implicitHeight + 20
        height: visible ? implicitHeight : 0
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.sparkAmber
        borderWidth: Theme.borderWidth
        cornerNotch: true
        sparkColor: Theme.sparkAmber

        Flow {
            id: bannerFlow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            Text {
                width: Math.max(80, bannerFlow.width >= 360 ? (bannerFlow.width - openCleanupBtn.implicitWidth - 12) : bannerFlow.width)
                text: Strings.t("sysmon.overview.cleanupBanner", Config.locale, {
                    size: SysmonAppModel.formatBytes(root._reclaimBytes)
                })
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }

            InlayBadge {
                id: openCleanupBtn
                objectName: "sysmonOverviewOpenCleanupBtn"
                maxWidth: Math.max(80, bannerFlow.width)
                text: Strings.t("sysmon.overview.openCleanup", Config.locale)
                uppercase: false
                active: true
                showCornerNotch: true
                clickable: true
                fontPixelSize: Theme.px(11)
                horizontalPadding: 10
                verticalPadding: Profile.isTablet ? 10 : 5
                activeFillColor: Theme.sparkAmber
                activeTextColor: Theme.inkOnChalk
                borderColor: Theme.sparkAmber
                onClicked: root.openCleanupRequested()
            }
        }
    }

    // 3. 60s Telemetry Charts (2-col wide, 1-col narrow)
    Grid {
        width: parent.width
        columns: root._chartCols
        columnSpacing: root._chartGap
        rowSpacing: root._chartGap

        // Chart A: CPU & Thermal
        ChamferSurface {
            width: root._chartCardWidth
            implicitHeight: cpuChartCol.implicitHeight + 20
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
                id: cpuChartCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    width: parent.width
                    text: Strings.t("sysmon.overview.cpuThermalChart", Config.locale).toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                SysmonChart {
                    width: parent.width
                    height: 118
                    series: root.service ? root.service.cpuHistory : []
                    secondarySeries: root.service ? root.service.tempHistory : []
                    minValue: 0
                    maxValue: 100
                    secondaryMinValue: 20
                    secondaryMaxValue: 105
                    lineColor: Theme.chalkSurface
                    secondaryColor: Theme.sparkAmber
                    revision: root.service ? root.service.historyRevision : 0
                    primaryLegend: "CPU " + root._cpuPct + "%"
                    secondaryLegend: root._tempC > 0 ? (Math.round(root._tempC) + "°C") : ""
                }
            }
        }

        // Chart B: Battery & Power (or Memory history on desktops without battery)
        ChamferSurface {
            width: root._chartCardWidth
            implicitHeight: pwrChartCol.implicitHeight + 20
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

            readonly property bool hasBat: !!(root.service && root.service.batteryAvailable)

            Column {
                id: pwrChartCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    width: parent.width
                    text: (parent.parent.hasBat
                        ? Strings.t("sysmon.overview.batteryPowerChart", Config.locale)
                        : Strings.t("sysmon.kpi.memory", Config.locale) + " (60s)").toUpperCase()
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    elide: Text.ElideRight
                }

                SysmonChart {
                    width: parent.width
                    height: 118
                    series: parent.parent.hasBat
                        ? (root.service ? root.service.batteryPowerHistory : [])
                        : (root.service ? root.service.memHistory : [])
                    minValue: 0
                    maxValue: parent.parent.hasBat ? 45 : 100
                    lineColor: Theme.sparkAmber
                    revision: root.service ? root.service.historyRevision : 0
                    primaryLegend: parent.parent.hasBat
                        ? ((Number(root.service.batteryPowerW) || 0).toFixed(1) + "W")
                        : ("RAM " + root._memPct + "%")
                    rightLegend: parent.parent.hasBat
                        ? (Math.round(Number(root.service.batteryPercent) || 0) + "% · " + SysmonAppModel.formatDurationMin(root.service.batteryRemainingMin))
                        : SysmonAppModel.formatCompactBytes(root._memUsed)
                }
            }
        }
    }

    // 4. Top Consumers Card
    ChamferSurface {
        width: parent.width
        implicitHeight: topCol.implicitHeight + 20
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
            id: topCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 6

            Text {
                width: parent.width
                text: Strings.t("sysmon.overview.topConsumers", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Text {
                visible: root._topProcs.length === 0
                width: parent.width
                text: Strings.t("sysmon.processes.empty", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                elide: Text.ElideRight
            }

            Repeater {
                model: root._topProcs

                delegate: Rectangle {
                    id: topRow
                    required property var modelData
                    required property int index
                    width: topCol.width
                    height: Profile.isTablet ? 44 : 32
                    radius: 0
                    color: topTap.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && topHover.hovered) ? Theme.surfaceHigh : (index % 2 === 0 ? Theme.flintWell : "transparent"))
                    clip: true

                    readonly property real _cpuVal: Number(topRow.modelData.cpuPercent) || 0
                    readonly property real _rssVal: Number(topRow.modelData.rssBytes) || 0

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(40, parent.width - 132)
                            text: String(topRow.modelData.name || "—")
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 48
                            horizontalAlignment: Text.AlignRight
                            text: topRow._cpuVal.toFixed(1) + "%"
                            color: topRow._cpuVal >= 50 ? Theme.sparkAmber : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 68
                            horizontalAlignment: Text.AlignRight
                            text: SysmonAppModel.formatCompactBytes(topRow._rssVal)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler {
                        id: topHover
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: topTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.selectProcessRequested(Number(topRow.modelData.pid) || 0)
                    }
                }
            }
        }
    }
}
