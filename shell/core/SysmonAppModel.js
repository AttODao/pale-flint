.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure System Monitor & Storage Cleanup app model.
// Zero Quickshell / QtQuick imports and zero Array.isArray calls (Qt6 QVariantList-safe).

var DEFAULT_TAB = "overview";

var TABS = [
    { id: "overview",  titleKey: "sysmon.tab.overview",  shortKey: "sysmon.tab.overview.short",  icon: "󰄪" },
    { id: "resources", titleKey: "sysmon.tab.resources", shortKey: "sysmon.tab.resources.short", icon: "󰍛" },
    { id: "processes", titleKey: "sysmon.tab.processes", shortKey: "sysmon.tab.processes.short", icon: "󰒓" },
    { id: "storage",   titleKey: "sysmon.tab.storage",   shortKey: "sysmon.tab.storage.short",   icon: "󰋊" },
    { id: "cleanup",   titleKey: "sysmon.tab.cleanup",   shortKey: "sysmon.tab.cleanup.short",   icon: "󰃢" }
];

var NIX_POLICIES = ["7d", "14d", "keep3"];
var DEFAULT_NIX_POLICY = "7d";

var INTERVAL_OPTIONS_MS = [1000, 2000, 5000];
var DEFAULT_INTERVAL_MS = 2000;

function isValidTab(id) {
    if (typeof id !== "string" || id.length === 0) return false;
    for (var i = 0; i < TABS.length; i++) {
        if (TABS[i].id === id) return true;
    }
    return false;
}

function isValidNixPolicy(policy) {
    if (typeof policy !== "string") return false;
    for (var i = 0; i < NIX_POLICIES.length; i++) {
        if (NIX_POLICIES[i] === policy) return true;
    }
    return false;
}

function resolvePaneMode(width) {
    var w = Number(width);
    if (!isFinite(w) || w < 520) return "drilldown";
    if (w < 720) return "rail";
    return "sidebar";
}

function uiMetrics(isTablet) {
    if (Boolean(isTablet)) {
        return {
            captionPx: 12,
            bodyPx: 14,
            titlePx: 15,
            sectionPx: 13,
            headingPx: 22,
            kpiPx: 28,
            iconPx: 19,
            monoSmallPx: 12,
            topbarH: 56,
            sidebarW: 268,
            railW: 68,
            navRowH: 56,
            controlH: 48,
            rowH: 56,
            chartH: 172,
            meterH: 10,
            stackedBarH: 22,
            checkboxSize: 24,
            cardPad: 16,
            sectionGap: 14,
            detailMargin: 18,
            badgePadH: 14,
            badgePadV: 10
        };
    }
    return {
        captionPx: 10,
        bodyPx: 12,
        titlePx: 13,
        sectionPx: 11,
        headingPx: 18,
        kpiPx: 20,
        iconPx: 15,
        monoSmallPx: 10,
        topbarH: 38,
        sidebarW: 226,
        railW: 56,
        navRowH: 38,
        controlH: 34,
        rowH: 40,
        chartH: 132,
        meterH: 6,
        stackedBarH: 14,
        checkboxSize: 18,
        cardPad: 10,
        sectionGap: 10,
        detailMargin: 14,
        badgePadH: 8,
        badgePadV: 4
    };
}

function computeCpuDelta(prevSample, curSample) {
    if (!prevSample || typeof prevSample !== "object" || !curSample || typeof curSample !== "object") {
        return 0;
    }
    var prevBusy = Number(prevSample.busy);
    var prevTotal = Number(prevSample.total);
    var curBusy = Number(curSample.busy);
    var curTotal = Number(curSample.total);
    if (!isFinite(prevBusy) || !isFinite(prevTotal) || !isFinite(curBusy) || !isFinite(curTotal)) {
        return 0;
    }
    var dTotal = curTotal - prevTotal;
    var dBusy = curBusy - prevBusy;
    if (dTotal <= 0 || dBusy <= 0) {
        return 0;
    }
    var pct = Math.round((dBusy / dTotal) * 100);
    return Math.max(0, Math.min(100, pct));
}

