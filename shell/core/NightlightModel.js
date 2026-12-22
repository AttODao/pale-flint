.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure JS schedule and backend command helpers for Nightlight (zero Quickshell imports).
var MIN_TEMP = 2500;
var MAX_TEMP = 6500;
var STEP_TEMP = 100;
var DEFAULT_DAY_TEMP = 6500;
var DEFAULT_NIGHT_TEMP = 4500;
var DEFAULT_NIGHT_START = "18:00";
var DEFAULT_NIGHT_END = "06:00";
var TRANSITION_MINUTES = 30;
var MINUTES_PER_DAY = 1440;

function clampTemp(val, fallback) {
    var fb = (typeof fallback === "number" && isFinite(fallback)) ? fallback : DEFAULT_NIGHT_TEMP;
    var num;
    if (val === null || val === undefined || val === "" || typeof val === "boolean") {
        num = fb;
    } else {
        num = Number(val);
        if (!isFinite(num)) num = fb;
    }
    var rounded = Math.round(num);
    if (rounded < MIN_TEMP) return MIN_TEMP;
    if (rounded > MAX_TEMP) return MAX_TEMP;
    return rounded;
}

function snapTemp(val, fallback) {
    var clamped = clampTemp(val, fallback);
    var snapped = Math.round(clamped / STEP_TEMP) * STEP_TEMP;
    if (snapped < MIN_TEMP) return MIN_TEMP;
    if (snapped > MAX_TEMP) return MAX_TEMP;
    return snapped;
}

function parseTimeMinutes(hhmm, fallbackMinutes) {
    var fb = (typeof fallbackMinutes === "number" && isFinite(fallbackMinutes))
        ? (((Math.floor(fallbackMinutes) % MINUTES_PER_DAY) + MINUTES_PER_DAY) % MINUTES_PER_DAY)
        : (18 * 60);
    if (typeof hhmm !== "string") return fb;
    var match = /^\s*(\d{1,2}):(\d{2})\s*$/.exec(hhmm);
    if (!match) return fb;
    var h = parseInt(match[1], 10);
    var min = parseInt(match[2], 10);
    if (isNaN(h) || isNaN(min) || h < 0 || h >= 24 || min < 0 || min >= 60) return fb;
    return h * 60 + min;
}

function formatTimeMinutes(totalMinutes) {
    var n = Number(totalMinutes);
    if (!isFinite(n)) n = 0;
    var wrapped = ((Math.round(n) % MINUTES_PER_DAY) + MINUTES_PER_DAY) % MINUTES_PER_DAY;
    var h = Math.floor(wrapped / 60);
    var min = wrapped % 60;
    return (h < 10 ? "0" : "") + String(h) + ":" + (min < 10 ? "0" : "") + String(min);
}

function _roundTransitionTemp(value, fallback) {
    return clampTemp(Math.round(value / 50) * 50, fallback);
}

