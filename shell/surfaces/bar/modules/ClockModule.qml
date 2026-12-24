// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../core/Strings.js" as Strings
import "../../../core/ClockCalendarModel.js" as ClockCal
import "../../../components"

// Tabular mono clock: HH:mm | DDD DD MMM with 1px vertical hairlineInner divider,
// plus optional zero-pill chamfered live chips when timers, Focus, alarms, or imminent events are active.
Item {
    id: root

    property var bar: null
    readonly property var clockCal: bar ? bar.clockCalendarService : null
    readonly property bool useCustom: !!(bar && bar.usesCustomClockFormat)
    readonly property bool showSplitParts: !useCustom
    readonly property string timeStr: bar ? String(bar.clockTimeText || bar.clockText || "") : ""
    readonly property string dateStr: bar ? String(bar.clockDateText || "") : ""
    readonly property string fallbackStr: bar ? String(bar.dateClockText || timeStr) : ""
    readonly property bool compactBar: !!(bar && bar.isCompactPortraitBar)
    readonly property bool showDatePart: showSplitParts && dateStr.length > 0 && !compactBar
    readonly property bool moduleVisible: !Profile.isTabletFullscreen || !!(bar && bar.showTabletHomeClock)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    readonly property var activeTimer: clockCal ? clockCal.shortestActiveTimer : null
    readonly property bool showTimerChip: !!(activeTimer && activeTimer.state === "running")
    readonly property bool showFocusChip: !!(clockCal && clockCal.focusActive && !compactBar)
    readonly property var imminentEv: clockCal ? clockCal.imminentEvent : null
    readonly property bool showImminentChip: !!(imminentEv && !compactBar)
    readonly property var nextAlarm: clockCal ? clockCal.nextAlarm : null
    readonly property bool showAlarmGlyph: !!nextAlarm
    readonly property bool alarmUrgent: !!(nextAlarm && (nextAlarm.within30m || nextAlarm.snoozed))

    implicitWidth: Math.max(Theme.touchTargetMin, moduleRow.implicitWidth + 8)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: root.useCustom ? root.fallbackStr : (root.timeStr + (root.dateStr.length > 0 ? (" " + root.dateStr) : ""))

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.calendarRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.calendarRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.calendarRequested(); event.accepted = true; }

    Row {
        id: moduleRow
        anchors.centerIn: parent
        spacing: 6

        // Clock button (tapping opens CalendarPopover).
        Item {
            id: clockBtn
            width: Math.max(24, clockRow.implicitWidth + 12)
            height: root._hitH
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: Math.max(Profile.isTablet ? 26 : 24, clockRow.implicitHeight + 6)
                radius: 0
                color: clockTap.pressed ? Theme.surfacePress : (clockHover.hovered ? Theme.flintPlate : "transparent")
                border.width: root.activeFocus ? 2 : 0
                border.color: Theme.focusRing
            }

            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    visible: root.showSplitParts
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.timeStr
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(Profile.isTablet ? 13 : 12)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                }

                Rectangle {
                    visible: root.showDatePart
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.borderWidth
                    height: 12
                    color: Theme.hairlineInner
                }

                Text {
                    visible: root.showDatePart
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.dateStr
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(Profile.isTablet ? 11 : 10)
                    font.weight: Font.Medium
                    font.letterSpacing: 0.8
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    visible: !root.showSplitParts
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.fallbackStr
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(Profile.isTablet ? 12 : 11)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }

            HoverHandler {
                id: clockHover
                enabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: clockTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.bar) root.bar.calendarRequested();
                }
            }
        }

        // Armed alarm monochrome glyph (sparkAmber when within 30m or snoozed).
        Item {
            id: alarmChip
            objectName: "barAlarmGlyphChip"
            visible: root.showAlarmGlyph
            width: 22
            height: root._hitH
            anchors.verticalCenter: parent.verticalCenter

            Text {
                anchors.centerIn: parent
                text: "󰀠"
                color: root.alarmUrgent ? Theme.sparkAmber : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
            }

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.clockCal) root.clockCal.openApp("clock/alarms");
                }
            }
        }

        // Running Timer chamfered chip (zero pill radii).
        ChamferSurface {
            id: timerChip
            objectName: "barLiveTimerChip"
            visible: root.showTimerChip
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: timerText.implicitWidth + 14
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: timerTap.pressed ? Theme.surfacePress : Theme.flintPlate
            borderColor: Theme.sparkAmber
            borderWidth: Theme.borderWidth

            Text {
                id: timerText
                anchors.centerIn: parent
                text: root.activeTimer ? ClockCal.formatMMSS(Number(root.activeTimer.remainingSec || 0) * 1000) : "00:00"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }

            TapHandler {
                id: timerTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.clockCal) root.clockCal.openApp("clock/timers");
                }
            }
        }

        // Active Focus chamfered chip.
        ChamferSurface {
            id: focusChip
            objectName: "barLiveFocusChip"
            visible: root.showFocusChip
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: focusText.implicitWidth + 14
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: focusTap.pressed ? Theme.surfacePress : Theme.flintPlate
            borderColor: ClockCal.mineralColor("safeChalk")
            borderWidth: Theme.borderWidth

            Text {
                id: focusText
                anchors.centerIn: parent
                text: {
                    const phaseKey = (root.clockCal && root.clockCal.focusPhase === "short_break")
                        ? "clockCal.focus.phaseShortBreak"
                        : ((root.clockCal && root.clockCal.focusPhase === "long_break")
                            ? "clockCal.focus.phaseLongBreak"
                            : "clockCal.focus.phaseWork");
                    const rem = root.clockCal ? ClockCal.formatMMSS(Number(root.clockCal.focusRemainingSec || 0) * 1000) : "00:00";
                    return Strings.t(phaseKey, Config.locale) + " " + rem;
                }
                color: ClockCal.mineralColor("safeChalk")
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }

            TapHandler {
                id: focusTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.clockCal) root.clockCal.openApp("clock/timers");
                }
            }
        }

        // Imminent calendar event chip (<= 15m before start, 3px semantic bar + HH:mm Title).
        ChamferSurface {
            id: eventChip
            objectName: "barLiveEventChip"
            visible: root.showImminentChip
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: Math.min(156, eventRow.implicitWidth + 14)
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: eventTap.pressed ? Theme.surfacePress : Theme.flintPlate
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Row {
                id: eventRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                spacing: 6

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 12
                    radius: 0
                    color: (root.imminentEv && root.imminentEv.color)
                        ? String(root.imminentEv.color)
                        : (root.imminentEv ? ClockCal.mineralColor(root.imminentEv.colorToken) : Theme.sparkAmber)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 126)
                    text: root.imminentEv
                        ? (String(root.imminentEv.startTime || "") + " " + String(root.imminentEv.title || ""))
                        : ""
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
            }

            TapHandler {
                id: eventTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.bar) root.bar.calendarRequested();
                }
            }
        }
    }
}
