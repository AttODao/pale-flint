.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure Clock & Calendar app logic model shared by QML views and offscreen unit tests.
// Zero Quickshell / QtQuick imports (Qt6 QVariantList-safe via ListUtil).

var MINERAL_PALETTE = {
    sparkAmber: "#E0A35C",
    steelBlue: "#8FB1D4",
    safeChalk: "#9EC4A6",
    dangerOxide: "#E68373",
    chalkSurface: "#E6E5E0",
    flintTextMuted: "#9AA2AE"
};

var MINERAL_DIM_PALETTE = {
    sparkAmber: "#5A462F",
    steelBlue: "#33485E",
    safeChalk: "#2E4635",
    dangerOxide: "#9E3B2E",
    chalkSurface: "#2D323A",
    flintTextMuted: "#25292E"
};

var MINERAL_TOKENS = [
    "sparkAmber",
    "steelBlue",
    "safeChalk",
    "dangerOxide",
    "chalkSurface",
    "flintTextMuted"
];

var WORKSPACES = ["calendar", "world", "alarms", "timers", "stopwatch"];
var CALENDAR_VIEWS = ["month", "week", "day", "agenda"];

var LAYOUT_METRICS = {
    desktop: {
        railWidth: 212,
        toolbarHeight: 44,
        filterStripHeight: 32,
        mainWidth: 652,
        rightPaneWidth: 320,
        heroHeight: 144,
        worldHeroAnalogPx: 112,
        worldCardAnalogPx: 46,
        alarmHeroAnalogPx: 188,
        minTouchTarget: 44,
        primaryActionHeight: 48
    },
    split: {
        railWidth: 52,
        toolbarHeight: 44,
        filterStripHeight: 32,
        mainWidth: 548,
        rightPaneWidth: 0,
        heroHeight: 144,
        worldHeroAnalogPx: 96,
        worldCardAnalogPx: 42,
        alarmHeroAnalogPx: 188,
        minTouchTarget: 44,
        primaryActionHeight: 48
    },
    slideover: {
        railWidth: 0,
        toolbarHeight: 44,
        filterStripHeight: 0,
        mainWidth: 340,
        rightPaneWidth: 0,
        bottomBarHeight: 56,
        heroHeight: 132,
        worldHeroAnalogPx: 88,
        worldCardAnalogPx: 40,
        alarmHeroAnalogPx: 140,
        minTouchTarget: 44,
        primaryActionHeight: 56
    }
};

function resolveLayoutMode(width) {
    var w = Number(width);
    if (!isFinite(w) || w < 520) return "slideover";
    if (w < 960) return "split";
    return "desktop";
}

function metricsForMode(mode) {
    if (mode === "split") return LAYOUT_METRICS.split;
    if (mode === "slideover") return LAYOUT_METRICS.slideover;
    return LAYOUT_METRICS.desktop;
}

function mineralColor(token, fallback) {
    var t = String(token || "");
    if (Object.prototype.hasOwnProperty.call(MINERAL_PALETTE, t)) {
        return MINERAL_PALETTE[t];
    }
    if (fallback && Object.prototype.hasOwnProperty.call(MINERAL_PALETTE, fallback)) {
        return MINERAL_PALETTE[fallback];
    }
    return MINERAL_PALETTE.steelBlue;
}

function mineralDimColor(token, fallback) {
    var t = String(token || "");
    if (Object.prototype.hasOwnProperty.call(MINERAL_DIM_PALETTE, t)) {
        return MINERAL_DIM_PALETTE[t];
    }
    if (fallback && Object.prototype.hasOwnProperty.call(MINERAL_DIM_PALETTE, fallback)) {
        return MINERAL_DIM_PALETTE[fallback];
    }
    return MINERAL_DIM_PALETTE.steelBlue;
}

function pad2(n) {
    var v = Math.floor(Math.max(0, Number(n) || 0));
    return v < 10 ? ("0" + v) : String(v);
}

function formatDateKey(year, month1Based, day) {
    return String(year) + "-" + pad2(month1Based) + "-" + pad2(day);
}

function parseDateKey(dateStr) {
    var s = String(dateStr || "").trim();
    if (s.length < 10) return null;
    var y = parseInt(s.slice(0, 4), 10);
    var m = parseInt(s.slice(5, 7), 10);
    var d = parseInt(s.slice(8, 10), 10);
    if (!isFinite(y) || !isFinite(m) || !isFinite(d) || m < 1 || m > 12 || d < 1 || d > 31) {
        return null;
    }
    return { year: y, month: m, day: d };
}

function isoWeekNumber(year, month1Based, day) {
    var d = new Date(Date.UTC(year, month1Based - 1, day));
    var dayNum = d.getUTCDay() || 7;
    d.setUTCDate(d.getUTCDate() + 4 - dayNum);
    var yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
    return Math.ceil((((d.getTime() - yearStart.getTime()) / 86400000) + 1) / 7);
}

