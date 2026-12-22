.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure system monitor parsing & formatting helpers (zero Quickshell imports, qmltestrunner-safe).

function parseProcStat(text, prevSample) {
    var fallback = {
        percent: 0,
        sample: (prevSample && typeof prevSample === "object") ? prevSample : null
    };
    if (typeof text !== "string" || text.length === 0) {
        return fallback;
    }

    var lines = text.split(/\r?\n/);
    var cpuLine = "";
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (line.indexOf("cpu ") === 0 || line.indexOf("cpu\t") === 0) {
            cpuLine = line;
            break;
        }
    }
    if (cpuLine.length === 0) {
        return fallback;
    }

    var parts = cpuLine.split(/\s+/);
    if (parts.length < 5) {
        return fallback;
    }

    var user = Number(parts[1]) || 0;
    var nice = Number(parts[2]) || 0;
    var system = Number(parts[3]) || 0;
    var idle = Number(parts[4]) || 0;
    var iowait = parts.length > 5 ? (Number(parts[5]) || 0) : 0;
    var irq = parts.length > 6 ? (Number(parts[6]) || 0) : 0;
    var softirq = parts.length > 7 ? (Number(parts[7]) || 0) : 0;
    var steal = parts.length > 8 ? (Number(parts[8]) || 0) : 0;

    var idleAll = idle + iowait;
    var busy = user + nice + system + irq + softirq + steal;
    var total = busy + idleAll;
    var sample = { busy: busy, total: total };

    var percent = 0;
    if (prevSample && typeof prevSample.total === "number" && typeof prevSample.busy === "number") {
        var totalDelta = total - prevSample.total;
        var busyDelta = busy - prevSample.busy;
        if (totalDelta > 0 && busyDelta >= 0) {
            percent = Math.max(0, Math.min(100, Math.round((busyDelta / totalDelta) * 100)));
        }
    }

    return {
        percent: percent,
        sample: sample
    };
}

function parseProcMeminfo(text) {
    var empty = { percent: 0, usedGiB: 0, totalGiB: 0 };
    if (typeof text !== "string" || text.length === 0) {
        return empty;
    }

    var values = {};
    var lines = text.split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (line.length === 0) continue;
        var colon = line.indexOf(":");
        if (colon <= 0) continue;
        var key = line.slice(0, colon).trim();
        var rest = line.slice(colon + 1).trim();
        var numMatch = rest.match(/^(\d+)/);
        if (numMatch) {
            values[key] = Number(numMatch[1]);
        }
    }

    var totalKb = values.MemTotal;
    if (typeof totalKb !== "number" || isNaN(totalKb) || totalKb <= 0) {
        return empty;
    }

    var availKb;
    if (typeof values.MemAvailable === "number" && !isNaN(values.MemAvailable)) {
        availKb = values.MemAvailable;
    } else {
        var memFree = (typeof values.MemFree === "number" && !isNaN(values.MemFree)) ? values.MemFree : 0;
        var buffers = (typeof values.Buffers === "number" && !isNaN(values.Buffers)) ? values.Buffers : 0;
        var cached = (typeof values.Cached === "number" && !isNaN(values.Cached)) ? values.Cached : 0;
        availKb = memFree + buffers + cached;
    }

    var usedKb = Math.max(0, totalKb - Math.max(0, availKb));
    var percent = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100)));
    var usedGiB = Math.round((usedKb / (1024 * 1024)) * 10) / 10;
    var totalGiB = Math.round((totalKb / (1024 * 1024)) * 10) / 10;

    return {
        percent: percent,
        usedGiB: usedGiB,
        totalGiB: totalGiB
    };
}

function parseThermalMillicelsius(rawText) {
    if (rawText === undefined || rawText === null) return -1;
    var s = String(rawText).trim();
    if (s.length === 0) return -1;
    var val = Number(s);
    if (isNaN(val) || !isFinite(val)) return -1;
    if (val <= 0) return -1;
    var celsius = Math.round(val / 1000);
    if (celsius <= 0 || celsius > 150) return -1;
    return celsius;
}

function formatCompactPill(metrics, opts) {
    var m = (metrics && typeof metrics === "object") ? metrics : {};
    var o = (opts && typeof opts === "object") ? opts : {};
    var showCpu = o.showCpu !== false;
    var showMemory = o.showMemory !== false;
    var showTemp = o.showTemp !== false;

    var parts = [];
    if (showCpu) {
        var cpu = Math.max(0, Math.min(100, Math.round(Number(m.cpuPercent) || 0)));
        parts.push("CPU " + cpu + "%");
    }
    if (showMemory) {
        var mem = Math.max(0, Math.min(100, Math.round(Number(m.memPercent) || 0)));
        parts.push("RAM " + mem + "%");
    }
    if (showTemp) {
        var temp = (typeof m.tempCelsius === "number" && !isNaN(m.tempCelsius))
            ? Math.round(m.tempCelsius)
            : -1;
        if (temp > 0) {
            parts.push(temp + "°C");
        }
    }
    return parts.join(" · ");
}

function appendHistorySample(history, value, maxSamples) {
    var arr = ListUtil.toArray(history).slice();
    var cap = (typeof maxSamples === "number" && isFinite(maxSamples) && maxSamples > 0)
        ? Math.floor(maxSamples)
        : 24;
    var n = Number(value);
    if (!isFinite(n)) n = 0;
    arr.push(n);
    if (arr.length > cap) {
        arr = arr.slice(arr.length - cap);
    }
    return arr;
}

function isSysmonEnabledInBar(barConfig) {
    if (!barConfig || !barConfig.modules || typeof barConfig.modules !== "object") {
        return false;
    }
    var slots = [barConfig.modules.left, barConfig.modules.center, barConfig.modules.right];
    for (var s = 0; s < slots.length; s++) {
        var list = slots[s];
        if (!ListUtil.isListLike(list)) continue;
        for (var i = 0; i < list.length; i++) {
            if (String(list[i] || "").trim() === "sysmon") {
                return true;
            }
        }
    }
    return false;
}
