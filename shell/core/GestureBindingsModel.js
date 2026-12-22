.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "FileIO.js" as FileIO

// Pure gesture & 4-corner hot-corner binding resolution model (C6).
// Defaults and shorthands are loaded from shell/data/gestures.json (single source
// of truth shared with Nix Home Manager modules).

var _RAW_DATA = FileIO.readJson(Qt.resolvedUrl("../data/gestures.json"));
var _DATA = (_RAW_DATA && typeof _RAW_DATA === "object") ? _RAW_DATA : {};

var DEFAULT_HOT_CORNERS = (_DATA.defaultHotCorners && typeof _DATA.defaultHotCorners === "object")
    ? _DATA.defaultHotCorners
    : {};

var DEFAULT_TABLET_GESTURES = (_DATA.defaultTabletGestures && typeof _DATA.defaultTabletGestures === "object")
    ? _DATA.defaultTabletGestures
    : {};

var _HOT_CORNER_SHORTHANDS = (function() {
    var out = {};
    var src = (_DATA.shorthands && typeof _DATA.shorthands === "object") ? _DATA.shorthands : {};
    var keys = Object.keys(src);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i].toLowerCase();
        var val = String(src[keys[i]] || "").trim();
        if (!val) continue;
        var parts = val.split(/\s+/);
        out[k] = {
            target: parts[0] || "",
            args: parts.slice(1)
        };
    }
    return out;
})();

function getShorthands() {
    var out = {};
    var keys = Object.keys(_HOT_CORNER_SHORTHANDS);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        var sh = _HOT_CORNER_SHORTHANDS[k];
        out[k] = sh.target + (sh.args.length > 0 ? (" " + sh.args.join(" ")) : "");
    }
    return out;
}

function resolveHotCorners(hotCornersConfig) {
    var cfg = (hotCornersConfig && typeof hotCornersConfig === "object") ? hotCornersConfig : {};
    var out = {};
    var keys = Object.keys(DEFAULT_HOT_CORNERS);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        out[k] = typeof cfg[k] === "string" ? cfg[k] : DEFAULT_HOT_CORNERS[k];
    }
    return out;
}

function resolveTabletGestures(gesturesConfig) {
    var cfg = (gesturesConfig && typeof gesturesConfig === "object") ? gesturesConfig : {};
    var out = {};
    var keys = Object.keys(DEFAULT_TABLET_GESTURES);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        out[k] = typeof cfg[k] === "string" ? cfg[k] : DEFAULT_TABLET_GESTURES[k];
    }
    return out;
}

function resolveAction(bindingStr) {
    var raw = String(bindingStr === undefined || bindingStr === null ? "" : bindingStr).trim();
    if (raw.length === 0 || raw.toLowerCase() === "none") {
        return {
            kind: "none",
            raw: "",
            command: "",
            target: "",
            args: []
        };
    }

    if (raw.indexOf("exec:") === 0) {
        var cmd = raw.slice(5).trim();
        if (cmd.length === 0) {
            return {
                kind: "none",
                raw: "",
                command: "",
                target: "",
                args: []
            };
        }
        return {
            kind: "exec",
            raw: raw,
            command: cmd,
            target: "",
            args: []
        };
    }

    var lower = raw.toLowerCase();
    if (Object.prototype.hasOwnProperty.call(_HOT_CORNER_SHORTHANDS, lower)) {
        var sh = _HOT_CORNER_SHORTHANDS[lower];
        var shArgs = sh.args.slice();
        return {
            kind: "ipc",
            raw: raw,
            command: sh.target + (shArgs.length > 0 ? (" " + shArgs.join(" ")) : ""),
            target: sh.target,
            args: shArgs
        };
    }

    var parts = raw.split(/\s+/);
    var target = parts[0] || "";
    var args = parts.slice(1);
    return {
        kind: "ipc",
        raw: raw,
        command: target + (args.length > 0 ? (" " + args.join(" ")) : ""),
        target: target,
        args: args
    };
}

function toHyprgrassCommand(bindingStr, ctlPrefix) {
    var act = resolveAction(bindingStr);
    if (act.kind === "none") return "";
    if (act.kind === "exec") return act.command;
    var ctl = String(ctlPrefix || "pale-flint-ctl").trim();
    return ctl + " " + act.command;
}
