.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure peripheral battery classification & formatting helpers (zero Quickshell imports, qmltestrunner-safe).

// UPowerDeviceType numeric enum values (freedesktop UPower / Quickshell.Services.UPower):
// 0=Unknown, 1=LinePower, 2=Battery, 3=Ups, 4=Monitor, 5=Mouse, 6=Keyboard,
// 7=Pda, 8=Phone, 9=MediaPlayer, 10=Tablet, 11=Computer, 12=GamingInput,
// 13=Pen, 14=Touchpad, 15=Modem, 16=Network, 17=Headset, 18=Speakers,
// 19=Headphones, 20=Video, 21=OtherAudio, 22=RemoteControl, 23=Printer,
// 24=Scanner, 25=Camera, 26=Wearable, 27=Toy, 28=BluetoothGeneric

function _normalizeKind(dev) {
    var t = dev.type;
    if (typeof t === "number") {
        if (t === 5) return "mouse";
        if (t === 6) return "keyboard";
        if (t === 8 || t === 7) return "phone";
        if (t === 10 || t === 13) return "stylus";
        if (t === 12) return "gamepad";
        if (t === 14) return "touchpad";
        if (t === 17) return "headset";
        if (t === 18) return "speakers";
        if (t === 19 || t === 21) return "headphones";
        if (t === 26) return "watch";
        if (t === 28) return "peripheral";
    }

    var hint = (
        String(dev.kind || "") + " " +
        String(typeof t === "string" ? t : "") + " " +
        String(dev.iconName || "") + " " +
        String(dev.model || "") + " " +
        String(dev.name || "")
    ).toLowerCase();

    if (hint.indexOf("headset") !== -1) return "headset";
    if (hint.indexOf("headphone") !== -1 || hint.indexOf("earbud") !== -1 || hint.indexOf("airpod") !== -1 || hint.indexOf("audio") !== -1) return "headphones";
    if (hint.indexOf("speaker") !== -1) return "speakers";
    if (hint.indexOf("keyboard") !== -1 || hint.indexOf("kbd") !== -1) return "keyboard";
    if (hint.indexOf("touchpad") !== -1 || hint.indexOf("trackpad") !== -1) return "touchpad";
    if (hint.indexOf("mouse") !== -1 || hint.indexOf("trackball") !== -1) return "mouse";
    if (hint.indexOf("stylus") !== -1 || hint.indexOf("pen") !== -1 || hint.indexOf("wacom") !== -1 || hint.indexOf("tablet") !== -1) return "stylus";
    if (hint.indexOf("gamepad") !== -1 || hint.indexOf("gaming") !== -1 || hint.indexOf("controller") !== -1 || hint.indexOf("dualshock") !== -1 || hint.indexOf("dualsense") !== -1) return "gamepad";
    if (hint.indexOf("phone") !== -1) return "phone";
    if (hint.indexOf("watch") !== -1 || hint.indexOf("wearable") !== -1) return "watch";
    return "peripheral";
}

function iconForKind(kind) {
    if (kind === "headphones") return "󰋋";
    if (kind === "headset") return "󰋎";
    if (kind === "speakers") return "󰓃";
    if (kind === "keyboard") return "󰌌";
    if (kind === "mouse") return "󰍽";
    if (kind === "touchpad") return "󰟸";
    if (kind === "stylus") return "󰏪";
    if (kind === "gamepad") return "󰊴";
    if (kind === "phone") return "󰏲";
    if (kind === "watch") return "󰖉";
    return "󰂯";
}

function _fallbackLabelForKind(kind) {
    if (kind === "headphones") return "Headphones";
    if (kind === "headset") return "Headset";
    if (kind === "speakers") return "Speakers";
    if (kind === "keyboard") return "Keyboard";
    if (kind === "mouse") return "Mouse";
    if (kind === "touchpad") return "Touchpad";
    if (kind === "stylus") return "Stylus";
    if (kind === "gamepad") return "Controller";
    if (kind === "phone") return "Phone";
    if (kind === "watch") return "Watch";
    return "Peripheral";
}

function _isExcludedDevice(dev) {
    if (!dev || typeof dev !== "object") return true;
    if (dev.isPresent === false) return true;
    if (dev.ready === false) return true;
    if (dev.isLaptopBattery === true) return true;
    if (dev.isDisplayDevice === true) return true;
    if (dev.powerSupply === true) return true;

    var t = dev.type;
    if (typeof t === "number") {
        // Exclude LinePower (1), primary Battery (2), UPS (3), Monitor (4), Computer (11)
        if (t === 1 || t === 2 || t === 3 || t === 4 || t === 11) {
            return true;
        }
    } else if (typeof t === "string") {
        var ts = t.toLowerCase().trim();
        if (ts === "line-power" || ts === "linepower" || ts === "ac" || ts === "battery" || ts === "ups" || ts === "monitor" || ts === "computer") {
            return true;
        }
    }

    var path = String(dev.nativePath || dev.objectPath || "").toUpperCase();
    if (path.indexOf("DISPLAYDEVICE") !== -1) return true;
    if (/(^|\/)(AC|ADP|ACAD|BAT)[0-9]*$/.test(path)) return true;

    return false;
}

function _isChargingState(dev) {
    if (dev.charging === true || dev.isCharging === true) return true;
    var s = dev.state;
    // UPowerDeviceState: 1 = Charging, 5 = PendingCharge
    if (s === 1 || s === 5) return true;
    if (typeof s === "string") {
        var low = s.toLowerCase().trim();
        if (low === "charging" || low === "pending-charge" || low === "pendingcharge") return true;
    }
    return false;
}

function _normalizePercentage(raw) {
    if (typeof raw !== "number" || !isFinite(raw) || raw < 0) return -1;
    var pct = raw <= 1.0 ? Math.round(raw * 100) : Math.round(raw);
    return Math.max(0, Math.min(100, pct));
}

function extractPeripheralBatteries(devices) {
    var list = ListUtil.isListLike(devices)
        ? ListUtil.toArray(devices)
        : ((devices && ListUtil.isListLike(devices.values)) ? ListUtil.toArray(devices.values) : []);

    var out = [];
    for (var i = 0; i < list.length; i++) {
        var dev = list[i];
        if (_isExcludedDevice(dev)) continue;

        var pct = _normalizePercentage(dev.percentage);
        if (pct < 0) continue;

        var kind = _normalizeKind(dev);
        var rawName = String(dev.model || dev.name || "").trim();
        var name = rawName.length > 0 ? rawName : _fallbackLabelForKind(kind);
        var id = String(dev.nativePath || dev.objectPath || dev.id || (kind + "-" + name + "-" + i));
        var charging = _isChargingState(dev);

        out.push({
            id: id,
            name: name,
            kind: kind,
            percentage: pct,
            charging: charging,
            low: pct <= 20,
            iconText: iconForKind(kind)
        });
    }

    out.sort(function(a, b) {
        if (a.low !== b.low) return a.low ? -1 : 1;
        return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
    });

    return out;
}

function formatCompactSummary(peripherals) {
    var list = ListUtil.toArray(peripherals);
    if (list.length === 0) return "";
    var parts = [];
    var limit = Math.min(2, list.length);
    for (var i = 0; i < limit; i++) {
        var p = list[i];
        if (!p) continue;
        var icon = String(p.iconText || "󰂯");
        var pct = Math.max(0, Math.min(100, Math.round(Number(p.percentage) || 0)));
        parts.push(icon + " " + pct + "%");
    }
    var summary = parts.join("  ");
    if (peripherals.length > limit) {
        summary += " +" + (peripherals.length - limit);
    }
    return summary;
}
