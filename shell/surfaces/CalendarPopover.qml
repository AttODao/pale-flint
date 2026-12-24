pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../components"
import "../core/CalendarModel.js" as CalendarModel
import "../core/ClockCalendarModel.js" as ClockCal
import "../core/Strings.js" as Strings

// Architectural Mineral Calendar date picker view:
// - Chamfered 40x40 day cells (chalkSurface + inkOnChalk active, sparkAmber today frame)
// - Square 4x4 sparkAmber event dots below tabular mono day numerals
// - Hairline separator + chronological agenda list (prefers ClockCalendarService with CalDavService fallback)
// - Active timer/Focus strip, inline Quick-Add input, and "Open in App" button
Item {
    id: root

    property var events: []
    property var caldavService: null
    property var clockCalendarService: null
    property int weekStartsOn: 0 // 0 = Sunday, 1 = Monday
    property bool dpmsOff: false
    property string quickAddStatus: ""
    property bool quickAddIsError: false

    readonly property bool usingUnifiedService: !!(clockCalendarService && clockCalendarService.connected)
    readonly property var effectiveEvents: usingUnifiedService
        ? (clockCalendarService.events || [])
        : (events || [])
    readonly property bool syncing: usingUnifiedService
        ? !!(clockCalendarService.lastSyncSummary && clockCalendarService.lastSyncSummary.state === "syncing")
        : !!(caldavService && (caldavService.refreshing || caldavService.loading))
    readonly property string syncError: usingUnifiedService
        ? String((clockCalendarService.lastSyncSummary && clockCalendarService.lastSyncSummary.lastError) || "")
        : ((caldavService && caldavService.lastError) ? String(caldavService.lastError) : "")

    property int displayYear: (new Date()).getFullYear()
    property int displayMonth: (new Date()).getMonth() + 1
    property var todayDate: {
        const d = new Date();
        return { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
    }
    property var selectedDate: todayDate
    readonly property string selectedDateKey: selectedDate
        ? CalendarModel.dateKey(selectedDate.year, selectedDate.month, selectedDate.day)
        : ""

    signal daySelected(int year, int month, int day)
    signal closeRequested()

    readonly property var headers: CalendarModel.weekdayHeaders(weekStartsOn)
    readonly property var gridCells: CalendarModel.buildMonthGrid(displayYear, displayMonth, {
        weekStartsOn: weekStartsOn,
        today: todayDate,
        selected: selectedDate,
        events: effectiveEvents
    })
    readonly property var selectedEvents: selectedDate
        ? CalendarModel.eventsForDay(effectiveEvents, selectedDate.year, selectedDate.month, selectedDate.day)
        : []

    implicitWidth: 356
    implicitHeight: calWrap.implicitHeight

    function goToday() {
        const d = new Date();
        const nowObj = { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
        todayDate = nowObj;
        displayYear = nowObj.year;
        displayMonth = nowObj.month;
        selectedDate = nowObj;
        daySelected(nowObj.year, nowObj.month, nowObj.day);
    }

    function refreshToday() {
        const d = new Date();
        const nextToday = { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
        const prevToday = todayDate;
        if (prevToday
            && prevToday.year === nextToday.year
            && prevToday.month === nextToday.month
            && prevToday.day === nextToday.day) {
            return false;
        }
        const wasTrackingToday = !!(selectedDate && prevToday
            && selectedDate.year === prevToday.year
            && selectedDate.month === prevToday.month
            && selectedDate.day === prevToday.day);
        const wasViewingTodayMonth = !!(prevToday
            && displayYear === prevToday.year
            && displayMonth === prevToday.month);
        todayDate = nextToday;
        if (wasTrackingToday) {
            selectedDate = nextToday;
            if (wasViewingTodayMonth) {
                displayYear = nextToday.year;
                displayMonth = nextToday.month;
            }
        }
        return true;
    }

    function stepMonth(delta) {
        const next = CalendarModel.stepMonth(displayYear, displayMonth, delta);
        displayYear = next.year;
        displayMonth = next.month;
    }

    function stepDay(deltaDays) {
        const base = selectedDate || todayDate;
        if (!base) return;
        const next = CalendarModel.stepDay(base.year, base.month, base.day, deltaDays);
        selectedDate = next;
        if (displayYear !== next.year || displayMonth !== next.month) {
            displayYear = next.year;
            displayMonth = next.month;
        }
        daySelected(next.year, next.month, next.day);
    }

    function selectCell(cell) {
        if (!cell) return;
        selectedDate = { year: cell.year, month: cell.month, day: cell.day };
        if (!cell.inMonth) {
            displayYear = cell.year;
            displayMonth = cell.month;
        }
        daySelected(cell.year, cell.month, cell.day);
    }

    onVisibleChanged: {
        if (visible && !dpmsOff) {
            refreshToday();
        }
    }

    onDpmsOffChanged: {
        if (!dpmsOff && visible) {
            refreshToday();
        }
    }

    Timer {
        id: midnightTimer
        interval: 60000
        repeat: true
        running: root.visible && !root.dpmsOff
        onTriggered: root.refreshToday()
    }

    function submitQuickAdd() {
        const raw = String(quickAddInput.text || "").trim();
        if (raw.length === 0) return;
        if (!root.clockCalendarService) {
            root.quickAddIsError = true;
            root.quickAddStatus = Strings.t("clockCal.sync.idle", Config.locale);
            return;
        }
        root.quickAddIsError = false;
        root.quickAddStatus = "";
        const ok = root.clockCalendarService.quickAddEvent(raw, function(success, _data, err) {
            if (success) {
                quickAddInput.text = "";
                root.quickAddIsError = false;
                root.quickAddStatus = "";
            } else {
                root.quickAddIsError = true;
                root.quickAddStatus = String(err || "error");
            }
        });
        if (ok) {
            quickAddInput.text = "";
        }
    }

    Keys.onLeftPressed: function(event) {
        if (quickAddInput.activeFocus) return;
        root.stepDay(-1);
        event.accepted = true;
    }
    Keys.onRightPressed: function(event) {
        if (quickAddInput.activeFocus) return;
        root.stepDay(1);
        event.accepted = true;
    }
    Keys.onUpPressed: function(event) {
        if (quickAddInput.activeFocus) return;
        root.stepDay(-7);
        event.accepted = true;
    }
    Keys.onDownPressed: function(event) {
        if (quickAddInput.activeFocus) return;
        root.stepDay(7);
        event.accepted = true;
    }
    Keys.onPressed: function(event) {
        if (quickAddInput.activeFocus) return;
        if (event.key === Qt.Key_PageUp) {
            root.stepMonth(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_PageDown) {
            root.stepMonth(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home || event.key === Qt.Key_T) {
            root.goToday();
            event.accepted = true;
        }
    }

    Column {
        id: calWrap
        width: parent.width
        spacing: 14

        // Header: Month label + 今日 chamfer button + < > chevrons
        Item {
            width: parent.width
            height: Profile.isTablet ? 44 : 32

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: CalendarModel.formatMonthTitle(root.displayYear, root.displayMonth)
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(14)
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                ChamferSurface {
                    id: todayBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Profile.isTablet ? 44 : 28
                    width: todayLbl.implicitWidth + 20
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: todayMouse.pressed ? Theme.surfacePress : (todayMouse.containsMouse ? Theme.surfaceHigh : Theme.flintPlate)
                    borderColor: todayBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                    borderWidth: todayBtn.activeFocus ? 2 : Theme.borderWidth
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: "今日"

                    Keys.onReturnPressed: function(event) {
                        root.goToday();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root.goToday();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root.goToday();
                        event.accepted = true;
                    }

                    Text {
                        id: todayLbl
                        anchors.centerIn: parent
                        text: "今日"
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: todayMouse
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.goToday()
                    }
                }

                Item { width: 2; height: 1 }

                IconButton {
                    iconText: "‹"
                    variant: "tonal"
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 44 : 32
                    accessibleLabel: "前の月"
                    onClicked: root.stepMonth(-1)
                }

                IconButton {
                    iconText: "›"
                    variant: "tonal"
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 44 : 32
                    accessibleLabel: "次の月"
                    onClicked: root.stepMonth(1)
                }
            }
        }

        // Weekday labels + 6x7 chamfered day grid (with wheel & horizontal swipe month stepping)
        Column {
            id: calendarGridArea
            width: parent.width
            spacing: 4

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: function(event) {
                    if (event.angleDelta.y > 0) {
                        root.stepMonth(-1);
                    } else if (event.angleDelta.y < 0) {
                        root.stepMonth(1);
                    }
                    event.accepted = true;
                }
            }

            DragHandler {
                target: null
                xAxis.enabled: true
                yAxis.enabled: false
                onActiveChanged: {
                    if (!active) {
                        const dx = centroid.position.x - centroid.pressPosition.x;
                        if (dx <= -60) {
                            root.stepMonth(1);
                        } else if (dx >= 60) {
                            root.stepMonth(-1);
                        }
                    }
                }
            }

            Grid {
                width: parent.width
                columns: 7

                Repeater {
                    model: root.headers

                    delegate: Item {
                        id: wdItem
                        required property var modelData
                        width: Math.floor(parent.width / 7)
                        height: 24

                        Text {
                            anchors.centerIn: parent
                            text: wdItem.modelData.label
                            color: wdItem.modelData.isSunday ? Theme.dangerOxide : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.6
                        }
                    }
                }
            }

            Grid {
                width: parent.width
                columns: 7
                rowSpacing: 4

                Repeater {
                    model: root.gridCells

                    delegate: Item {
                        id: cellSlot
                        required property var modelData

                        readonly property bool isSel: !!cellSlot.modelData.isSelected
                        readonly property bool isTodayUnselected: !!cellSlot.modelData.isToday && !isSel
                        readonly property bool isOut: !cellSlot.modelData.inMonth

                        width: Math.floor(parent.width / 7)
                        height: 44

                        // 40x40 chamfered mineral day cell
                        ChamferSurface {
                            id: dayCell
                            anchors.centerIn: parent
                            width: 40
                            height: 40
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: {
                                if (cellSlot.isSel) return Theme.chalkSurface;
                                if (!cellSlot.isOut && cellMouse.containsMouse) return Theme.surfaceHigh;
                                return "transparent";
                            }
                            borderColor: {
                                if (cellSlot.isSel) return Theme.chalkSurface;
                                if (cellSlot.isTodayUnselected) return Theme.sparkAmber;
                                if (!cellSlot.isOut && cellMouse.containsMouse) return Theme.hairlineOuter;
                                return "transparent";
                            }
                            borderWidth: (cellSlot.isSel || cellSlot.isTodayUnselected || (!cellSlot.isOut && cellMouse.containsMouse)) ? Theme.borderWidth : 0
                            cornerNotch: cellSlot.isSel
                            sparkColor: Theme.sparkAmber

                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: cellSlot.modelData.hasEvents ? -3 : 0
                                text: String(cellSlot.modelData.day)
                                color: {
                                    if (cellSlot.isSel) return Theme.inkOnChalk;
                                    if (cellSlot.isTodayUnselected) return Theme.sparkAmber;
                                    if (cellSlot.isOut) return Theme.flintTextMuted;
                                    return Theme.chalkText;
                                }
                                opacity: 1.0
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(13)
                                font.weight: (cellSlot.isTodayUnselected || cellSlot.isSel) ? Font.Bold : (cellSlot.isOut ? Font.Normal : Font.Medium)
                                font.features: ({ "tnum": 1 })
                            }

                            // 4x4 square event indicator dot centered below numeral
                            Rectangle {
                                visible: !!cellSlot.modelData.hasEvents
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 5
                                width: 4
                                height: 4
                                radius: 0
                                color: cellSlot.isSel
                                    ? Theme.inkOnChalk
                                    : (cellSlot.modelData.eventColor ? cellSlot.modelData.eventColor : Theme.sparkAmber)
                            }
                        }

                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: !Profile.isTablet
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectCell(cellSlot.modelData)
                        }
                    }
                }
            }
        }

        // Hairline separator
        Rectangle {
            width: parent.width
            height: 1
            color: Theme.hairlineOuter
        }

        // Chronological agenda list for selected day
        Column {
            width: parent.width
            spacing: 10

            Repeater {
                model: root.selectedEvents

                delegate: Row {
                    id: evRow
                    required property var modelData
                    width: parent.width
                    spacing: 12

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 0
                        color: evRow.modelData.color || Theme.sparkAmber
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        text: String(evRow.modelData.startTime || "終日")
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        font.features: ({ "tnum": 1 })
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(80, parent.width - 75)
                        text: String(evRow.modelData.title || "")
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(13)
                        elide: Text.ElideRight
                    }
                }
            }

            Text {
                objectName: "calendarSyncErrorText"
                visible: root.syncError.length > 0
                width: parent.width
                text: root.syncError
                color: Theme.dangerOxide
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(11)
                wrapMode: Text.Wrap
            }

            Text {
                objectName: "calendarSyncingText"
                visible: root.syncing && root.selectedEvents.length === 0
                width: parent.width
                text: "カレンダーを同期中..."
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
            }

            Text {
                visible: root.selectedEvents.length === 0 && !root.syncing
                width: parent.width
                text: "予定なし"
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
            }
        }

        // Compact active timer / Focus strip (shown only when running).
        ChamferSurface {
            id: activeTimerStrip
            objectName: "calPopoverTimerStrip"
            readonly property bool hasTimer: !!(root.clockCalendarService && root.clockCalendarService.shortestActiveTimer)
            readonly property bool hasFocus: !!(root.clockCalendarService && root.clockCalendarService.focusActive)
            visible: hasTimer || hasFocus
            width: parent.width
            height: Profile.isTablet ? 40 : 32
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: timerStripTap.pressed ? Theme.surfacePress : Theme.flintPlate
            borderColor: hasTimer ? Theme.sparkAmber : ClockCal.mineralColor("safeChalk")
            borderWidth: Theme.borderWidth

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: activeTimerStrip.hasTimer
                        ? String((root.clockCalendarService.shortestActiveTimer && root.clockCalendarService.shortestActiveTimer.label) || Strings.t("clockCal.timers.title", Config.locale))
                        : Strings.t("clockCal.focus.phaseWork", Config.locale)
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.Medium
                    width: Math.max(40, parent.width - stripCountdown.implicitWidth - 12)
                    elide: Text.ElideRight
                }

                Text {
                    id: stripCountdown
                    anchors.verticalCenter: parent.verticalCenter
                    text: activeTimerStrip.hasTimer
                        ? ClockCal.formatMMSS(Number((root.clockCalendarService.shortestActiveTimer && root.clockCalendarService.shortestActiveTimer.remainingSec) || 0) * 1000)
                        : ClockCal.formatMMSS(Number((root.clockCalendarService && root.clockCalendarService.focusRemainingSec) || 0) * 1000)
                    color: activeTimerStrip.hasTimer ? Theme.sparkAmber : ClockCal.mineralColor("safeChalk")
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                }
            }

            TapHandler {
                id: timerStripTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.clockCalendarService) {
                        root.clockCalendarService.openApp("clock/timers");
                    }
                    root.closeRequested();
                }
            }
        }

        // Inline bilingual quick-add input.
        Column {
            visible: root.clockCalendarService !== null
            width: parent.width
            spacing: 4

            Row {
                width: parent.width
                spacing: 6

                ChamferSurface {
                    width: Math.max(120, parent.width - quickAddCommitBtn.width - 6)
                    height: Profile.isTablet ? 40 : 32
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: Theme.flintWell
                    borderColor: quickAddInput.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                    borderWidth: Theme.borderWidth

                    TextInput {
                        id: quickAddInput
                        objectName: "calPopoverQuickAddInput"
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.chalkText
                        selectionColor: Theme.sparkAmber
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        clip: true
                        onAccepted: root.submitQuickAdd()

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: quickAddInput.text.length === 0
                            text: "+ " + Strings.t("clockCal.cal.quickAddPlaceholder", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(11)
                            elide: Text.ElideRight
                        }
                    }
                }

                ChamferSurface {
                    id: quickAddCommitBtn
                    objectName: "calPopoverQuickAddBtn"
                    height: Profile.isTablet ? 40 : 32
                    width: quickAddLbl.implicitWidth + 20
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: quickAddTap.pressed ? Theme.surfacePress : Theme.flintPlate
                    borderColor: Theme.hairlineOuter
                    borderWidth: Theme.borderWidth

                    Text {
                        id: quickAddLbl
                        anchors.centerIn: parent
                        text: Strings.t("clockCal.cal.quickAddCommit", Config.locale)
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.DemiBold
                    }

                    TapHandler {
                        id: quickAddTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.submitQuickAdd()
                    }
                }
            }

            Text {
                visible: root.quickAddStatus.length > 0
                width: parent.width
                text: root.quickAddStatus
                color: root.quickAddIsError ? Theme.dangerOxide : Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(10)
                elide: Text.ElideRight
            }
        }

        // Chamfered footer button: Open in App
        ChamferSurface {
            id: openAppBtn
            objectName: "calPopoverOpenAppBtn"
            visible: root.clockCalendarService !== null
            width: parent.width
            height: Profile.isTablet ? 44 : 34
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: openAppTap.pressed ? Theme.surfacePress : Theme.chalkSurface
            borderColor: Theme.chalkSurface
            borderWidth: Theme.borderWidth
            cornerNotch: true
            sparkColor: Theme.sparkAmber

            Text {
                anchors.centerIn: parent
                text: Strings.t("clockCal.cal.openInApp", Config.locale)
                color: Theme.inkOnChalk
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.Bold
            }

            TapHandler {
                id: openAppTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    const route = root.selectedDateKey.length > 0
                        ? ("calendar/month?date=" + root.selectedDateKey)
                        : "calendar/month";
                    if (root.clockCalendarService) {
                        root.clockCalendarService.openApp(route);
                    }
                    root.closeRequested();
                }
            }
        }
    }
}