function computeCoreDeltas(prevCores, curCores) {
    var prevArr = ListUtil.toArray(prevCores);
    var curArr = ListUtil.toArray(curCores);
    var prevById = {};
    for (var i = 0; i < prevArr.length; i++) {
        var p = prevArr[i];
        if (p && typeof p === "object" && p.id !== undefined) {
            prevById[String(p.id)] = p;
        }
    }
    var out = [];
    for (var j = 0; j < curArr.length; j++) {
        var c = curArr[j];
        if (!c || typeof c !== "object") continue;
        var prev = prevById[String(c.id)] || null;
        var pct = computeCpuDelta(prev, c);
        out.push({
            id: c.id,
            label: c.label || ("CPU " + c.id),
            percent: pct,
            freqKHz: Number(c.freqKHz) || 0,
            governor: c.governor || ""
        });
    }
    return out;
}

function computeRateBytesPerSec(prevBytes, curBytes, elapsedMs) {
    var prev = Number(prevBytes);
    var cur = Number(curBytes);
    var dt = Number(elapsedMs);
    if (!isFinite(prev) || !isFinite(cur) || !isFinite(dt) || dt <= 0) {
        return 0;
    }
    var delta = cur - prev;
    if (delta <= 0) {
        return 0;
    }
    return (delta * 1000) / dt;
}

function appendHistory(list, value, maxLen) {
    var arr = ListUtil.toArray(list).slice();
    var cap = (typeof maxLen === "number" && isFinite(maxLen) && maxLen > 0)
        ? Math.floor(maxLen)
        : 60;
    var n = Number(value);
    if (!isFinite(n)) n = 0;
    arr.push(n);
    if (arr.length > cap) {
        arr = arr.slice(arr.length - cap);
    }
    return arr;
}

function filterAndSortProcesses(list, opts) {
    var arr = ListUtil.toArray(list);
    var o = (opts && typeof opts === "object") ? opts : {};
    var query = String(o.query || "").trim().toLowerCase();
    var kind = String(o.kind || "all").trim().toLowerCase();
    var sortBy = String(o.sortBy || "cpu").trim().toLowerCase();

    var filtered = [];
    for (var i = 0; i < arr.length; i++) {
        var p = arr[i];
        if (!p || typeof p !== "object") continue;
        if (kind && kind !== "all") {
            if (String(p.kind || "system").toLowerCase() !== kind) {
                continue;
            }
        }
        if (query.length > 0) {
            var name = String(p.name || "").toLowerCase();
            var pidStr = String(p.pid !== undefined ? p.pid : "");
            var cmdline = String(p.cmdline || "").toLowerCase();
            var unit = String(p.unit || "").toLowerCase();
            if (
                name.indexOf(query) < 0 &&
                pidStr.indexOf(query) < 0 &&
                cmdline.indexOf(query) < 0 &&
                unit.indexOf(query) < 0
            ) {
                continue;
            }
        }
        filtered.push(p);
    }

    filtered.sort(function (a, b) {
        var pidA = Number(a.pid) || 0;
        var pidB = Number(b.pid) || 0;
        if (sortBy === "mem") {
            var rssA = Number(a.rssBytes) || 0;
            var rssB = Number(b.rssBytes) || 0;
            if (rssB !== rssA) return rssB - rssA;
            return pidA - pidB;
        }
        if (sortBy === "name") {
            var nameA = String(a.name || "").toLowerCase();
            var nameB = String(b.name || "").toLowerCase();
            if (nameA < nameB) return -1;
            if (nameA > nameB) return 1;
            return pidA - pidB;
        }
        // Default: "cpu" (prefer cpuPercent if present, else cpuTicks)
        var cpuA = (a.cpuPercent !== undefined && a.cpuPercent !== null)
            ? (Number(a.cpuPercent) || 0)
            : (Number(a.cpuTicks) || 0);
        var cpuB = (b.cpuPercent !== undefined && b.cpuPercent !== null)
            ? (Number(b.cpuPercent) || 0)
            : (Number(b.cpuTicks) || 0);
        if (cpuB !== cpuA) return cpuB - cpuA;
        return pidA - pidB;
    });

    return filtered;
}

function canSafelySignalProcess(proc, shellPid, selfPid) {
    if (!proc || typeof proc !== "object") return false;
    var pid = Number(proc.pid);
    if (!isFinite(pid) || pid <= 1) return false;
    if (!proc.canSignal) return false;
    var sPid = Number(shellPid);
    if (isFinite(sPid) && sPid > 0 && pid === sPid) return false;
    var mPid = Number(selfPid);
    if (isFinite(mPid) && mPid > 0 && pid === mPid) return false;
    return true;
}

function defaultSelectionMap(items) {
    var arr = ListUtil.toArray(items);
    var map = {};
    for (var i = 0; i < arr.length; i++) {
        var item = arr[i];
        if (!item || typeof item !== "object" || !item.id) continue;
        map[String(item.id)] = Boolean(item.available && item.defaultSelected);
    }
    return map;
}

