pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Convergent top-level Clock & Calendar shell adhering strictly to Architectural Mineral v2
// and Owner Refinements:
// - Desktop (>=960px): 212px Left Rail (5 workspaces + Bedside + Sync status; NO global New Event,
//   NO global My Calendars!) + Main Workspace + uniform 320px Right Context Pane
// - Split (520..959px): 52px SVG Icon Rail + stacked workspace
// - Slide Over (<520px): 44px compact header + active timer mini-strip + Mini-Month/Agenda + 54px 5-tab bottom bar
Rectangle {
    id: root

    property var service: null
    property string activeTab: "calendar"      // "calendar" | "world" | "alarms" | "timers" | "stopwatch"
    property string calendarSubView: "month"   // "month" | "week" | "day" | "agenda"
    property string selectedDateKey: "2026-12-24"
    property string todayKey: "2026-12-24"
    property int currentYear: 2026
    property int currentMonth: 12
    property bool showInspector: true
    property bool standByActive: false
    property bool nightDim: true
    property string activeDialog: ""           // "" | "event" | "sync"
    property var dialogDraftEvent: null
    property string dialogPrefillStart: "14:00"
    property string dialogPrefillEnd: "15:00"
    property real nowUtcMs: Date.UTC(2026, 11, 24, 5, 35, 0)

    signal closeRequested()

    color: Theme.flintBase
    focus: true
    clip: true

    readonly property string layoutMode: ClockCal.resolveLayoutMode(root.width)
    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSplit: root.layoutMode === "split"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property int _railW: root._isDesktop ? 212 : (root._isSplit ? 52 : 0)
    readonly property int _bottomBarH: root._isSlide ? 54 : 0
    readonly property int _slideHeaderH: root._isSlide ? 44 : 0

    readonly property var _timers: root.service ? ListUtil.toArray(root.service.timers) : []
    readonly property var _runningTimer: {
        for (let i = 0; i < root._timers.length; i++) {
            if (root._timers[i] && root._timers[i].state === "running") return root._timers[i];
        }
        return null;
    }
    readonly property string _syncSummary: (root.service && root.service.syncSummary) ? String(root.service.syncSummary) : Strings.t("clockCal.sync.ok", Config.locale)
    readonly property int _conflictCount: (root.service && root.service.conflicts) ? ListUtil.toArray(root.service.conflicts).length : 0

    readonly property var _nowLocal: {
        const offMin = ClockCal.tzOffsetMinutes("Asia/Tokyo", root.nowUtcMs);
        const d = new Date(root.nowUtcMs + offMin * 60000);
        return {
            hour: d.getUTCHours(),
            minute: d.getUTCMinutes(),
            second: d.getUTCSeconds(),
            timeText: ClockCal.pad2(d.getUTCHours()) + ":" + ClockCal.pad2(d.getUTCMinutes()),
            dateKey: ClockCal.formatDateKey(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate())
        };
    }

    readonly property var _navItems: [
        { id: "calendar", glyph: "calendar", label: Strings.t("clockCal.nav.calendar", Config.locale), shortLabel: Config.locale === "ja" ? "予定" : "Cal" },
        { id: "world", glyph: "world", label: Strings.t("clockCal.nav.world", Config.locale), shortLabel: Config.locale === "ja" ? "世界" : "World" },
        { id: "alarms", glyph: "alarm", label: Strings.t("clockCal.nav.alarms", Config.locale), shortLabel: Config.locale === "ja" ? "アラ" : "Alarm" },
        { id: "timers", glyph: "timer", label: Strings.t("clockCal.nav.timers", Config.locale), shortLabel: Config.locale === "ja" ? "タイ" : "Timer" },
        { id: "stopwatch", glyph: "stopwatch", label: Strings.t("clockCal.nav.stopwatch", Config.locale), shortLabel: Config.locale === "ja" ? "計測" : "Lap" }
    ]

    function openNewEvent(prefillStart, prefillEnd) {
        root.activeTab = "calendar";
        root.dialogDraftEvent = null;
        root.dialogPrefillStart = prefillStart || "14:00";
        root.dialogPrefillEnd = prefillEnd || "15:00";
        root.activeDialog = "event";
    }

    function openSyncDialog() {
        root.activeDialog = "sync";
    }

    function applyRoute(routeStr) {
        const raw = String(routeStr || "").trim();
        if (!raw) return;
        const low = raw.toLowerCase();
        if (low.indexOf("standby") >= 0) {
            root.standByActive = true;
            return;
        }
        root.standByActive = false;
        if (low.indexOf("clock/world") === 0 || low === "world") {
            root.activeTab = "world";
        } else if (low.indexOf("clock/alarms") === 0 || low === "alarms") {
            root.activeTab = "alarms";
        } else if (low.indexOf("clock/timers") === 0 || low === "timers") {
            root.activeTab = "timers";
        } else if (low.indexOf("clock/stopwatch") === 0 || low === "stopwatch") {
            root.activeTab = "stopwatch";
        } else if (low.indexOf("calendar") === 0 || low === "month" || low === "week" || low === "day" || low === "agenda") {
            root.activeTab = "calendar";
            if (low.indexOf("week") >= 0) root.calendarSubView = "week";
            else if (low.indexOf("day") >= 0) root.calendarSubView = "day";
            else if (low.indexOf("agenda") >= 0) root.calendarSubView = "agenda";
            else root.calendarSubView = "month";
            const dm = raw.match(/date=(\d{4}-\d{2}-\d{2})/);
            if (dm && dm[1]) {
                root.selectedDateKey = dm[1];
                const p = ClockCal.parseDateKey(dm[1]);
                if (p) { root.currentYear = p.year; root.currentMonth = p.month; }
            }
            if (low.indexOf("--new") >= 0 || low.indexOf("new=1") >= 0) {
                root.openNewEvent("14:00", "15:00");
            }
        }
    }

    // ---------- LEFT RAIL (Desktop 212px / Split 52px) ----------
    Rectangle {
        id: leftRail
        objectName: "clockCalLeftRail"
        visible: root._railW > 0 && !root.standByActive
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: root._railW
        color: Theme.flintPlate
        clip: true

        Rectangle { anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom; width: 1; color: Theme.hairlineOuter }

        Column {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root._isDesktop ? 10 : 4
            spacing: 4

            Text {
                visible: root._isDesktop
                text: Strings.t("clockCal.nav.heading", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                leftPadding: 8
                topPadding: 6
                bottomPadding: 4
            }

            Repeater {
                model: root._navItems
                delegate: Item {
                    required property var modelData
                    readonly property bool isAct: root.activeTab === modelData.id
                    width: parent ? parent.width : 192
                    height: 44

                    ChamferSurface {
                        anchors.fill: parent
                        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                        fillColor: isAct ? Theme.chalkSurface : "transparent"
                        borderColor: isAct ? Theme.chalkSurface : "transparent"
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: root._isDesktop ? undefined : parent.horizontalCenter
                        anchors.left: root._isDesktop ? parent.left : undefined
                        anchors.leftMargin: root._isDesktop ? 10 : 0
                        spacing: 10

                        MineralGlyph {
                            name: modelData.glyph
                            glyphSize: 18
                            strokeColor: isAct ? Theme.inkOnChalk : Theme.chalkText
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            visible: root._isDesktop
                            text: modelData.label
                            color: isAct ? Theme.inkOnChalk : Theme.chalkText
                            font.pixelSize: Theme.px(13)
                            font.weight: isAct ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                            width: 132
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeTab = modelData.id
                    }
                }
            }
        }

        // Footer: Bedside StandBy + CalDAV sync status ONLY (no global New Event, no My Calendars!)
        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: root._isDesktop ? 10 : 4
            spacing: 6

            Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }

            MineralButton {
                objectName: "railStandByBtn"
                width: parent.width
                minHeightPx: 44
                glyphName: "standby"
                text: root._isDesktop ? Strings.t("clockCal.nav.standby", Config.locale) : ""
                onClicked: {
                    root.standByActive = true;
                    if (root.service && root.service.setStandBy) root.service.setStandBy(true, root.nightDim);
                }
            }

            MineralButton {
                objectName: "railSyncStatusBtn"
                visible: root._isDesktop
                width: parent.width
                minHeightPx: 32
                compact: true
                mono: true
                glyphName: root._conflictCount > 0 ? "alert" : "sync"
                textColor: root._conflictCount > 0 ? Theme.dangerOxide : ClockCal.mineralColor("safeChalk")
                text: root._conflictCount > 0
                    ? Strings.t("clockCal.sync.conflict", Config.locale, { count: root._conflictCount })
                    : root._syncSummary
                onClicked: root.openSyncDialog()
            }
        }
    }

    // ---------- SLIDE OVER COMPACT HEADER (44px) + ACTIVE TIMER MINI-STRIP ----------
    Rectangle {
        id: slideHeader
        visible: root._isSlide && !root.standByActive
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: root._slideHeaderH
        color: Theme.flintPlate
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairlineOuter }

        Text {
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            text: root._navItems.filter(function(x) { return x.id === root.activeTab; })[0].label
            color: Theme.chalkText; font.pixelSize: Theme.px(13); font.weight: Font.DemiBold
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Text {
                visible: root._runningTimer !== null
                text: root._runningTimer ? ClockCal.formatMMSS(root._runningTimer.remainingMs) : ""
                color: Theme.sparkAmber; font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.features: ({ "tnum": 1 }); anchors.verticalCenter: parent.verticalCenter
            }
            MineralButton {
                compact: true; minHeightPx: 34; glyphName: "standby"
                onClicked: root.standByActive = true
            }
        }
    }

    // ---------- ACTIVE WORKSPACE AREA ----------
    Item {
        id: workspaceHost
        visible: !root.standByActive
        anchors.top: root._isSlide ? slideHeader.bottom : parent.top
        anchors.left: root._railW > 0 ? leftRail.right : parent.left
        anchors.right: parent.right
        anchors.bottom: root._isSlide ? bottomBar.top : parent.bottom
        clip: true

        CalendarWorkspace {
            visible: root.activeTab === "calendar"
            anchors.fill: parent
            service: root.service
            layoutMode: root.layoutMode
            subView: root.calendarSubView
            selectedDateKey: root.selectedDateKey
            todayKey: root.todayKey
            currentYear: root.currentYear
            currentMonth: root.currentMonth
            showInspector: root.showInspector
            onSubViewRequested: function(v) { root.calendarSubView = v; }
            onOpenEventEditor: function(ev, s, e) {
                root.dialogDraftEvent = ev;
                root.dialogPrefillStart = s;
                root.dialogPrefillEnd = e;
                root.activeDialog = "event";
            }
            onOpenSyncDialog: root.openSyncDialog()
        }

        WorldClockWorkspace {
            visible: root.activeTab === "world"
            anchors.fill: parent
            service: root.service
            layoutMode: root.layoutMode
            baseUtcMs: root.nowUtcMs
            onScheduleAtTimeRequested: function(s, e) {
                root.openNewEvent(s, e);
            }
        }

        AlarmsWorkspace {
            visible: root.activeTab === "alarms"
            anchors.fill: parent
            service: root.service
            layoutMode: root.layoutMode
            nowHour: root._nowLocal.hour
            nowMinute: root._nowLocal.minute
            nowSecond: root._nowLocal.second
            onEnterStandByRequested: {
                root.standByActive = true;
                if (root.service && root.service.setStandBy) root.service.setStandBy(true, root.nightDim);
            }
        }

        TimersFocusWorkspace {
            visible: root.activeTab === "timers"
            anchors.fill: parent
            service: root.service
            layoutMode: root.layoutMode
        }

        StopwatchWorkspace {
            visible: root.activeTab === "stopwatch"
            anchors.fill: parent
            service: root.service
            layoutMode: root.layoutMode
        }
    }

    // ---------- SLIDE OVER 5-TAB BOTTOM BAR (54px, >= 44px touch targets) ----------
    Rectangle {
        id: bottomBar
        objectName: "clockCalBottomBar"
        visible: root._isSlide && !root.standByActive
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: root._bottomBarH
        color: Theme.flintPlate
        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.hairlineOuter }

        Row {
            anchors.fill: parent
            Repeater {
                model: root._navItems
                delegate: Item {
                    required property var modelData
                    readonly property bool isAct: root.activeTab === modelData.id
                    width: bottomBar.width / 5.0
                    height: bottomBar.height

                    Rectangle {
                        visible: isAct
                        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                        height: 2; color: Theme.sparkAmber
                    }
                    Column {
                        anchors.centerIn: parent; spacing: 2
                        MineralGlyph {
                            name: modelData.glyph; glyphSize: 18
                            strokeColor: isAct ? Theme.sparkAmber : Theme.chalkText
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                        Text {
                            text: modelData.shortLabel
                            color: isAct ? Theme.sparkAmber : Theme.flintTextMuted
                            font.pixelSize: Theme.px(10)
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.activeTab = modelData.id
                    }
                }
            }
        }
    }

    // ---------- EVENT EDITOR & CALDAV SYNC DIALOG ----------
    EventAndSyncDialog {
        visible: root.activeDialog.length > 0 && !root.standByActive
        anchors.fill: parent
        service: root.service
        mode: root.activeDialog === "sync" ? "sync" : "event"
        draftEvent: root.dialogDraftEvent
        selectedDateKey: root.selectedDateKey
        prefillStartTime: root.dialogPrefillStart
        prefillEndTime: root.dialogPrefillEnd
        onCloseRequested: root.activeDialog = ""
    }

    // ---------- FULL-FRAME BEDSIDE / STANDBY OVERLAY ----------
    StandByOverlay {
        objectName: "standByOverlay"
        visible: root.standByActive
        anchors.fill: parent
        service: root.service
        nowTimeText: root._nowLocal.timeText
        nowDateText: root._nowLocal.dateKey
        nightDim: root.nightDim
        onToggleNightDim: {
            root.nightDim = !root.nightDim;
            if (root.service && root.service.setStandBy) root.service.setStandBy(true, root.nightDim);
        }
        onExitRequested: {
            root.standByActive = false;
            if (root.service && root.service.setStandBy) root.service.setStandBy(false, root.nightDim);
        }
    }
}