function resolveSchedule(cfg, nowDate) {
    if (!cfg || !cfg.enabled) {
        return {
            enabled: false,
            active: false,
            force: false,
            targetTemp: DEFAULT_DAY_TEMP,
            phase: "off"
        };
    }

    var nightTemp = clampTemp(cfg.nightTemp, DEFAULT_NIGHT_TEMP);
    var dayTemp = clampTemp(cfg.dayTemp, DEFAULT_DAY_TEMP);

    if (cfg.force === true) {
        return {
            enabled: true,
            active: true,
            force: true,
            targetTemp: nightTemp,
            phase: "forced"
        };
    }

    var d = (nowDate instanceof Date && !isNaN(nowDate.getTime())) ? nowDate : new Date();
    var m = d.getHours() * 60 + d.getMinutes();
    var startMin = parseTimeMinutes(cfg.nightStart, 18 * 60);
    var endMin = parseTimeMinutes(cfg.nightEnd, 6 * 60);

    if (startMin === endMin) {
        return {
            enabled: true,
            active: true,
            force: false,
            targetTemp: nightTemp,
            phase: "night"
        };
    }

    var nightLen = (endMin - startMin + MINUTES_PER_DAY) % MINUTES_PER_DAY;
    var dayLen = MINUTES_PER_DAY - nightLen;
    var sinceStart = (m - startMin + MINUTES_PER_DAY) % MINUTES_PER_DAY;

    if (dayTemp === nightTemp) {
        return {
            enabled: true,
            active: true,
            force: false,
            targetTemp: nightTemp,
            phase: (sinceStart < nightLen) ? "night" : "day"
        };
    }

    if (sinceStart < nightLen) {
        return {
            enabled: true,
            active: true,
            force: false,
            targetTemp: nightTemp,
            phase: "night"
        };
    }

    var ramp = Math.min(TRANSITION_MINUTES, Math.floor(Math.min(nightLen, dayLen) / 2));
    var sinceEnd = (m - endMin + MINUTES_PER_DAY) % MINUTES_PER_DAY;
    var untilStart = MINUTES_PER_DAY - sinceStart;

    if (ramp > 0 && sinceEnd < ramp) {
        var morningProgress = sinceEnd / ramp;
        var morningTemp = nightTemp + (dayTemp - nightTemp) * morningProgress;
        return {
            enabled: true,
            active: true,
            force: false,
            targetTemp: _roundTransitionTemp(morningTemp, nightTemp),
            phase: "transition"
        };
    }

    if (ramp > 0 && untilStart < ramp) {
        var eveningProgress = (ramp - untilStart) / ramp;
        var eveningTemp = dayTemp + (nightTemp - dayTemp) * eveningProgress;
        return {
            enabled: true,
            active: true,
            force: false,
            targetTemp: _roundTransitionTemp(eveningTemp, nightTemp),
            phase: "transition"
        };
    }

    return {
        enabled: true,
        active: true,
        force: false,
        targetTemp: dayTemp,
        phase: "day"
    };
}

function buildBackendCommand(backend, resolved, cfg) {
    if (!resolved || !resolved.active) return [];

    var target = Number(resolved.targetTemp);
    if (!isFinite(target)) target = DEFAULT_NIGHT_TEMP;
    target = Math.max(1500, Math.min(6500, Math.round(target)));

    if (backend === "hyprsunset") {
        return ["hyprsunset", "-t", String(target)];
    }

    if (backend === "wlsunset") {
        var nightTemp = clampTemp(cfg ? cfg.nightTemp : undefined, DEFAULT_NIGHT_TEMP);
        var dayTemp = clampTemp(cfg ? cfg.dayTemp : undefined, DEFAULT_DAY_TEMP);
        if (resolved.force || dayTemp <= nightTemp) {
            var low = Math.min(6499, target);
            var high = Math.min(6500, low + 1);
            return ["wlsunset", "-T", String(high), "-t", String(low), "-S", "00:00", "-s", "00:01"];
        }
        var sunrise = formatTimeMinutes(parseTimeMinutes(cfg ? cfg.nightEnd : undefined, 6 * 60));
        var sunset = formatTimeMinutes(parseTimeMinutes(cfg ? cfg.nightStart : undefined, 18 * 60));
        return ["wlsunset", "-T", String(dayTemp), "-t", String(nightTemp), "-S", sunrise, "-s", sunset];
    }

    return [];
}

function needsPeriodicScheduleTick(backend, resolved, cfg) {
    if (!resolved || !resolved.active || resolved.force) return false;
    if (backend === "hyprsunset") return true;
    if (backend === "wlsunset") {
        var nightTemp = clampTemp(cfg ? cfg.nightTemp : undefined, DEFAULT_NIGHT_TEMP);
        var dayTemp = clampTemp(cfg ? cfg.dayTemp : undefined, DEFAULT_DAY_TEMP);
        return dayTemp <= nightTemp;
    }
    return false;
}
