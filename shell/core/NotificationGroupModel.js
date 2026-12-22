.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure notification grouping and relative-time formatting model (zero Quickshell imports).

function formatRelativeTime(timestampMs, nowMs) {
    var now = (typeof nowMs === "number") ? nowMs : Date.now();
    var ts = Number(timestampMs) || 0;
    if (ts <= 0) return "たった今";
    var diffSec = Math.max(0, Math.floor((now - ts) / 1000));
    if (diffSec < 60) {
        return "たった今";
    }
    if (diffSec < 3600) {
        return String(Math.floor(diffSec / 60)) + "分前";
    }
    if (diffSec < 86400) {
        return String(Math.floor(diffSec / 3600)) + "時間前";
    }
    return String(Math.floor(diffSec / 86400)) + "日前";
}

function appKeyFor(notif) {
    if (!notif) return "system";
    var raw = notif.desktopEntry || notif.appId || notif.appName || "system";
    var normalized = String(raw).trim().toLowerCase();
    return normalized.length > 0 ? normalized : "system";
}

function groupNotifications(history, expandedAppsMap) {
    if (!Array.isArray(history) || history.length === 0) {
        return [];
    }
    var expandedMap = (expandedAppsMap && typeof expandedAppsMap === "object") ? expandedAppsMap : ({});
    var groupsByKey = {};
    var order = [];

    for (var i = 0; i < history.length; i++) {
        var item = history[i];
        if (!item) continue;
        var key = appKeyFor(item);
        if (!groupsByKey[key]) {
            groupsByKey[key] = [];
            order.push(key);
        }
        groupsByKey[key].push(item);
    }

    var result = [];
    for (var g = 0; g < order.length; g++) {
        var k = order[g];
        var items = groupsByKey[k];
        var latest = items[0];
        var appName = String((latest && latest.appName) || "Notification");
        var isGrouped = items.length >= 2;
        result.push({
            grouped: isGrouped,
            appKey: k,
            appName: appName,
            count: items.length,
            expanded: isGrouped ? !!expandedMap[k] : true,
            latest: latest,
            items: items
        });
    }

    return result;
}
