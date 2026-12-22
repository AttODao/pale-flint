// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Recessed telemetry well hosting SparklineReadout pairs for CPU XX% and MEM X.XG.
// Condenses to tabular text readouts on narrow portrait viewports.
Item {
    id: root

    property var bar: null
    readonly property var sysmonService: bar ? bar.sysmonService : null
    readonly property var cfg: (Config.bar && Config.bar.sysmon) ? Config.bar.sysmon : ({})
    readonly property bool showCpu: cfg.showCpu !== false
    readonly property bool showMem: cfg.showMemory !== false
    readonly property bool showTemp: cfg.showTemp !== false
    readonly property bool hasTempReading: !!(sysmonService && sysmonService.hasTemp)
    readonly property int tempCelsius: sysmonService ? Math.round(sysmonService.tempCelsius) : -1
    readonly property bool showTempItem: showTemp && hasTempReading
    readonly property bool highTemp: tempCelsius >= 85
    readonly property bool showSparklines: !bar || bar.showSparklines !== false
    readonly property int cpuVal: sysmonService ? Math.max(0, Math.min(100, Math.round(sysmonService.cpuPercent))) : 0
    readonly property real memGiB: sysmonService ? Number(sysmonService.memUsedGiB || 0) : 0
    readonly property int memPct: sysmonService ? Math.max(0, Math.min(100, Math.round(sysmonService.memPercent))) : 0
    readonly property bool highCpu: cpuVal >= 85
    readonly property bool highMem: memPct >= 85
    readonly property bool moduleVisible: sysmonService !== null && (showCpu || showMem || showTempItem)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, (showSparklines ? sparkRow.implicitWidth : compactRow.implicitWidth) + 14)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: "システムモニタ"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.systemTabRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.systemTabRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.systemTabRequested(); event.accepted = true; }

    RecessedWell {
        anchors.centerIn: parent
        width: (root.showSparklines ? sparkRow.implicitWidth : compactRow.implicitWidth) + 14
        height: Profile.isTablet ? 28 : 24
        topBorderColor: root.activeFocus ? Theme.focusRing : Theme.wellBorder
        bottomBorderColor: root.activeFocus ? Theme.focusRing : Theme.wellCatchlight

        Row {
            id: sparkRow
        visible: root.showSparklines
        anchors.centerIn: parent
        spacing: 10

        SparklineReadout {
            visible: root.showCpu
            anchors.verticalCenter: parent.verticalCenter
            label: "CPU"
            valueText: root.cpuVal + "%"
            values: root.sysmonService ? root.sysmonService.cpuHistory : []
            lineColor: root.highCpu ? Theme.dangerOxide : Theme.sparkAmber
            valueColor: root.highCpu ? Theme.dangerOxide : Theme.chalkText
            sparkWidth: 38
            sparkHeight: 16
        }

        Rectangle {
            visible: root.showCpu && root.showMem
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.borderWidth
            height: 14
            color: Theme.hairlineInner
        }

        SparklineReadout {
            visible: root.showMem
            anchors.verticalCenter: parent.verticalCenter
            label: "MEM"
            valueText: root.memGiB.toFixed(1) + "G"
            values: root.sysmonService ? root.sysmonService.memHistory : []
            lineColor: root.highMem ? Theme.dangerOxide : Theme.sparkAmber
            valueColor: root.highMem ? Theme.dangerOxide : Theme.chalkText
            sparkWidth: 38
            sparkHeight: 16
        }

        Rectangle {
            visible: (root.showCpu || root.showMem) && root.showTempItem
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.borderWidth
            height: 14
            color: Theme.hairlineInner
        }

        Text {
            visible: root.showTempItem
            anchors.verticalCenter: parent.verticalCenter
            text: root.tempCelsius + "°C"
            color: root.highTemp ? Theme.dangerOxide : (root.tempCelsius >= 70 ? Theme.sparkAmber : Theme.chalkText)
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
    }

    Row {
        id: compactRow
        visible: !root.showSparklines
        anchors.centerIn: parent
        spacing: 8

        Text {
            visible: root.showCpu
            anchors.verticalCenter: parent.verticalCenter
            text: "CPU " + root.cpuVal + "%"
            color: root.highCpu ? Theme.dangerOxide : Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }

        Text {
            visible: root.showMem
            anchors.verticalCenter: parent.verticalCenter
            text: "MEM " + root.memGiB.toFixed(1) + "G"
            color: root.highMem ? Theme.dangerOxide : Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }

        Text {
            visible: root.showTempItem
            anchors.verticalCenter: parent.verticalCenter
            text: root.tempCelsius + "°C"
            color: root.highTemp ? Theme.dangerOxide : (root.tempCelsius >= 70 ? Theme.sparkAmber : Theme.chalkText)
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
    }
    }

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.systemTabRequested()
    }
}
