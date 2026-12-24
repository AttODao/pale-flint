.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "HyprlandLua.js" as HyprlandLua

// Dual-mode Hyprland compatibility helpers:
// - Runtime IPC mode detection (Hyprland 0.55+ Lua provider / 0.57+ Lua-only vs classic Hyprlang)
// - Active layout detection & layout-aware Split View command builders (scrolling, dwindle, master)
// - Decoration option snapshot parsing & non-clobbering restore formatting
// Kept free of Qt/Quickshell imports so qmltestrunner can test every helper offscreen.

var DECORATION_KEYS = [
    "general:gaps_in",
    "general:gaps_out",
    "general:border_size",
    "decoration:rounding"
];

function normalizeIpcMode(mode) {
    var m = (mode === null || mode === undefined) ? "" : String(mode).trim().toLowerCase();
    if (m === "legacy" || m === "hyprlang" || m === "classic" || m === "conf") {
        return "legacy";
    }
    return "lua";
}

function parseEvalProbe(exitCode, stdout) {
    var code = Number(exitCode);
    var text = (stdout === null || stdout === undefined) ? "" : String(stdout).trim();
    if (code === 0 && text === "ok") {
        return "lua";
    }
    return "legacy";
}

function parseVersionJson(rawJson) {
    var empty = { valid: false, raw: "", major: 0, minor: 0, patch: 0, supportsLua: false, requiresLua: false };
    if (rawJson === null || rawJson === undefined) return empty;
    var text = String(rawJson).trim();
    if (!text) return empty;
    var obj = null;
    try {
        obj = JSON.parse(text);
    } catch (e) {
        return empty;
    }
    if (!obj || typeof obj !== "object") return empty;
    var raw = String(obj.version || obj.tag || "").trim();
    var match = /v?(\d+)\.(\d+)(?:\.(\d+))?/.exec(raw);
    if (!match) {
        return { valid: false, raw: raw, major: 0, minor: 0, patch: 0, supportsLua: false, requiresLua: false };
    }
    var major = parseInt(match[1], 10);
    var minor = parseInt(match[2], 10);
    var patch = match[3] ? parseInt(match[3], 10) : 0;
    return {
        valid: true,
        raw: raw,
        major: major,
        minor: minor,
        patch: patch,
        supportsLua: (major > 0 || minor >= 55),
        requiresLua: (major > 0 || minor >= 57)
    };
}

function detectIpcModeFromProbe(evalExitCode, evalStdout, versionJson) {
    var text = (evalStdout === null || evalStdout === undefined) ? "" : String(evalStdout).trim();
    if (Number(evalExitCode) === 0 && text === "ok") {
        return "lua";
    }
    if (text.indexOf("eval is only supported") !== -1 || text.indexOf("unknown request") !== -1) {
        return "legacy";
    }
    var ver = parseVersionJson(versionJson);
    if (ver.valid) {
        return ver.requiresLua ? "lua" : "legacy";
    }
    return "legacy";
}

function normalizeLayoutName(raw) {
    var s = (raw === null || raw === undefined) ? "" : String(raw).trim().toLowerCase();
    if (!s) return "dwindle";
    if (s === "scrolling" || s === "dwindle" || s === "master") {
        return s;
    }
    return s;
}

function parseOptionValue(rawJson) {
    if (rawJson === null || rawJson === undefined) return { valid: false };
    var text = String(rawJson).trim();
    if (!text) return { valid: false };
    var obj = null;
    try {
        obj = JSON.parse(text);
    } catch (e) {
        return { valid: false };
    }
    if (!obj || typeof obj !== "object") return { valid: false };
    if (Object.prototype.hasOwnProperty.call(obj, "str") && obj.str !== null && obj.str !== undefined) {
        return { valid: true, kind: "str", value: String(obj.str) };
    }
    if (Object.prototype.hasOwnProperty.call(obj, "css") && obj.css !== null && obj.css !== undefined
            && String(obj.css).trim() !== "") {
        return { valid: true, kind: "css", value: String(obj.css) };
    }
    if (Object.prototype.hasOwnProperty.call(obj, "custom") && obj.custom !== null && obj.custom !== undefined
            && String(obj.custom).trim() !== "") {
        return { valid: true, kind: "custom", value: String(obj.custom) };
    }
    if (Object.prototype.hasOwnProperty.call(obj, "int") && typeof obj.int === "number" && isFinite(obj.int)) {
        return { valid: true, kind: "int", value: Math.round(obj.int) };
    }
    if (Object.prototype.hasOwnProperty.call(obj, "bool") && typeof obj.bool === "boolean") {
        return { valid: true, kind: "bool", value: obj.bool };
    }
    if (Object.prototype.hasOwnProperty.call(obj, "float") && typeof obj.float === "number" && isFinite(obj.float)) {
        return { valid: true, kind: "float", value: obj.float };
    }
    return { valid: false };
}

