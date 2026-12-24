pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import PaleFlint.Native 1.0
import core 1.0

// Out-of-process NDJSON bridge to pale-flintd clock.* & calendar.* RPCs.
// Provides deterministic offline preview state when pale-flintd is unavailable (e.g. offscreen tests).
QtObject {
    id: root

    property var daemonBridge: null
    property bool connected: !!(daemonBridge && daemonBridge.connected)
    property bool offlinePreview: true

    property var capabilities: ({
        wakeFromSuspendSupported: false,
        deviceProfile: "attopad",
        onExternalPower: true,
        chargingWakeLockEnabled: true,
        sleepInhibitorActive: true
    })
    property var alarms: []
    property var nextAlarm: null
    property string ringingAlarmId: ""
    property var timers: []
    property var focus: ({
        phase: "idle",
        taskLabel: "",
        workMin: 25,
        shortBreakMin: 5,
        longBreakMin: 15,
        cycleIndex: 1,
        cycleTarget: 4,
        remainingMs: 0,
        totalMs: 1500000,
        paused: false,
        autoDnd: true,
        focusDndActive: false,
        autoLog: true,
        todayFocusMinutes: 0,
        todayFocusBlocks: 0
    })
    property var stopwatch: ({
        running: false,
        elapsedMs: 0,
        activeLapMs: 0,
        laps: []
    })
    property var cities: []
    property bool standByActive: false
    property bool nightDim: true

    property var sources: []
    property var events: []
    property var conflicts: []
    property string syncSummary: Strings.t("clockCal.sync.ok", Config.locale)
    property string lastError: ""

    property var _pendingCallbacks: ({})
    property var _pendingKinds: ({})
    property real _rangeStartUtc: Math.floor(Date.UTC(2026, 11, 1, 0, 0, 0) / 1000) - 86400 * 7
    property real _rangeEndUtc: Math.floor(Date.UTC(2027, 0, 31, 0, 0, 0) / 1000)

    Component.onCompleted: {
        _seedOfflineDefaults();
    }

    function _seedOfflineDefaults() {
        sources = [
            { id: "local-personal", kind: "local", name: "個人", colorToken: "sparkAmber", visible: true, readOnly: false },
            { id: "local-focus", kind: "local", name: "Focus", colorToken: "safeChalk", visible: true, readOnly: false },
            { id: "builtin-jp-holidays", kind: "builtin_holidays", name: "日本の祝日", colorToken: "dangerOxide", visible: true, readOnly: true }
        ];
        cities = [
            { id: "city_tokyo", tzid: "Asia/Tokyo", labelJa: "東京", labelEn: "Tokyo", sortOrder: 0 },
            { id: "city_utc", tzid: "Etc/UTC", labelJa: "協定世界時", labelEn: "UTC", sortOrder: 1 },
            { id: "city_london", tzid: "Europe/London", labelJa: "ロンドン", labelEn: "London", sortOrder: 2 },
            { id: "city_newyork", tzid: "America/New_York", labelJa: "ニューヨーク", labelEn: "New York", sortOrder: 3 },
            { id: "city_losangeles", tzid: "America/Los_Angeles", labelJa: "サンフランシスコ", labelEn: "San Francisco", sortOrder: 4 }
        ];
        events = [
            { sourceId: "builtin-jp-holidays", uid: "jp-2027-01-01", summary: "元日", colorToken: "dangerOxide", date: "2027-01-01", endDate: "2027-01-01", allDay: true, isHoliday: true, holidayName: "元日" }
        ];
        alarms = [
            { id: "alm_1", enabled: true, hour: 7, minute: 0, daysBitmask: 0x3e, label: "平日起床", snoozeMin: 9, fadeSec: 30, skipJpHolidays: true, skippedHolidayDate: "2027-01-01", skippedHolidayName: "元日" }
        ];
        nextAlarm = alarms[0];
    }

    function _call(method, params, kind, cb) {
        if (!daemonBridge || !daemonBridge.connected) {
            if (cb) cb(null, false, "offline");
            return -1;
        }
        const id = daemonBridge.request(method, params || ({}));
        if (id > 0) {
            if (kind) _pendingKinds[id] = kind;
            if (cb) _pendingCallbacks[id] = cb;
        }
        return id;
    }

    function _applyStatusSnapshot(data) {
        if (!data || typeof data !== "object") return;
        offlinePreview = false;
        if (data.capabilities) capabilities = data.capabilities;
        if (data.nextAlarm !== undefined) nextAlarm = data.nextAlarm;
        ringingAlarmId = String(data.ringingAlarmId || "");
        if (data.activeTimers) timers = data.activeTimers;
        if (data.focus) focus = data.focus;
        if (data.stopwatch) stopwatch = data.stopwatch;
        if (data.standByActive !== undefined) standByActive = !!data.standByActive;
        if (data.nightDim !== undefined) nightDim = !!data.nightDim;
    }

    function _rebuildConflicts() {
        let out = [];
        for (let i = 0; i < events.length; i++) {
            if (events[i] && events[i].dirtyState === "conflict") {
                out.push(events[i]);
            }
        }
        conflicts = out;
    }

    function handleResponse(id, ok, data, err) {
        const kind = _pendingKinds[id] || "";
        const cb = _pendingCallbacks[id];
        delete _pendingKinds[id];
        delete _pendingCallbacks[id];

        if (!ok) {
            lastError = String(err || "RPC error");
            if (cb) cb(data, false, lastError);
            return;
        }
        lastError = "";

        if (kind === "status") {
            _applyStatusSnapshot(data);
        } else if (kind === "sources" && data && data.sources) {
            sources = data.sources;
        } else if (kind === "events" && data && data.occurrences) {
            events = data.occurrences;
            _rebuildConflicts();
        } else if (kind === "alarms" && data && data.alarms) {
            alarms = data.alarms;
        } else if (kind === "cities" && data && data.cities) {
            cities = data.cities;
        } else if (kind === "focus" && data && data.focus) {
            focus = data.focus;
        } else if (kind === "stopwatch" && data && data.stopwatch) {
            stopwatch = data.stopwatch;
        } else if (kind === "sync") {
            syncSummary = Strings.t("clockCal.sync.ok", Config.locale);
            fetchRange(_rangeStartUtc, _rangeEndUtc);
        } else if (kind === "refreshAfterMutation") {
            refreshAll();
        }

        if (cb) cb(data, true, "");
    }

    function handleEvent(evName, data) {
        if (evName === "clock.statusChanged") {
            _applyStatusSnapshot(data);
        } else if (evName === "clock.tick" && data) {
            if (data.stopwatchElapsedMs !== undefined) {
                stopwatch = Object.assign({}, stopwatch, {
                    elapsedMs: data.stopwatchElapsedMs,
                    running: !!data.stopwatchRunning
                });
            }
            if (data.focusRemainingMs !== undefined && data.focusRemainingMs >= 0) {
                focus = Object.assign({}, focus, {
                    remainingMs: data.focusRemainingMs,
                    phase: data.focusPhase || focus.phase,
                    focusDndActive: !!data.focusDndActive
                });
            }
            if (data.shortestTimerRemainingMs !== undefined && data.shortestTimerRemainingMs >= 0) {
                _call("clock.getStatus", ({}), "status", null);
            }
        } else if (evName === "clock.focusPhaseChanged" && data) {
            focus = data;
        } else if (evName === "clock.alarmRinging" && data) {
            ringingAlarmId = String(data.id || "");
            _call("clock.alarm.list", ({}), "alarms", null);
        } else if (evName === "clock.timerExpired") {
            _call("clock.getStatus", ({}), "status", null);
        } else if (evName === "calendar.eventsChanged") {
            fetchRange(_rangeStartUtc, _rangeEndUtc);
        } else if (evName === "calendar.syncStateChanged" && data) {
            const st = String(data.state || "ok");
            if (st === "syncing") syncSummary = Strings.t("clockCal.sync.syncing", Config.locale);
            else if (st === "error") syncSummary = Strings.t("clockCal.sync.error", Config.locale);
            else if (st === "conflict") syncSummary = Strings.t("clockCal.sync.conflict", Config.locale, { count: data.conflictCount || 1 });
            else syncSummary = Strings.t("clockCal.sync.ok", Config.locale);
        }
    }

    property Connections _bridgeConn: Connections {
        target: root.daemonBridge
        function onConnectedChanged() {
            root.connected = !!(root.daemonBridge && root.daemonBridge.connected);
            if (root.connected) {
                root.refreshAll();
            }
        }
        function onResponseReceived(id, ok, data, err) {
            root.handleResponse(id, ok, data, err);
        }
        function onEventReceived(evName, data) {
            root.handleEvent(evName, data);
        }
    }

    function refreshAll() {
        _call("clock.getStatus", ({}), "status", null);
        _call("clock.alarm.list", ({}), "alarms", null);
        _call("clock.world.list", ({}), "cities", null);
        _call("calendar.source.list", ({}), "sources", null);
        fetchRange(_rangeStartUtc, _rangeEndUtc);
    }

    function fetchRange(startUtc, endUtc) {
        _rangeStartUtc = startUtc;
        _rangeEndUtc = endUtc;
        _call("calendar.event.listRange", { startUtc: Math.floor(startUtc), endUtc: Math.floor(endUtc), includeHidden: false }, "events", null);
    }

    function quickAddPreview(input, cb) {
        _call("calendar.event.quickAdd", { input: String(input || ""), commit: false }, "", cb);
    }

    function quickAddCommit(input) {
        _call("calendar.event.quickAdd", { input: String(input || ""), commit: true }, "refreshAfterMutation", null);
    }

    function upsertEvent(ev, scope) {
        _call("calendar.event.upsert", { event: ev, scope: scope || "all" }, "refreshAfterMutation", null);
    }

    function deleteEvent(sourceId, uid, recurrenceId, scope) {
        _call("calendar.event.delete", { sourceId: sourceId, uid: uid, recurrenceId: recurrenceId || "", scope: scope || "all" }, "refreshAfterMutation", null);
    }

    function resolveConflict(sourceId, uid, recurrenceId, resolution) {
        _call("calendar.event.resolveConflict", { sourceId: sourceId, uid: uid, recurrenceId: recurrenceId || "", resolution: resolution }, "refreshAfterMutation", null);
    }

    function syncNow(sourceId) {
        syncSummary = Strings.t("clockCal.sync.syncing", Config.locale);
        _call("calendar.source.syncNow", { sourceId: sourceId || "all" }, "sync", null);
    }

    function toggleSource(id, visible) {
        _call("calendar.source.setVisible", { id: String(id), visible: !!visible }, "refreshAfterMutation", null);
    }

    function importIcs(path, targetSourceId) {
        _call("calendar.ics.import", { path: String(path), targetSourceId: targetSourceId || "local-personal" }, "refreshAfterMutation", null);
    }

    function exportIcs(path, sourceId) {
        _call("calendar.ics.export", { path: String(path), sourceId: sourceId || "" }, "", null);
    }

    function upsertAlarm(alarm) {
        _call("clock.alarm.upsert", alarm, "refreshAfterMutation", null);
    }

    function toggleAlarm(id, enabled) {
        let next = null;
        for (let i = 0; i < alarms.length; i++) {
            if (alarms[i] && alarms[i].id === id) {
                next = Object.assign({}, alarms[i], { enabled: !!enabled });
                break;
            }
        }
        if (next) upsertAlarm(next);
    }

    function skipNextAlarm(id, skip) {
        _call("clock.alarm.skipNext", { id: String(id), skip: !!skip }, "refreshAfterMutation", null);
    }

    function respondAlarm(id, action) {
        _call("clock.alarm.respond", { id: String(id), action: String(action) }, "refreshAfterMutation", null);
    }

    function setChargingWakeLock(enabled) {
        _call("clock.setChargingWakeLock", { enabled: !!enabled }, "status", null);
    }

    function createTimer(label, durationMs, autoStart) {
        _call("clock.timer.create", { label: String(label || "Timer"), durationMs: Number(durationMs) || 60000, autoStart: autoStart !== false }, "refreshAfterMutation", null);
    }

    function controlTimer(id, action) {
        _call("clock.timer.control", { id: String(id), action: String(action) }, "status", null);
    }

    function deleteTimer(id) {
        _call("clock.timer.delete", { id: String(id) }, "status", null);
    }

    function configureFocus(patch) {
        _call("clock.focus.configure", patch || ({}), "focus", null);
    }

    function controlFocus(action, taskLabel) {
        _call("clock.focus.control", { action: String(action), taskLabel: String(taskLabel || "") }, "focus", null);
    }

    function controlStopwatch(action) {
        _call("clock.stopwatch.control", { action: String(action) }, "stopwatch", null);
    }

    function upsertCity(city) {
        _call("clock.world.upsert", city, "cities", null);
    }

    function deleteCity(id) {
        _call("clock.world.delete", { id: String(id) }, "cities", null);
    }

    function setStandBy(active, nightDimVal) {
        standByActive = !!active;
        if (nightDimVal !== undefined) nightDim = !!nightDimVal;
        _call("clock.standby.setActive", { active: !!active, nightDim: !!nightDim }, "status", null);
    }

    function copyToClipboard(text) {
        _call("clipboard.copy", { text: String(text || "") }, "", null);
    }
}
