.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure hardware-keyboard / pointer convergence classifier for tablet devices.
// Explicitly ignores virtual keyboards (especially `futaba`), power/sleep/volume
// buttons, and non-user-input devices so OSK usage never triggers laptop mode.

var IGNORED_KEYBOARD_PATTERNS = [
    "futaba",
    "virtual",
    "power button",
    "sleep button",
    "video bus",
    "gpio-keys",
    "pmic_pon",
    "qpnp_pon",
    "pmic_pwrkey",
    "pmic_resin",
    "pwrkey",
    "resin",
    "lid-sleep",
    "yupei-lid-sleep",
    "headset",
    "avrcp",
    "(avrcp)",
    "-(avrcp)",
    "(mcs)",
    "-(mcs)",
    "(mcp)",
    "-(mcp)",
    "media control",
    "media-control",
    "media_control",
    "consumer control",
    "system control",
    "ydotool",
    "wtype",
    "dotool",
    "uinput"
];

function _matchesAny(text, patterns) {
    var lower = String(text || "").toLowerCase();
    if (!lower) return false;
    for (var i = 0; i < patterns.length; i++) {
        if (lower.indexOf(patterns[i]) >= 0) {
            return true;
        }
    }
    return false;
}

function isPhysicalKeyboard(kb) {
    if (!kb || typeof kb !== "object") return false;
    var name = String(kb.name || kb.description || "").toLowerCase();
    if (!name) return false;
    if (kb.virtual === true || kb.isVirtual === true) return false;
    if (_matchesAny(name, IGNORED_KEYBOARD_PATTERNS)) return false;
    return true;
}

function isPhysicalPointer(dev) {
    if (!dev || typeof dev !== "object") return false;
    var name = String(dev.name || dev.description || "").toLowerCase();
    if (!name) return false;
    if (dev.virtual === true || dev.isVirtual === true) return false;
    if (_matchesAny(name, ["futaba", "virtual", "touchscreen", "goodix", "focaltech", "synaptics_dsx"])) {
        return false;
    }
    return true;
}

// Parse `hyprctl devices -j` object and report attached physical keyboards/pointers.
function classifyDevices(devicesObj) {
    var result = {
        physicalKeyboardCount: 0,
        physicalPointerCount: 0,
        hardwareInputAttached: false,
        keyboards: [],
        pointers: []
    };
    if (!devicesObj || typeof devicesObj !== "object") {
        return result;
    }

    var kbs = Array.isArray(devicesObj.keyboards) ? devicesObj.keyboards : [];
    for (var i = 0; i < kbs.length; i++) {
        if (isPhysicalKeyboard(kbs[i])) {
            result.physicalKeyboardCount++;
            result.keyboards.push(String(kbs[i].name || ""));
        }
    }

    var mice = Array.isArray(devicesObj.mice) ? devicesObj.mice : [];
    for (var j = 0; j < mice.length; j++) {
        if (isPhysicalPointer(mice[j])) {
            result.physicalPointerCount++;
            result.pointers.push(String(mice[j].name || ""));
        }
    }

    result.hardwareInputAttached = (result.physicalKeyboardCount > 0 || result.physicalPointerCount > 0);
    return result;
}

function resolveEffectiveProfile(configuredProfile, autoSwitch, overrideMode, hardwareInputAttached, keepTabletGestures, tabletTargetMode) {
    var cfg = String(configuredProfile || "desktop");
    var ov = String(overrideMode || "auto");
    var target = (String(tabletTargetMode || "windowed") === "laptop") ? "laptop" : "windowed";
    var isTabletDevice = (cfg === "tablet");
    var isConverged = (isTabletDevice && autoSwitch !== false && !!hardwareInputAttached && ov === "auto");
    var effective = cfg;

    if (ov === "tablet" || ov === "desktop" || ov === "laptop") {
        effective = ov;
    } else if (isConverged) {
        effective = (target === "laptop") ? "laptop" : "tablet";
    }

    return {
        effectiveProfile: effective,
        isTabletDevice: isTabletDevice,
        isConverged: isConverged,
        convergedToLaptop: isTabletDevice && effective === "laptop",
        convergedToWindowed: isConverged && target === "windowed",
        keepTabletGestures: isTabletDevice && (keepTabletGestures !== false)
    };
}