function parseLayoutOptionJson(rawJson) {
    var parsed = parseOptionValue(rawJson);
    if (!parsed.valid || parsed.kind !== "str") {
        return "";
    }
    var val = String(parsed.value).trim();
    if (!val) return "";
    return normalizeLayoutName(val);
}

function parseCssGap(raw) {
    if (raw === null || raw === undefined) return null;
    var sides = HyprlandLua._parseCssGapSides(raw);
    if (!sides) return null;
    if (sides.top === sides.right && sides.top === sides.bottom && sides.top === sides.left) {
        return { type: "int", value: sides.top };
    }
    return { type: "sides", top: sides.top, right: sides.right, bottom: sides.bottom, left: sides.left };
}

function parseRounding(raw) {
    if (raw === null || raw === undefined) return null;
    if (typeof raw === "number" && isFinite(raw)) {
        return { type: "int", value: Math.round(raw) };
    }
    if (typeof raw === "object") {
        if (raw.type === "int" && isFinite(Number(raw.value))) {
            return { type: "int", value: Math.round(Number(raw.value)) };
        }
        if (raw.top_left !== undefined || raw.top_right !== undefined
                || raw.bottom_left !== undefined || raw.bottom_right !== undefined) {
            return {
                type: "corners",
                top_left: Math.round(Number(raw.top_left || 0)),
                top_right: Math.round(Number(raw.top_right || 0)),
                bottom_left: Math.round(Number(raw.bottom_left || 0)),
                bottom_right: Math.round(Number(raw.bottom_right || 0))
            };
        }
        return null;
    }
    var s = String(raw).trim();
    if (!s) return null;
    if (/^-?\d+$/.test(s)) {
        return { type: "int", value: Math.round(Number(s)) };
    }
    var parts = s.split(/\s+/);
    if (parts.length === 4) {
        var nums = [];
        for (var i = 0; i < 4; i++) {
            var v = Number(parts[i]);
            if (!isFinite(v)) return null;
            nums.push(Math.round(v));
        }
        return {
            type: "corners",
            top_left: nums[0],
            top_right: nums[1],
            bottom_left: nums[2],
            bottom_right: nums[3]
        };
    }
    return null;
}

function extractDecorationOption(key, rawJson) {
    var parsed = parseOptionValue(rawJson);
    if (!parsed.valid) return { valid: false, shortKey: "", value: null };
    if (key === "general:gaps_in") {
        var gi = parseCssGap(parsed.value);
        return gi ? { valid: true, shortKey: "gaps_in", value: gi } : { valid: false, shortKey: "gaps_in", value: null };
    }
    if (key === "general:gaps_out") {
        var go = parseCssGap(parsed.value);
        return go ? { valid: true, shortKey: "gaps_out", value: go } : { valid: false, shortKey: "gaps_out", value: null };
    }
    if (key === "general:border_size") {
        if (parsed.kind === "int" && isFinite(parsed.value)) {
            return { valid: true, shortKey: "border_size", value: { type: "int", value: Math.round(parsed.value) } };
        }
        return { valid: false, shortKey: "border_size", value: null };
    }
    if (key === "decoration:rounding") {
        var rd = parseRounding(parsed.value);
        return rd ? { valid: true, shortKey: "rounding", value: rd } : { valid: false, shortKey: "rounding", value: null };
    }
    return { valid: false, shortKey: "", value: null };
}

function formatConfGap(gap) {
    if (!gap) return null;
    if (typeof gap === "object" && gap.type === "int" && isFinite(Number(gap.value))) {
        return String(Math.round(Number(gap.value)));
    }
    var parsed = (typeof gap === "object" && gap.type === "sides") ? gap : parseCssGap(gap);
    if (!parsed) return null;
    if (parsed.type === "int") {
        return String(parsed.value);
    }
    return parsed.top + " " + parsed.right + " " + parsed.bottom + " " + parsed.left;
}

