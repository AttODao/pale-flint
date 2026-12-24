// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/ClockCalendarModel.js" as ClockCal
import "../../shell/surfaces/clockcalendar"

Item {
    id: root
    width: 1200
    height: 900

    QtObject {
        id: mockService
        property bool connected: true
        property bool offlinePreview: false
        property var capabilities: ({
            wakeFromSuspendSupported: false,
            deviceProfile: "attopad",
            onExternalPower: true,
            chargingWakeLockEnabled: true,
            sleepInhibitorActive: true
        })
        property var sources: [
            { id: "cal-work", kind: "caldav", name: "Work (Radicale)", colorToken: "steelBlue", visible: true, readOnly: false },
            { id: "local-personal", kind: "local", name: "個人", colorToken: "sparkAmber", visible: true, readOnly: false },
            { id: "local-focus", kind: "local", name: "Focus", colorToken: "safeChalk", visible: true, readOnly: false },
            { id: "builtin-jp-holidays", kind: "builtin_holidays", name: "日本の祝日", colorToken: "dangerOxide", visible: true, readOnly: true }
        ]
        property var events: [
            { sourceId: "cal-work", uid: "ev-1", summary: "Morning Triage", colorToken: "steelBlue", date: "2026-12-24", endDate: "2026-12-24", startTime: "09:30", endTime: "10:00", allDay: false, transp: "OPAQUE" },
            { sourceId: "cal-work", uid: "ev-2", summary: "Wayland Shell IPC Review", colorToken: "steelBlue", date: "2026-12-24", endDate: "2026-12-24", startTime: "14:00", endTime: "15:30", allDay: false, transp: "OPAQUE" },
            { sourceId: "cal-work", uid: "ev-3", summary: "Radicale ETag Conflict Check", colorToken: "steelBlue", date: "2026-12-24", endDate: "2026-12-24", startTime: "14:30", endTime: "15:15", allDay: false, transp: "OPAQUE" },
            { sourceId: "local-focus", uid: "ev-4", summary: "[Focus] Daemon Cache", colorToken: "safeChalk", date: "2026-12-24", endDate: "2026-12-24", startTime: "10:00", endTime: "10:50", allDay: false, transp: "OPAQUE" },
            { sourceId: "builtin-jp-holidays", uid: "jp-2027-01-01", summary: "元日", colorToken: "dangerOxide", date: "2027-01-01", endDate: "2027-01-01", allDay: true, isHoliday: true, holidayName: "元日" }
        ]
        property var conflicts: []
        property string syncSummary: "Sync OK"
        property var cities: [
            { id: "c1", tzid: "Asia/Tokyo", offsetMin: 540, labelJa: "東京", labelEn: "Tokyo" },
            { id: "c2", tzid: "Etc/UTC", offsetMin: 0, labelJa: "協定世界時", labelEn: "UTC" },
            { id: "c3", tzid: "Europe/London", offsetMin: 0, labelJa: "ロンドン", labelEn: "London" },
            { id: "c4", tzid: "America/Los_Angeles", offsetMin: -480, labelJa: "サンフランシスコ", labelEn: "San Francisco" }
        ]
        property var alarms: [
            { id: "a1", enabled: true, hour: 7, minute: 0, daysBitmask: 62, label: "平日起床", snoozeMin: 9, fadeSec: 30, skipJpHolidays: true, skippedHolidayDate: "2027-01-01", skippedHolidayName: "元日" },
            { id: "a2", enabled: true, hour: 8, minute: 30, daysBitmask: 65, label: "休日朝ラン", snoozeMin: 9, fadeSec: 30, skipJpHolidays: false },
            { id: "a3", enabled: true, hour: 9, minute: 25, daysBitmask: 62, label: "Triage", snoozeMin: 9, fadeSec: 30, skipJpHolidays: true, skipOnceDate: "2026-12-25" },
            { id: "a4", enabled: false, hour: 23, minute: 30, daysBitmask: 127, label: "就寝", snoozeMin: 9, fadeSec: 30, skipJpHolidays: false }
        ]
        property var nextAlarm: alarms[0]
        property string ringingAlarmId: ""
        property var timers: [
            { id: "t1", label: "ドリップコーヒー", durationMs: 180000, remainingMs: 102000, state: "running" },
            { id: "t2", label: "洗濯・乾燥", durationMs: 2700000, remainingMs: 1695000, state: "running" }
        ]
        property var focus: ({
            phase: "work",
            taskLabel: "CalDAV ETag sync",
            workMin: 25,
            shortBreakMin: 5,
            longBreakMin: 15,
            cycleIndex: 3,
            cycleTarget: 4,
            remainingMs: 1120000,
            totalMs: 1500000,
            paused: false,
            autoDnd: true,
            focusDndActive: true,
            autoLog: true,
            todayFocusMinutes: 100,
            todayFocusBlocks: 4
        })
        property var stopwatch: ({
            running: true,
            elapsedMs: 252680,
            activeLapMs: 49140,
            laps: [
                { index: 1, lapMs: 54310, totalMs: 54310 },
                { index: 2, lapMs: 52080, totalMs: 106390 },
                { index: 3, lapMs: 46820, totalMs: 153210 },
                { index: 4, lapMs: 50470, totalMs: 203680 },
                { index: 5, lapMs: 49850, totalMs: 253530 }
            ]
        })
        property bool standByActive: false
        property bool nightDim: true

        function toggleSource(id, vis) {}
        function syncNow(id) {}
        function quickAddPreview(txt, cb) { if (cb) cb({ tokens: [{ label: "12/25" }, { label: "14:00-15:00" }] }); }
        function quickAddCommit(txt) {}
        function upsertEvent(ev, sc) {}
        function deleteEvent(s, u, r, sc) {}
        function resolveConflict(s, u, r, res) {}
        function toggleAlarm(id, en) {}
        function skipNextAlarm(id, sk) {}
        function respondAlarm(id, a) {}
        function setChargingWakeLock(en) {}
        function createTimer(l, d, a) {}
        function controlTimer(id, a) {}
        function deleteTimer(id) {}
        function configureFocus(p) {}
        function controlFocus(a, t) {}
        function controlStopwatch(a) {}
        function setStandBy(a, n) { standByActive = a; }
        function copyToClipboard(t) {}
    }

    ClockCalendarView {
        id: view
        width: 1184
        height: 760
        service: mockService
    }

    TestCase {
        name: "ClockCalendarLayoutBoundsTests"
        when: windowShown

        function _findAll(node, objectName, out) {
            if (!node) return;
            if (node.objectName === objectName) out.push(node);
            if (!node.children) return;
            for (let i = 0; i < node.children.length; i++) {
                _findAll(node.children[i], objectName, out);
            }
        }

        function _isInside(child, ancestor) {
            let p = child.parent;
            while (p) {
                if (p === ancestor) return true;
                p = p.parent;
            }
            return false;
        }

        function test_ownerRefinements() {
            view.width = 1184;
            view.height = 760;
            view.standByActive = false;

            const rails = [];
            _findAll(view, "clockCalLeftRail", rails);
            verify(rails.length === 1, "Left rail must exist");
            const rail = rails[0];

            // Refinement #1 & #2: New Event button & My Calendars strip MUST NOT live in Left Rail.
            view.activeTab = "calendar";
            view.calendarSubView = "month";
            wait(15);
            const newBtns = [];
            const myCalStrips = [];
            _findAll(view, "calNewEventBtn", newBtns);
            _findAll(view, "calMyCalendarsStrip", myCalStrips);
            verify(newBtns.length === 1 && !_isInside(newBtns[0], rail), "New Event button must live inside Calendar tab, never in global rail");
            verify(myCalStrips.length === 1 && !_isInside(myCalStrips[0], rail), "My Calendars strip must live inside Calendar tab, never in global rail");

            // Refinement #3a: World Clock has hero analog clock + per-city analog clocks.
            view.activeTab = "world";
            wait(15);
            const worldHero = [];
            const worldCards = [];
            _findAll(view, "worldHeroAnalogClock", worldHero);
            _findAll(view, "worldCityAnalogClock", worldCards);
            compare(worldHero.length, 1);
            compare(worldHero[0].width, 112);
            verify(worldCards.length >= 4, "Each World Clock city card must render its own analog clock");

            // Refinement #3b: Alarms has ONLY ONE large 116px analog clock inside hero card.
            view.activeTab = "alarms";
            wait(15);
            const alarmHero = [];
            const alarmCardClocks = [];
            _findAll(view, "alarmsHeroAnalogClock", alarmHero);
            _findAll(view, "alarmCardAnalogClock", alarmCardClocks);
            compare(alarmHero.length, 1);
            compare(alarmHero[0].width, 116);
            compare(alarmCardClocks.length, 0);
        }

        function test_responsiveMatrixNoOverflow() {
            const widths = [340, 520, 600, 860, 1080, 1184];
            const tabs = ["calendar", "world", "alarms", "timers", "stopwatch"];
            const profiles = [
                { label: "desktop", isTab: false, fontScale: 1.0 },
                { label: "tablet", isTab: true, fontScale: 1.0 },
                { label: "tablet-1.2x", isTab: true, fontScale: 1.2 }
            ];

            const origHardware = Profile.hardwareInputAttached;
            const violations = [];

            try {
                for (let pi = 0; pi < profiles.length; pi++) {
                    const prof = profiles[pi];
                    Config.loadConfigObject({
                        profile: prof.isTab ? "tablet" : "desktop",
                        theme: { fontScale: prof.fontScale }
                    });
                    Profile.hardwareInputAttached = !prof.isTab;
                    wait(10);

                    for (let wi = 0; wi < widths.length; wi++) {
                        const w = widths[wi];
                        view.width = w;
                        view.height = 760;
                        compare(view.layoutMode, ClockCal.resolveLayoutMode(w));

                        for (let ti = 0; ti < tabs.length; ti++) {
                            view.standByActive = false;
                            view.activeDialog = "";
                            view.activeTab = tabs[ti];
                            if (tabs[ti] === "calendar") {
                                view.calendarSubView = w < 520 ? "agenda" : "month";
                            }
                            wait(12);

                            // Root clipping/bounds check: visible top-level children must fit inside view.width x view.height
                            for (let ci = 0; ci < view.children.length; ci++) {
                                const ch = view.children[ci];
                                if (!ch || !ch.visible || ch.width <= 0 || ch.height <= 0) continue;
                                const pt = ch.mapToItem(view, 0, 0);
                                if (pt.x < -2 || pt.y < -2 || pt.x + ch.width > w + 2 || pt.y + ch.height > view.height + 2) {
                                    violations.push(prof.label + "@" + w + "/" + tabs[ti] + ": child overflow " + ch.objectName + " rect=(" + Math.round(pt.x) + "," + Math.round(pt.y) + "," + Math.round(ch.width) + "x" + Math.round(ch.height) + ")");
                                }
                            }

                            // Verify >= 44px touch target height on bottom bar / rail at 340px and 600px
                            if (w === 340) {
                                const bars = [];
                                _findAll(view, "clockCalBottomBar", bars);
                                verify(bars.length === 1 && bars[0].visible && bars[0].height >= 44, "Bottom bar must be >= 44px at 340px");
                            }
                            if (w === 600) {
                                const rls = [];
                                _findAll(view, "clockCalLeftRail", rls);
                                verify(rls.length === 1 && rls[0].visible && rls[0].width >= 44, "Icon rail must be >= 44px wide at 600px");
                            }
                        }

                        // StandBy overlay check
                        view.standByActive = true;
                        wait(12);
                        const sb = [];
                        _findAll(view, "standByOverlay", sb);
                        verify(sb.length === 1 && sb[0].visible && sb[0].width <= w + 1, "StandBy overlay must fit viewport at " + w + "px");
                    }
                }
            } finally {
                view.standByActive = false;
                Profile.hardwareInputAttached = origHardware;
                Config.resetToDefaults();
            }

            if (violations.length > 0) {
                fail("ClockCalendar layout bounds violations:\n" + violations.slice(0, 15).join("\n"));
            }
        }
    }
}
