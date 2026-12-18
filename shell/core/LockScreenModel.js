.pragma library

// Pure lock screen notification privacy & summary helpers (zero Quickshell imports, qmltestrunner-safe).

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

    if (!Array.isArray(history) || history.length === 0) {
        return {
            totalCount: 0,
            overflowCount: 0,
            items: []
        };
    }

    var valid = [];
    for (var i = 0; i < history.length; i++) {
        var rec = history[i];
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
