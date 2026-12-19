.pragma library

// Pure gesture & 4-corner hot-corner binding resolution model (C6).

var DEFAULT_HOT_CORNERS = {
    topLeft: "launcher",
    topRight: "none",
    bottomLeft: "none",
    bottomRight: "none"
};

var DEFAULT_TABLET_GESTURES = {
    swipe3Up: "panel toggle recents",
    swipe3Down: "home show",
    swipe3Left: "workspace next",
    swipe3Right: "workspace prev",
    swipe4Up: "panel toggle launcher",
    swipe4Down: "dock peek",
    edgeLeft: "panel toggle notifications",
    edgeRight: "panel toggle quick-settings",
    edgeTop: "bar peek",
    edgeBottom: "home show",
    bottomLeftCorner: "none",
    bottomRightCorner: "note toggle"
};

var _HOT_CORNER_SHORTHANDS = {
    "launcher": { target: "launcher", args: ["open", "apps"] },
    "recents": { target: "panel", args: ["toggle", "recents"] },
    "control-center": { target: "panel", args: ["toggle", "control-center"] },
    "notifications": { target: "panel", args: ["toggle", "notifications"] },
    "quick-settings": { target: "panel", args: ["toggle", "quick-settings"] },
    "clipboard": { target: "panel", args: ["toggle", "clipboard"] },
    "home": { target: "home", args: ["show"] },
    "dock": { target: "dock", args: ["peek"] },
    "bar": { target: "bar", args: ["peek"] },
    "note": { target: "note", args: ["toggle"] },
    "quick-note": { target: "note", args: ["toggle"] },
    "settings": { target: "panel", args: ["toggle", "settings"] }
};

function resolveHotCorners(hotCornersConfig) {
    var cfg = (hotCornersConfig && typeof hotCornersConfig === "object") ? hotCornersConfig : {};
    return {
        topLeft: typeof cfg.topLeft === "string" ? cfg.topLeft : DEFAULT_HOT_CORNERS.topLeft,
        topRight: typeof cfg.topRight === "string" ? cfg.topRight : DEFAULT_HOT_CORNERS.topRight,
        bottomLeft: typeof cfg.bottomLeft === "string" ? cfg.bottomLeft : DEFAULT_HOT_CORNERS.bottomLeft,
        bottomRight: typeof cfg.bottomRight === "string" ? cfg.bottomRight : DEFAULT_HOT_CORNERS.bottomRight
    };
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
