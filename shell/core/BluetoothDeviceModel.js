.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure Bluetooth device filtering, priority sorting, and category icon helpers.
// Used by BluetoothService.qml and BluetoothDrawer.qml and unit-tested directly
// under qmltestrunner without relying on Array.isArray (broken for QVariantList in Qt 6.12).

var _MAC_PATTERN = /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/;

function toList(val) {
    if (!val || typeof val === "string" || typeof val.length !== "number") {
        return [];
    }
    var out = [];
    for (var i = 0; i < val.length; i++) {
        out.push(val[i]);
    }
    return out;
}

function isMacLikeName(name, address) {
    var trimmed = String(name || "").trim();
    if (trimmed.length === 0) {
        return true;
    }
    if (_MAC_PATTERN.test(trimmed)) {
        return true;
    }
    var normAddr = String(address || "").trim().toLowerCase().replace(/-/g, ":");
    var normName = trimmed.toLowerCase().replace(/-/g, ":");
    if (normAddr.length > 0 && normName === normAddr) {
        return true;
    }
    return false;
}

function _effectiveName(dev) {
    if (!dev || typeof dev !== "object") {
        return "";
    }
    var dn = String(dev.deviceName || "").trim();
    if (dn.length > 0) {
        return dn;
    }
    return String(dev.name || "").trim();
}

function _normalizeIcon(devOrIcon) {
    var raw = "";
    if (typeof devOrIcon === "string") {
        raw = devOrIcon;
    } else if (devOrIcon && typeof devOrIcon === "object") {
        raw = String(devOrIcon.icon || "");
    }
    return String(raw || "").trim().toLowerCase().replace(/-symbolic$/, "");
}

function devicePriority(dev) {
    var icon = _normalizeIcon(dev);
    if (
        icon === "audio-headset" ||
        icon === "audio-headphones" ||
        icon === "audio-card" ||
        icon === "audio-speakers"
    ) {
        return 3;
    }
    if (
        icon === "input-keyboard" ||
        icon === "input-mouse" ||
        icon === "input-gaming" ||
        icon === "input-tablet"
    ) {
        return 2;
    }
    if (icon === "phone" || icon === "computer") {
        return 1;
    }
    return 0;
}

function deviceIcon(devOrIcon) {
    var icon = _normalizeIcon(devOrIcon);
    if (icon === "audio-headset") return "󰋎";
    if (icon === "audio-headphones" || icon === "audio-card") return "󰋋";
    if (icon === "audio-speakers") return "󰓃";
    if (icon === "input-keyboard") return "󰌌";
    if (icon === "input-mouse") return "󰍽";
    if (icon === "input-gaming") return "󰊴";
    if (icon === "input-tablet") return "󰏪";
    if (icon === "phone") return "󰏲";
    return "󰂯";
}

function countHiddenUnnamed(rawDevices) {
    var src = toList(rawDevices);
    var count = 0;
    for (var i = 0; i < src.length; i++) {
        var dev = src[i];
        if (!dev || typeof dev !== "object") continue;
        if (dev.blocked === true) continue;
        if (dev.connected === true || dev.paired === true || dev.trusted === true) continue;
        if (isMacLikeName(_effectiveName(dev), dev.address)) {
            count++;
        }
    }
    return count;
}

function filterAndSortDevices(rawDevices, showUnnamed) {
    var src = toList(rawDevices);
    var includeUnnamed = !!showUnnamed;
    var list = [];
    for (var i = 0; i < src.length; i++) {
        var dev = src[i];
        if (!dev || typeof dev !== "object") continue;
        if (dev.blocked === true) continue;
        var keepAlways = (dev.connected === true || dev.paired === true || dev.trusted === true);
        if (!keepAlways && !includeUnnamed && isMacLikeName(_effectiveName(dev), dev.address)) {
            continue;
        }
        list.push(dev);
    }

    list.sort(function(a, b) {
        var aConn = !!a.connected;
        var bConn = !!b.connected;
        if (aConn !== bConn) return bConn ? 1 : -1;

        var aPair = !!a.paired;
        var bPair = !!b.paired;
        if (aPair !== bPair) return bPair ? 1 : -1;

        var pa = devicePriority(a);
        var pb = devicePriority(b);
        if (pa !== pb) return pb - pa;

        var aUnnamed = isMacLikeName(_effectiveName(a), a.address);
        var bUnnamed = isMacLikeName(_effectiveName(b), b.address);
        if (aUnnamed !== bUnnamed) return aUnnamed ? 1 : -1;

        var na = String(a.name || a.deviceName || a.address || "").toLowerCase();
        var nb = String(b.name || b.deviceName || b.address || "").toLowerCase();
        if (na < nb) return -1;
        if (na > nb) return 1;

        var aa = String(a.address || "").toLowerCase();
        var ab = String(b.address || "").toLowerCase();
        if (aa < ab) return -1;
        if (aa > ab) return 1;
        return 0;
    });

    return list;
}