function formatLuaDecorationConfig(snapshot) {
    return HyprlandLua.tabletLayoutStyle(false, snapshot);
}

function formatLegacyDecorationBatch(gapless, snapshot) {
    if (gapless) {
        return "keyword general:gaps_in 0 ; keyword general:gaps_out 0 ; keyword general:border_size 0 ; keyword decoration:rounding 0";
    }
    if (!snapshot || typeof snapshot !== "object") {
        return "";
    }
    var cmds = [];
    if (Object.prototype.hasOwnProperty.call(snapshot, "gaps_in")) {
        var gi = formatConfGap(snapshot.gaps_in);
        if (gi !== null) cmds.push("keyword general:gaps_in " + gi);
    }
    if (Object.prototype.hasOwnProperty.call(snapshot, "gaps_out")) {
        var go = formatConfGap(snapshot.gaps_out);
        if (go !== null) cmds.push("keyword general:gaps_out " + go);
    }
    if (Object.prototype.hasOwnProperty.call(snapshot, "border_size")) {
        var bsRaw = (snapshot.border_size && typeof snapshot.border_size === "object")
            ? snapshot.border_size.value
            : snapshot.border_size;
        if (bsRaw !== null && bsRaw !== undefined && isFinite(Number(bsRaw))) {
            cmds.push("keyword general:border_size " + String(Math.round(Number(bsRaw))));
        }
    }
    if (Object.prototype.hasOwnProperty.call(snapshot, "rounding")) {
        var rdRaw = snapshot.rounding;
        var rd = parseRounding(rdRaw);
        if (rd && rd.type === "int") {
            cmds.push("keyword decoration:rounding " + String(rd.value));
        }
    }
    return cmds.join(" ; ");
}

function tabletStyleCommand(gapless, snapshot, mode) {
    var m = normalizeIpcMode(mode);
    if (m === "legacy") {
        var batch = formatLegacyDecorationBatch(!!gapless, snapshot);
        return batch ? { mode: "legacy", argv: ["hyprctl", "--batch", batch] } : null;
    }
    var expr = HyprlandLua.tabletLayoutStyle(!!gapless, snapshot);
    return expr ? { mode: "lua", argv: ["hyprctl", "eval", expr] } : null;
}

function _shortDir(direction) {
    var dir = (direction === null || direction === undefined) ? "" : String(direction);
    if (dir === "left") return "l";
    if (dir === "right") return "r";
    if (dir === "up") return "u";
    if (dir === "down") return "d";
    return "";
}

function _workspaceStr(workspaceId) {
    if (typeof workspaceId === "number" && isFinite(workspaceId)) {
        return String(Math.round(workspaceId));
    }
    return (workspaceId === null || workspaceId === undefined) ? "" : String(workspaceId).trim();
}

function dpms(state, monitorName, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.dpms(state, monitorName);
    }
    var st;
    if (state === "on" || state === "off" || state === "toggle") {
        st = state;
    } else {
        st = state ? "on" : "off";
    }
    var mon = (monitorName === null || monitorName === undefined) ? "" : String(monitorName).trim();
    return mon ? ("dpms " + st + " " + mon) : ("dpms " + st);
}

function focusWorkspace(workspaceId, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.focusWorkspace(workspaceId);
    }
    var ws = _workspaceStr(workspaceId);
    return ws ? ("workspace " + ws) : "";
}

function stepWorkspace(delta, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.stepWorkspace(delta);
    }
    var step = Number(delta) || 0;
    if (step === 0) return "";
    return focusWorkspace(step > 0 ? "r+1" : "r-1", "legacy");
}

function focusToplevel(address, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.focusToplevel(address);
    }
    var sel = HyprlandLua._windowSelector(address);
    return sel ? ("focuswindow " + sel) : "";
}

function moveToplevelToWorkspace(address, workspaceId, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.moveToplevelToWorkspace(address, workspaceId);
    }
    var ws = _workspaceStr(workspaceId);
    if (!ws) return "";
    var sel = HyprlandLua._windowSelector(address);
    return sel ? ("movetoworkspacesilent " + ws + "," + sel) : ("movetoworkspacesilent " + ws);
}

function closeToplevel(address, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.closeToplevel(address);
    }
    var sel = HyprlandLua._windowSelector(address);
    return sel ? ("closewindow " + sel) : "killactive";
}