// Builds a 7-day or 3-day column descriptor array anchored around anchorDateKey ("YYYY-MM-DD").
function buildDayGrid(anchorDateKey, numDays, weekStartsOn, todayKey) {
    var count = (numDays === 3 || numDays === 1) ? numDays : 7;
    var p = parseDateKey(anchorDateKey);
    if (!p) {
        var now = new Date();
        p = { year: now.getFullYear(), month: now.getMonth() + 1, day: now.getDate() };
    }
    var base = new Date(Date.UTC(p.year, p.month - 1, p.day));
    var start = new Date(base.getTime());
    if (count === 7) {
        var ws = (weekStartsOn === 1) ? 1 : 0;
        var dow = base.getUTCDay();
        var diff = (dow - ws + 7) % 7;
        start.setUTCDate(base.getUTCDate() - diff);
    }
    var jpDays = ["日", "月", "火", "水", "木", "金", "土"];
    var enDays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    var cols = [];
    for (var i = 0; i < count; i++) {
        var d = new Date(start.getTime());
        d.setUTCDate(start.getUTCDate() + i);
        var y = d.getUTCFullYear();
        var m = d.getUTCMonth() + 1;
        var day = d.getUTCDate();
        var key = formatDateKey(y, m, day);
        var wd = d.getUTCDay();
        cols.push({
            year: y,
            month: m,
            day: day,
            dateKey: key,
            weekday: wd,
            weekdayJa: jpDays[wd],
            weekdayEn: enDays[wd],
            isSunday: wd === 0,
            isSaturday: wd === 6,
            isToday: !!(todayKey && key === todayKey),
            isoWeek: isoWeekNumber(y, m, day)
        });
    }
    return cols;
}

function _eventMinutes(ev, field, fallback) {
    if (!ev) return fallback;
    var s = ev[field];
    if (typeof s === "number" && isFinite(s)) {
        return Math.max(0, Math.min(1440, s));
    }
    if (typeof s === "string" && s.length >= 5 && s.indexOf(":") > 0) {
        var parts = s.split(":");
        var hh = parseInt(parts[0], 10);
        var mm = parseInt(parts[1], 10);
        if (isFinite(hh) && isFinite(mm)) {
            return Math.max(0, Math.min(1440, hh * 60 + mm));
        }
    }
    return fallback;
}

// Deterministic side-by-side overlap packing for timed events on a single day.
// Returns cloned items augmented with { startMin, endMin, column, columnCount, hasConflict }.
function packDayEvents(events) {
    var list = ListUtil.toArray(events);
    if (list.length === 0) return [];

    var items = [];
    for (var i = 0; i < list.length; i++) {
        var raw = list[i] || {};
        var startMin = _eventMinutes(raw, "startMin", _eventMinutes(raw, "startTime", 0));
        var endMin = _eventMinutes(raw, "endMin", _eventMinutes(raw, "endTime", startMin + 60));
        if (endMin <= startMin) {
            endMin = Math.min(1440, startMin + 30);
        }
        var copy = {};
        var keys = Object.keys(raw);
        for (var k = 0; k < keys.length; k++) {
            copy[keys[k]] = raw[keys[k]];
        }
        copy.startMin = startMin;
        copy.endMin = endMin;
        copy.column = 0;
        copy.columnCount = 1;
        copy.hasConflict = false;
        copy._origIdx = i;
        items.push(copy);
    }

    items.sort(function(a, b) {
        if (a.startMin !== b.startMin) return a.startMin - b.startMin;
        if (a.endMin !== b.endMin) return b.endMin - a.endMin;
        var ta = String(a.uid || a.summary || "");
        var tb = String(b.uid || b.summary || "");
        if (ta < tb) return -1;
        if (ta > tb) return 1;
        return a._origIdx - b._origIdx;
    });

    // Build connected overlap clusters and greedily assign columns inside each cluster.
    var cluster = [];
    var clusterMaxEnd = -1;

    function flushCluster() {
        if (cluster.length === 0) return;
        var colEnds = [];
        for (var ci = 0; ci < cluster.length; ci++) {
            var ev = cluster[ci];
            var placed = -1;
            for (var c = 0; c < colEnds.length; c++) {
                if (colEnds[c] <= ev.startMin) {
                    placed = c;
                    break;
                }
            }
            if (placed < 0) {
                placed = colEnds.length;
                colEnds.push(ev.endMin);
            } else {
                colEnds[placed] = ev.endMin;
            }
            ev.column = placed;
        }
        var colCount = Math.max(1, colEnds.length);
        for (var cj = 0; cj < cluster.length; cj++) {
            var a = cluster[cj];
            a.columnCount = colCount;
            var aBusy = String(a.transp || "OPAQUE").toUpperCase() !== "TRANSPARENT";
            if (!aBusy) continue;
            for (var ck = 0; ck < cluster.length; ck++) {
                if (cj === ck) continue;
                var b = cluster[ck];
                var bBusy = String(b.transp || "OPAQUE").toUpperCase() !== "TRANSPARENT";
                if (!bBusy) continue;
                if (a.startMin < b.endMin && b.startMin < a.endMin) {
                    a.hasConflict = true;
                    break;
                }
            }
        }
        cluster = [];
    }

    for (var idx = 0; idx < items.length; idx++) {
        var cur = items[idx];
        if (cluster.length > 0 && cur.startMin >= clusterMaxEnd) {
            flushCluster();
            clusterMaxEnd = -1;
        }
        cluster.push(cur);
        if (cur.endMin > clusterMaxEnd) {
            clusterMaxEnd = cur.endMin;
        }
    }
    flushCluster();

    for (var outIdx = 0; outIdx < items.length; outIdx++) {
        delete items[outIdx]._origIdx;
    }
    return items;
}

