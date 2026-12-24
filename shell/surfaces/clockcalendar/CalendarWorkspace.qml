pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/CalendarModel.js" as CalendarModel
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Calendar Workspace: 44px Toolbar (+ New Event strictly here), 32px My Calendars strip
// (strictly here), Month 6x7 / Week 7-day (3-day Split) / Day / Agenda (Slide Over default + Mini-Month).
Item {
    id: root

    property var service: null
    property string layoutMode: "desktop" // "desktop" | "split" | "slideover"
    property string subView: "month"      // "month" | "week" | "day" | "agenda"
    property string selectedDateKey: ""
    property string todayKey: ""
    property int currentYear: 0
    property int currentMonth: 0
    property bool showInspector: true
    property bool showMiniMonth: true
    property int nowMinutes: 0
    property int localOffsetMin: -new Date().getTimezoneOffset()
    property string localTzLabel: ""
    property string quickAddText: ""
    property var quickAddTokens: []

    signal openEventEditor(var eventObj, string prefillStart, string prefillEnd)
    signal openSyncDialog()
    signal subViewRequested(string view)
    signal dateSelected(string dateKey)
    signal periodChanged(int year, int month, string dateKey, real startUtc, real endUtc)

    Component.onCompleted: {
        const d = new Date();
        const liveKey = ClockCal.formatDateKey(d.getFullYear(), d.getMonth() + 1, d.getDate());
        if (root.todayKey.length === 0) root.todayKey = liveKey;
        if (root.selectedDateKey.length === 0) root.selectedDateKey = root.todayKey;
        const p = ClockCal.parseDateKey(root.selectedDateKey);
        if (root.currentYear <= 0) root.currentYear = p ? p.year : d.getFullYear();
        if (root.currentMonth <= 0) root.currentMonth = p ? p.month : (d.getMonth() + 1);
    }

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSplit: root.layoutMode === "split"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property var _sources: root.service ? ListUtil.toArray(root.service.sources) : []
    readonly property var _events: root.service ? ListUtil.toArray(root.service.events) : []
    readonly property int _conflictCount: (root.service && root.service.conflicts) ? ListUtil.toArray(root.service.conflicts).length : 0
    readonly property bool _hasSyncError: {
        for (let i = 0; i < root._sources.length; i++) {
            if (root._sources[i] && root._sources[i].lastError && String(root._sources[i].lastError).length > 0) return true;
        }
        return false;
    }
    readonly property string _syncBadgeText: {
        if (root._conflictCount > 0) {
            return Strings.t("clockCal.sync.conflict", Config.locale, { count: root._conflictCount });
        }
        if (root._hasSyncError) {
            return Strings.t("clockCal.sync.error", Config.locale);
        }
        if (root.service && root.service.syncSummary) {
            return String(root.service.syncSummary);
        }
        return Strings.t("clockCal.sync.idle", Config.locale);
    }
    readonly property color _syncBadgeColor: (root._conflictCount > 0 || root._hasSyncError)
        ? Theme.dangerOxide
        : ((root.service && root.service.connected) ? ClockCal.mineralColor("safeChalk") : Theme.flintTextMuted)
    readonly property int _rightPaneW: (root._isDesktop && root.showInspector && root.subView !== "week") ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)
    readonly property int _dayColsCount: root._isSplit ? 3 : 7

    readonly property var _visibleSourceMap: {
        let m = {};
        for (let i = 0; i < root._sources.length; i++) {
            const s = root._sources[i];
            if (s && s.id) m[s.id] = !!s.visible;
        }
        return m;
    }

    readonly property var _filteredEvents: {
        let out = [];
        for (let i = 0; i < root._events.length; i++) {
            const e = root._events[i];
            if (!e) continue;
            if (e.sourceId && root._visibleSourceMap[e.sourceId] === false) continue;
            out.push(e);
        }
        return out;
    }

    readonly property var _monthCells: {
        const sel = ClockCal.parseDateKey(root.selectedDateKey) || { year: root.currentYear, month: root.currentMonth, day: 1 };
        const tod = ClockCal.parseDateKey(root.todayKey) || sel;
        let mapped = [];
        for (let i = 0; i < root._filteredEvents.length; i++) {
            const e = root._filteredEvents[i];
            mapped.push(Object.assign({}, e, {
                color: ClockCal.mineralColor(e.colorToken || (e.isHoliday ? "dangerOxide" : "steelBlue")),
                title: e.summary || e.title || ""
            }));
        }
        return CalendarModel.buildMonthGrid(root.currentYear, root.currentMonth, {
            weekStartsOn: 0,
            today: tod,
            selected: sel,
            events: mapped
        });
    }

    readonly property var _selectedDayEvents: {
        let out = [];
        for (let i = 0; i < root._filteredEvents.length; i++) {
            const e = root._filteredEvents[i];
            const d = String(e.date || "");
            const ed = String(e.endDate || d);
            if (root.selectedDateKey >= d && root.selectedDateKey <= ed) {
                out.push(e);
            }
        }
        return out;
    }

    readonly property var _selectedHolidayName: {
        for (let i = 0; i < root._selectedDayEvents.length; i++) {
            if (root._selectedDayEvents[i].isHoliday) {
                return String(root._selectedDayEvents[i].holidayName || root._selectedDayEvents[i].summary || "");
            }
        }
        return "";
    }

    function _emitPeriod(year, month, dateKey) {
        const startUtc = Math.floor(Date.UTC(year, month - 1, 1, 0, 0, 0) / 1000) - 86400 * 7;
        const endUtc = Math.floor(Date.UTC(year, month, 0, 23, 59, 59) / 1000) + 86400 * 7;
        root.periodChanged(year, month, dateKey, startUtc, endUtc);
    }

    function _stepPeriod(delta) {
        if (root.subView === "month" || root._isSlide) {
            const nxt = CalendarModel.stepMonth(root.currentYear, root.currentMonth, delta);
            root._emitPeriod(nxt.year, nxt.month, root.selectedDateKey);
        } else {
            const p = ClockCal.parseDateKey(root.selectedDateKey) || { year: root.currentYear, month: root.currentMonth, day: 1 };
            const step = root.subView === "week" ? delta * root._dayColsCount : delta;
            const nxtD = CalendarModel.stepDay(p.year, p.month, p.day, step);
            const nextKey = ClockCal.formatDateKey(nxtD.year, nxtD.month, nxtD.day);
            root._emitPeriod(nxtD.year, nxtD.month, nextKey);
        }
    }

    function jumpToday() {
        const d = new Date();
        const fallbackKey = ClockCal.formatDateKey(d.getFullYear(), d.getMonth() + 1, d.getDate());
        const targetKey = root.todayKey.length > 0 ? root.todayKey : fallbackKey;
        const p = ClockCal.parseDateKey(targetKey) || { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
        root._emitPeriod(p.year, p.month, targetKey);
    }

    function _eventsForDate(dateKey) {
        let out = [];
        for (let i = 0; i < root._filteredEvents.length; i++) {
            const e = root._filteredEvents[i];
            const d = String(e.date || "");
            const ed = String(e.endDate || d);
            if (dateKey >= d && dateKey <= ed) {
                out.push(e);
            }
        }
        return out;
    }

    function _timedEventsPacked(dateKey) {
        let timed = [];
        const all = root._eventsForDate(dateKey);
        for (let i = 0; i < all.length; i++) {
            if (!all[i].allDay && !all[i].isHoliday) {
                timed.push(all[i]);
            }
        }
        return ClockCal.packDayEvents(timed);
    }

    function _commitQuickAdd() {
        const txt = root.quickAddText.trim();
        if (!txt || !root.service) return;
        if (typeof root.service.quickAddCommit === "function") {
            root.service.quickAddCommit(txt, function(_data, ok, _err) {
                if (ok) {
                    root.quickAddText = "";
                    root.quickAddTokens = [];
                }
            });
        }
    }

    function _updateQuickPreview(txt) {
        root.quickAddText = txt;
        if (!txt.trim()) {
            root.quickAddTokens = [];
            return;
        }
        if (root.service && typeof root.service.quickAddPreview === "function") {
            root.service.quickAddPreview(txt, function(res) {
                if (res && res.tokens) {
                    root.quickAddTokens = ListUtil.toArray(res.tokens);
                }
            });
        }
    }

    // 44px Unified Workspace Toolbar (+ New Event strictly inside Calendar tab!)
    Rectangle {
        id: toolbar
        objectName: "calToolbar"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 44
        color: Theme.flintPlate
        clip: true

        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 1; color: Theme.hairlineOuter
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: root._isSlide ? 6 : 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: root._isSlide ? 4 : 6

            MineralButton {
                compact: true
                glyphName: "chevronLeft"
                minHeightPx: root._isSlide ? 34 : 30
                onClicked: root._stepPeriod(-1)
            }
            MineralButton {
                visible: !root._isSlide
                compact: true
                text: Strings.t("clockCal.cal.today", Config.locale)
                minHeightPx: 30
                onClicked: root.jumpToday()
            }
            MineralButton {
                compact: true
                glyphName: "chevronRight"
                minHeightPx: root._isSlide ? 34 : 30
                onClicked: root._stepPeriod(1)
            }
            Text {
                text: String(root.currentYear) + "/" + ClockCal.pad2(root.currentMonth)
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root._isSlide ? 13 : 15)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                width: Math.min(root._isSlide ? 76 : 110, Math.max(54, toolbar.width - (root._isSlide ? 250 : 410)))
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: root._isSlide ? 6 : 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            MineralButton {
                objectName: "calSlideSourcesSyncBtn"
                visible: root._isSlide
                compact: true
                glyphName: (root._conflictCount > 0 || root._hasSyncError) ? "alert" : "sync"
                textColor: (root._conflictCount > 0 || root._hasSyncError) ? Theme.dangerOxide : Theme.chalkText
                borderColor: (root._conflictCount > 0 || root._hasSyncError) ? Theme.dangerOxide : Theme.hairlineOuter
                text: root._conflictCount > 0
                    ? Strings.t("clockCal.sync.conflict", Config.locale, { count: root._conflictCount })
                    : Strings.t("clockCal.cal.sourcesSyncShort", Config.locale)
                width: Math.min(118, implicitWidth)
                minHeightPx: (Profile.isTablet || Profile.isTabletDevice) ? 44 : 30
                onClicked: root.openSyncDialog()
            }

            Repeater {
                model: root._isSlide
                    ? []
                    : [
                        { k: "month", l: Strings.t("clockCal.cal.viewMonth", Config.locale) },
                        { k: "week", l: root._isSplit ? Strings.t("clockCal.cal.view3Day", Config.locale) : Strings.t("clockCal.cal.viewWeek", Config.locale) },
                        { k: "day", l: Strings.t("clockCal.cal.viewDay", Config.locale) },
                        { k: "agenda", l: Strings.t("clockCal.cal.viewAgenda", Config.locale) }
                      ]
                delegate: MineralButton {
                    required property var modelData
                    compact: true
                    text: modelData.l
                    active: root.subView === modelData.k
                    minHeightPx: 30
                    onClicked: root.subViewRequested(modelData.k)
                }
            }

            // Owner Refinement #1: New Event button lives strictly inside the Calendar tab!
            MineralButton {
                objectName: "calNewEventBtn"
                compact: true
                primary: true
                glyphName: "plus"
                text: root._isSlide ? "" : Strings.t("clockCal.cal.newEvent", Config.locale)
                minHeightPx: root._isSlide ? 36 : 30
                onClicked: root.openEventEditor(null, "14:00", "15:00")
            }
        }
    }

    // Owner Refinement #2: 32px My Calendars filter strip strictly inside the Calendar tab!
    Rectangle {
        id: filterStrip
        objectName: "calMyCalendarsStrip"
        visible: !root._isSlide
        anchors.top: toolbar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? ((Profile.isTablet || Profile.isTabletDevice) ? 48 : 32) : 0
        color: Theme.flintWell
        clip: true

        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 1; color: Theme.hairlineInner
        }

        Flickable {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: calSyncControlsRow.left
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            contentWidth: sourceChipsRow.implicitWidth
            clip: true

            Row {
                id: sourceChipsRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    text: Strings.t("clockCal.cal.myCalendars", Config.locale)
                    color: Theme.flintTextMuted
                    font.pixelSize: Theme.px(10)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Repeater {
                    model: root._sources
                    delegate: Item {
                        required property var modelData
                        width: srcChipRow.implicitWidth + 14
                        height: 22
                        opacity: modelData.visible ? 1.0 : 0.48

                        ChamferSurface {
                            anchors.fill: parent
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 4
                            fillColor: modelData.visible ? Theme.flintPlate : Theme.flintWell
                            borderColor: modelData.visible ? ClockCal.mineralColor(modelData.colorToken) : Theme.hairlineOuter
                        }
                        Row {
                            id: srcChipRow
                            anchors.centerIn: parent
                            spacing: 5
                            Rectangle { width: 6; height: 6; color: ClockCal.mineralColor(modelData.colorToken); anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: String(modelData.name || modelData.id)
                                color: Theme.chalkText
                                font.pixelSize: Theme.px(10)
                                elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.service && root.service.toggleSource) root.service.toggleSource(modelData.id, !modelData.visible)
                        }
                    }
                }
            }
        }

        Row {
            id: calSyncControlsRow
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                id: calSyncStatusBadge
                objectName: "calSyncStatusBadge"
                anchors.verticalCenter: parent.verticalCenter
                height: 22
                width: Math.min(root._isSplit ? 88 : 136, syncBadgeRow.implicitWidth + 12)
                color: Theme.flintPlate
                border.width: 1
                border.color: (root._conflictCount > 0 || root._hasSyncError) ? Theme.dangerOxide : Theme.hairlineInner
                clip: true

                Row {
                    id: syncBadgeRow
                    anchors.centerIn: parent
                    spacing: 4
                    MineralGlyph {
                        name: (root._conflictCount > 0 || root._hasSyncError) ? "alert" : "sync"
                        glyphSize: 11
                        strokeColor: root._syncBadgeColor
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root._syncBadgeText
                        color: root._syncBadgeColor
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, (root._isSplit ? 88 : 136) - 28)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            MineralButton {
                id: manageSourcesBtn
                objectName: "calManageSourcesBtn"
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                minHeightPx: 22
                glyphName: "sync"
                text: root._isSplit
                    ? Strings.t("clockCal.cal.sourcesSyncShort", Config.locale)
                    : Strings.t("clockCal.cal.sourcesSync", Config.locale)
                onClicked: root.openSyncDialog()
            }
        }
    }

    // Body container
    Item {
        id: bodyArea
        anchors.top: filterStrip.visible ? filterStrip.bottom : toolbar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        clip: true

        // Main Area
        Item {
            id: mainPane
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: root._mainW
            clip: true

            // ---------- MONTH VIEW (Desktop & Split) ----------
            Item {
                visible: !root._isSlide && root.subView === "month"
                anchors.fill: parent
                clip: true

                readonly property real cellW: width / 7.0
                readonly property real headerH: 24
                readonly property real gridH: root._isSplit ? Math.min(348, Math.max(240, height * 0.56)) : Math.max(200, height - headerH)
                readonly property real cellH: Math.max(36, gridH / 6.0)

                // Weekday headers
                Row {
                    id: dowHeader
                    width: parent.width
                    height: 24
                    Repeater {
                        model: CalendarModel.weekdayHeaders(0)
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            width: mainPane.width / 7.0
                            height: 24
                            color: Theme.flintPlate
                            border.color: Theme.hairlineInner
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: index === 0 ? Theme.dangerOxide : (index === 6 ? ClockCal.mineralColor("steelBlue") : Theme.flintTextMuted)
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                // 6x7 Month Grid
                Grid {
                    id: monthGrid
                    anchors.top: dowHeader.bottom
                    width: parent.width
                    height: parent.parent ? (root._isSplit ? Math.min(348, Math.max(240, (mainPane.height - 24) * 0.56)) : Math.max(200, mainPane.height - 24)) : 360
                    columns: 7
                    rows: 6

                    Repeater {
                        model: root._monthCells
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property var cellEvents: modelData.events || []
                            readonly property int maxChips: root._isSplit ? 1 : 3
                            readonly property bool hasHoliday: {
                                for (let hi = 0; hi < cellEvents.length; hi++) {
                                    if (cellEvents[hi].isHoliday) return true;
                                }
                                return false;
                            }

                            width: monthGrid.width / 7.0
                            height: monthGrid.height / 6.0
                            color: modelData.isSelected ? "#2C2823" : Theme.flintBase
                            border.width: modelData.isSelected ? 1 : 1
                            border.color: modelData.isSelected ? Theme.sparkAmber : Theme.hairlineInner
                            clip: true

                            // Today top spark bar
                            Rectangle {
                                visible: modelData.isToday
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 2; color: Theme.sparkAmber
                            }

                            // Date badge
                            Rectangle {
                                id: dayBadge
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.margins: 4
                                width: 22; height: 18
                                color: modelData.isToday ? Theme.sparkAmber : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: String(modelData.day)
                                    opacity: modelData.inMonth ? 1.0 : 0.45
                                    color: modelData.isToday
                                        ? Theme.inkOnChalk
                                        : ((modelData.isSunday || parent.parent.hasHoliday)
                                            ? Theme.dangerOxide
                                            : (modelData.isSaturday ? ClockCal.mineralColor("steelBlue") : Theme.chalkText))
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(11)
                                    font.weight: modelData.isToday ? Font.Bold : Font.Medium
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                            // Event chips
                            Column {
                                anchors.top: dayBadge.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: 3
                                spacing: 2
                                clip: true

                                Repeater {
                                    model: cellEvents.slice(0, maxChips)
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: parent ? parent.width : 60
                                        height: 15
                                        color: Theme.flintPlate
                                        clip: true

                                        Rectangle {
                                            width: 3; height: parent.height
                                            color: modelData.color || ClockCal.mineralColor(modelData.colorToken)
                                        }
                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 5
                                            anchors.right: parent.right
                                            anchors.rightMargin: 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (modelData.allDay || modelData.isHoliday || !modelData.startTime)
                                                ? String(modelData.title || modelData.summary || "")
                                                : (String(modelData.startTime) + " " + String(modelData.title || modelData.summary || ""))
                                            color: modelData.isHoliday ? Theme.dangerOxide : Theme.chalkText
                                            font.pixelSize: Theme.px(9)
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }
                                    }
                                }
                                Text {
                                    visible: cellEvents.length > maxChips
                                    text: Strings.t("clockCal.cal.moreEvents", Config.locale, { count: cellEvents.length - maxChips })
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(9)
                                    elide: Text.ElideRight
                                    width: parent ? parent.width : 60
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.dateSelected(modelData.dateKey)
                            }
                        }
                    }
                }

                // Docked Bottom Day Inspector on Split View (520..959px)
                Rectangle {
                    visible: root._isSplit
                    anchors.top: monthGrid.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    color: Theme.flintPlate
                    clip: true

                    Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Theme.hairlineOuter }

                    Column {
                        anchors.fill: parent; anchors.margins: 10; spacing: 6
                        Text {
                            text: root.selectedDateKey + (root._selectedHolidayName ? (" · " + root._selectedHolidayName) : "")
                            color: root._selectedHolidayName ? Theme.dangerOxide : Theme.chalkText
                            font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.weight: Font.DemiBold
                        }
                        ListView {
                            width: parent.width; height: Math.max(40, parent.height - 28); clip: true; spacing: 4
                            model: root._selectedDayEvents
                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width; height: 34; color: Theme.flintWell; border.color: Theme.hairlineInner; border.width: 1
                                Rectangle { width: 3; height: parent.height; color: ClockCal.mineralColor(modelData.colorToken) }
                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 10; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                    text: (modelData.allDay ? Strings.t("clockCal.cal.allDay", Config.locale) : String(modelData.startTime || "")) + "  " + String(modelData.summary || "")
                                    color: Theme.chalkText; font.pixelSize: Theme.px(11); elide: Text.ElideRight
                                }
                                MouseArea { anchors.fill: parent; onClicked: if (!modelData.isHoliday) root.openEventEditor(modelData, modelData.startTime || "14:00", modelData.endTime || "15:00") }
                            }
                        }
                    }
                }
            }

            // ---------- WEEK / 3-DAY / DAY TIME-GRID ----------
            Item {
                id: weekView
                visible: !root._isSlide && (root.subView === "week" || root.subView === "day")
                anchors.fill: parent
                clip: true

                readonly property int colsCount: root.subView === "day" ? 1 : root._dayColsCount
                readonly property var cols: ClockCal.buildDayGrid(root.selectedDateKey, colsCount, 0, root.todayKey)
                readonly property int gutterW: (root._isDesktop && root.subView === "week") ? 92 : 48
                readonly property real colW: Math.max(40, (width - gutterW) / Math.max(1, colsCount))

                // Sticky Day Header
                Rectangle {
                    id: wkHeader
                    width: parent.width; height: 34; color: Theme.flintPlate
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairlineOuter }

                    Text {
                        visible: root._isDesktop && root.subView === "week"
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        width: weekView.gutterW - 10
                        text: {
                            const raw = String(root.localTzLabel || "");
                            const shortTz = raw.indexOf("/") >= 0 ? raw.slice(raw.lastIndexOf("/") + 1) : raw;
                            const label = shortTz.length > 0 ? shortTz.slice(0, 6) : Strings.t("clockCal.cal.localTzFallback", Config.locale);
                            return label + "/" + Strings.t("clockCal.cal.utcAxis", Config.locale);
                        }
                        elide: Text.ElideRight
                        color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(9)
                    }

                    Row {
                        x: weekView.gutterW
                        height: parent.height
                        Repeater {
                            model: weekView.cols
                            delegate: Rectangle {
                                required property var modelData
                                width: weekView.colW; height: 34
                                color: modelData.isToday ? "#2C2823" : "transparent"
                                border.color: Theme.hairlineInner; border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.month + "/" + modelData.day + " " + (Config.locale === "ja" ? modelData.weekdayJa : modelData.weekdayEn)
                                    color: modelData.isToday ? Theme.sparkAmber : (modelData.isSunday ? Theme.dangerOxide : (modelData.isSaturday ? ClockCal.mineralColor("steelBlue") : Theme.chalkText))
                                    font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 }); elide: Text.ElideRight; width: Math.max(24, parent.width - 4); horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }
                    }
                }

                // Scrollable 24h Time Grid (hours 0..23 at 44px/hr)
                Flickable {
                    anchors.top: wkHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    contentWidth: width
                    contentHeight: 24 * 44
                    contentY: 8 * 44
                    clip: true

                    Item {
                        width: parent.width
                        height: 24 * 44

                        Repeater {
                            model: 24
                            delegate: Item {
                                required property int index
                                y: index * 44
                                width: parent ? parent.width : weekView.width
                                height: 44
                                Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.hairlineInner }
                                Text {
                                    x: 6; y: 2
                                    text: {
                                        const base = ClockCal.pad2(index) + ":00";
                                        if (!(root._isDesktop && root.subView === "week")) return base;
                                        const utcTotalMin = ((index * 60 - root.localOffsetMin) % 1440 + 1440) % 1440;
                                        const uh = Math.floor(utcTotalMin / 60);
                                        const um = utcTotalMin % 60;
                                        return base + " " + ClockCal.pad2(uh) + (um !== 0 ? (":" + ClockCal.pad2(um)) : "");
                                    }
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(9)
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }

                        // Day columns + packed events
                        Repeater {
                            model: weekView.cols
                            delegate: Item {
                                required property var modelData
                                required property int index
                                readonly property var packed: root._timedEventsPacked(modelData.dateKey)

                                x: weekView.gutterW + index * weekView.colW
                                width: weekView.colW
                                height: 24 * 44
                                clip: true

                                Rectangle { anchors.left: parent.left; width: 1; height: parent.height; color: Theme.hairlineInner }

                                // Current-time amber hairline + 45deg diamond
                                Item {
                                    visible: modelData.isToday
                                    y: (root.nowMinutes / 60.0) * 44
                                    width: parent.width; height: 2; z: 5
                                    Rectangle { width: parent.width; height: 1; color: Theme.sparkAmber }
                                    Rectangle { x: -3; y: -3; width: 6; height: 6; color: Theme.sparkAmber; rotation: 45 }
                                }

                                Repeater {
                                    model: packed
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property real laneW: Math.max(20, ((parent ? parent.width : weekView.colW) - 4) / Math.max(1, modelData.columnCount || 1))
                                        x: 2 + (modelData.column || 0) * laneW
                                        y: (modelData.startMin / 60.0) * 44
                                        width: Math.max(18, laneW - 2)
                                        height: Math.max(22, ((modelData.endMin - modelData.startMin) / 60.0) * 44)
                                        color: ClockCal.mineralDimColor(modelData.colorToken)
                                        border.width: 1
                                        border.color: modelData.hasConflict ? Theme.dangerOxide : ClockCal.mineralColor(modelData.colorToken)
                                        clip: true

                                        Rectangle { width: 3; height: parent.height; color: modelData.hasConflict ? Theme.dangerOxide : ClockCal.mineralColor(modelData.colorToken) }
                                        Column {
                                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 3; anchors.topMargin: 2
                                            Text {
                                                text: String(modelData.startTime || "") + (modelData.hasConflict ? (" [" + Strings.t("clockCal.cal.conflictBadge", Config.locale) + "]") : "")
                                                color: modelData.hasConflict ? Theme.dangerOxide : Theme.chalkText
                                                font.family: Theme.fontMono; font.pixelSize: Theme.px(9); elide: Text.ElideRight; width: parent.width
                                            }
                                            Text {
                                                text: String(modelData.summary || "")
                                                color: Theme.chalkText; font.pixelSize: Theme.px(10); elide: Text.ElideRight; width: parent.width
                                            }
                                        }
                                        MouseArea { anchors.fill: parent; onClicked: root.openEventEditor(modelData, modelData.startTime || "14:00", modelData.endTime || "15:00") }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- AGENDA VIEW (+ Slide Over Mini-Month Dot Grid) ----------
            Item {
                visible: root._isSlide || root.subView === "agenda"
                anchors.fill: parent
                clip: true

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    // Mini-month dot grid on Slide Over (zero crushed text chips!)
                    Rectangle {
                        visible: root._isSlide && root.showMiniMonth
                        width: parent.width
                        height: 24 + 6 * 32
                        color: Theme.flintPlate
                        border.color: Theme.hairlineOuter
                        border.width: 1

                        Grid {
                            anchors.fill: parent
                            anchors.margins: 4
                            columns: 7
                            rows: 7

                            Repeater {
                                model: CalendarModel.weekdayHeaders(0)
                                delegate: Item {
                                    required property var modelData
                                    required property int index
                                    width: (parent ? parent.width : 280) / 7.0; height: 20
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: index === 0 ? Theme.dangerOxide : (index === 6 ? ClockCal.mineralColor("steelBlue") : Theme.flintTextMuted)
                                        font.pixelSize: Theme.px(10)
                                    }
                                }
                            }

                            Repeater {
                                model: root._monthCells
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property var evs: modelData.events || []
                                    width: (parent ? parent.width : 280) / 7.0; height: 32
                                    color: modelData.isSelected ? "#2C2823" : "transparent"
                                    border.width: modelData.isSelected ? 1 : 0
                                    border.color: Theme.sparkAmber

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: parent.top; anchors.topMargin: 3
                                        text: String(modelData.day)
                                        opacity: modelData.inMonth ? 1.0 : 0.4
                                        color: modelData.isToday ? Theme.sparkAmber : (modelData.isSunday ? Theme.dangerOxide : Theme.chalkText)
                                        font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 })
                                    }

                                    // Max three 4px square semantic color dots
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                                        spacing: 2
                                        Repeater {
                                            model: evs.slice(0, 3)
                                            delegate: Rectangle {
                                                required property var modelData
                                                width: 4; height: 4
                                                color: modelData.color || ClockCal.mineralColor(modelData.colorToken)
                                            }
                                        }
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: root.dateSelected(modelData.dateKey) }
                                }
                            }
                        }
                    }

                    Text {
                        text: root.selectedDateKey + (root._selectedHolidayName ? (" · " + root._selectedHolidayName) : "")
                        color: root._selectedHolidayName ? Theme.dangerOxide : Theme.chalkText
                        font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.weight: Font.DemiBold
                        elide: Text.ElideRight; width: parent.width
                    }

                    ListView {
                        width: parent.width
                        height: Math.max(60, parent.height - (root._isSlide && root.showMiniMonth ? (24 + 6 * 32 + 40) : 32))
                        clip: true
                        spacing: 6
                        model: root._selectedDayEvents.length > 0 ? root._selectedDayEvents : [{ summary: Strings.t("clockCal.cal.noEvents", Config.locale), empty: true }]

                        delegate: ChamferSurface {
                            required property var modelData
                            width: ListView.view ? ListView.view.width : 280
                            height: 48
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                            fillColor: Theme.flintPlate
                            borderColor: modelData.isHoliday ? Theme.dangerOxide : Theme.hairlineOuter

                            Rectangle {
                                visible: !modelData.empty
                                width: 3; height: parent.height
                                color: modelData.isHoliday ? Theme.dangerOxide : ClockCal.mineralColor(modelData.colorToken)
                            }
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 8
                                Text {
                                    visible: !modelData.empty
                                    width: 44
                                    text: modelData.allDay ? Strings.t("clockCal.cal.allDay", Config.locale) : String(modelData.startTime || "")
                                    color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 }); anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: Math.max(60, parent.width - (modelData.empty ? 0 : 54))
                                    text: String(modelData.summary || "")
                                    color: modelData.empty ? Theme.flintTextMuted : Theme.chalkText
                                    font.pixelSize: Theme.px(12); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !modelData.empty && !modelData.isHoliday
                                onClicked: root.openEventEditor(modelData, modelData.startTime || "14:00", modelData.endTime || "15:00")
                            }
                        }
                    }
                }
            }
        }

        // ---------- UNIFIED 320px RIGHT CONTEXT PANE (Day Inspector + Quick-Add) ----------
        Rectangle {
            id: dayInspector
            objectName: "calRightInspector"
            visible: root._rightPaneW > 0
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: root._rightPaneW
            color: Theme.flintPlate
            clip: true

            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom; width: 1; color: Theme.hairlineOuter }

            Column {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Row {
                    width: parent.width
                    Text {
                        text: root.selectedDateKey
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(14)
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        width: parent.width - 90
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: root._selectedHolidayName.length > 0
                        text: root._selectedHolidayName
                        color: Theme.dangerOxide
                        font.pixelSize: Theme.px(11)
                        horizontalAlignment: Text.AlignRight
                        width: 90; elide: Text.ElideRight
                    }
                }

                // Live bilingual Quick-Add input
                TextField {
                    id: quickAddInput
                    objectName: "calQuickAddInput"
                    width: parent.width
                    height: 36
                    placeholderText: Strings.t("clockCal.cal.quickAddPlaceholder", Config.locale)
                    placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                    text: root.quickAddText
                    onTextChanged: root._updateQuickPreview(text)
                    onAccepted: root._commitQuickAdd()
                    color: Theme.chalkText
                    font.pixelSize: Theme.px(11)
                    background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                }

                // Parsed preview token chips
                Flow {
                    visible: root.quickAddTokens.length > 0
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: root.quickAddTokens
                        delegate: Rectangle {
                            required property var modelData
                            width: tokLbl.implicitWidth + 10
                            height: 20
                            color: Theme.sparkDim
                            border.color: Theme.sparkAmber
                            border.width: 1
                            Text {
                                id: tokLbl
                                anchors.centerIn: parent
                                text: String(modelData.label || modelData.value || "")
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }

                // Selected Day Events List
                ListView {
                    width: parent.width
                    height: Math.max(80, parent.height - 160)
                    clip: true
                    spacing: 6
                    model: root._selectedDayEvents

                    delegate: ChamferSurface {
                        required property var modelData
                        width: ListView.view ? ListView.view.width : 280
                        height: 56
                        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                        fillColor: Theme.flintWell
                        borderColor: modelData.hasConflict ? Theme.dangerOxide : Theme.hairlineOuter

                        Rectangle { width: 3; height: parent.height; color: modelData.isHoliday ? Theme.dangerOxide : ClockCal.mineralColor(modelData.colorToken) }
                        Column {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; anchors.topMargin: 8; spacing: 3
                            Row {
                                width: parent.width; spacing: 6
                                Text {
                                    text: modelData.allDay ? Strings.t("clockCal.cal.allDay", Config.locale) : (String(modelData.startTime || "") + "–" + String(modelData.endTime || ""))
                                    color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); font.features: ({ "tnum": 1 })
                                }
                                Text {
                                    visible: !!modelData.hasConflict
                                    text: Strings.t("clockCal.cal.conflictBadge", Config.locale)
                                    color: Theme.dangerOxide; font.family: Theme.fontMono; font.pixelSize: Theme.px(9); font.weight: Font.Bold
                                }
                            }
                            Text {
                                width: parent.width
                                text: String(modelData.summary || "")
                                color: Theme.chalkText; font.pixelSize: Theme.px(12); elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !modelData.isHoliday
                            onClicked: root.openEventEditor(modelData, modelData.startTime || "14:00", modelData.endTime || "15:00")
                        }
                    }
                }

                // Footer CTA
                MineralButton {
                    width: parent.width
                    primary: true
                    text: Strings.t("clockCal.cal.quickAddCommit", Config.locale)
                    onClicked: {
                        if (root.quickAddText.trim().length > 0) root._commitQuickAdd();
                        else root.openEventEditor(null, "14:00", "15:00");
                    }
                }
            }
        }
    }
}
