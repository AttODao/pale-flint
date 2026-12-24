.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

var KNOWN_BAR_MODULES = [
    "launcher",
    "workspaces",
    "windowTitle",
    "clock",
    "attosJobs",
    "recording",
    "privacy",
    "mpris",
    "tailscale",
    "tray",
    "notifications",
    "systemCluster",
    "sysmon",
    "clipboard",
    "brightness",
    "osk",
    "windowedBadge",
    "power"
];

var KNOWN_MODULES = KNOWN_BAR_MODULES;

var DEFAULT_LEFT = ["launcher", "workspaces", "windowTitle"];
var DEFAULT_CENTER = ["clock"];
var DEFAULT_RIGHT = [
    "mpris",
    "recording",
    "tailscale",
    "tray",
    "privacy",
    "notifications",
    "systemCluster",
    "power"
];

var DEFAULT_TABLET_FULLSCREEN_LEFT = ["launcher", "windowTitle"];
var DEFAULT_TABLET_FULLSCREEN_CENTER = ["clock"];
var DEFAULT_TABLET_FULLSCREEN_RIGHT = ["windowedBadge", "osk", "privacy", "systemCluster"];

var DEFAULT_TABLET_WINDOWED_LEFT = ["launcher", "workspaces", "windowTitle"];
var DEFAULT_TABLET_WINDOWED_CENTER = ["clock"];
var DEFAULT_TABLET_WINDOWED_RIGHT = ["windowedBadge", "osk", "privacy", "systemCluster"];

function defaultSlotsForProfile(isTabletFullscreen, isTabletWindowed) {
    if (isTabletFullscreen) {
        return {
            left: DEFAULT_TABLET_FULLSCREEN_LEFT,
            center: DEFAULT_TABLET_FULLSCREEN_CENTER,
            right: DEFAULT_TABLET_FULLSCREEN_RIGHT
        };
    }
    if (isTabletWindowed) {
        return {
            left: DEFAULT_TABLET_WINDOWED_LEFT,
            center: DEFAULT_TABLET_WINDOWED_CENTER,
            right: DEFAULT_TABLET_WINDOWED_RIGHT
        };
    }
    return {
        left: DEFAULT_LEFT,
        center: DEFAULT_CENTER,
        right: DEFAULT_RIGHT
    };
}

var _ALIASES = {
    "active-window": "windowTitle",
    "window-title": "windowTitle",
    "attos-jobs": "attosJobs",
    "system-cluster": "systemCluster",
    "control-center": "systemCluster",
    "network": "systemCluster",
    "audio": "systemCluster",
    "battery": "systemCluster",
    "windowed-badge": "windowedBadge"
};

function normalizeModuleId(raw) {
    var s = String(raw || "").trim();
    if (s.length === 0) return "";
    if (s.indexOf("custom:") === 0) return s;
    if (Object.prototype.hasOwnProperty.call(_ALIASES, s)) {
        return _ALIASES[s];
    }
    return s;
}

function _toNameSet(names) {
    var set = {};
    if (ListUtil.isListLike(names)) {
        for (var i = 0; i < names.length; i++) {
            var n = String(names[i] || "").trim();
            if (n.length > 0) set[n] = true;
        }
    } else if (names && typeof names === "object") {
        for (var k in names) {
            if (Object.prototype.hasOwnProperty.call(names, k)) {
                var key = String(k || "").trim();
                if (key.length > 0) set[key] = true;
            }
        }
    }
    return set;
}

function resolveSlotModules(configuredList, fallbackList, customModuleNames, options) {
    var cfgArr = ListUtil.toArray(configuredList);
    var source = cfgArr.length > 0 ? cfgArr : ListUtil.toArray(fallbackList);
    var customSet = _toNameSet(customModuleNames);
    var isTabletFullscreen = !!(options && options.isTabletFullscreen === true);

    var knownSet = {};
    for (var i = 0; i < KNOWN_BAR_MODULES.length; i++) {
        knownSet[KNOWN_BAR_MODULES[i]] = true;
    }

    var out = [];
    var seen = {};
    for (var j = 0; j < source.length; j++) {
        var norm = normalizeModuleId(source[j]);
        if (norm.length === 0) continue;

        if (isTabletFullscreen && norm === "workspaces") {
            continue;
        }

        if (norm.indexOf("custom:") === 0) {
            var customName = norm.slice(7).trim();
            if (customName.length === 0 || !customSet[customName]) continue;
            var canonicalCustom = "custom:" + customName;
            if (!seen[canonicalCustom]) {
                seen[canonicalCustom] = true;
                out.push(canonicalCustom);
            }
            continue;
        }

        if (!knownSet[norm]) continue;
        if (!seen[norm]) {
            seen[norm] = true;
            out.push(norm);
        }
    }
    return out;
}

function formatCustomOutput(rawText, formatStr, maxLen) {
    var cleaned = String(rawText || "").replace(/\r?\n/g, " ").replace(/\s+/g, " ").trim();
    var fmt = (typeof formatStr === "string" && formatStr.length > 0) ? formatStr : "{text}";
    var result = "";
    if (cleaned.length === 0) {
        if (fmt === "{text}") return "";
        result = fmt.replace(/\{text\}/g, "").trim();
    } else if (fmt.indexOf("{text}") !== -1) {
        result = fmt.replace(/\{text\}/g, cleaned).trim();
    } else {
        result = (fmt + " " + cleaned).trim();
    }

    var limit = (typeof maxLen === "number" && !isNaN(maxLen) && maxLen > 0)
        ? Math.floor(maxLen)
        : 40;
    if (result.length > limit) {
        if (limit <= 1) return result.slice(0, limit);
        return result.slice(0, limit - 1).trim() + "…";
    }
    return result;
}

