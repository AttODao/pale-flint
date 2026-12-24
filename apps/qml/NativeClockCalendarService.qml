pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import PaleFlint.Native 1.0
import core 1.0

// Out-of-process NDJSON bridge to pale-flintd clock.* & calendar.* RPCs.
// Offline preview fixtures are seeded ONLY when allowOfflinePreview is true
// or PALE_FLINT_CLOCK_OFFLINE_PREVIEW=1 is set explicitly.
QtObject {
    id: root

    property var daemonBridge: null
    property bool connected: !!(daemonBridge && daemonBridge.connected)
    property bool allowOfflinePreview: false
    property bool offlinePreview: false

    property string localTz: ""
    property bool hasLocalOffsetMin: false
    property int localOffsetMin: 0

    property var capabilities: ({
        wakeFromSuspendSupported: false,
        deviceProfile: "",
        onExternalPower: false,
        chargingWakeLockEnabled: false,
        sleepInhibitorActive: false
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
    property string syncSummary: Strings.t("clockCal.sync.idle", Config.locale)
    property string lastError: ""

    property var _pendingCallbacks: ({})
    property var _pendingKinds: ({})
    property real _lastTickUtcMs: 0
    property real _rangeStartUtc: {
        const now = new Date();
        return Math.floor(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1, 0, 0, 0) / 1000) - 86400 * 7;
    }
    property real _rangeEndUtc: {
        const now = new Date();
        return Math.floor(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 0, 23, 59, 59) / 1000) + 86400 * 7;
    }

    function _shouldSeedPreview() {
        if (allowOfflinePreview) return true;
        if (typeof AppHost !== "undefined" && AppHost && typeof AppHost.env === "function") {
            return AppHost.env("PALE_FLINT_CLOCK_OFFLINE_PREVIEW") === "1";
        }
        return false;
    }

    Component.onCompleted: {
        if (!connected && _shouldSeedPreview()) {
            _seedOfflineDefaults();
        }
    }

    onAllowOfflinePreviewChanged: {
        if (allowOfflinePreview && !connected && !offlinePreview && sources.length === 0 && alarms.length === 0 && events.length === 0) {
            _seedOfflineDefaults();
        }
    }

    function _seedOfflineDefaults() {
        offlinePreview = true;
        capabilities = {
            wakeFromSuspendSupported: false,
            deviceProfile: "attopad",
            onExternalPower: true,
            chargingWakeLockEnabled: true,
            sleepInhibitorActive: true
        };
        syncSummary = Strings.t("clockCal.sync.ok", Config.locale);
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
        nextAlarm = (data.nextAlarm !== undefined && data.nextAlarm !== null) ? data.nextAlarm : null;
        if (typeof data.localTz === "string" && data.localTz.length > 0) localTz = data.localTz;
        if (typeof data.localOffsetMin === "number" && isFinite(data.localOffsetMin)) {
            localOffsetMin = Math.round(data.localOffsetMin);
            hasLocalOffsetMin = true;
        }
        if (data.worldCities) cities = data.worldCities;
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
            if (data && data.started === false) {
                syncSummary = Strings.t("clockCal.sync.ok", Config.locale);
                fetchRange(_rangeStartUtc, _rangeEndUtc);
            } else {
                syncSummary = Strings.t("clockCal.sync.syncing", Config.locale);
            }
        } else if (kind === "refreshAfterMutation") {
            refreshAll();
        }

        if (cb) cb(data, true, "");
    }

    function handleEvent(evName, data) {
        if (evName === "clock.statusChanged") {
            _applyStatusSnapshot(data);
        } else if (evName === "clock.tick" && data) {
            const tickNow = (typeof data.serverNowUtcMs === "number" && data.serverNowUtcMs > 0)
                ? Number(data.serverNowUtcMs)
                : Date.now();
            const deltaMs = (_lastTickUtcMs > 0 && tickNow > _lastTickUtcMs)
                ? Math.min(5000, tickNow - _lastTickUtcMs)
                : 1000;
            _lastTickUtcMs = tickNow;
            if (data.stopwatchElapsedMs !== undefined) {
                stopwatch = Object.assign({}, stopwatch, {
                    elapsedMs: data.stopwatchElapsedMs,
                    running: !!data.stopwatchRunning,
                    startedWallMs: data.stopwatchStartedWallMs !== undefined ? data.stopwatchStartedWallMs : stopwatch.startedWallMs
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
                const shortestMs = Math.max(0, Number(data.shortestTimerRemainingMs));
                const list = timers || [];
                let shortestIdx = -1;
                let shortestCur = 0;
                const nextList = [];
                for (let i = 0; i < list.length; i++) {
                    const item = list[i] ? Object.assign({}, list[i]) : list[i];
                    if (item && item.state === "running") {
                        const rem = Math.max(0, Number(item.remainingMs || 0) - deltaMs);
                        item.remainingMs = rem;
                        if (shortestIdx < 0 || rem < shortestCur) {
                            shortestIdx = i;
                            shortestCur = rem;
                        }
                    }
                    nextList.push(item);
                }
                if (shortestIdx >= 0) {
                    nextList[shortestIdx].remainingMs = shortestMs;
                    timers = nextList;
                } else {
                    _call("clock.getStatus", ({}), "status", null);
                }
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
            else if (st === "conflict") {
                syncSummary = Strings.t("clockCal.sync.conflict", Config.locale, { count: data.conflictCount || 1 });
                fetchRange(_rangeStartUtc, _rangeEndUtc);
            } else {
                syncSummary = Strings.t("clockCal.sync.ok", Config.locale);
                fetchRange(_rangeStartUtc, _rangeEndUtc);
            }
        }
    }

    property Connections _bridgeConn: Connections {
        target: root.daemonBridge
        function onConnectedChanged() {
            root.connected = !!(root.daemonBridge && root.daemonBridge.connected);
            if (root.connected) {
                root.syncSummary = Strings.t("clockCal.sync.ok", Config.locale);
                root.refreshAll();
            } else {
                root.syncSummary = Strings.t("clockCal.sync.idle", Config.locale);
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

    function quickAddCommit(input, cb) {
        _call("calendar.event.quickAdd", { input: String(input || ""), commit: true }, "refreshAfterMutation", cb || null);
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

    function upsertSource(sourceObj, cb) {
        _call("calendar.source.upsert", sourceObj || ({}), "refreshAfterMutation", cb || null);
    }

    function deleteSource(id, cb) {
        _call("calendar.source.delete", { id: String(id || "") }, "refreshAfterMutation", cb || null);
    }

    function importIcs(path, targetSourceId, cb) {
        _call("calendar.ics.import", { path: String(path), targetSourceId: targetSourceId || "local-personal" }, "refreshAfterMutation", cb || null);
    }

    function exportIcs(path, sourceId) {
        _call("calendar.ics.export", { path: String(path), sourceId: sourceId || "" }, "", null);
    }

    function upsertAlarm(alarm, cb) {
        _call("clock.alarm.upsert", alarm, "refreshAfterMutation", cb || null);
    }

    function deleteAlarm(id, cb) {
        _call("clock.alarm.delete", { id: String(id || "") }, "refreshAfterMutation", cb || null);
    }

    function fetchWorldOffsets(utcMs, cb) {
        const params = (typeof utcMs === "number" && utcMs > 0) ? { utcMs: Math.floor(utcMs) } : ({});
        _call("clock.world.offsets", params, "", cb || null);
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
