pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Timers & Focus Workspace:
// - Quick-Add presets (+1m..+60m) + concurrent named Multi-Timer cards (+1:00, pause/resume, reset)
// - Unified 320px Right Context Pane (safeChalk top accent) for Pomodoro Focus Session
Item {
    id: root

    property var service: null
    property string layoutMode: "desktop"

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property int _rightPaneW: root._isDesktop ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)

    readonly property var _timers: root.service ? ListUtil.toArray(root.service.timers) : []
    readonly property var _focus: (root.service && root.service.focus) ? root.service.focus : ({ phase: "idle", workMin: 25, cycleIndex: 1, cycleTarget: 4, remainingMs: 0, totalMs: 1500000, autoDnd: true, autoLog: true, todayFocusMinutes: 0, todayFocusBlocks: 0 })
    readonly property real _focusPct: (Number(_focus.totalMs) > 0) ? Math.max(0, Math.min(1, 1.0 - (Number(_focus.remainingMs) || 0) / Number(_focus.totalMs))) : 0

    // 44px Unified Workspace Toolbar
    Rectangle {
        id: toolbar
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 44; color: Theme.flintPlate
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairlineOuter }

        Text {
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            text: Strings.t("clockCal.timers.title", Config.locale)
            color: Theme.chalkText; font.pixelSize: Theme.px(14); font.weight: Font.DemiBold
        }
        MineralButton {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            compact: true; primary: true; glyphName: "plus"
            text: root._isSlide ? "" : Strings.t("clockCal.timers.newTimer", Config.locale)
            onClicked: if (root.service && root.service.createTimer) root.service.createTimer(Strings.t("clockCal.timers.defaultLabel", Config.locale), 300000, true)
        }
    }

    Item {
        anchors.top: toolbar.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        clip: true

        Flickable {
            anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom
            width: root._mainW
            contentWidth: width
            contentHeight: mainCol.implicitHeight + 24
            clip: true

            Column {
                id: mainCol
                x: 12; y: 12
                width: Math.max(80, parent.width - 24)
                spacing: 12

                // Quick presets bar
                Flow {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: [1, 3, 5, 10, 15, 30, 45, 60]
                        delegate: MineralButton {
                            required property int modelData
                            compact: true; mono: true
                            text: "+" + Strings.t("clockCal.timers.minutesShort", Config.locale, { min: modelData })
                            onClicked: if (root.service && root.service.createTimer) root.service.createTimer(Strings.t("clockCal.timers.minutesShort", Config.locale, { min: modelData }), modelData * 60000, true)
                        }
                    }
                }

                // Concurrent Multi-Timers
                Repeater {
                    model: root._timers
                    delegate: ChamferSurface {
                        required property var modelData
                        readonly property bool isRinging: modelData.state === "ringing"
                        readonly property bool isRunning: modelData.state === "running"
                        readonly property real pct: Number(modelData.durationMs) > 0
                            ? Math.max(0, Math.min(1, (Number(modelData.remainingMs) || 0) / Number(modelData.durationMs)))
                            : 0

                        width: mainCol.width
                        height: 108
                        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                        fillColor: isRinging ? "#299E3B2E" : Theme.flintPlate
                        borderColor: isRinging ? Theme.dangerOxide : (isRunning ? Theme.sparkAmber : Theme.hairlineOuter)

                        Column {
                            anchors.fill: parent; anchors.margins: 12; spacing: 8

                            Row {
                                width: parent.width
                                Text {
                                    width: Math.max(60, parent.width - 110)
                                    text: String(modelData.label || Strings.t("clockCal.timers.defaultLabel", Config.locale))
                                    color: isRinging ? Theme.dangerOxide : Theme.chalkText
                                    font.pixelSize: Theme.px(13); font.weight: Font.DemiBold; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: 110
                                    text: ClockCal.formatMMSS(modelData.remainingMs)
                                    color: isRinging ? Theme.dangerOxide : (isRunning ? Theme.sparkAmber : Theme.chalkText)
                                    font.family: Theme.fontMono; font.pixelSize: Theme.px(22); font.features: ({ "tnum": 1 }); horizontalAlignment: Text.AlignRight
                                }
                            }

                            // Rectilinear progress bar
                            Rectangle {
                                width: parent.width; height: 6; color: Theme.flintWell; border.color: Theme.hairlineInner; border.width: 1
                                Rectangle { width: parent.width * pct; height: parent.height; color: isRinging ? Theme.dangerOxide : Theme.sparkAmber }
                            }

                            Row {
                                width: parent.width; spacing: 6
                                MineralButton {
                                    objectName: "timerDismissBtn"
                                    visible: isRinging
                                    compact: true; danger: true
                                    text: Strings.t("clockCal.alarms.dismiss", Config.locale)
                                    onClicked: if (root.service && root.service.controlTimer) root.service.controlTimer(modelData.id, "dismiss")
                                }
                                MineralButton {
                                    compact: true; mono: true
                                    text: Strings.t("clockCal.timers.add60s", Config.locale)
                                    onClicked: if (root.service && root.service.controlTimer) root.service.controlTimer(modelData.id, "add60s")
                                }
                                MineralButton {
                                    visible: !isRinging
                                    compact: true
                                    text: isRunning ? Strings.t("clockCal.timers.pause", Config.locale) : Strings.t("clockCal.timers.start", Config.locale)
                                    onClicked: if (root.service && root.service.controlTimer) root.service.controlTimer(modelData.id, isRunning ? "pause" : "start")
                                }
                                MineralButton {
                                    visible: !isRinging
                                    compact: true
                                    text: Strings.t("clockCal.timers.reset", Config.locale)
                                    onClicked: if (root.service && root.service.controlTimer) root.service.controlTimer(modelData.id, "reset")
                                }
                                Item { width: Math.max(0, parent.width - 260); height: 1 }
                                MineralButton {
                                    compact: true; glyphName: "trash"
                                    onClicked: if (root.service && root.service.deleteTimer) root.service.deleteTimer(modelData.id)
                                }
                            }
                        }
                    }
                }

                // Inline Focus card when Right Pane is collapsed (Split / Slide Over)
                Loader {
                    active: !root._isDesktop
                    width: parent.width
                    sourceComponent: focusCardComponent
                }
            }
        }

        // Unified 320px Right Context Pane (safeChalk top accent — Focus Pomodoro)
        Rectangle {
            visible: root._rightPaneW > 0
            anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom
            width: root._rightPaneW; color: Theme.flintPlate; clip: true
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom; width: 1; color: Theme.hairlineOuter }
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 2; color: ClockCal.mineralColor("safeChalk") }

            Loader {
                anchors.fill: parent
                anchors.margins: 14
                active: root._rightPaneW > 0
                sourceComponent: focusCardComponent
            }
        }
    }

    Component {
        id: focusCardComponent
        Column {
            width: parent ? parent.width : 292
            spacing: 10

            Row {
                width: parent.width
                Text {
                    width: Math.max(60, parent.width - 96)
                    text: Strings.t("clockCal.focus.title", Config.locale)
                    color: ClockCal.mineralColor("safeChalk"); font.pixelSize: Theme.px(13); font.weight: Font.DemiBold; elide: Text.ElideRight
                }
                Text {
                    width: 96
                    text: Strings.t("clockCal.focus.cycle", Config.locale, { cur: root._focus.cycleIndex || 1, total: root._focus.cycleTarget || 4 })
                    color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); horizontalAlignment: Text.AlignRight
                }
            }

            Text {
                text: root._focus.phase === "idle"
                    ? (ClockCal.pad2(root._focus.workMin || 25) + ":00")
                    : ClockCal.formatMMSS(root._focus.remainingMs)
                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(36); font.weight: Font.Medium; font.features: ({ "tnum": 1 })
            }

            // 4-segment cycle indicator
            Row {
                width: parent.width; spacing: 4
                Repeater {
                    model: Number(root._focus.cycleTarget) || 4
                    delegate: Rectangle {
                        required property int index
                        width: Math.max(12, ((parent ? parent.width : 260) - ((Number(root._focus.cycleTarget) || 4) - 1) * 4) / (Number(root._focus.cycleTarget) || 4))
                        height: 6
                        color: index < ((Number(root._focus.cycleIndex) || 1) - 1) ? ClockCal.mineralColor("safeChalk") : (index === ((Number(root._focus.cycleIndex) || 1) - 1) && root._focus.phase !== "idle" ? ClockCal.mineralDimColor("safeChalk") : Theme.flintWell)
                        border.width: 1; border.color: index === ((Number(root._focus.cycleIndex) || 1) - 1) && root._focus.phase !== "idle" ? ClockCal.mineralColor("safeChalk") : Theme.hairlineInner
                    }
                }
            }

            TextField {
                id: taskField
                objectName: "focusTaskField"
                width: parent.width; height: 34
                placeholderText: Strings.t("clockCal.focus.taskPlaceholder", Config.locale)
                placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                Component.onCompleted: text = String(root._focus.taskLabel || "")
                Connections {
                    target: root
                    function on_FocusChanged() {
                        if (!taskField.activeFocus) {
                            const nextLabel = String(root._focus.taskLabel || "");
                            if (taskField.text !== nextLabel) taskField.text = nextLabel;
                        }
                    }
                }
                onAccepted: if (root.service && root.service.configureFocus) root.service.configureFocus({ taskLabel: text })
                onEditingFinished: if (root.service && root.service.configureFocus) root.service.configureFocus({ taskLabel: text })
                color: Theme.chalkText; font.pixelSize: Theme.px(12)
                background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
            }

            Row {
                width: parent.width; spacing: 6
                MineralButton {
                    width: Math.max(44, (parent.width - 6) / 2); compact: true
                    primary: root._focus.phase === "idle" || !!root._focus.paused
                    text: (root._focus.phase === "idle" || !!root._focus.paused)
                        ? Strings.t("clockCal.timers.start", Config.locale)
                        : Strings.t("clockCal.timers.pause", Config.locale)
                    onClicked: if (root.service && root.service.controlFocus) root.service.controlFocus((root._focus.phase === "idle" || !!root._focus.paused) ? "start" : "pause", String(taskField.text || ""))
                }
                MineralButton {
                    width: Math.max(44, (parent.width - 6) / 2); compact: true
                    text: Strings.t("clockCal.focus.skipPhase", Config.locale)
                    onClicked: if (root.service && root.service.controlFocus) root.service.controlFocus("skipPhase", String(taskField.text || ""))
                }
            }

            MineralButton {
                objectName: "focusStopBtn"
                visible: root._focus.phase !== "idle"
                width: parent.width; compact: true; danger: true
                text: Strings.t("clockCal.focus.stop", Config.locale)
                onClicked: if (root.service && root.service.controlFocus) root.service.controlFocus("stop", String(taskField.text || ""))
            }

            MineralButton {
                width: parent.width; compact: true
                active: !!root._focus.autoDnd
                activeFillColor: ClockCal.mineralDimColor("safeChalk")
                activeTextColor: ClockCal.mineralColor("safeChalk")
                text: Strings.t("clockCal.focus.autoDnd", Config.locale)
                onClicked: if (root.service && root.service.configureFocus) root.service.configureFocus({ autoDnd: !root._focus.autoDnd })
            }

            MineralButton {
                width: parent.width; compact: true
                active: !!root._focus.autoLog
                activeFillColor: ClockCal.mineralDimColor("safeChalk")
                activeTextColor: ClockCal.mineralColor("safeChalk")
                text: Strings.t("clockCal.focus.autoLog", Config.locale)
                onClicked: if (root.service && root.service.configureFocus) root.service.configureFocus({ autoLog: !root._focus.autoLog })
            }

            Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }
            Text {
                width: parent.width
                text: Strings.t("clockCal.focus.todayTally", Config.locale, { min: root._focus.todayFocusMinutes || 0, blocks: root._focus.todayFocusBlocks || 0 })
                color: ClockCal.mineralColor("safeChalk"); font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 }); elide: Text.ElideRight
            }
        }
    }
}
