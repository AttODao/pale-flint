.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure dark-resume event parsing and notification screen-wake/chime policy
// (zero Quickshell imports, Qt6 QVariantList-safe).

function parseSleepWatchEvent(line) {
    var invalid = {
        valid: false,
        sleeping: false,
        dark: false,
        reason: ""
    };
    if (typeof line !== "string") {
        return invalid;
    }
    var raw = line.trim();
    if (!raw) {
        return invalid;
    }
    var obj;
    try {
        obj = JSON.parse(raw);
    } catch (e) {
        return invalid;
    }
    if (!obj || typeof obj !== "object" || typeof obj.sleeping !== "boolean") {
        return invalid;
    }
    return {
        valid: true,
        sleeping: obj.sleeping,
        dark: !!obj.dark,
        reason: String(obj.reason || (obj.sleeping ? "" : "user"))
    };
}

function isLidClosedText(raw) {
    if (raw === undefined || raw === null) {
        return false;
    }
    var s = String(raw).trim().toLowerCase();
    return s === "closed" || /^state:\s*closed(?:\s|$)/.test(s);
}

function shouldWakeForNotification(record, ctx) {
    var c = (ctx && typeof ctx === "object") ? ctx : {};
    if (!record || record.transient || c.dnd) {
        return {
            wakeScreen: false,
            playChime: false,
            peekSeconds: 0
        };
    }
    var isLow = String(record.urgency || "normal").toLowerCase() === "low";
    var playChime = !!c.chimeEnabled && !isLow && (!c.gameModeActive || !!c.locked);
    var wakeScreen = !!c.locked && !!c.dpmsOff && !!c.wakeScreenOnLock && !c.lidClosed && !isLow;
    var peekSeconds = wakeScreen
        ? Math.max(2, Math.min(30, Number(c.peekDurationSec) || 6))
        : 0;
    return {
        wakeScreen: wakeScreen,
        playChime: playChime,
        peekSeconds: peekSeconds
    };
}