function toggleFloat(address, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.toggleFloat(address);
    }
    var sel = HyprlandLua._windowSelector(address);
    return sel ? ("togglefloating " + sel) : "togglefloating";
}

function fullscreen(fsMode, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.fullscreen(fsMode);
    }
    return (fsMode === "fullscreen") ? "fullscreen 0" : "fullscreen 1";
}

function fullscreenState(internalState, clientState, address, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.fullscreenState(internalState, clientState, address);
    }
    var internalVal = isFinite(Number(internalState)) ? Math.round(Number(internalState)) : 0;
    var clientVal = isFinite(Number(clientState)) ? Math.round(Number(clientState)) : 0;
    return "fullscreenstate " + internalVal + " " + clientVal + " set";
}

function maximizeState(maximized, trueFullscreen, address, mode) {
    if (!maximized) {
        return fullscreenState(0, 0, address, mode);
    }
    return fullscreenState(trueFullscreen ? 2 : 1, trueFullscreen ? 2 : 0, address, mode);
}

function moveDirection(direction, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.moveDirection(direction);
    }
    var d = _shortDir(direction);
    return d ? ("movewindow " + d) : "";
}

function swapDirection(direction, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.swapDirection(direction);
    }
    var d = _shortDir(direction);
    return d ? ("swapwindow " + d) : "";
}

function resizeWindow(address, w, h, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.resizeWindow(address, w, h);
    }
    var rw = isFinite(Number(w)) ? Math.round(Number(w)) : 400;
    var rh = isFinite(Number(h)) ? Math.round(Number(h)) : 300;
    rw = Math.max(100, rw);
    rh = Math.max(100, rh);
    var sel = HyprlandLua._windowSelector(address);
    var base = "resizewindowpixel exact " + rw + " " + rh;
    return sel ? (base + "," + sel) : base;
}

function moveWindow(address, x, y, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.moveWindow(address, x, y);
    }
    var rx = isFinite(Number(x)) ? Math.round(Number(x)) : 0;
    var ry = isFinite(Number(y)) ? Math.round(Number(y)) : 0;
    var sel = HyprlandLua._windowSelector(address);
    var base = "movewindowpixel exact " + rx + " " + ry;
    return sel ? (base + "," + sel) : base;
}

function pinWindow(address, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.pinWindow(address);
    }
    var sel = HyprlandLua._windowSelector(address);
    return sel ? ("pin " + sel) : "pin";
}

function moveToSpecialWorkspace(address, specialName, restore, workspaceId, mode) {
    if (!address) return "";
    var name = String(specialName || "pf-stash");
    if (!restore) {
        return moveToplevelToWorkspace(address, "special:" + name, mode);
    }
    return moveToplevelToWorkspace(address, workspaceId, mode);
}

function layoutCommand(cmd, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.layoutCommand(cmd);
    }
    var s = (cmd === null || cmd === undefined) ? "" : String(cmd).trim();
    if (!s || s === "layoutmsg") return "";
    if (s.indexOf("layoutmsg ") === 0) {
        s = s.slice("layoutmsg ".length).trim();
        if (!s) return "";
    }
    return "layoutmsg " + s;
}

function sendShortcut(mods, key, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.sendShortcut(mods, key);
    }
    var m = (mods === null || mods === undefined) ? "" : String(mods);
    var k = (key === null || key === undefined) ? "" : String(key);
    if (!k) return "";
    return "sendshortcut " + m + "," + k + ",";
}

function execCmd(command, mode) {
    if (normalizeIpcMode(mode) === "lua") {
        return HyprlandLua.execCmd(command);
    }
    var cmd = (command === null || command === undefined) ? "" : String(command);
    return cmd ? ("exec " + cmd) : "";
}

