// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/services"
import "../../shell/surfaces"
import "../../shell/surfaces/bar/modules"

Item {
    id: root
    width: 1280
    height: 800

    QtObject {
        id: mockDaemon
        property bool connected: false
        property var calls: []
        signal eventReceived(string topic, var data)

        function call(method, params, cb) {
            const copy = calls.slice();
            copy.push({ method: method, params: params || ({}) });
            calls = copy;
            if (typeof cb === "function") {
                if (method === "clock.getStatus") {
                    cb(true, {
                        capabilities: { wakeFromSuspendSupported: false, deviceProfile: "attopad" },
                        activeTimers: [],
                        focus: { phase: "idle", remainingMs: 0, focusDndActive: false },
                        serverNowUtcMs: 1735000000000
                    }, "");
                } else if (method === "clock.alarm.list") {
                    cb(true, { alarms: [{ id: "alm-1", hour: 7, minute: 30, label: "Wake", snoozeMin: 10 }] }, "");
                } else if (method === "calendar.event.listRange") {
                    cb(true, { occurrences: [] }, "");
                } else if (method === "calendar.event.quickAdd") {
                    cb(true, { committed: true }, "");
                } else {
                    cb(true, {}, "");
                }
            }
            return calls.length;
        }
    }

    QtObject {
        id: mockBar
        property var clockCalendarService: null
        property bool usesCustomClockFormat: false
        property string clockTimeText: "09:41"
        property string clockText: "09:41"
        property string clockDateText: "木 24 12月"
        property string dateClockText: ""
        property bool isCompactPortraitBar: false
        property bool showTabletHomeClock: true
        property int barBaseHeight: 44
        property int implicitHeight: 44
        property int calendarRequestedCount: 0
        function calendarRequested() { calendarRequestedCount += 1; }
    }

    QtObject {
        id: mockClockCalForUi
        property bool connected: true
        property var shortestActiveTimer: null
        property bool focusActive: false
        property string focusPhase: "idle"
        property int focusRemainingSec: 0
        property bool focusDndActive: false
        property var nextAlarm: null
        property var ringingAlarm: null
        property var expiredTimer: null
        property var imminentEvent: null
        property var events: []
        property var lastSyncSummary: null
        property var openedRoutes: []
        property var quickAddedTexts: []
        property var snoozedIds: []
        property var dismissedAlarmIds: []
        property var addedTimerIds: []
        property var dismissedTimerIds: []
        property bool quickAddShouldSucceed: true

        function openApp(route) {
            const next = openedRoutes.slice();
            next.push(String(route));
            openedRoutes = next;
            return ["pale-flint-ctl", route];
        }
        function quickAddEvent(text, cb) {
            const next = quickAddedTexts.slice();
            next.push(String(text));
            quickAddedTexts = next;
            if (typeof cb === "function") {
                cb(quickAddShouldSucceed, quickAddShouldSucceed ? { committed: true } : null, quickAddShouldSucceed ? "" : "offline");
            }
            return quickAddShouldSucceed;
        }
        function snoozeAlarm(id) {
            const next = snoozedIds.slice();
            next.push(String(id));
            snoozedIds = next;
            ringingAlarm = null;
            return true;
        }
        function dismissAlarm(id) {
            const next = dismissedAlarmIds.slice();
            next.push(String(id));
            dismissedAlarmIds = next;
            ringingAlarm = null;
            return true;
        }
        function addTimerMinute(id) {
            const next = addedTimerIds.slice();
            next.push(String(id));
            addedTimerIds = next;
            expiredTimer = null;
            return true;
        }
        function dismissTimer(id) {
            const next = dismissedTimerIds.slice();
            next.push(String(id));
            dismissedTimerIds = next;
            expiredTimer = null;
            return true;
        }
    }

    ClockCalendarService {
        id: clockCalSvc
        daemonClient: mockDaemon
        appLauncher: function(argv) {
            testCase.launchedArgvs.push(argv);
        }
    }

    NotificationStore {
        id: notifStore
    }

    ClockModule {
        id: clockMod
        x: 20
        y: 20
        bar: mockBar
    }

    CalendarPopover {
        id: calPopover
        x: 20
        y: 100
        width: 356
        clockCalendarService: mockClockCalForUi
    }

    Item {
        id: lockHost
        width: 1280
        height: 800
    }

    LockScreen {
        id: lockScreen
        clockCalendarService: mockClockCalForUi
    }

    TestCase {
        id: testCase
        name: "ClockCalendarShellIntegration"
        when: windowShown

        property var launchedArgvs: []
        property var activeLockSurface: null
        property int popoverClosedCount: 0
        property int alarmAlertCount: 0
        property int missedAlertCount: 0
        property int timerAlertCount: 0
        property int reminderAlertCount: 0

        Connections {
            target: calPopover
            function onCloseRequested() {
                testCase.popoverClosedCount += 1;
            }
        }
        Connections {
            target: clockCalSvc
            function onAlarmRingingAlert(_info) { testCase.alarmAlertCount += 1; }
            function onAlarmMissedAlert(_info) { testCase.missedAlertCount += 1; }
            function onTimerExpiredAlert(_info) { testCase.timerAlertCount += 1; }
            function onReminderFiredAlert(_info) { testCase.reminderAlertCount += 1; }
        }

        function _findByObjectName(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = _findByObjectName(kids[i], name);
                if (found) return found;
            }
            return null;
        }

        function _findInData(obj, name) {
            const list = (obj && obj.data) ? obj.data : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === name) return list[i];
            }
            return null;
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                locale: "ja",
                theme: { reducedMotion: true },
                lockScreen: { twoStage: true, hideNotificationContent: true }
            });
            notifStore.clearAll();
            notifStore.setFocusDndLease(false, 0);

            launchedArgvs = [];
            popoverClosedCount = 0;
            alarmAlertCount = 0;
            missedAlertCount = 0;
            timerAlertCount = 0;
            reminderAlertCount = 0;

            mockDaemon.connected = false;
            mockDaemon.calls = [];

            mockBar.clockCalendarService = mockClockCalForUi;
            mockBar.isCompactPortraitBar = false;
            mockBar.calendarRequestedCount = 0;

            mockClockCalForUi.connected = true;
            mockClockCalForUi.shortestActiveTimer = null;
            mockClockCalForUi.focusActive = false;
            mockClockCalForUi.focusPhase = "idle";
            mockClockCalForUi.focusRemainingSec = 0;
            mockClockCalForUi.focusDndActive = false;
            mockClockCalForUi.nextAlarm = null;
            mockClockCalForUi.ringingAlarm = null;
            mockClockCalForUi.expiredTimer = null;
            mockClockCalForUi.imminentEvent = null;
            mockClockCalForUi.events = [];
            mockClockCalForUi.lastSyncSummary = null;
            mockClockCalForUi.openedRoutes = [];
            mockClockCalForUi.quickAddedTexts = [];
            mockClockCalForUi.snoozedIds = [];
            mockClockCalForUi.dismissedAlarmIds = [];
            mockClockCalForUi.addedTimerIds = [];
            mockClockCalForUi.dismissedTimerIds = [];
        }

        function cleanup() {
            if (activeLockSurface) {
                activeLockSurface.destroy();
                activeLockSurface = null;
            }
            lockScreen.unlock();
            Profile.hardwareInputAttached = false;
            Config.resetToDefaults();
        }

        function test_serviceEventsAndRpcs() {
            compare(clockCalSvc.connected, false);
            clockCalSvc.openApp("calendar/month?date=2026-12-25&new=1");
            compare(launchedArgvs.length, 1);
            compare(launchedArgvs[0].join(" "), "pale-flint-ctl calendar open month --date 2026-12-25 --new");

            mockDaemon.connected = true;
            wait(10);
            compare(clockCalSvc.connected, true);
            verify(mockDaemon.calls.length >= 3);

            mockDaemon.eventReceived("clock.statusChanged", {
                activeTimers: [{ id: "t-1", label: "Tea", remainingMs: 185000, durationMs: 300000, state: "running" }],
                focus: { phase: "work", remainingMs: 1200000, focusDndActive: true },
                nextAlarm: { id: "alm-1", label: "Wake", hour: 7, minute: 30, nextOccurrenceUtc: 1735001200, snoozed: false },
                serverNowUtcMs: 1735000000000
            });
            verify(clockCalSvc.shortestActiveTimer !== null);
            compare(clockCalSvc.shortestActiveTimer.remainingSec, 185);
            compare(clockCalSvc.focusActive, true);
            compare(clockCalSvc.focusDndActive, true);
            compare(clockCalSvc.nextAlarm.time, "07:30");
            compare(clockCalSvc.nextAlarm.within30m, true);

            mockDaemon.eventReceived("clock.tick", {
                serverNowUtcMs: 1735000001000,
                shortestTimerRemainingMs: 180000,
                focusPhase: "work",
                focusRemainingMs: 1199000,
                focusDndActive: true
            });
            compare(clockCalSvc.shortestActiveTimer.remainingSec, 180);
            compare(clockCalSvc.focusRemainingSec, 1199);

            mockDaemon.eventReceived("clock.alarmRinging", { id: "alm-1", hour: 7, minute: 30, label: "Wake" });
            compare(alarmAlertCount, 1);
            verify(clockCalSvc.ringingAlarm !== null);
            compare(clockCalSvc.ringingAlarm.snoozeMin, 10);

            clockCalSvc.snoozeAlarm("alm-1");
            compare(clockCalSvc.ringingAlarm, null);
            compare(mockDaemon.calls[mockDaemon.calls.length - 1].method, "clock.alarm.respond");

            mockDaemon.eventReceived("clock.alarmMissed", { id: "alm-1", label: "Wake", scheduledUtc: 1734990000 });
            compare(missedAlertCount, 1);

            mockDaemon.eventReceived("clock.timerExpired", { id: "t-1", label: "Tea", durationMs: 300000 });
            compare(timerAlertCount, 1);
            verify(clockCalSvc.expiredTimer !== null);
            clockCalSvc.addTimerMinute("t-1");
            compare(clockCalSvc.expiredTimer, null);

            mockDaemon.eventReceived("calendar.reminderFired", { sourceId: "local", uid: "u1", summary: "Standup", startUtc: 1735000600 });
            compare(reminderAlertCount, 1);

            // M15: minute-boundary clock.tick recomputes nextAlarm.within30m
            const baseMs = Date.UTC(2026, 11, 24, 6, 20, 0);
            clockCalSvc.applyStatusSnapshot({
                serverNowUtcMs: baseMs,
                nextAlarm: {
                    id: "alm-prox",
                    label: "Train",
                    hour: 7,
                    minute: 0,
                    nextOccurrenceUtc: Math.floor(Date.UTC(2026, 11, 24, 7, 0, 0) / 1000)
                }
            });
            compare(clockCalSvc.nextAlarm.within30m, false);
            mockDaemon.eventReceived("clock.tick", { serverNowUtcMs: Date.UTC(2026, 11, 24, 6, 35, 0) });
            compare(clockCalSvc.nextAlarm.within30m, true);
        }

        function test_statusBarLiveChipsVisibilityAndRouting() {
            const alarmChip = _findByObjectName(clockMod, "barAlarmGlyphChip");
            const timerChip = _findByObjectName(clockMod, "barLiveTimerChip");
            const focusChip = _findByObjectName(clockMod, "barLiveFocusChip");
            const eventChip = _findByObjectName(clockMod, "barLiveEventChip");
            verify(alarmChip && timerChip && focusChip && eventChip);

            compare(alarmChip.visible, false);
            compare(timerChip.visible, false);
            compare(focusChip.visible, false);
            compare(eventChip.visible, false);

            mockClockCalForUi.nextAlarm = { id: "a1", time: "07:00", within30m: true, snoozed: false };
            mockClockCalForUi.shortestActiveTimer = { id: "t1", label: "Pasta", remainingSec: 95, state: "running" };
            mockClockCalForUi.focusActive = true;
            mockClockCalForUi.focusPhase = "work";
            mockClockCalForUi.focusRemainingSec = 1500;
            mockClockCalForUi.imminentEvent = { uid: "e1", title: "Sync", startTime: "10:00", minutesUntil: 10, colorToken: "steelBlue", color: "#8FB1D4" };
            wait(30);
            waitForItemPolished(clockMod);
            waitForItemPolished(timerChip);
            waitForItemPolished(alarmChip);
            waitForItemPolished(eventChip);

            compare(alarmChip.visible, true);
            compare(timerChip.visible, true);
            compare(focusChip.visible, true);
            compare(eventChip.visible, true);
            verify(timerChip.width >= 20 && timerChip.height >= 20);
            verify(alarmChip.x > 0 && timerChip.x > alarmChip.x && eventChip.x > focusChip.x);

            mouseClick(timerChip, timerChip.width / 2, timerChip.height / 2);
            tryCompare(mockClockCalForUi, "openedRoutes", ["clock/timers"], 500);

            mouseClick(alarmChip, alarmChip.width / 2, alarmChip.height / 2);
            tryCompare(mockClockCalForUi, "openedRoutes", ["clock/timers", "clock/alarms"], 500);

            mouseClick(eventChip, eventChip.width / 2, eventChip.height / 2);
            tryCompare(mockBar, "calendarRequestedCount", 1, 500);
        }

        function test_calendarPopoverUnifiedFallbackQuickAddAndOpenInApp() {
            calPopover.selectedDate = { year: 2026, month: 12, day: 24 };
            calPopover.displayYear = 2026;
            calPopover.displayMonth = 12;

            // Legacy fallback when disconnected.
            mockClockCalForUi.connected = false;
            calPopover.events = [{ date: "2026-12-24", startTime: "11:00", title: "LegacyEvent", color: "#E0A35C" }];
            wait(10);
            compare(calPopover.usingUnifiedService, false);
            compare(calPopover.selectedEvents.length, 1);
            compare(calPopover.selectedEvents[0].title, "LegacyEvent");

            // Unified service takes priority when connected.
            mockClockCalForUi.connected = true;
            mockClockCalForUi.events = [{ date: "2026-12-24", startTime: "15:00", title: "UnifiedEvent", color: "#8FB1D4" }];
            wait(10);
            compare(calPopover.usingUnifiedService, true);
            compare(calPopover.selectedEvents.length, 1);
            compare(calPopover.selectedEvents[0].title, "UnifiedEvent");

            const timerStrip = _findByObjectName(calPopover, "calPopoverTimerStrip");
            verify(timerStrip !== null);
            compare(timerStrip.visible, false);
            mockClockCalForUi.shortestActiveTimer = { id: "t1", label: "Brew", remainingSec: 45, state: "running" };
            wait(10);
            compare(timerStrip.visible, true);

            const quickInput = _findByObjectName(calPopover, "calPopoverQuickAddInput");
            const quickBtn = _findByObjectName(calPopover, "calPopoverQuickAddBtn");
            const openBtn = _findByObjectName(calPopover, "calPopoverOpenAppBtn");
            verify(quickInput && quickBtn && openBtn);
            waitForItemPolished(calPopover);

            // Failure preserves typed text; success clears it.
            mockClockCalForUi.quickAddShouldSucceed = false;
            quickInput.text = "明日 14:00 歯医者";
            mouseClick(quickBtn);
            compare(mockClockCalForUi.quickAddedTexts.length, 1);
            compare(mockClockCalForUi.quickAddedTexts[0], "明日 14:00 歯医者");
            compare(quickInput.text, "明日 14:00 歯医者");

            mockClockCalForUi.quickAddShouldSucceed = true;
            mouseClick(quickBtn);
            compare(mockClockCalForUi.quickAddedTexts.length, 2);
            compare(quickInput.text, "");

            mouseClick(openBtn);
            compare(mockClockCalForUi.openedRoutes.length, 1);
            compare(mockClockCalForUi.openedRoutes[0], "calendar/month?date=2026-12-24");
            compare(popoverClosedCount, 1);
        }

        function test_lockScreenPreAuthRingingAndIdleHud() {
            Profile.hardwareInputAttached = false;
            lockScreen.lock();
            compare(lockScreen.twoStageEnabled, true);
            compare(lockScreen.stage, "cover");

            const sl = _findInData(lockScreen, "sessionLock");
            verify(sl !== null && sl.surface !== null);
            activeLockSurface = sl.surface.createObject(lockHost, { width: 1280, height: 800 });
            verify(activeLockSurface !== null);

            mockClockCalForUi.nextAlarm = { id: "a1", time: "06:30", label: "Morning", within30m: true, snoozed: false };
            mockClockCalForUi.shortestActiveTimer = { id: "t1", label: "Steep", remainingSec: 120, state: "running" };
            mockClockCalForUi.imminentEvent = { uid: "e1", title: "PrivateMeeting", startTime: "10:00", color: "#8FB1D4" };
            wait(20);
            waitForItemPolished(activeLockSurface);

            const hud = _findByObjectName(activeLockSurface, "lockCoverClockHud");
            verify(hud !== null);
            compare(hud.visible, true);

            // Alarm ringing overlay with >= 56px touch buttons.
            mockClockCalForUi.ringingAlarm = { id: "alm-99", time: "06:30", label: "Alarm", snoozeMin: 9 };
            waitForItemPolished(activeLockSurface);

            const banner = _findByObjectName(activeLockSurface, "lockPreAuthRingingBanner");
            const snoozeBtn = _findByObjectName(activeLockSurface, "lockRingingSnoozeBtn");
            const dismissBtn = _findByObjectName(activeLockSurface, "lockRingingDismissBtn");
            verify(banner && snoozeBtn && dismissBtn);
            compare(banner.visible, true);
            verify(snoozeBtn.height >= 56);
            verify(dismissBtn.height >= 56);

            mouseClick(snoozeBtn);
            compare(mockClockCalForUi.snoozedIds.length, 1);
            compare(mockClockCalForUi.snoozedIds[0], "alm-99");
            compare(banner.visible, false);

            // Timer expired overlay with >= 56px touch buttons.
            mockClockCalForUi.expiredTimer = { id: "tmr-7", label: "Coffee" };
            waitForItemPolished(activeLockSurface);
            const add60Btn = _findByObjectName(activeLockSurface, "lockRingingAdd60sBtn");
            verify(add60Btn !== null);
            compare(banner.visible, true);
            verify(add60Btn.height >= 56);
            verify(dismissBtn.height >= 56);

            mouseClick(add60Btn);
            compare(mockClockCalForUi.addedTimerIds.length, 1);
            compare(mockClockCalForUi.addedTimerIds[0], "tmr-7");
            compare(banner.visible, false);

            mockClockCalForUi.expiredTimer = { id: "tmr-8", label: "Tea" };
            waitForItemPolished(activeLockSurface);
            mouseClick(dismissBtn);
            compare(mockClockCalForUi.dismissedTimerIds.length, 1);
            compare(mockClockCalForUi.dismissedTimerIds[0], "tmr-8");

            // M16: hideNotificationContent masks alarm and timer labels on LockScreen
            Config.loadConfigObject({
                profile: "tablet",
                locale: "ja",
                theme: { reducedMotion: true },
                lockScreen: { twoStage: true, hideNotificationContent: true }
            });
            mockClockCalForUi.nextAlarm = { id: "a1", time: "06:30", label: "SecretAlarm", within30m: true, snoozed: false };
            mockClockCalForUi.ringingAlarm = { id: "alm-mask", time: "06:30", label: "SecretAlarm", snoozeMin: 9 };
            wait(20);
            waitForItemPolished(activeLockSurface);
            function _hasText(node, needle) {
                if (!node) return false;
                if (typeof node.text === "string" && node.text.indexOf(needle) >= 0) return true;
                if (!node.children) return false;
                for (let i = 0; i < node.children.length; i++) {
                    if (_hasText(node.children[i], needle)) return true;
                }
                return false;
            }
            verify(!_hasText(activeLockSurface, "SecretAlarm"), "Alarm label must be masked when hideNotificationContent is true");
            mockClockCalForUi.ringingAlarm = null;
            mockClockCalForUi.expiredTimer = { id: "tmr-mask", label: "SecretTimer" };
            wait(20);
            waitForItemPolished(activeLockSurface);
            verify(!_hasText(activeLockSurface, "SecretTimer"), "Timer label must be masked when hideNotificationContent is true");
            mockClockCalForUi.expiredTimer = null;
            Config.resetToDefaults();
        }

        function test_persistentCriticalAlarmToastNeverAutoExpires() {
            notifStore.clearAll();
            const rec = notifStore.pushNotification({
                id: 777,
                appName: "Alarms",
                summary: "Alarm Ringing · 07:00",
                body: "Wake up",
                urgency: "critical",
                expireTimeoutMs: 0
            }, 10000);
            compare(rec.persistent, true);
            compare(notifStore.toasts.length, 1);
            compare(notifStore.expireToasts(10000 + 600000), false);
            compare(notifStore.toasts.length, 1);
            notifStore.dismissToast(777);
            compare(notifStore.toasts.length, 0);
        }

        function test_focusAutoDndLeaseNeverClobbersManualDnd() {
            // Case 1: Manual DND OFF -> lease ON -> lease OFF => returns to OFF.
            compare(notifStore.manualDnd, false);
            compare(notifStore.dnd, false);

            notifStore.setFocusDndLease(true, 1500);
            compare(notifStore.manualDnd, false);
            compare(notifStore.focusDndLease, true);
            compare(notifStore.focusDndRemainingSec, 1500);
            compare(notifStore.dnd, true);

            // Normal notification suppressed while critical alarm bypasses lease.
            notifStore.pushNotification({ id: 101, appName: "Chat", summary: "Hi", urgency: "normal" }, 1000);
            compare(notifStore.toasts.length, 0);
            notifStore.pushNotification({ id: 102, appName: "Alarm", summary: "Ring", urgency: "critical" }, 1001);
            compare(notifStore.toasts.length, 1);
            compare(notifStore.toasts[0].id, 102);

            notifStore.setFocusDndLease(false, 0);
            compare(notifStore.focusDndLease, false);
            compare(notifStore.manualDnd, false);
            compare(notifStore.dnd, false);

            // Case 2: Manual DND ON -> lease ON -> lease OFF => manual DND remains ON!
            notifStore.setDnd(true);
            compare(notifStore.manualDnd, true);
            compare(notifStore.dnd, true);

            notifStore.setFocusDndLease(true, 900);
            compare(notifStore.manualDnd, true);
            compare(notifStore.focusDndLease, true);
            compare(notifStore.dnd, true);

            notifStore.setFocusDndLease(false, 0);
            compare(notifStore.focusDndLease, false);
            compare(notifStore.manualDnd, true);
            compare(notifStore.dnd, true);

            // Case 3: Manual turn-off during active lease cleanly releases lease.
            notifStore.setDnd(false);
            notifStore.setFocusDndLease(true, 600);
            compare(notifStore.dnd, true);
            notifStore.setDnd(false);
            compare(notifStore.dnd, false);
            compare(notifStore.focusDndLease, false);
        }
    }
}
