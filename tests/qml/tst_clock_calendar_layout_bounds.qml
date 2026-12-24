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
        property string lastError: ""
        property string localTz: "Asia/Tokyo"
        property bool hasLocalOffsetMin: true
        property int localOffsetMin: 540
        property var recordedUpsertedAlarms: []
        property var recordedDeletedAlarmIds: []
        property var recordedUpsertedEvents: []
        property var recordedDeletedEvents: []
        property var recordedUpsertedSources: []
        property var recordedDeletedSourceIds: []
        property var recordedImportedIcs: []
        property var recordedFetchRanges: []
        property var recordedStandBy: []
        property var recordedTimerActions: []
        property var recordedFocusActions: []
        property bool quickAddShouldSucceed: true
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
            { id: "a1", enabled: true, hour: 7, minute: 0, daysBitmask: 62, label: "平日起床", snoozeMin: 9, fadeSec: 30, skipJpHolidays: true, skippedHolidayDate: "2027-01-01", skippedHolidayName: "元日", nextOccurrenceUtc: Math.floor(Date.UTC(2026, 11, 24, 22, 0, 0) / 1000) },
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

        function fetchRange(startUtc, endUtc) { recordedFetchRanges = recordedFetchRanges.concat([{ startUtc: startUtc, endUtc: endUtc }]); }
        function toggleSource(id, vis) {}
        function upsertSource(src, cb) {
            recordedUpsertedSources = recordedUpsertedSources.concat([src]);
            if (cb) cb({ source: src }, true, "");
        }
        function deleteSource(id, cb) {
            recordedDeletedSourceIds = recordedDeletedSourceIds.concat([id]);
            if (cb) cb({ deleted: true }, true, "");
        }
        function syncNow(id) {}
        function quickAddPreview(txt, cb) { if (cb) cb({ tokens: [{ label: "12/25" }, { label: "14:00-15:00" }] }); }
        function quickAddCommit(txt, cb) { if (cb) cb(null, quickAddShouldSucceed, quickAddShouldSucceed ? "" : "offline"); }
        function upsertEvent(ev, sc) { recordedUpsertedEvents = recordedUpsertedEvents.concat([{ event: ev, scope: sc }]); }
        function deleteEvent(s, u, r, sc) { recordedDeletedEvents = recordedDeletedEvents.concat([{ sourceId: s, uid: u, recurrenceId: r, scope: sc }]); }
        function importIcs(p, src) { recordedImportedIcs = recordedImportedIcs.concat([{ path: p, sourceId: src }]); }
        function resolveConflict(s, u, r, res) {}
        function upsertAlarm(a) { recordedUpsertedAlarms = recordedUpsertedAlarms.concat([a]); }
        function deleteAlarm(id) { recordedDeletedAlarmIds = recordedDeletedAlarmIds.concat([id]); }
        function toggleAlarm(id, en) {}
        function skipNextAlarm(id, sk) {}
        function respondAlarm(id, a) {}
        function setChargingWakeLock(en) {}
        function createTimer(l, d, a) {}
        function controlTimer(id, a) { recordedTimerActions = recordedTimerActions.concat([{ id: id, action: a }]); }
        function deleteTimer(id) {}
        function configureFocus(p) {}
        function controlFocus(a, t) { recordedFocusActions = recordedFocusActions.concat([{ action: a, taskLabel: t }]); }
        function controlStopwatch(a) {}
        function setStandBy(a, n) { standByActive = a; recordedStandBy = recordedStandBy.concat([{ active: a, nightDim: n }]); }
        function copyToClipboard(t) {}
    }

    ClockCalendarView {
        id: view
        width: 1184
        height: 760
        service: mockService
        selectedDateKey: "2026-12-24"
        todayKey: "2026-12-24"
        currentYear: 2026
        currentMonth: 12
        nowUtcMs: Date.UTC(2026, 11, 24, 5, 35, 0)
        liveClock: false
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

            // Refinement #1 & #2 & Wave U1 #3: New Event button, My Calendars strip, and ALL
            // calendar sync/source controls MUST live strictly inside CalendarWorkspace, NEVER in Left Rail.
            view.activeTab = "calendar";
            view.calendarSubView = "month";
            wait(15);
            const newBtns = [];
            const myCalStrips = [];
            const railSyncBtns = [];
            const calManageBtns = [];
            const calSyncBadges = [];
            const slideSyncBtns = [];
            _findAll(view, "calNewEventBtn", newBtns);
            _findAll(view, "calMyCalendarsStrip", myCalStrips);
            _findAll(view, "railSyncStatusBtn", railSyncBtns);
            _findAll(view, "calManageSourcesBtn", calManageBtns);
            _findAll(view, "calSyncStatusBadge", calSyncBadges);
            _findAll(view, "calSlideSourcesSyncBtn", slideSyncBtns);
            verify(newBtns.length === 1 && !_isInside(newBtns[0], rail), "New Event button must live inside Calendar tab, never in global rail");
            verify(myCalStrips.length === 1 && !_isInside(myCalStrips[0], rail), "My Calendars strip must live inside Calendar tab, never in global rail");
            compare(railSyncBtns.length, 0);
            verify(calManageBtns.length === 1 && !_isInside(calManageBtns[0], rail), "CalDAV manage sources button must live inside Calendar tab, never in global rail");
            verify(calSyncBadges.length === 1 && !_isInside(calSyncBadges[0], rail), "Sync status badge must live inside Calendar tab, never in global rail");
            verify(slideSyncBtns.length === 1 && !_isInside(slideSyncBtns[0], rail), "Slide-over sync button must live inside Calendar tab, never in global rail");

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

            // Refinement #3b & Wave U1 #1: Alarms has ONLY ONE enlarged 188px analog clock (140px Slide Over)
            // inside a 224px hero card (184px Slide Over) with 56px digital readout (40px Slide Over).
            view.activeTab = "alarms";
            wait(15);
            const alarmHeroCard = [];
            const alarmHero = [];
            const alarmDigital = [];
            const alarmCardClocks = [];
            _findAll(view, "alarmsHeroCard", alarmHeroCard);
            _findAll(view, "alarmsHeroAnalogClock", alarmHero);
            _findAll(view, "alarmsHeroDigitalReadout", alarmDigital);
            _findAll(view, "alarmCardAnalogClock", alarmCardClocks);
            compare(alarmHeroCard.length, 1);
            compare(alarmHeroCard[0].height, 224);
            compare(alarmHero.length, 1);
            compare(alarmHero[0].width, 188);
            compare(alarmHero[0].height, 188);
            compare(alarmDigital.length, 1);
            compare(alarmDigital[0].font.pixelSize, Theme.px(56));
            compare(alarmCardClocks.length, 0);

            view.width = 340;
            wait(15);
            compare(alarmHeroCard[0].height, 184);
            compare(alarmHero[0].width, 140);
            compare(alarmHero[0].height, 140);
            compare(alarmDigital[0].font.pixelSize, Theme.px(40));
            view.width = 1184;
            wait(15);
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

        function test_alarmEditorEmptyStateAndDeleteConfirm() {
            view.width = 1184;
            view.height = 760;
            view.standByActive = false;
            view.activeTab = "alarms";
            mockService.recordedUpsertedAlarms = [];
            mockService.recordedDeletedAlarmIds = [];
            wait(15);

            // Empty state when alarms array is empty (no fake 07:00 alarm)
            const origAlarms = mockService.alarms;
            mockService.alarms = [];
            mockService.nextAlarm = null;
            wait(10);
            const emptyCards = [];
            _findAll(view, "alarmsEmptyStateCard", emptyCards);
            verify(emptyCards.length === 1 && emptyCards[0].visible, "Empty state card must show when alarms is empty");

            // Open New Alarm editor and save
            const newBtns = [];
            _findAll(view, "alarmsNewAlarmBtn", newBtns);
            compare(newBtns.length, 1);
            mouseClick(newBtns[0]);
            wait(10);

            const editors = [];
            _findAll(view, "alarmEditorDialog", editors);
            verify(editors.length === 1 && editors[0].visible, "Alarm editor dialog must open on New Alarm");

            const hourFields = [];
            const minFields = [];
            const labelFields = [];
            const saveBtns = [];
            _findAll(view, "alarmEditorHourField", hourFields);
            _findAll(view, "alarmEditorMinuteField", minFields);
            _findAll(view, "alarmEditorLabelField", labelFields);
            _findAll(view, "alarmEditorSaveBtn", saveBtns);
            hourFields[0].text = "06";
            minFields[0].text = "45";
            labelFields[0].text = "Morning Run";
            mouseClick(saveBtns[0]);
            wait(10);
            compare(mockService.recordedUpsertedAlarms.length, 1);
            compare(mockService.recordedUpsertedAlarms[0].hour, 6);
            compare(mockService.recordedUpsertedAlarms[0].minute, 45);
            compare(mockService.recordedUpsertedAlarms[0].label, "Morning Run");
            compare(editors[0].visible, false);

            // Restore alarms, open edit via workspace method, test 2-step delete confirm
            mockService.alarms = origAlarms;
            mockService.nextAlarm = origAlarms[0];
            wait(10);
            const ws = editors[0].parent;
            ws.openEditAlarmEditor(origAlarms[0]);
            wait(10);
            verify(editors[0].visible);
            const delBtns = [];
            _findAll(view, "alarmEditorDeleteBtn", delBtns);
            compare(delBtns.length, 1);
            mouseClick(delBtns[0]);
            compare(mockService.recordedDeletedAlarmIds.length, 0);
            mouseClick(delBtns[0]);
            compare(mockService.recordedDeletedAlarmIds.length, 1);
            compare(mockService.recordedDeletedAlarmIds[0], "a1");
        }

        function test_eventEditorRecurrenceScopeValidationAndIcsConfirm() {
            view.width = 1184;
            view.height = 760;
            view.standByActive = false;
            view.activeTab = "calendar";
            mockService.recordedUpsertedEvents = [];
            mockService.recordedDeletedEvents = [];
            mockService.recordedImportedIcs = [];

            const recurringDraft = {
                uid: "rec-1",
                recurrenceId: "2026-12-24",
                sourceId: "cal-work",
                summary: "Weekly Standup",
                date: "2026-12-24",
                startTime: "10:00",
                endTime: "10:30",
                tzid: "Asia/Tokyo",
                rrule: "FREQ=WEEKLY",
                exdates: ["2026-12-31"],
                valarms: [-1800]
            };
            view.dialogDraftEvent = recurringDraft;
            view.activeDialog = "event";
            wait(15);

            const scopeRows = [];
            const dateFields = [];
            const saveBtns = [];
            const delBtns = [];
            const errTexts = [];
            _findAll(view, "eventEditorScopeRow", scopeRows);
            _findAll(view, "eventEditorDateField", dateFields);
            _findAll(view, "eventEditorSaveBtn", saveBtns);
            _findAll(view, "eventEditorDeleteBtn", delBtns);
            _findAll(view, "eventEditorValidationError", errTexts);
            verify(scopeRows.length === 1 && scopeRows[0].visible, "Recurring event must show scope selector");

            // Invalid date blocks save with visible validation error
            dateFields[0].text = "2026-02-31";
            mouseClick(saveBtns[0]);
            compare(mockService.recordedUpsertedEvents.length, 0);
            verify(errTexts[0].visible);

            // Fix date -> preserves recurrenceId, exdates, valarms
            dateFields[0].text = "2026-12-24";
            mouseClick(saveBtns[0]);
            compare(mockService.recordedUpsertedEvents.length, 1);
            const savedEv = mockService.recordedUpsertedEvents[0].event;
            compare(savedEv.recurrenceId, "2026-12-24");
            compare(savedEv.exdates, ["2026-12-31"]);
            compare(savedEv.valarms, [-1800]);

            // 2-step delete confirmation
            view.dialogDraftEvent = recurringDraft;
            view.activeDialog = "event";
            wait(10);
            mouseClick(delBtns[0]);
            compare(mockService.recordedDeletedEvents.length, 0);
            mouseClick(delBtns[0]);
            compare(mockService.recordedDeletedEvents.length, 1);

            // .ics import confirmation dialog
            view.openIcsImportDialog("/tmp/sample.ics");
            wait(15);
            const icsPanels = [];
            const icsBtns = [];
            _findAll(view, "icsImportConfirmPanel", icsPanels);
            _findAll(view, "icsImportConfirmBtn", icsBtns);
            verify(icsPanels.length === 1 && icsPanels[0].visible);
            verify(icsBtns.length === 1 && icsBtns[0].visible);
            waitForItemPolished(icsBtns[0]);
            const dlg = icsPanels[0].parent.parent.parent.parent.parent;
            compare(mockService.recordedImportedIcs.length, 0);
            mouseClick(icsBtns[0]);
            verify(
                mockService.recordedImportedIcs.length === 1,
                "ics import did not fire: btn=(" + icsBtns[0].x + "," + icsBtns[0].y + "," + icsBtns[0].width + "x" + icsBtns[0].height
                + ") enabled=" + icsBtns[0].enabled
                + " pending=" + view.pendingIcsPath
                + " mode=" + dlg.mode
                + " draft=" + dlg._icsPathDraft
                + " target=" + dlg._icsTargetSourceId
                + " err=" + dlg._validationError
                + " mapped=" + JSON.stringify(icsBtns[0].mapToItem(view, 0, 0))
            );
            compare(mockService.recordedImportedIcs[0].path, "/tmp/sample.ics");
            compare(mockService.recordedImportedIcs[0].sourceId, "cal-work");
        }

        function test_slideOverBannersOfflineSliderAndStandBy() {
            // Slide Over Calendar Sources/Sync button
            view.width = 340;
            view.height = 760;
            view.activeTab = "calendar";
            view.calendarSubView = "agenda";
            view.standByActive = false;
            wait(15);
            const slideSyncBtns = [];
            _findAll(view, "calSlideSourcesSyncBtn", slideSyncBtns);
            verify(slideSyncBtns.length === 1 && slideSyncBtns[0].visible);
            mouseClick(slideSyncBtns[0]);
            compare(view.activeDialog, "sync");
            view.activeDialog = "";

            // Slide Over Alarms inline ringing banner + wake-lock strip
            view.activeTab = "alarms";
            mockService.ringingAlarmId = "a1";
            wait(15);
            const ringBanners = [];
            const wakeStrips = [];
            _findAll(view, "alarmsInlineRingingBanner", ringBanners);
            _findAll(view, "alarmsInlineWakeLockStrip", wakeStrips);
            verify(ringBanners.length === 1 && ringBanners[0].visible);
            verify(wakeStrips.length === 1 && wakeStrips[0].visible);
            mockService.ringingAlarmId = "";

            // Offline banner when disconnected
            mockService.connected = false;
            wait(10);
            const offBanners = [];
            _findAll(view, "clockCalOfflineBanner", offBanners);
            verify(offBanners.length === 1 && offBanners[0].visible);
            mockService.connected = true;

            // StandBy single source of truth
            mockService.recordedStandBy = [];
            view.setStandBy(true);
            compare(view.standByActive, true);
            view.setStandBy(false);
            compare(view.standByActive, false);
            compare(mockService.recordedStandBy.length, 2);
            compare(mockService.recordedStandBy[0].active, true);
            compare(mockService.recordedStandBy[1].active, false);

            // World Clock rectilinear chamfered Slider
            view.width = 1184;
            view.activeTab = "world";
            wait(15);
            const sliders = [];
            _findAll(view, "worldScrubSlider", sliders);
            compare(sliders.length, 1);
            compare(sliders[0].handle.width, 14);
            compare(sliders[0].handle.height, 22);
            compare(sliders[0].handle.chamferTR, true);

            // Timers ringing Dismiss + Focus Stop
            view.activeTab = "timers";
            mockService.timers = [{ id: "t-ring", label: "Pasta", durationMs: 60000, remainingMs: 0, state: "ringing" }];
            mockService.recordedTimerActions = [];
            mockService.recordedFocusActions = [];
            wait(15);
            const dismissBtns = [];
            const stopBtns = [];
            _findAll(view, "timerDismissBtn", dismissBtns);
            _findAll(view, "focusStopBtn", stopBtns);
            verify(dismissBtns.length === 1 && dismissBtns[0].visible);
            verify(stopBtns.length === 1 && stopBtns[0].visible);
            mouseClick(dismissBtns[0]);
            mouseClick(stopBtns[0]);
            compare(mockService.recordedTimerActions.length, 1);
            compare(mockService.recordedTimerActions[0].action, "dismiss");
            compare(mockService.recordedFocusActions.length, 1);
            compare(mockService.recordedFocusActions[0].action, "stop");

            // Dynamic period navigation invokes fetchRange without breaking bindings
            view.activeTab = "calendar";
            view.calendarSubView = "month";
            mockService.recordedFetchRanges = [];
            wait(15);
            const calWs = view.children[0];
            view.applyRoute("calendar/month?date=2027-02-10");
            compare(view.currentYear, 2027);
            compare(view.currentMonth, 2);
            verify(mockService.recordedFetchRanges.length >= 1);
            verify(calWs !== null);
        }

        function test_inAppCaldavSourceAddValidateAndDelete() {
            view.width = 1184;
            view.height = 760;
            view.standByActive = false;
            view.activeTab = "calendar";
            mockService.recordedUpsertedSources = [];
            mockService.recordedDeletedSourceIds = [];
            view.openSyncDialog();
            wait(15);

            const toggleBtns = [];
            const addForms = [];
            _findAll(view, "caldavAddToggleBtn", toggleBtns);
            _findAll(view, "caldavAddForm", addForms);
            verify(toggleBtns.length === 1 && toggleBtns[0].visible);
            verify(addForms.length === 1 && !addForms[0].visible);

            // Expand add form
            mouseClick(toggleBtns[0]);
            wait(15);
            verify(addForms[0].visible);

            const nameFields = [];
            const urlFields = [];
            const userFields = [];
            const passFields = [];
            const insecureBtns = [];
            const errTexts = [];
            const saveBtns = [];
            const amberSwatches = [];
            _findAll(view, "caldavNameField", nameFields);
            _findAll(view, "caldavUrlField", urlFields);
            _findAll(view, "caldavUsernameField", userFields);
            _findAll(view, "caldavPasswordField", passFields);
            _findAll(view, "caldavAllowInsecureBtn", insecureBtns);
            _findAll(view, "caldavAddError", errTexts);
            _findAll(view, "caldavSaveAndSyncBtn", saveBtns);
            _findAll(view, "caldavColorSwatch_sparkAmber", amberSwatches);
            verify(nameFields.length === 1 && urlFields.length === 1 && userFields.length === 1 && passFields.length === 1);
            verify(insecureBtns.length === 1 && errTexts.length === 1 && saveBtns.length === 1 && amberSwatches.length === 1);
            compare(passFields[0].echoMode, TextInput.Password);

            // Validation: empty name
            saveBtns[0].clicked();
            compare(mockService.recordedUpsertedSources.length, 0);
            verify(errTexts[0].visible);

            // Validation: empty URL for caldav
            nameFields[0].text = "Work (Radicale)";
            saveBtns[0].clicked();
            compare(mockService.recordedUpsertedSources.length, 0);
            verify(errTexts[0].visible);

            // Validation: insecure non-loopback http:// rejected without allowInsecure
            urlFields[0].text = "http://cal.example.com/dav/";
            saveBtns[0].clicked();
            compare(mockService.recordedUpsertedSources.length, 0);
            verify(errTexts[0].visible);

            // Valid HTTPS CalDAV add dispatches upsertSource and immediately clears password field
            urlFields[0].text = "https://cal.attodao.local/ato/calendar/";
            userFields[0].text = "ato";
            passFields[0].text = "s3cr3t-pw";
            amberSwatches[0].children[2].clicked(null);
            wait(10);
            saveBtns[0].clicked();
            wait(10);

            compare(mockService.recordedUpsertedSources.length, 1);
            const sent = mockService.recordedUpsertedSources[0];
            compare(sent.kind, "caldav");
            compare(sent.name, "Work (Radicale)");
            compare(sent.url, "https://cal.attodao.local/ato/calendar/");
            compare(sent.username, "ato");
            compare(sent.password, "s3cr3t-pw");
            compare(sent.colorToken, "sparkAmber");
            compare(sent.allowInsecure, false);
            compare(sent.visible, true);
            compare(passFields[0].text, "");
            compare(addForms[0].visible, false);

            // Protected sources must hide delete button; user caldav source uses 2-step delete confirm
            const holDel = [];
            const persDel = [];
            const workDel = [];
            _findAll(view, "sourceDeleteBtn_builtin-jp-holidays", holDel);
            _findAll(view, "sourceDeleteBtn_local-personal", persDel);
            _findAll(view, "sourceDeleteBtn_cal-work", workDel);
            verify(holDel.length === 0 || !holDel[0].visible);
            verify(persDel.length === 0 || !persDel[0].visible);
            verify(workDel.length === 1 && workDel[0].visible);

            workDel[0].clicked();
            compare(mockService.recordedDeletedSourceIds.length, 0);
            workDel[0].clicked();
            compare(mockService.recordedDeletedSourceIds.length, 1);
            compare(mockService.recordedDeletedSourceIds[0], "cal-work");

            view.activeDialog = "";
        }
    }
}
