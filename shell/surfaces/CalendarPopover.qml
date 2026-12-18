pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../components"
import "../core/CalendarModel.js" as CalendarModel

// Apple Calendar / Material 3 Date Picker view matching pale-flint-v2.html:
// - 40x40px circular day cells
// - Today (unselected): 1.5px crisp circular outline ring (inkHi dark / #211E55 light)
// - Selected / Focused: solid #211E55 circle + 2px-offset clean focus halo ring
// - Event indicator: 4px circular dot centered below numeral (never an underline bar)
// - Hairline separator + chronological agenda list (ready for Wave 5 CalDavService)
Item {
    id: root

    property var events: []
    property int weekStartsOn: 0 // 0 = Sunday, 1 = Monday

    property int displayYear: (new Date()).getFullYear()
    property int displayMonth: (new Date()).getMonth() + 1
    property var todayDate: {
        const d = new Date();
        return { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
    }
    property var selectedDate: todayDate

    signal daySelected(int year, int month, int day)

    readonly property var headers: CalendarModel.weekdayHeaders(weekStartsOn)
    readonly property var gridCells: CalendarModel.buildMonthGrid(displayYear, displayMonth, {
        weekStartsOn: weekStartsOn,
        today: todayDate,
        selected: selectedDate,
        events: events
    })
    readonly property var selectedEvents: selectedDate
        ? CalendarModel.eventsForDay(events, selectedDate.year, selectedDate.month, selectedDate.day)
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

    Timer {
        id: midnightTimer
        interval: 60000
        repeat: true
        running: true
        onTriggered: root.refreshToday()
    }

    Keys.onLeftPressed: function(event) {
        root.stepDay(-1);
        event.accepted = true;
    }
    Keys.onRightPressed: function(event) {
        root.stepDay(1);
        event.accepted = true;
    }
    Keys.onUpPressed: function(event) {
        root.stepDay(-7);
        event.accepted = true;
    }
    Keys.onDownPressed: function(event) {
        root.stepDay(7);
        event.accepted = true;
    }
    Keys.onPressed: function(event) {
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

        // Header: Month label + 今日 pill + < > chevrons
        Item {
            width: parent.width
            height: 32

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: CalendarModel.formatMonthTitle(root.displayYear, root.displayMonth)
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Rectangle {
                    id: todayBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: todayLbl.implicitWidth + 22
                    radius: 14
                    color: todayMouse.pressed ? Theme.surfacePress : (todayMouse.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)

                    Text {
                        id: todayLbl
                        anchors.centerIn: parent
                        text: "今日"
                        color: Theme.ink
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: todayMouse
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        onClicked: root.goToday()
                    }
                }

                Item { width: 2; height: 1 }

                IconButton {
                    iconText: "‹"
                    variant: "tonal"
                    buttonSize: 32
                    accessibleLabel: "Previous month"
                    onClicked: root.stepMonth(-1)
                }

                IconButton {
                    iconText: "›"
                    variant: "tonal"
                    buttonSize: 32
                    accessibleLabel: "Next month"
                    onClicked: root.stepMonth(1)
                }
            }
        }

        // Weekday labels + 6x7 circular day grid (with wheel & horizontal swipe month stepping)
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
                            color: wdItem.modelData.isSunday ? Theme.danger : Theme.inkMuted
                            opacity: wdItem.modelData.isSunday ? 0.85 : 1.0
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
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

                        // 2px-offset focus halo ring around the 40x40 selected circle
                        Rectangle {
                            visible: cellSlot.isSel
                            anchors.centerIn: parent
                            width: 47
                            height: 47
                            radius: 23.5
                            color: "transparent"
                            border.width: 1.5
                            border.color: Theme.focusRing
                        }

                        // 40x40 circular day cell
                        Rectangle {
                            id: dayCircle
                            anchors.centerIn: parent
                            width: 40
                            height: 40
                            radius: 20

                            color: {
                                if (cellSlot.isSel) return Theme.accent;
                                if (!cellSlot.isOut && cellMouse.containsMouse) return Theme.surfaceHigh;
                                return "transparent";
                            }

                            border.width: cellSlot.isTodayUnselected ? 1.5 : 0
                            border.color: Theme.isLight ? Theme.accent : Theme.inkHi

                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: cellSlot.modelData.hasEvents ? -2 : 0
                                text: String(cellSlot.modelData.day)
                                color: {
                                    if (cellSlot.isSel) return Theme.accentFg;
                                    if (cellSlot.isTodayUnselected) return Theme.isLight ? Theme.accent : Theme.inkHi;
                                    if (cellSlot.isOut) return Theme.inkFaint;
                                    return Theme.ink;
                                }
                                opacity: cellSlot.isOut ? 0.55 : 1.0
                                font.family: Theme.fontSans
                                font.pixelSize: 13
                                font.weight: cellSlot.isTodayUnselected
                                    ? Font.Bold
                                    : (cellSlot.isSel ? Font.DemiBold : Font.Medium)
                            }

                            // 4px circular event indicator dot centered below numeral
                            Rectangle {
                                visible: !!cellSlot.modelData.hasEvents
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 5
                                width: 4
                                height: 4
                                radius: 2
                                color: cellSlot.isSel
                                    ? "#D9F4F4F8"
                                    : (cellSlot.modelData.eventColor ? cellSlot.modelData.eventColor : Theme.calEventDot)
                            }

                            MouseArea {
                                id: cellMouse
                                anchors.fill: parent
                                hoverEnabled: !Profile.isTablet
                                onClicked: root.selectCell(cellSlot.modelData)
                            }
                        }
                    }
                }
            }
        }

        // Hairline separator
        Rectangle {
            width: parent.width
            height: 1
            color: Theme.hairline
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
                        width: 7
                        height: 7
                        radius: 3.5
                        color: evRow.modelData.color || Theme.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        text: String(evRow.modelData.startTime || "終日")
                        color: Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(80, parent.width - 75)
                        text: String(evRow.modelData.title || "")
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                }
            }

            Text {
                visible: root.selectedEvents.length === 0
                width: parent.width
                text: "予定なし"
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 13
            }
        }
    }
}