function monitorKeyword(mon, targetHz) {
    if (!mon || typeof mon !== "object") return "";
    var rawOutput = (mon.name !== undefined && mon.name !== null && String(mon.name).trim() !== "")
        ? mon.name
        : mon.output;
    var output = (rawOutput === null || rawOutput === undefined) ? "" : String(rawOutput).trim();
    if (!output) return "";

    var w = Math.round(Number(mon.width || 0));
    var h = Math.round(Number(mon.height || 0));
    var hzSource = (targetHz !== undefined && targetHz !== null && targetHz !== "")
        ? targetHz
        : mon.refreshRate;
    var hz = Math.round(Number(hzSource || 0));
    var modeStr = (isFinite(w) && w > 0 && isFinite(h) && h > 0 && isFinite(hz) && hz > 0)
        ? (w + "x" + h + "@" + hz)
        : "preferred";

    var hasX = mon.x !== undefined && mon.x !== null && mon.x !== "" && isFinite(Number(mon.x));
    var hasY = mon.y !== undefined && mon.y !== null && mon.y !== "" && isFinite(Number(mon.y));
    var position = (hasX && hasY)
        ? (Math.round(Number(mon.x)) + "x" + Math.round(Number(mon.y)))
        : "auto";

    var scaleStr = "auto";
    if (mon.scale !== undefined && mon.scale !== null && mon.scale !== "") {
        var sc = Number(mon.scale);
        if (isFinite(sc) && sc > 0) {
            scaleStr = String(sc);
        }
    }

    var spec = output + "," + modeStr + "," + position + "," + scaleStr;
    if (mon.transform !== undefined && mon.transform !== null && mon.transform !== "") {
        var tr = Math.round(Number(mon.transform));
        if (isFinite(tr) && tr >= 0 && tr <= 7) {
            spec += ",transform," + String(tr);
        }
    }
    return spec;
}

function monitorCommandArgv(spec, mode) {
    var m = normalizeIpcMode(mode);
    if (typeof spec === "string") {
        var raw = spec.trim();
        if (!raw) return null;
        if (m === "legacy") {
            return ["hyprctl", "keyword", "monitor", raw];
        }
        return ["hyprctl", "eval", raw];
    }
    if (m === "legacy") {
        var kw = monitorKeyword(spec, spec ? spec.refreshRate : undefined);
        return kw ? ["hyprctl", "keyword", "monitor", kw] : null;
    }
    var expr = HyprlandLua.monitor(spec, spec ? spec.refreshRate : undefined);
    return expr ? ["hyprctl", "eval", expr] : null;
}

function normalizeOskAction(action) {
    var normalized = (action === "split") ? "toggle_split" : String(action || "toggle");
    if (normalized !== "toggle" && normalized !== "show" && normalized !== "hide"
            && normalized !== "toggle_split" && normalized !== "reset") {
        return "toggle";
    }
    return normalized;
}

function oskDispatchExpr(action, mode) {
    var normalized = normalizeOskAction(action);
    if (normalizeIpcMode(mode) === "legacy") {
        return "futaba:" + normalized;
    }
    return "hl.plugin.futaba." + normalized;
}

function oskCommandArgv(action, mode) {
    var normalized = normalizeOskAction(action);
    if (normalizeIpcMode(mode) === "legacy") {
        return ["hyprctl", "dispatch", "futaba:" + normalized];
    }
    return ["hyprctl", "eval", "hl.plugin.futaba." + normalized + "()"];
}

function futabaAutoShowArgv(enabled, mode) {
    var on = !!enabled;
    if (normalizeIpcMode(mode) === "legacy") {
        return ["hyprctl", "keyword", "plugin:futaba:auto_show", on ? "1" : "0"];
    }
    return ["hyprctl", "eval", "hl.config({ plugin = { futaba = { auto_show = " + (on ? "true" : "false") + " } } })"];
}

function parseFutabaLoadedFromPluginsJson(rawJson) {
    if (rawJson === null || rawJson === undefined) return false;
    var text = String(rawJson).trim();
    if (!text) return false;
    var parsed = null;
    try {
        parsed = JSON.parse(text);
    } catch (e) {
        return false;
    }
    if (!parsed || typeof parsed !== "object" || typeof parsed.length !== "number") {
        return false;
    }
    for (var i = 0; i < parsed.length; i++) {
        var entry = parsed[i];
        if (!entry || typeof entry !== "object") continue;
        var name = String(entry.name || "").trim().toLowerCase();
        if (name === "futaba") {
            return true;
        }
    }
    return false;
}

function parseFutabaEvent(evName, evData) {
    if (String(evName || "").trim().toLowerCase() !== "futaba") {
        return null;
    }
    var raw = (evData === null || evData === undefined) ? "" : String(evData).trim();
    var parts = raw.split(",");
    if (parts.length < 2) {
        return null;
    }
    var kind = String(parts[0] || "").trim().toLowerCase();
    var valRaw = String(parts[1] || "").trim().toLowerCase();
    if (kind !== "visible" && kind !== "split") {
        return null;
    }
    if (valRaw === "1" || valRaw === "true" || valRaw === "on") {
        return { kind: kind, value: true };
    }
    if (valRaw === "0" || valRaw === "false" || valRaw === "off") {
        return { kind: kind, value: false };
    }
    return null;
}

