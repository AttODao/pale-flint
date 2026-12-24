// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core/ListUtil.js" as ListUtil
import "../core/ClockCalendarModel.js" as ClockCal

// Shared Quickshell service bridging pale-flintd clock.* and calendar.* RPCs/events
// to StatusBar, CalendarPopover, HomeScreen, LockScreen, NotificationToasts, and ControlCenter.
// Stays completely inert (no crash, no console spam) when daemonClient is absent or disconnected.
Scope {
    id: root

    property var daemonClient: null
    property var appLauncher: null
    property bool autoRefresh: true

    readonly property bool connected: !!(daemonClient && daemonClient.connected)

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
    property var alarms: []
    property var lastSyncSummary: null
    property var lastMissedAlarm: null
    property double serverNowUtcMs: 0
    property double _lastImminentCheckMin: -1

    signal alarmRingingAlert(var info)
    signal alarmMissedAlert(var info)
    signal timerExpiredAlert(var info)
    signal reminderFiredAlert(var info)
    signal appOpenRequested(string route)

    function _formatHHMM(hour, minute) {
        return ClockCal.pad2(hour) + ":" + ClockCal.pad2(minute);
    }

    function _nowMs() {
        return root.serverNowUtcMs > 0 ? root.serverNowUtcMs : Date.now();
    }

    function _resetLiveState() {
        shortestActiveTimer = null;
        focusActive = false;
        focusPhase = "idle";
        focusRemainingSec = 0;
        focusDndActive = false;
        nextAlarm = null;
        ringingAlarm = null;
        expiredTimer = null;
        imminentEvent = null;
    }

    function _normalizeOccurrence(occ) {
        if (!occ || typeof occ !== "object") return null;
        const token = String(occ.colorToken || "steelBlue");
        const color = ClockCal.mineralColor(token);
        const startTime = occ.allDay ? "" : String(occ.startTime || "");
        const title = String(occ.summary || occ.title || "");
        return {
            sourceId: String(occ.sourceId || ""),
            uid: String(occ.uid || ""),
            recurrenceId: String(occ.recurrenceId || ""),
            title: title,
            summary: title,
            location: String(occ.location || ""),
            description: String(occ.description || ""),
            date: String(occ.date || ""),
            endDate: String(occ.endDate || occ.date || ""),
            startTime: startTime,
            endTime: occ.allDay ? "" : String(occ.endTime || ""),
            time: occ.allDay ? "終日" : startTime,
            allDay: !!occ.allDay,
            startUtc: Number(occ.startUtc || 0),
            endUtc: Number(occ.endUtc || 0),
            tzid: String(occ.tzid || ""),
            colorToken: token,
            color: color,
            transp: String(occ.transp || "OPAQUE"),
            isHoliday: !!occ.isHoliday,
            holidayName: String(occ.holidayName || ""),
            hasConflict: !!occ.hasConflict,
            dirtyState: String(occ.dirtyState || "clean")
        };
    }

    function _recomputeImminentEvent(nowMs) {
        const list = ListUtil.toArray(root.events);
        const curMs = (typeof nowMs === "number" && nowMs > 0) ? nowMs : root._nowMs();
        let best = null;
        let bestStartMs = 0;
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            if (!ev || ev.allDay || ev.isHoliday) continue;
            const startMs = Number(ev.startUtc || 0) * 1000;
            if (!isFinite(startMs) || startMs <= 0) continue;
            const diffMs = startMs - curMs;
            // Show imminent chip within 15 minutes before start (and up to 60s after start).
            if (diffMs <= 15 * 60000 && diffMs >= -60000) {
                if (!best || startMs < bestStartMs) {
                    best = ev;
                    bestStartMs = startMs;
                }
            }
        }
        if (best) {
            const mins = Math.max(0, Math.ceil((bestStartMs - curMs) / 60000));
            root.imminentEvent = {
                uid: best.uid,
                sourceId: best.sourceId,
                title: best.title,
                startTime: best.startTime,
                date: best.date,
                minutesUntil: mins,
                colorToken: best.colorToken,
                color: best.color
            };
        } else {
            root.imminentEvent = null;
        }
    }

    function _computeNextAlarm(raw, nowMs) {
        if (!raw || typeof raw !== "object" || !raw.id) return null;
        const targetUtcSec = (raw.snoozed && Number(raw.snoozedUntilUtc || 0) > 0)
            ? Number(raw.snoozedUntilUtc)
            : Number(raw.nextOccurrenceUtc || 0);
        const curMs = (typeof nowMs === "number" && nowMs > 0) ? nowMs : root._nowMs();
        let within30m = false;
        if (targetUtcSec > 0) {
            const diffMs = targetUtcSec * 1000 - curMs;
            within30m = diffMs >= -60000 && diffMs <= 30 * 60000;
        }
        return {
            id: String(raw.id),
            label: String(raw.label || ""),
            time: _formatHHMM(raw.hour, raw.minute),
            hour: Number(raw.hour || 0),
            minute: Number(raw.minute || 0),
            nextOccurrenceUtc: Number(raw.nextOccurrenceUtc || 0),
            snoozed: !!raw.snoozed,
            snoozedUntilUtc: Number(raw.snoozedUntilUtc || 0),
            within30m: within30m,
            skippedHolidayName: String(raw.skippedHolidayName || ""),
            skipOnceDate: String(raw.skipOnceDate || "")
        };
    }

    function _recomputeNextAlarmProximity(nowMs) {
        const cur = root.nextAlarm;
        if (!cur || typeof cur !== "object" || !cur.id) return;
        const targetUtcSec = (cur.snoozed && Number(cur.snoozedUntilUtc || 0) > 0)
            ? Number(cur.snoozedUntilUtc)
            : Number(cur.nextOccurrenceUtc || 0);
        const curMs = (typeof nowMs === "number" && nowMs > 0) ? nowMs : root._nowMs();
        let within30m = false;
        if (targetUtcSec > 0) {
            const diffMs = targetUtcSec * 1000 - curMs;
            within30m = diffMs >= -60000 && diffMs <= 30 * 60000;
        }
        if (!!cur.within30m !== within30m) {
            const next = Object.assign({}, cur);
            next.within30m = within30m;
            root.nextAlarm = next;
        }
    }

    function _lookupAlarmMeta(id) {
        const list = ListUtil.toArray(root.alarms);
        for (let i = 0; i < list.length; i++) {
            if (list[i] && String(list[i].id || "") === String(id || "")) {
                return list[i];
            }
        }
        return null;
    }

    function applyStatusSnapshot(snap) {
        if (!snap || typeof snap !== "object") return;
        const nowMs = (typeof snap.serverNowUtcMs === "number" && snap.serverNowUtcMs > 0)
            ? Number(snap.serverNowUtcMs)
            : root._nowMs();
        if (typeof snap.serverNowUtcMs === "number" && snap.serverNowUtcMs > 0) {
            root.serverNowUtcMs = Number(snap.serverNowUtcMs);
        }

        // Shortest active timer & ringing timer.
        const timers = ListUtil.isListLike(snap.activeTimers) ? ListUtil.toArray(snap.activeTimers) : [];
        let shortest = null;
        let ringingTmr = null;
        for (let i = 0; i < timers.length; i++) {
            const t = timers[i];
            if (!t || typeof t !== "object") continue;
            const st = String(t.state || "");
            if (st === "ringing" && !ringingTmr) {
                ringingTmr = {
                    id: String(t.id || ""),
                    label: String(t.label || ""),
                    durationMs: Number(t.durationMs || 0)
                };
            }
            if (st === "running" || st === "paused") {
                const remMs = Number(t.remainingMs || 0);
                if (!shortest || remMs < Number(shortest.remainingMs || 0)) {
                    shortest = {
                        id: String(t.id || ""),
                        label: String(t.label || ""),
                        remainingMs: Math.max(0, remMs),
                        remainingSec: Math.max(0, Math.ceil(remMs / 1000)),
                        durationMs: Number(t.durationMs || 0),
                        state: st
                    };
                }
            }
        }
        root.shortestActiveTimer = shortest;
        root.expiredTimer = ringingTmr;

        // Focus session & Auto-DND lease state.
        const focus = (snap.focus && typeof snap.focus === "object") ? snap.focus : null;
        if (focus) {
            const phase = String(focus.phase || "idle");
            root.focusPhase = phase;
            root.focusActive = phase !== "idle";
            root.focusRemainingSec = root.focusActive
                ? Math.max(0, Math.ceil(Number(focus.remainingMs || 0) / 1000))
                : 0;
            root.focusDndActive = !!focus.focusDndActive || !!snap.focusDndActive;
        } else {
            root.focusPhase = "idle";
            root.focusActive = false;
            root.focusRemainingSec = 0;
            root.focusDndActive = !!snap.focusDndActive;
        }

        // Next armed alarm.
        root.nextAlarm = root._computeNextAlarm(snap.nextAlarm, nowMs);

        // Ringing alarm synchronization (clears lockscreen overlay when dismissed elsewhere).
        const rid = String(snap.ringingAlarmId || "");
        if (rid.length > 0) {
            const meta = root._lookupAlarmMeta(rid);
            const cur = root.ringingAlarm;
            if (!cur || cur.id !== rid) {
                const nowD = new Date(nowMs);
                const hh = meta ? meta.hour : nowD.getHours();
                const mm = meta ? meta.minute : nowD.getMinutes();
                root.ringingAlarm = {
                    id: rid,
                    time: root._formatHHMM(hh, mm),
                    label: String(snap.ringingAlarmLabel || (meta ? meta.label : "") || ""),
                    snoozeMin: (meta && Number(meta.snoozeMin) > 0) ? Number(meta.snoozeMin) : 9,
                    delayed: !!(cur && cur.delayed)
                };
            }
        } else if (root.ringingAlarm !== null) {
            root.ringingAlarm = null;
        }

        root._recomputeImminentEvent(nowMs);
    }

    function applyOccurrences(rawList) {
        const list = ListUtil.isListLike(rawList) ? ListUtil.toArray(rawList) : [];
        const normalized = [];
        for (let i = 0; i < list.length; i++) {
            const item = root._normalizeOccurrence(list[i]);
            if (item) normalized.push(item);
        }
        root.events = normalized;
        root._recomputeImminentEvent(root._nowMs());
    }

    function handleDaemonEvent(topic, data) {
        const t = String(topic || "");
        const d = (data && typeof data === "object") ? data : ({});
        if (t === "clock.tick") {
            if (typeof d.serverNowUtcMs === "number" && d.serverNowUtcMs > 0) {
                root.serverNowUtcMs = Number(d.serverNowUtcMs);
            }
            const shortestMs = Number(d.shortestTimerRemainingMs);
            if (isFinite(shortestMs) && shortestMs >= 0) {
                const prev = root.shortestActiveTimer;
                root.shortestActiveTimer = {
                    id: prev ? prev.id : "",
                    label: prev ? prev.label : "",
                    remainingMs: shortestMs,
                    remainingSec: Math.max(0, Math.ceil(shortestMs / 1000)),
                    durationMs: prev ? prev.durationMs : 0,
                    state: "running"
                };
            } else if (root.shortestActiveTimer && root.shortestActiveTimer.state === "running") {
                root.shortestActiveTimer = null;
            }
            if (typeof d.focusPhase === "string") {
                root.focusPhase = d.focusPhase;
                root.focusActive = d.focusPhase !== "idle";
            }
            const fRemMs = Number(d.focusRemainingMs);
            if (isFinite(fRemMs) && fRemMs >= 0 && root.focusActive) {
                root.focusRemainingSec = Math.max(0, Math.ceil(fRemMs / 1000));
            } else if (!root.focusActive) {
                root.focusRemainingSec = 0;
            }
            if (typeof d.focusDndActive === "boolean") {
                root.focusDndActive = d.focusDndActive;
            }
            const curMin = Math.floor(root._nowMs() / 60000);
            if (curMin !== root._lastImminentCheckMin) {
                root._lastImminentCheckMin = curMin;
                root._recomputeImminentEvent(root._nowMs());
                root._recomputeNextAlarmProximity(root._nowMs());
            }
            return;
        }
        if (t === "clock.statusChanged") {
            root.applyStatusSnapshot(d);
            return;
        }
        if (t === "clock.focusPhaseChanged") {
            const phase = String(d.phase || "idle");
            root.focusPhase = phase;
            root.focusActive = phase !== "idle";
            root.focusRemainingSec = root.focusActive
                ? Math.max(0, Math.ceil(Number(d.remainingMs || 0) / 1000))
                : 0;
            root.focusDndActive = !!d.focusDndActive;
            return;
        }
        if (t === "clock.alarmRinging") {
            const rid = String(d.id || "");
            const meta = root._lookupAlarmMeta(rid);
            const info = {
                id: rid,
                time: root._formatHHMM(d.hour, d.minute),
                label: String(d.label || ""),
                snoozeMin: (meta && Number(meta.snoozeMin) > 0) ? Number(meta.snoozeMin) : 9,
                delayed: !!d.delayed
            };
            root.ringingAlarm = info;
            root.alarmRingingAlert(info);
            return;
        }
        if (t === "clock.alarmMissed") {
            const info = {
                id: String(d.id || ""),
                label: String(d.label || ""),
                scheduledUtc: Number(d.scheduledUtc || 0),
                reason: String(d.reason || "suspend")
            };
            root.lastMissedAlarm = info;
            root.alarmMissedAlert(info);
            return;
        }
        if (t === "clock.timerExpired") {
            const info = {
                id: String(d.id || ""),
                label: String(d.label || ""),
                durationMs: Number(d.durationMs || 0)
            };
            root.expiredTimer = info;
            root.timerExpiredAlert(info);
            return;
        }
        if (t === "calendar.eventsChanged") {
            if (root.connected) root.refreshEvents();
            return;
        }
        if (t === "calendar.syncStateChanged") {
            root.lastSyncSummary = d;
            return;
        }
        if (t === "calendar.reminderFired") {
            const startUtc = Number(d.startUtc || 0);
            const dt = startUtc > 0 ? new Date(startUtc * 1000) : null;
            const info = {
                sourceId: String(d.sourceId || ""),
                uid: String(d.uid || ""),
                summary: String(d.summary || ""),
                location: String(d.location || ""),
                startUtc: startUtc,
                offsetSec: Number(d.offsetSec || 0),
                date: dt ? ClockCal.formatDateKey(dt.getFullYear(), dt.getMonth() + 1, dt.getDate()) : "",
                startTime: dt ? root._formatHHMM(dt.getHours(), dt.getMinutes()) : ""
            };
            root.reminderFiredAlert(info);
        }
    }

    function refreshStatus() {
        if (!root.connected) return;
        root.daemonClient.call("clock.getStatus", {}, function(ok, data) {
            if (ok && data) root.applyStatusSnapshot(data);
        });
    }

    function refreshAlarms() {
        if (!root.connected) return;
        root.daemonClient.call("clock.alarm.list", {}, function(ok, data) {
            if (ok && data && ListUtil.isListLike(data.alarms)) {
                root.alarms = ListUtil.toArray(data.alarms);
            }
        });
    }

    function refreshEvents() {
        if (!root.connected) return;
        const nowSec = Math.floor(Date.now() / 1000);
        root.daemonClient.call("calendar.event.listRange", {
            startUtc: nowSec - 90 * 86400,
            endUtc: nowSec + 180 * 86400,
            includeHidden: false
        }, function(ok, data) {
            if (ok && data && ListUtil.isListLike(data.occurrences)) {
                root.applyOccurrences(data.occurrences);
            }
        });
    }

    function refreshAll() {
        if (!root.connected) return;
        root.refreshAlarms();
        root.refreshStatus();
        root.refreshEvents();
    }

    function snoozeAlarm(id) {
        const aid = String(id || (root.ringingAlarm ? root.ringingAlarm.id : "") || "");
        if (!aid) return false;
        if (root.ringingAlarm && root.ringingAlarm.id === aid) {
            root.ringingAlarm = null;
        }
        if (!root.connected) return false;
        root.daemonClient.call("clock.alarm.respond", { id: aid, action: "snooze" }, null);
        return true;
    }

    function dismissAlarm(id) {
        const aid = String(id || (root.ringingAlarm ? root.ringingAlarm.id : "") || "");
        if (!aid) return false;
        if (root.ringingAlarm && root.ringingAlarm.id === aid) {
            root.ringingAlarm = null;
        }
        if (!root.connected) return false;
        root.daemonClient.call("clock.alarm.respond", { id: aid, action: "dismiss" }, null);
        return true;
    }

    function addTimerMinute(id) {
        const tid = String(id || (root.expiredTimer ? root.expiredTimer.id : "") || "");
        if (!tid) return false;
        if (root.expiredTimer && root.expiredTimer.id === tid) {
            root.expiredTimer = null;
        }
        if (!root.connected) return false;
        root.daemonClient.call("clock.timer.control", { id: tid, action: "add60s" }, null);
        return true;
    }

    function dismissTimer(id) {
        const tid = String(id || (root.expiredTimer ? root.expiredTimer.id : "") || "");
        if (!tid) return false;
        if (root.expiredTimer && root.expiredTimer.id === tid) {
            root.expiredTimer = null;
        }
        if (!root.connected) return false;
        root.daemonClient.call("clock.timer.control", { id: tid, action: "dismiss" }, null);
        return true;
    }

    function quickAddEvent(text, cb) {
        const trimmed = String(text || "").trim();
        if (trimmed.length === 0) {
            if (typeof cb === "function") cb(false, null, "empty input");
            return false;
        }
        if (!root.connected) {
            if (typeof cb === "function") cb(false, null, "not connected");
            return false;
        }
        root.daemonClient.call("calendar.event.quickAdd", {
            input: trimmed,
            commit: true
        }, function(ok, data, err) {
            if (ok) {
                root.refreshEvents();
            }
            if (typeof cb === "function") cb(ok, data, err);
        });
        return true;
    }

    function _routeToArgv(route) {
        const raw = String(route || "clock").trim();
        const qIdx = raw.indexOf("?");
        const pathPart = (qIdx >= 0 ? raw.slice(0, qIdx) : raw).replace(/^\/+/, "");
        const queryPart = qIdx >= 0 ? raw.slice(qIdx + 1) : "";
        const segs = pathPart.split("/");
        const domain = segs[0] || "clock";
        const target = segs[1] || "";
        const params = ({});
        if (queryPart.length > 0) {
            const pairs = queryPart.split("&");
            for (let i = 0; i < pairs.length; i++) {
                const kv = pairs[i].split("=");
                if (kv[0]) {
                    params[kv[0]] = kv.length > 1 ? decodeURIComponent(kv[1]) : "1";
                }
            }
        }
        if (domain === "calendar") {
            const argv = ["pale-flint-ctl", "calendar", "open"];
            if (target === "month" || target === "week" || target === "day" || target === "agenda") {
                argv.push(target);
            }
            if (params.date) {
                argv.push("--date", String(params.date));
            }
            if (params.new === "1" || params.new === "true") {
                argv.push("--new");
            }
            return argv;
        }
        const clockArgv = ["pale-flint-ctl", "clock", "open"];
        if (target === "world" || target === "alarms" || target === "timers" || target === "stopwatch" || target === "standby") {
            clockArgv.push(target);
        }
        return clockArgv;
    }

    function openApp(route) {
        const normalized = String(route || "clock");
        const argv = root._routeToArgv(normalized);
        root.appOpenRequested(normalized);
        if (typeof root.appLauncher === "function") {
            root.appLauncher(argv);
            return argv;
        }
        if (typeof Quickshell !== "undefined" && typeof Quickshell.execDetached === "function") {
            Quickshell.execDetached(argv);
        }
        return argv;
    }

    onConnectedChanged: {
        if (root.connected && root.autoRefresh) {
            root.refreshAll();
        } else if (!root.connected) {
            root._resetLiveState();
        }
    }

    Component.onCompleted: {
        if (root.connected && root.autoRefresh) {
            root.refreshAll();
        }
    }

    Connections {
        target: root.daemonClient
        function onEventReceived(topic, data) {
            root.handleDaemonEvent(topic, data);
        }
    }
}