// Formats a millisecond duration as MM:SS (or HH:MM:SS when >= 1 hour).
function formatMMSS(ms) {
    var totalSec = Math.max(0, Math.floor((Number(ms) || 0) / 1000));
    var h = Math.floor(totalSec / 3600);
    var m = Math.floor((totalSec % 3600) / 60);
    var s = totalSec % 60;
    if (h > 0) {
        return pad2(h) + ":" + pad2(m) + ":" + pad2(s);
    }
    return pad2(m) + ":" + pad2(s);
}

// Formats a millisecond duration as MM:SS.cc (or HH:MM:SS.cc when >= 1 hour).
function formatCentis(ms) {
    var totalCs = Math.max(0, Math.floor((Number(ms) || 0) / 10));
    var cs = totalCs % 100;
    var totalSec = Math.floor(totalCs / 100);
    var h = Math.floor(totalSec / 3600);
    var m = Math.floor((totalSec % 3600) / 60);
    var s = totalSec % 60;
    if (h > 0) {
        return pad2(h) + ":" + pad2(m) + ":" + pad2(s) + "." + pad2(cs);
    }
    return pad2(m) + ":" + pad2(s) + "." + pad2(cs);
}

// Annotates stopwatch laps with deltaMs and fastest/slowest extrema (>= 3 laps).
function annotateLaps(laps) {
    var list = ListUtil.toArray(laps);
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var raw = list[i] || {};
        var lapMs = Math.max(0, Number(raw.lapMs) || 0);
        var prevMs = i > 0 ? out[i - 1].lapMs : lapMs;
        out.push({
            index: (typeof raw.index === "number" && raw.index > 0) ? raw.index : (i + 1),
            lapMs: lapMs,
            totalMs: Math.max(0, Number(raw.totalMs) || 0),
            deltaMs: i > 0 ? (lapMs - prevMs) : 0,
            isFastest: false,
            isSlowest: false
        });
    }
    if (out.length >= 3) {
        var minIdx = 0;
        var maxIdx = 0;
        for (var j = 1; j < out.length; j++) {
            if (out[j].lapMs < out[minIdx].lapMs) minIdx = j;
            if (out[j].lapMs > out[maxIdx].lapMs) maxIdx = j;
        }
        if (out[minIdx].lapMs !== out[maxIdx].lapMs) {
            out[minIdx].isFastest = true;
            out[maxIdx].isSlowest = true;
        }
    }
    return out;
}

// Returns UTC offset in minutes for known standard IANA zones at utcEpochMs (DST-safe fallback).
// Uses Intl.DateTimeFormat when available in Qt6 JS engine, otherwise static standard offsets.
function tzOffsetMinutes(tzid, utcEpochMs) {
    var tz = String(tzid || "UTC").trim();
    if (!tz || tz === "UTC" || tz === "Etc/UTC") return 0;
    try {
        if (typeof Intl !== "undefined" && Intl.DateTimeFormat) {
            var d = new Date(utcEpochMs);
            var fmt = new Intl.DateTimeFormat("en-US", {
                timeZone: tz,
                year: "numeric",
                month: "2-digit",
                day: "2-digit",
                hour: "2-digit",
                minute: "2-digit",
                second: "2-digit",
                hour12: false
            });
            var parts = fmt.formatToParts(d);
            var map = {};
            for (var i = 0; i < parts.length; i++) {
                map[parts[i].type] = parseInt(parts[i].value, 10);
            }
            var hr = map.hour === 24 ? 0 : map.hour;
            var asUtc = Date.UTC(map.year, map.month - 1, map.day, hr, map.minute, map.second);
            return Math.round((asUtc - utcEpochMs) / 60000);
        }
    } catch (e) {
        // Fallback below when runtime lacks Intl timezone database.
    }
    var fallbacks = {
        "Asia/Tokyo": 540,
        "Asia/Seoul": 540,
        "Europe/London": 0,
        "Europe/Paris": 60,
        "America/New_York": -300,
        "America/Chicago": -360,
        "America/Denver": -420,
        "America/Los_Angeles": -480
    };
    if (Object.prototype.hasOwnProperty.call(fallbacks, tz)) {
        return fallbacks[tz];
    }
    return 0;
}