// Layout-aware Split View command builders for scrolling, dwindle, and master layouts.

function stackSplitCommands(layout, orientation, primaryAddr, secondaryAddr, mode, isCurrentlyVertical) {
    var lay = normalizeLayoutName(layout);
    var m = normalizeIpcMode(mode);
    var isVert = (String(orientation || "horizontal") === "vertical");
    var cmds = [];

    if (lay === "scrolling") {
        if (isVert) {
            var pF = focusToplevel(primaryAddr, m);
            var sF = focusToplevel(secondaryAddr, m);
            if (pF) {
                cmds.push(pF);
                cmds.push(layoutCommand("colresize 1.0", m));
            }
            if (sF) {
                cmds.push(sF);
                cmds.push(layoutCommand("consume", m));
            }
        } else {
            var sFocus = focusToplevel(secondaryAddr, m);
            if (sFocus) {
                cmds.push(sFocus);
                cmds.push(layoutCommand("expel", m));
            }
        }
        return cmds;
    }

    if (typeof isCurrentlyVertical === "boolean" && isCurrentlyVertical === isVert) {
        return cmds;
    }

    if (lay === "master") {
        var mpF = focusToplevel(primaryAddr, m);
        if (mpF) {
            cmds.push(mpF);
        }
        cmds.push(layoutCommand("orientationnext", m));
        return cmds;
    }

    // Dwindle (and unknown layout fallback).
    var dpF = focusToplevel(primaryAddr, m);
    if (dpF) {
        cmds.push(dpF);
    }
    cmds.push(layoutCommand("togglesplit", m));
    return cmds;
}

function splitRatioCommands(layout, ratio, orientation, address, usableWidth, usableHeight, mode, isSecondary) {
    var lay = normalizeLayoutName(layout);
    var m = normalizeIpcMode(mode);
    var isVert = (String(orientation || "horizontal") === "vertical");
    var r = HyprlandLua.clampSplitRatio(ratio);
    var cmds = [];

    if (lay === "scrolling") {
        var sf = focusToplevel(address, m);
        if (isVert) {
            var uw = Math.max(100, Math.round(Number(usableWidth) || 1068));
            var uh = Math.max(200, Math.round(Number(usableHeight) || 1600));
            var paneH = Math.max(100, Math.round(uh * r));
            if (sf) cmds.push(sf);
            cmds.push(layoutCommand("colresize 1.0", m));
            cmds.push(resizeWindow(address, uw, paneH, m));
        } else {
            if (sf) cmds.push(sf);
            cmds.push(layoutCommand("colresize " + r, m));
        }
        return cmds;
    }

    // Dwindle splitratio and master mfact govern the shared split ratio of the pair;
    // ignore the secondary complement call so it cannot invert the primary ratio.
    if (isSecondary) {
        return cmds;
    }

    var pf = focusToplevel(address, m);
    if (pf) cmds.push(pf);

    if (lay === "master") {
        cmds.push(layoutCommand("mfact exact " + r, m));
        return cmds;
    }

    // Dwindle splitratio uses [0.1, 1.9] where 1.0 == 50/50 split.
    var dwindleRatio = Math.max(0.1, Math.min(1.9, Math.round(r * 2 * 100) / 100));
    cmds.push(layoutCommand("splitratio " + dwindleRatio + " exact", m));
    return cmds;
}

function swapSplitCommands(layout, orientation, primaryAddr, direction, mode) {
    var lay = normalizeLayoutName(layout);
    var m = normalizeIpcMode(mode);
    var isVert = (String(orientation || "horizontal") === "vertical");
    var dir = direction || (isVert ? "down" : "right");
    var cmds = [];

    var pf = focusToplevel(primaryAddr, m);
    if (pf) cmds.push(pf);

    if (lay === "master") {
        cmds.push(layoutCommand("swapwithmaster", m));
        return cmds;
    }

    var sw = swapDirection(dir, m);
    if (sw) cmds.push(sw);
    if (lay === "scrolling" && !isVert) {
        cmds.push(layoutCommand(dir === "left" ? "swapcol l" : "swapcol r", m));
    }
    return cmds;
}