function applyCleanupPreset(items, preset) {
    var arr = ListUtil.toArray(items);
    var p = String(preset || "none").trim().toLowerCase();
    var map = {};
    for (var i = 0; i < arr.length; i++) {
        var item = arr[i];
        if (!item || typeof item !== "object" || !item.id) continue;
        var id = String(item.id);
        if (!item.available) {
            map[id] = false;
        } else if (p === "safe") {
            map[id] = String(item.group || "") === "safe";
        } else if (p === "recommended") {
            map[id] = Boolean(item.defaultSelected);
        } else {
            map[id] = false;
        }
    }
    return map;
}

function summarizeCleanupSelection(items, selectedMap) {
    var arr = ListUtil.toArray(items);
    var sel = (selectedMap && typeof selectedMap === "object") ? selectedMap : {};
    var selectedCount = 0;
    var totalBytes = 0;
    var needsPolkit = false;
    var selectedItems = [];

    for (var i = 0; i < arr.length; i++) {
        var item = arr[i];
        if (!item || typeof item !== "object" || !item.id) continue;
        var id = String(item.id);
        if (!item.available || !sel[id]) continue;
        selectedCount += 1;
        var est = Number(item.estimatedBytes);
        if (isFinite(est) && est > 0) {
            totalBytes += est;
        }
        if (item.needsPolkit) {
            needsPolkit = true;
        }
        selectedItems.push(item);
    }

    return {
        selectedCount: selectedCount,
        totalBytes: totalBytes,
        needsPolkit: needsPolkit,
        selectedItems: selectedItems
    };
}

function formatDryRunLines(items, selectedMap, nixGen) {
    var summary = summarizeCleanupSelection(items, selectedMap);
    var lines = [];
    for (var i = 0; i < summary.selectedItems.length; i++) {
        var item = summary.selectedItems[i];
        var prefix = item.needsPolkit ? "[pkexec] " : "[user] ";
        var cmd = String(item.previewCmd || item.pathSummary || item.id);
        lines.push(prefix + cmd);
        if (item.id === "nixGc" && nixGen !== undefined && nixGen !== null && Number(nixGen) > 0) {
            lines.push("# Protected active/booted NixOS generation: #" + Number(nixGen));
        }
    }
    return lines;
}

function formatBytes(bytes) {
    var n = Number(bytes);
    if (!isFinite(n) || n <= 0) return "0 B";
    var units = ["B", "KiB", "MiB", "GiB", "TiB"];
    var idx = 0;
    while (n >= 1024 && idx < units.length - 1) {
        n /= 1024;
        idx += 1;
    }
    if (idx === 0) {
        return Math.round(n) + " B";
    }
    var str = n >= 100 ? Math.round(n).toString() : n.toFixed(1);
    return str + " " + units[idx];
}

function formatCompactBytes(bytes) {
    var n = Number(bytes);
    if (!isFinite(n) || n <= 0) return "0B";
    var units = ["B", "K", "M", "G", "T"];
    var idx = 0;
    while (n >= 1024 && idx < units.length - 1) {
        n /= 1024;
        idx += 1;
    }
    if (idx === 0) {
        return Math.round(n) + "B";
    }
    var str = n >= 100 ? Math.round(n).toString() : n.toFixed(1);
    return str + units[idx];
}

function formatRate(bytesPerSec) {
    var n = Number(bytesPerSec);
    if (!isFinite(n) || n <= 0) return "0 B/s";
    return formatBytes(n) + "/s";
}

function formatUptime(sec) {
    var s = Number(sec);
    if (!isFinite(s) || s < 0) return "0m";
    var totalMin = Math.floor(s / 60);
    var days = Math.floor(totalMin / 1440);
    var hours = Math.floor((totalMin % 1440) / 60);
    var mins = totalMin % 60;
    if (days > 0) {
        return days + "d " + hours + "h";
    }
    if (hours > 0) {
        return hours + "h " + mins + "m";
    }
    return mins + "m";
}

function formatDurationMin(min) {
    if (min === undefined || min === null) return "—";
    var m = Number(min);
    if (!isFinite(m) || m < 0) return "—";
    var total = Math.round(m);
    var hours = Math.floor(total / 60);
    var rem = total % 60;
    if (hours > 0) {
        return hours + "h " + rem + "m";
    }
    return rem + "m";
}
