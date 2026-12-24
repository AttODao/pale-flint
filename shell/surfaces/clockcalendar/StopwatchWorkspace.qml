pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Stopwatch Workspace:
// - Unified 144px Hero Chronograph (MM:SS.cc + active lap + Start/Stop/Lap/Reset)
// - Lap Table with [FASTEST] (safeChalk) & [SLOWEST] (dangerOxide) badges
// - Hides secondary DELTA column at 340px Slide Over to guarantee zero overflow
// - Unified 320px Right Context Pane: Fastest / Slowest / Average stats + Copy footer
Item {
    id: root

    property var service: null
    property string layoutMode: "desktop"
    property bool copiedFlag: false
    property real _liveNowMs: Date.now()
    property real _anchorWallMs: 0
    property real _anchorElapsedMs: 0

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property int _rightPaneW: root._isDesktop ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)

    readonly property var _sw: (root.service && root.service.stopwatch) ? root.service.stopwatch : ({ running: false, elapsedMs: 0, activeLapMs: 0, startedWallMs: 0, laps: [] })
    readonly property var _laps: ClockCal.annotateLaps(root._sw.laps || [])
    readonly property real _lastLapTotalMs: root._laps.length > 0 ? Number(root._laps[root._laps.length - 1].totalMs || 0) : 0
    readonly property real _displayElapsedMs: {
        if (!root._sw.running) return Math.max(0, Number(root._sw.elapsedMs || 0));
        const startedWall = Number(root._sw.startedWallMs || 0);
        if (startedWall > 0) {
            return Math.max(Number(root._sw.elapsedMs || 0), root._liveNowMs - startedWall);
        }
        return Math.max(0, root._anchorElapsedMs + Math.max(0, root._liveNowMs - root._anchorWallMs));
    }
    readonly property real _displayActiveLapMs: {
        if (!root._sw.running) return Math.max(0, Number(root._sw.activeLapMs || 0));
        return Math.max(0, root._displayElapsedMs - root._lastLapTotalMs);
    }

    on_SwChanged: {
        root._anchorWallMs = Date.now();
        root._anchorElapsedMs = Number(root._sw.elapsedMs || 0);
        root._liveNowMs = root._anchorWallMs;
    }

    Timer {
        interval: 33
        repeat: true
        running: root.visible && !!root._sw.running
        onTriggered: root._liveNowMs = Date.now()
    }
    readonly property var _stats: {
        let minMs = 0, maxMs = 0, sumMs = 0;
        for (let i = 0; i < root._laps.length; i++) {
            const v = Number(root._laps[i].lapMs) || 0;
            sumMs += v;
            if (i === 0 || v < minMs) minMs = v;
            if (i === 0 || v > maxMs) maxMs = v;
        }
        return {
            minMs: minMs,
            maxMs: maxMs,
            avgMs: root._laps.length > 0 ? Math.round(sumMs / root._laps.length) : 0
        };
    }

    // 44px Unified Workspace Toolbar
    Rectangle {
        id: toolbar
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 44; color: Theme.flintPlate
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairlineOuter }
        Text {
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            text: Strings.t("clockCal.stopwatch.title", Config.locale)
            color: Theme.chalkText; font.pixelSize: Theme.px(14); font.weight: Font.DemiBold
        }
    }

    Item {
        anchors.top: toolbar.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        clip: true

        Column {
            anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom
            anchors.margins: 12
            width: Math.max(80, root._mainW - 24)
            spacing: 12

            // Unified 144px Hero Chronograph
            ChamferSurface {
                objectName: "stopwatchHeroCard"
                width: parent.width
                height: root._isSlide ? 132 : 144
                chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                fillColor: Theme.flintPlate
                borderColor: root._sw.running ? Theme.sparkAmber : Theme.hairlineOuter

                Column {
                    anchors.fill: parent; anchors.margins: root._isSlide ? 10 : 14; spacing: 8

                    Row {
                        width: parent.width
                        Text {
                            width: Math.max(100, parent.width - 100)
                            text: ClockCal.formatCentis(root._displayElapsedMs)
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(root._isSlide ? 28 : 42); font.weight: Font.Medium; font.features: ({ "tnum": 1 }); elide: Text.ElideRight
                        }
                        Text {
                            width: 100
                            text: Strings.t("clockCal.stopwatch.lapItem", Config.locale, { num: ClockCal.pad2(root._laps.length + 1) }) + "\n" + ClockCal.formatCentis(root._displayActiveLapMs)
                            color: Theme.sparkAmber; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 }); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        width: parent.width; spacing: 8
                        MineralButton {
                            width: Math.max(44, (parent.width - 16) / 3)
                            minHeightPx: root._isSlide ? 44 : 36
                            primary: !root._sw.running
                            danger: !!root._sw.running
                            text: root._sw.running ? Strings.t("clockCal.stopwatch.stop", Config.locale) : Strings.t("clockCal.stopwatch.start", Config.locale)
                            onClicked: if (root.service && root.service.controlStopwatch) root.service.controlStopwatch(root._sw.running ? "stop" : "start")
                        }
                        MineralButton {
                            width: Math.max(44, (parent.width - 16) / 3)
                            minHeightPx: root._isSlide ? 44 : 36
                            text: Strings.t("clockCal.stopwatch.lap", Config.locale)
                            onClicked: if (root.service && root.service.controlStopwatch) root.service.controlStopwatch("lap")
                        }
                        MineralButton {
                            width: Math.max(44, (parent.width - 16) / 3)
                            minHeightPx: root._isSlide ? 44 : 36
                            text: Strings.t("clockCal.stopwatch.reset", Config.locale)
                            onClicked: if (root.service && root.service.controlStopwatch) root.service.controlStopwatch("reset")
                        }
                    }
                }
            }

            // Lap Table header
            Rectangle {
                width: parent.width; height: 28; color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1
                Row {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                    Text { width: root._isSlide ? 56 : 90; text: Strings.t("clockCal.stopwatch.colLap", Config.locale); color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); anchors.verticalCenter: parent.verticalCenter }
                    Text { width: Math.max(70, (parent.width - (root._isSlide ? 56 : 90)) / (root._isSlide ? 2 : 3)); text: Strings.t("clockCal.stopwatch.colSplit", Config.locale); color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); anchors.verticalCenter: parent.verticalCenter }
                    Text { visible: !root._isSlide; width: Math.max(60, (parent.width - 90) / 3); text: Strings.t("clockCal.stopwatch.colDelta", Config.locale); color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); anchors.verticalCenter: parent.verticalCenter }
                    Text { width: Math.max(70, (parent.width - (root._isSlide ? 56 : 90)) / (root._isSlide ? 2 : 3)); text: Strings.t("clockCal.stopwatch.colTotal", Config.locale); color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter }
                }
            }

            // Lap Rows (newest first)
            ListView {
                width: parent.width
                height: Math.max(80, parent.height - (root._isSlide ? 196 : 208))
                clip: true
                spacing: 4
                model: root._laps.slice().reverse()

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view ? ListView.view.width : 300
                    height: 36
                    color: modelData.isFastest ? ClockCal.mineralDimColor("safeChalk") : (modelData.isSlowest ? "#299E3B2E" : Theme.flintPlate)
                    border.width: 1
                    border.color: modelData.isFastest ? ClockCal.mineralColor("safeChalk") : (modelData.isSlowest ? Theme.dangerOxide : Theme.hairlineInner)

                    Row {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        Text {
                            width: root._isSlide ? 56 : 90
                            text: "#" + ClockCal.pad2(modelData.index) + (modelData.isFastest && !root._isSlide ? (" " + Strings.t("clockCal.stopwatch.fastest", Config.locale)) : (modelData.isSlowest && !root._isSlide ? (" " + Strings.t("clockCal.stopwatch.slowest", Config.locale)) : ""))
                            color: modelData.isFastest ? ClockCal.mineralColor("safeChalk") : (modelData.isSlowest ? Theme.dangerOxide : Theme.chalkText)
                            font.family: Theme.fontMono; font.pixelSize: Theme.px(10); font.features: ({ "tnum": 1 }); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: Math.max(70, (parent.width - (root._isSlide ? 56 : 90)) / (root._isSlide ? 2 : 3))
                            text: ClockCal.formatCentis(modelData.lapMs)
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.features: ({ "tnum": 1 }); anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            visible: !root._isSlide
                            width: Math.max(60, (parent.width - 90) / 3)
                            text: modelData.index === 1 ? "—" : ((modelData.deltaMs >= 0 ? "+" : "-") + ClockCal.formatCentis(Math.abs(modelData.deltaMs)))
                            color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 }); anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: Math.max(70, (parent.width - (root._isSlide ? 56 : 90)) / (root._isSlide ? 2 : 3))
                            text: ClockCal.formatCentis(modelData.totalMs)
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.features: ({ "tnum": 1 }); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }
        }

        // Unified 320px Right Context Pane (Lap Statistics + TSV Copy)
        Rectangle {
            visible: root._rightPaneW > 0
            anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom
            width: root._rightPaneW; color: Theme.flintPlate; clip: true
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom; width: 1; color: Theme.hairlineOuter }

            Column {
                anchors.fill: parent; anchors.margins: 14; spacing: 12

                Repeater {
                    model: [
                        { label: Strings.t("clockCal.stopwatch.fastest", Config.locale), val: ClockCal.formatCentis(root._stats.minMs), col: ClockCal.mineralColor("safeChalk") },
                        { label: Strings.t("clockCal.stopwatch.slowest", Config.locale), val: ClockCal.formatCentis(root._stats.maxMs), col: Theme.dangerOxide },
                        { label: Strings.t("clockCal.stopwatch.avg", Config.locale), val: ClockCal.formatCentis(root._stats.avgMs), col: Theme.chalkText }
                    ]
                    delegate: ChamferSurface {
                        required property var modelData
                        width: parent ? parent.width : 280; height: 58
                        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 8
                        fillColor: Theme.flintWell; borderColor: Theme.hairlineOuter
                        Column {
                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                            Text { text: modelData.label; color: modelData.col; font.family: Theme.fontMono; font.pixelSize: Theme.px(10) }
                            Text { text: modelData.val; color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(18); font.features: ({ "tnum": 1 }) }
                        }
                    }
                }

                Item { width: 1; height: Math.max(12, parent.height - 290) }

                MineralButton {
                    width: parent.width; primary: true; glyphName: "copy"
                    text: root.copiedFlag ? Strings.t("clockCal.stopwatch.copied", Config.locale) : Strings.t("clockCal.stopwatch.copy", Config.locale)
                    onClicked: {
                        root.copiedFlag = true;
                        let lines = ["LAP\tSPLIT\tTOTAL"];
                        for (let i = 0; i < root._laps.length; i++) {
                            lines.push(root._laps[i].index + "\t" + ClockCal.formatCentis(root._laps[i].lapMs) + "\t" + ClockCal.formatCentis(root._laps[i].totalMs));
                        }
                        if (root.service && root.service.copyToClipboard) root.service.copyToClipboard(lines.join("\n"));
                    }
                }
            }
        }
    }
}