function classifyTopEdgePull(x, width, dy, rightRatio) {
    var pull = Number(dy || 0);
    if (pull < 12) {
        return "none";
    }
    if (pull < 28) {
        return "bar-peek";
    }
    var ratio = (typeof rightRatio === "number" && !isNaN(rightRatio) && rightRatio > 0 && rightRatio < 1)
        ? rightRatio
        : 0.28;
    var w = Number(width || 0);
    var px = Number(x || 0);
    if (w > 0 && px >= w * (1 - ratio)) {
        return "quick-settings";
    }
    return "notifications";
}

function computeIslandDrop(isTablet) {
    return isTablet ? 6 : 5;
}

function shouldShowSparklines(viewportWidth, isPortrait) {
    if (isPortrait === true) return false;
    var w = Number(viewportWidth);
    if (!isFinite(w) || w <= 0) return true;
    return w >= 1100;
}

function computeIslandWidth(viewportWidth, hasMedia, isTablet) {
    var w = Number(viewportWidth);
    var base = hasMedia ? (isTablet ? 420 : 400) : (isTablet ? 220 : 200);
    if (!isFinite(w) || w <= 0) return base;
    if (!hasMedia && w < 700) {
        var narrowNoMedia = Math.max(84, Math.floor(w * 0.16));
        return Math.min(base, narrowNoMedia);
    }
    if (!hasMedia && w < 1000) {
        var midNoMedia = Math.max(150, Math.floor(w * 0.20));
        return Math.min(base, midNoMedia);
    }
    var maxAllowed = Math.max(160, Math.floor(w * 0.44));
    return Math.max(160, Math.min(base, maxAllowed));
}

function computeOverhangMaskRect(viewportWidth, barHeight, islandWidth, islandDrop, barAtBottom) {
    var w = Math.max(0, Math.round(Number(viewportWidth) || 0));
    var bh = Math.max(0, Math.round(Number(barHeight) || 0));
    var drop = Math.max(0, Math.round(Number(islandDrop) || 0));
    var iw = Math.max(0, Math.min(w, Math.round(Number(islandWidth) || 0)));
    var ix = Math.round((w - iw) / 2);
    var overhangH = drop > 0 ? (drop + 2) : 0;
    return {
        barRect: {
            x: 0,
            y: barAtBottom ? overhangH : 0,
            width: w,
            height: bh
        },
        islandRect: {
            x: ix,
            y: barAtBottom ? 0 : bh,
            width: iw,
            height: overhangH
        }
    };
}

// Non-game shell maximization on tablet ALWAYS uses Hyprland internal=1, client=0
// so WlrLayer.Top surfaces (NavBar, FreeformStashTab, SlideOverBar) and floating /
// Slide Over windows stay visible above maximized apps. True fullscreen
// (internal=2) is reserved for explicit client/manual fullscreen and
// contentType === "game" windows via TabletWindowPolicy.wantsTrueFullscreen().
function shouldUseTrueFullscreen(_isTabletFullscreen, _tabletAlwaysVisible, _tabletReserveSpace) {
    return false;
}

function ensureTabletDeviceRightModules(modules, isTabletDevice) {
    var out = ListUtil.toArray(modules).slice();
    if (!isTabletDevice) return out;
    var required = ["windowedBadge", "osk"];
    for (var i = required.length - 1; i >= 0; i--) {
        if (out.indexOf(required[i]) === -1) {
            out.unshift(required[i]);
        }
    }
    return out;
}

function computeStatusBarState(opts) {
    var o = (opts && typeof opts === "object") ? opts : {};
    var showBar = o.showBar !== false;
    var isTabletFullscreen = !!o.isTabletFullscreen;
    var isHomeVisible = !!o.isHomeVisible;
    var tabletPeekActive = !!o.tabletPeekActive;
    var anyShadeOpen = !!o.anyShadeOpen;
    var tabletAlwaysVisible = !!o.tabletAlwaysVisible;
    var tabletReserveSpace = o.tabletReserveSpace !== false;
    var gameModeActive = !!o.gameModeActive;
    var gameModeSuppressTouch = !!o.gameModeSuppressTouch;
    var trueFullscreenActive = !!o.trueFullscreenActive;
    var barHeight = (typeof o.barHeight === "number" && o.barHeight > 0) ? o.barHeight : 40;

    if (isTabletFullscreen && tabletAlwaysVisible && !gameModeActive && !trueFullscreenActive) {
        return {
            autoHidden: false,
            visible: showBar,
            exclusiveZone: (showBar && !isHomeVisible && tabletReserveSpace) ? barHeight : 0,
            overlayLayer: anyShadeOpen || tabletPeekActive,
            triggerVisible: false
        };
    }

    var autoHidden = isTabletFullscreen && !isHomeVisible && !tabletPeekActive && !anyShadeOpen;
    var visible = showBar && !autoHidden;
    var exclusiveZone = isTabletFullscreen ? 0 : (visible ? barHeight : 0);
    var overlayLayer = isTabletFullscreen && (tabletPeekActive || anyShadeOpen);
    var triggerVisible = showBar && isTabletFullscreen && !isHomeVisible && !tabletPeekActive && !anyShadeOpen && !gameModeSuppressTouch;

    return {
        autoHidden: autoHidden,
        visible: visible,
        exclusiveZone: exclusiveZone,
        overlayLayer: overlayLayer,
        triggerVisible: triggerVisible
    };
}
