.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "Strings.js" as Strings
.import "ListUtil.js" as ListUtil

// Pure model for the in-shell Keybind & Gesture Cheat-Sheet Overlay (P2-2).
// Dynamically formats Config.tablet.gestures, Config.bar.hotCorners, launcher
// slash-prefixes (+ customCommands), and default Hyprland keybinds.

var DEFAULT_KEYBINDS = [
    { chord: "SUPER + SPACE", action: "launcher open apps", labelKey: "help.bind.launcher" },
    { chord: "SUPER + PERIOD", action: "launcher open emoji", labelKey: "help.bind.emoji" },
    { chord: "SUPER + V", action: "panel toggle clipboard", labelKey: "help.bind.clipboard" },
    { chord: "SUPER + N", action: "panel toggle notifications", labelKey: "help.bind.notifications" },
    { chord: "SUPER + A", action: "panel toggle control-center", labelKey: "help.bind.controlCenter" },
    { chord: "SUPER + SLASH", action: "panel toggle help", labelKey: "help.bind.help" },
    { chord: "SUPER + L", action: "session lock", labelKey: "help.bind.lock" },
    { chord: "SUPER + TAB", action: "switcher next", labelKey: "help.bind.switcherNext" },
    { chord: "SUPER + SHIFT + TAB", action: "switcher prev", labelKey: "help.bind.switcherPrev" },
    { chord: "SUPER_L (release)", action: "switcher confirm", labelKey: "help.bind.switcherConfirm" },
    { chord: "SUPER + F", action: "window maximize", labelKey: "help.bind.maximize" },
    { chord: "SUPER + R", action: "window float", labelKey: "help.bind.float" },
    { chord: "SUPER + S", action: "window split", labelKey: "help.bind.split" },
    { chord: "SUPER + Backslash", action: "slideover toggle", labelKey: "help.bind.slideover" },
    { chord: "Print", action: "screenshot region", labelKey: "help.bind.screenshotRegion" },
    { chord: "SHIFT + Print", action: "screenshot annotate", labelKey: "help.bind.screenshotAnnotate" },
    { chord: "SUPER + Print", action: "screenshot fullscreen", labelKey: "help.bind.screenshotFullscreen" },
    { chord: "SUPER + ALT + R", action: "recorder toggle", labelKey: "help.bind.recorder" },
    { chord: "XF86AudioRaiseVolume", action: "audio up", labelKey: "help.bind.audioUp" },
    { chord: "XF86AudioLowerVolume", action: "audio down", labelKey: "help.bind.audioDown" },
    { chord: "XF86AudioMute", action: "audio mute", labelKey: "help.bind.audioMute" },
    { chord: "XF86AudioMicMute", action: "audio mic-mute", labelKey: "help.bind.audioMicMute" },
    { chord: "XF86MonBrightnessUp", action: "brightness up", labelKey: "help.bind.brightnessUp" },
    { chord: "XF86MonBrightnessDown", action: "brightness down", labelKey: "help.bind.brightnessDown" },
    { chord: "XF86AudioPlay", action: "media toggle", labelKey: "help.bind.mediaToggle" },
    { chord: "XF86AudioNext", action: "media next", labelKey: "help.bind.mediaNext" },
    { chord: "XF86AudioPrev", action: "media prev", labelKey: "help.bind.mediaPrev" }
];

var GESTURE_SLOTS = [
    { key: "swipe3Up", labelKey: "help.gesture.swipe3Up" },
    { key: "swipe3Down", labelKey: "help.gesture.swipe3Down" },
    { key: "swipe3Left", labelKey: "help.gesture.swipe3Left" },
    { key: "swipe3Right", labelKey: "help.gesture.swipe3Right" },
    { key: "swipe4Up", labelKey: "help.gesture.swipe4Up" },
    { key: "swipe4Down", labelKey: "help.gesture.swipe4Down" },
    { key: "edgeLeft", labelKey: "help.gesture.edgeLeft" },
    { key: "edgeRight", labelKey: "help.gesture.edgeRight" },
    { key: "edgeTop", labelKey: "help.gesture.edgeTop" },
    { key: "edgeBottom", labelKey: "help.gesture.edgeBottom" },
    { key: "bottomLeftCorner", labelKey: "help.gesture.bottomLeftCorner" },
    { key: "bottomRightCorner", labelKey: "help.gesture.bottomRightCorner" }
];

var CORNER_SLOTS = [
    { key: "topLeft", labelKey: "help.corner.topLeft" },
    { key: "topRight", labelKey: "help.corner.topRight" },
    { key: "bottomLeft", labelKey: "help.corner.bottomLeft" },
    { key: "bottomRight", labelKey: "help.corner.bottomRight" }
];