function formatOffsetLabel(offsetMin) {
    if (offsetMin === 0) return "UTC±0";
    var sign = offsetMin > 0 ? "+" : "-";
    var abs = Math.abs(offsetMin);
    var hh = Math.floor(abs / 60);
    var mm = abs % 60;
    if (mm === 0) return "UTC" + sign + String(hh);
    return "UTC" + sign + String(hh) + ":" + pad2(mm);
}

// Computes live or scrubbed times across world cities relative to localTz (default Asia/Tokyo).
// scrubOffsetMin shifts baseUtcMs in 15-minute increments (0 when live).
// Optional localOffsetMinOverride honors daemon-supplied local offset when live.
function computeCityTimes(cities, baseUtcMs, localTz, scrubOffsetMin, localOffsetMinOverride) {
    var list = ListUtil.toArray(cities);
    var baseMs = Number(baseUtcMs);
    if (!isFinite(baseMs)) baseMs = Date.now();
    var refTz = String(localTz || "Etc/UTC");
    var shiftMin = Math.round((Number(scrubOffsetMin) || 0) / 15) * 15;
    var effectiveMs = baseMs + shiftMin * 60000;

    var localOff = (shiftMin === 0 && typeof localOffsetMinOverride === "number" && isFinite(localOffsetMinOverride))
        ? localOffsetMinOverride
        : tzOffsetMinutes(refTz, effectiveMs);
    var localShifted = new Date(effectiveMs + localOff * 60000);
    var localDayKey = formatDateKey(localShifted.getUTCFullYear(), localShifted.getUTCMonth() + 1, localShifted.getUTCDate());
    var localDayOrdinal = Math.floor(Date.UTC(localShifted.getUTCFullYear(), localShifted.getUTCMonth(), localShifted.getUTCDate()) / 86400000);

    var jpDays = ["日", "月", "火", "水", "木", "金", "土"];
    var enDays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

    var out = [];
    for (var i = 0; i < list.length; i++) {
        var c = list[i] || {};
        var tz = String(c.tzid || "Etc/UTC");
        var off = (shiftMin === 0 && typeof c.offsetMin === "number" && isFinite(c.offsetMin))
            ? c.offsetMin
            : tzOffsetMinutes(tz, effectiveMs);
        var shifted = new Date(effectiveMs + off * 60000);
        var y = shifted.getUTCFullYear();
        var m = shifted.getUTCMonth() + 1;
        var d = shifted.getUTCDate();
        var hh = shifted.getUTCHours();
        var mm = shifted.getUTCMinutes();
        var wd = shifted.getUTCDay();
        var dKey = formatDateKey(y, m, d);
        var dOrd = Math.floor(Date.UTC(y, m - 1, d) / 86400000);
        var dayDiff = dOrd - localDayOrdinal;
        var deltaMin = off - localOff;
        var deltaHours = Math.round((deltaMin / 60) * 10) / 10;

        var isWorkHours = (hh >= 9 && hh < 18);
        var tone = "night";
        if (hh >= 8 && hh < 18) {
            tone = "day";
        } else if ((hh >= 6 && hh < 8) || (hh >= 18 && hh < 20)) {
            tone = "twilight";
        }

        out.push({
            id: String(c.id || tz),
            tzid: tz,
            tzAbbr: String(c.tzAbbr || ""),
            isDst: !!c.isDst,
            labelJa: String(c.labelJa || c.label || tz),
            labelEn: String(c.labelEn || c.label || tz),
            timeText: pad2(hh) + ":" + pad2(mm),
            hour: hh,
            minute: mm,
            dateKey: dKey,
            dateLabel: pad2(m) + "/" + pad2(d),
            weekdayJa: jpDays[wd],
            weekdayEn: enDays[wd],
            offsetMin: off,
            offsetLabel: formatOffsetLabel(off),
            deltaHours: deltaHours,
            dayDiff: dayDiff,
            isLocalDay: dKey === localDayKey,
            isWorkHours: isWorkHours,
            tone: tone,
            scrubbed: shiftMin !== 0
        });
    }
    return out;
}
