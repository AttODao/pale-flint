.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure lock screen stage machine + notification privacy & summary helpers
// (zero Quickshell imports, qmltestrunner-safe).

var AUTH_IDLE_RETURN_MS = 20000;
var UNLOCK_SWIPE_MIN_PX = 48;

function initialStage(isTablet, twoStage) {
    return (!!isTablet && twoStage !== false) ? "cover" : "auth";
}

function nextStageOnEvent(currentStage, eventName, isTablet, twoStage) {
    if (!isTablet || twoStage === false) {
        return "auth";
    }
    var cur = (currentStage === "cover" || currentStage === "auth") ? currentStage : "cover";
    var ev = String(eventName || "");
    if (ev === "lock") {
        return "cover";
    }
    if (ev === "swipe-up" || ev === "tap" || ev === "keypress") {
        return "auth";
    }
    if (ev === "cancel" || ev === "swipe-down" || ev === "auth-timeout") {
        return "cover";
    }
    return cur;
}

function formatSingleLine(text, maxLen) {
    var s = String(text === undefined || text === null ? "" : text)
        .replace(/[\r\n\t]+/g, " ")
        .replace(/\s+/g, " ")
        .trim();
    var limit = (typeof maxLen === "number" && maxLen > 1) ? Math.floor(maxLen) : 96;
    if (s.length > limit) {
        return s.slice(0, limit - 1).trim() + "…";
    }
    return s;
}

function formatTimestamp(timestampMs) {
    if (typeof timestampMs !== "number" || !isFinite(timestampMs) || timestampMs <= 0) {
        return "";
    }
    var d = new Date(timestampMs);
    if (isNaN(d.getTime())) {
        return "";
    }
    var hh = d.getHours();
    var mm = d.getMinutes();
    return (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm;
}

function summarizeNotifications(history, opts) {
    var options = (opts && typeof opts === "object") ? opts : {};
    var maxItems = (typeof options.maxItems === "number" && isFinite(options.maxItems))
        ? Math.max(0, Math.floor(options.maxItems))
        : 3;
    var hideContent = options.hideContent !== false;

    if (!ListUtil.isListLike(history) || history.length === 0) {
        return {
            totalCount: 0,
            overflowCount: 0,
            items: []
        };
    }

    var list = ListUtil.toArray(history);
    var valid = [];
    for (var i = 0; i < list.length; i++) {
        var rec = list[i];
        if (!rec || typeof rec !== "object") continue;
        valid.push(rec);
    }

    var items = [];
    var take = Math.min(valid.length, maxItems);
    for (var j = 0; j < take; j++) {
        var r = valid[j];
        var appName = formatSingleLine(r.appName || "Notification", 36) || "Notification";
        var summaryText = hideContent
            ? "Notification"
            : (formatSingleLine(r.summary || "", 64) || "Notification");
        var bodyText = hideContent
            ? ""
            : formatSingleLine(r.body || "", 96);

        items.push({
            id: (typeof r.id === "number") ? r.id : (j + 1),
            appName: appName,
            summary: summaryText,
            body: bodyText,
            isAndroid: !!r.isAndroid,
            timestampText: formatTimestamp(r.timestampMs)
        });
    }

    return {
        totalCount: valid.length,
        overflowCount: Math.max(0, valid.length - items.length),
        items: items
    };
}