function _isDisabledBinding(val) {
    if (val === undefined || val === null) return true;
    var s = String(val).trim().toLowerCase();
    return s === "" || s === "none" || s === "disabled";
}

function buildKeybinds(locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    var out = [];
    for (var i = 0; i < DEFAULT_KEYBINDS.length; i++) {
        var b = DEFAULT_KEYBINDS[i];
        out.push({
            key: b.chord,
            description: Strings.t(b.labelKey, loc),
            detail: b.action
        });
    }
    return out;
}

function buildGestures(gesturesObj, locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    var g = (gesturesObj && typeof gesturesObj === "object") ? gesturesObj : {};
    var out = [];
    for (var i = 0; i < GESTURE_SLOTS.length; i++) {
        var slot = GESTURE_SLOTS[i];
        var binding = g[slot.key];
        if (_isDisabledBinding(binding)) continue;
        out.push({
            key: Strings.t(slot.labelKey, loc),
            description: String(binding).trim(),
            detail: slot.key
        });
    }
    return out;
}

function buildHotCorners(hotCornersObj, locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    var hc = (hotCornersObj && typeof hotCornersObj === "object") ? hotCornersObj : {};
    var out = [];
    for (var i = 0; i < CORNER_SLOTS.length; i++) {
        var slot = CORNER_SLOTS[i];
        var binding = hc[slot.key];
        if (_isDisabledBinding(binding)) continue;
        out.push({
            key: Strings.t(slot.labelKey, loc),
            description: String(binding).trim(),
            detail: slot.key
        });
    }
    return out;
}

function buildLauncherPrefixes(launcherObj, locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    var lcfg = (launcherObj && typeof launcherObj === "object") ? launcherObj : {};
    var out = [
        { key: "text", description: Strings.t("help.launcher.apps", loc), detail: "" },
        { key: "/emo", description: Strings.t("help.launcher.emo", loc), detail: "" },
        { key: "/svc", description: Strings.t("help.launcher.svc", loc), detail: "" }
    ];
    var snippets = ListUtil.isListLike(lcfg.snippets) ? ListUtil.toArray(lcfg.snippets) : [];
    if (snippets.length > 0) {
        out.push({ key: "/snip", description: Strings.t("help.launcher.snip", loc), detail: "" });
    }
    out.push({ key: "=expr", description: Strings.t("help.launcher.calc", loc), detail: "" });

    var custom = (lcfg.customCommands && typeof lcfg.customCommands === "object") ? lcfg.customCommands : {};
    var customKeys = Object.keys(custom).sort();
    for (var i = 0; i < customKeys.length; i++) {
        var p = customKeys[i];
        var spec = custom[p];
        var label = "";
        if (typeof spec === "string") {
            label = spec;
        } else if (spec && typeof spec === "object") {
            label = String(spec.label || spec.description || spec.title || spec.cmd || spec.command || "");
        }
        out.push({
            key: p.charAt(0) === "/" ? p : ("/" + p),
            description: label || Strings.t("help.launcher.custom", loc),
            detail: p
        });
    }
    return out;
}

function buildSections(configObj, locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    var cfg = (configObj && typeof configObj === "object") ? configObj : {};
    var tablet = (cfg.tablet && typeof cfg.tablet === "object") ? cfg.tablet : {};
    var bar = (cfg.bar && typeof cfg.bar === "object") ? cfg.bar : {};
    var hotCorners = (bar.hotCorners && typeof bar.hotCorners === "object") ? bar.hotCorners : {};
    var delayMs = (typeof hotCorners.delayMs === "number" && isFinite(hotCorners.delayMs))
        ? Math.max(0, Math.round(hotCorners.delayMs))
        : 150;

    return {
        keybinds: {
            id: "keybinds",
            title: Strings.t("helpSectionKeybinds", loc),
            subtitle: "",
            items: buildKeybinds(loc)
        },
        gestures: {
            id: "gestures",
            title: Strings.t("helpSectionGestures", loc),
            subtitle: "",
            items: buildGestures(tablet.gestures, loc)
        },
        hotCorners: {
            id: "hotCorners",
            title: Strings.t("helpSectionHotCorners", loc),
            subtitle: Strings.t("helpHotCornerDelay", loc, { ms: delayMs }),
            items: buildHotCorners(hotCorners, loc)
        },
        launcher: {
            id: "launcher",
            title: Strings.t("helpSectionLauncher", loc),
            subtitle: "",
            items: buildLauncherPrefixes(cfg.launcher, loc)
        }
    };
}
