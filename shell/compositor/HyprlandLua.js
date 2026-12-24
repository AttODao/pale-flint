.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure Hyprland 0.55+ Lua IPC expression builders (0.57+ Lua-only: hl.dsp.*, hl.config, hl.monitor).
// Kept free of Qt/Quickshell imports so qmltestrunner can test every builder offscreen.

function luaQuote(value) {
    var s = (value === null || value === undefined) ? "" : String(value);
    var out = "\"";
    for (var i = 0; i < s.length; i++) {
        var ch = s.charAt(i);
        var code = s.charCodeAt(i);
        if (ch === "\\") {
            out += "\\\\";
        } else if (ch === "\"") {
            out += "\\\"";
        } else if (ch === "\n") {
            out += "\\n";
        } else if (ch === "\r") {
            out += "\\r";
        } else if (ch === "\t") {
            out += "\\t";
        } else if (ch === "\b") {
            out += "\\b";
        } else if (ch === "\f") {
            out += "\\f";
        } else if (code < 0x20 || code === 0x7f) {
            var dec = String(code);
            while (dec.length < 3) dec = "0" + dec;
            out += "\\" + dec;
        } else {
            out += ch;
        }
    }
    return out + "\"";
}

function _workspaceValue(workspaceId) {
    if (typeof workspaceId === "number" && isFinite(workspaceId)) {
        return String(Math.round(workspaceId));
    }
    var s = (workspaceId === null || workspaceId === undefined) ? "" : String(workspaceId);
    if (/^-?(?:0|[1-9]\d*)$/.test(s)) {
        return s;
    }
    return luaQuote(s);
}

function _windowSelector(address) {
    if (address === null || address === undefined) return "";
    var s = String(address).trim();
    if (!s) return "";
    if (s.indexOf("address:") === 0) {
        var rest = s.slice("address:".length).trim();
        if (!rest) return "";
        if (rest.indexOf("0x") === 0) return "address:" + rest;
        if (rest.indexOf("0X") === 0) return "address:0x" + rest.slice(2);
        if (/^[0-9a-fA-F]+$/.test(rest)) return "address:0x" + rest;
        return "address:" + rest;
    }
    // Leave non-address Hyprland selectors (e.g. "class:...", "title:...", "pid:...") intact.
    if (s.indexOf(":") !== -1) {
        return s;
    }
    if (s.indexOf("0x") === 0) return "address:" + s;
    if (s.indexOf("0X") === 0) return "address:0x" + s.slice(2);
    if (/^[0-9a-fA-F]+$/.test(s)) return "address:0x" + s;
    return "address:" + s;
}

function _isDirection(dir) {
    return dir === "left" || dir === "right" || dir === "up" || dir === "down";
}

function _luaTable(entries) {
    var parts = [];
    for (var i = 0; i < entries.length; i++) {
        var pair = entries[i];
        if (pair[1] !== null && pair[1] !== undefined) {
            parts.push(pair[0] + " = " + pair[1]);
        }
    }
    return "{ " + parts.join(", ") + " }";
}

function dpms(state, monitorName) {
    var st;
    if (state === "on" || state === "off" || state === "toggle") {
        st = state;
    } else {
        st = state ? "on" : "off";
    }
    var mon = (monitorName === null || monitorName === undefined) ? "" : String(monitorName);
    if (mon) {
        return "hl.dsp.dpms(" + _luaTable([
            ["action", luaQuote(st)],
            ["monitor", luaQuote(mon)]
        ]) + ")";
    }
    return "hl.dsp.dpms(" + _luaTable([
        ["action", luaQuote(st)]
    ]) + ")";
}

function focusWorkspace(workspaceId) {
    if (workspaceId === null || workspaceId === undefined || workspaceId === "") return "";
    return "hl.dsp.focus(" + _luaTable([
        ["workspace", _workspaceValue(workspaceId)]
    ]) + ")";
}

function stepWorkspace(delta) {
    var step = Number(delta) || 0;
    if (step === 0) return "";
    return focusWorkspace(step > 0 ? "r+1" : "r-1");
}

function focusToplevel(address) {
    var sel = _windowSelector(address);
    if (!sel) return "";
    return "hl.dsp.focus(" + _luaTable([
        ["window", luaQuote(sel)]
    ]) + ")";
}

function moveToplevelToWorkspace(address, workspaceId) {
    if (workspaceId === null || workspaceId === undefined || workspaceId === "") return "";
    var sel = _windowSelector(address);
    return "hl.dsp.window.move(" + _luaTable([
        ["workspace", _workspaceValue(workspaceId)],
        ["silent", "true"],
        ["window", sel ? luaQuote(sel) : null]
    ]) + ")";
}

function closeToplevel(address) {
    var sel = _windowSelector(address);
    if (sel) {
        return "hl.dsp.window.close(" + _luaTable([
            ["window", luaQuote(sel)]
        ]) + ")";
    }
    return "hl.dsp.window.close()";
}

function toggleFloat(address) {
    var sel = _windowSelector(address);
    return "hl.dsp.window.float(" + _luaTable([
        ["action", luaQuote("toggle")],
        ["window", sel ? luaQuote(sel) : null]
    ]) + ")";
}

function fullscreen(mode) {
    var m = (mode === "fullscreen") ? "fullscreen" : "maximized";
    return "hl.dsp.window.fullscreen(" + _luaTable([
        ["mode", luaQuote(m)]
    ]) + ")";
}

function fullscreenState(internalState, clientState, address) {
    var internalVal = isFinite(Number(internalState)) ? Math.round(Number(internalState)) : 0;
    var clientVal = isFinite(Number(clientState)) ? Math.round(Number(clientState)) : 0;
    var sel = _windowSelector(address);
    return "hl.dsp.window.fullscreen_state(" + _luaTable([
        ["internal", String(internalVal)],
        ["client", String(clientVal)],
        ["action", luaQuote("set")],
        ["window", sel ? luaQuote(sel) : null]
    ]) + ")";
}

function maximizeState(maximized, trueFullscreen, address) {
    if (!maximized) {
        return fullscreenState(0, 0, address);
    }
    return fullscreenState(trueFullscreen ? 2 : 1, trueFullscreen ? 2 : 0, address);
}

function moveDirection(direction) {
    var dir = (direction === null || direction === undefined) ? "" : String(direction);
    if (!_isDirection(dir)) return "";
    return "hl.dsp.window.move(" + _luaTable([
        ["direction", luaQuote(dir)]
    ]) + ")";
}

function clampSplitRatio(ratio) {
    var r = Number(ratio);
    if (!isFinite(r) || r <= 0) r = 0.5;
    return Math.max(0.2, Math.min(0.8, Math.round(r * 100) / 100));
}

function splitRatio(ratio) {
    return layoutCommand("colresize " + clampSplitRatio(ratio));
}

function portraitSplitStack(primaryAddr, secondaryAddr) {
    var cmds = [];
    var pFocus = focusToplevel(primaryAddr);
    var sFocus = focusToplevel(secondaryAddr);
    if (pFocus) {
        cmds.push(pFocus);
        cmds.push(layoutCommand("colresize 1.0"));
    }
    if (sFocus) {
        cmds.push(sFocus);
        cmds.push(layoutCommand("consume"));
    }
    return cmds;
}

function landscapeSplitUnstack(primaryAddr, secondaryAddr) {
    var cmds = [];
    var sFocus = focusToplevel(secondaryAddr);
    if (sFocus) {
        cmds.push(sFocus);
        cmds.push(layoutCommand("expel"));
    }
    return cmds;
}

function splitResize(ratio, isPortrait, primaryAddr, secondaryAddr, usableWidth, usableHeight) {
    var r = clampSplitRatio(ratio);
    var comp = clampSplitRatio(1 - r);
    var cmds = [];
    if (isPortrait) {
        var uw = Math.max(100, Math.round(Number(usableWidth) || 1068));
        var uh = Math.max(200, Math.round(Number(usableHeight) || 1600));
        var primaryH = Math.max(100, Math.round(uh * r));
        var secondaryH = Math.max(100, uh - primaryH);
        var pFocus = focusToplevel(primaryAddr);
        if (pFocus) {
            cmds.push(pFocus);
            cmds.push(layoutCommand("colresize 1.0"));
            cmds.push(resizeWindow(primaryAddr, uw, primaryH));
        }
        var sFocus = focusToplevel(secondaryAddr);
        if (sFocus) {
            cmds.push(sFocus);
            cmds.push(resizeWindow(secondaryAddr, uw, secondaryH));
        }
        return cmds;
    }
    var pFocusL = focusToplevel(primaryAddr);
    if (pFocusL) {
        cmds.push(pFocusL);
        cmds.push(splitRatio(r));
    }
    var sFocusL = focusToplevel(secondaryAddr);
    if (sFocusL) {
        cmds.push(sFocusL);
        cmds.push(splitRatio(comp));
    }
    return cmds;
}

function swapDirection(direction) {
    var dir = (direction === null || direction === undefined) ? "" : String(direction);
    if (!_isDirection(dir)) return "";
    return "hl.dsp.window.swap(" + _luaTable([
        ["direction", luaQuote(dir)]
    ]) + ")";
}

function resizeWindow(address, w, h) {
    var rw = isFinite(Number(w)) ? Math.round(Number(w)) : 400;
    var rh = isFinite(Number(h)) ? Math.round(Number(h)) : 300;
    rw = Math.max(100, rw);
    rh = Math.max(100, rh);
    var sel = _windowSelector(address);
    return "hl.dsp.window.resize(" + _luaTable([
        ["x", String(rw)],
        ["y", String(rh)],
        ["exact", "true"],
        ["window", sel ? luaQuote(sel) : null]
    ]) + ")";
}

function moveWindow(address, x, y) {
    var rx = isFinite(Number(x)) ? Math.round(Number(x)) : 0;
    var ry = isFinite(Number(y)) ? Math.round(Number(y)) : 0;
    var sel = _windowSelector(address);
    return "hl.dsp.window.move(" + _luaTable([
        ["x", String(rx)],
        ["y", String(ry)],
        ["exact", "true"],
        ["window", sel ? luaQuote(sel) : null]
    ]) + ")";
}

function pinWindow(address) {
    var sel = _windowSelector(address);
    if (sel) {
        return "hl.dsp.window.pin(" + _luaTable([
            ["window", luaQuote(sel)]
        ]) + ")";
    }
    return "hl.dsp.window.pin()";
}

function moveToSpecialWorkspace(address, specialName, restore, workspaceId) {
    if (!address) return "";
    var name = String(specialName || "pf-stash");
    if (!restore) {
        return moveToplevelToWorkspace(address, "special:" + name);
    }
    return moveToplevelToWorkspace(address, workspaceId);
}

function layoutCommand(cmd) {
    var s = (cmd === null || cmd === undefined) ? "" : String(cmd).trim();
    if (!s) return "";
    if (s.indexOf("hl.dsp.") === 0) {
        return s;
    }
    if (s === "layoutmsg") {
        return "";
    }
    if (s.indexOf("layoutmsg ") === 0) {
        s = s.slice("layoutmsg ".length).trim();
        if (!s) return "";
    }
    return "hl.dsp.layout(" + luaQuote(s) + ")";
}

function sendShortcut(mods, key) {
    var m = (mods === null || mods === undefined) ? "" : String(mods);
    var k = (key === null || key === undefined) ? "" : String(key);
    if (!k) return "";
    return "hl.dsp.send_shortcut(" + _luaTable([
        ["mods", luaQuote(m)],
        ["key", luaQuote(k)]
    ]) + ")";
}

function execCmd(command) {
    var cmd = (command === null || command === undefined) ? "" : String(command);
    if (!cmd) return "";
    return "hl.dsp.exec_cmd(" + luaQuote(cmd) + ")";
}

function _parseCssGapSides(raw) {
    if (raw === null || raw === undefined) return null;
    if (typeof raw === "number") {
        if (!isFinite(raw)) return null;
        var n = Math.round(raw);
        return { top: n, right: n, bottom: n, left: n };
    }
    if (typeof raw === "object") {
        if (raw.top !== undefined || raw.right !== undefined || raw.bottom !== undefined || raw.left !== undefined) {
            var ot = Math.round(Number(raw.top || 0));
            var or = Math.round(Number(raw.right || 0));
            var ob = Math.round(Number(raw.bottom || 0));
            var ol = Math.round(Number(raw.left || 0));
            if (!isFinite(ot) || !isFinite(or) || !isFinite(ob) || !isFinite(ol)) return null;
            return { top: ot, right: or, bottom: ob, left: ol };
        }
        return null;
    }
    var s = String(raw).trim();
    if (!s) return null;
    var parts = s.split(/\s+/);
    var nums = [];
    for (var i = 0; i < parts.length; i++) {
        var v = Number(parts[i]);
        if (!isFinite(v)) return null;
        nums.push(Math.round(v));
    }
    if (nums.length === 1) return { top: nums[0], right: nums[0], bottom: nums[0], left: nums[0] };
    if (nums.length === 2) return { top: nums[0], right: nums[1], bottom: nums[0], left: nums[1] };
    if (nums.length === 3) return { top: nums[0], right: nums[1], bottom: nums[2], left: nums[1] };
    if (nums.length === 4) return { top: nums[0], right: nums[1], bottom: nums[2], left: nums[3] };
    return null;
}

function _formatLuaGapValue(val) {
    if (val && typeof val === "object" && val.type === "int" && isFinite(Number(val.value))) {
        return String(Math.round(Number(val.value)));
    }
    var sides = (val && typeof val === "object" && val.type === "sides")
        ? val
        : _parseCssGapSides(val);
    if (!sides) return null;
    if (sides.top === sides.right && sides.top === sides.bottom && sides.top === sides.left) {
        return String(sides.top);
    }
    return "{ top = " + sides.top + ", right = " + sides.right + ", bottom = " + sides.bottom + ", left = " + sides.left + " }";
}

function _formatLuaRoundingValue(val) {
    if (val && typeof val === "object" && val.type === "int" && isFinite(Number(val.value))) {
        return String(Math.round(Number(val.value)));
    }
    if (typeof val === "number" && isFinite(val)) {
        return String(Math.round(val));
    }
    if (val && typeof val === "object" && val.type === "corners") {
        return "{ top_left = " + Math.round(Number(val.top_left || 0))
            + ", top_right = " + Math.round(Number(val.top_right || 0))
            + ", bottom_left = " + Math.round(Number(val.bottom_left || 0))
            + ", bottom_right = " + Math.round(Number(val.bottom_right || 0)) + " }";
    }
    if (typeof val === "string" && /^-?\d+$/.test(val.trim())) {
        return String(Math.round(Number(val.trim())));
    }
    return null;
}

function tabletLayoutStyle(gapless, snapshot) {
    if (gapless) {
        return "hl.config({ general = { gaps_in = 0, gaps_out = 0, border_size = 0 }, decoration = { rounding = 0 } })";
    }
    if (!snapshot || typeof snapshot !== "object") {
        return "";
    }
    var generalEntries = [];
    if (Object.prototype.hasOwnProperty.call(snapshot, "gaps_in")) {
        var gi = _formatLuaGapValue(snapshot.gaps_in);
        if (gi !== null) generalEntries.push(["gaps_in", gi]);
    }
    if (Object.prototype.hasOwnProperty.call(snapshot, "gaps_out")) {
        var go = _formatLuaGapValue(snapshot.gaps_out);
        if (go !== null) generalEntries.push(["gaps_out", go]);
    }
    if (Object.prototype.hasOwnProperty.call(snapshot, "border_size")) {
        var bsRaw = (snapshot.border_size && typeof snapshot.border_size === "object")
            ? snapshot.border_size.value
            : snapshot.border_size;
        if (bsRaw !== null && bsRaw !== undefined && isFinite(Number(bsRaw))) {
            generalEntries.push(["border_size", String(Math.round(Number(bsRaw)))]);
        }
    }
    var decEntries = [];
    if (Object.prototype.hasOwnProperty.call(snapshot, "rounding")) {
        var rd = _formatLuaRoundingValue(snapshot.rounding);
        if (rd !== null) decEntries.push(["rounding", rd]);
    }
    var topEntries = [];
    if (generalEntries.length > 0) {
        topEntries.push(["general", _luaTable(generalEntries)]);
    }
    if (decEntries.length > 0) {
        topEntries.push(["decoration", _luaTable(decEntries)]);
    }
    if (topEntries.length === 0) {
        return "";
    }
    return "hl.config(" + _luaTable(topEntries) + ")";
}

function monitor(mon, targetHz) {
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
    var mode = (isFinite(w) && w > 0 && isFinite(h) && h > 0 && isFinite(hz) && hz > 0)
        ? (w + "x" + h + "@" + hz)
        : "preferred";

    var hasX = mon.x !== undefined && mon.x !== null && mon.x !== "" && isFinite(Number(mon.x));
    var hasY = mon.y !== undefined && mon.y !== null && mon.y !== "" && isFinite(Number(mon.y));
    var position = (hasX && hasY)
        ? (Math.round(Number(mon.x)) + "x" + Math.round(Number(mon.y)))
        : "auto";

    var scaleVal = null;
    if (mon.scale !== undefined && mon.scale !== null && mon.scale !== "") {
        var sc = Number(mon.scale);
        if (isFinite(sc) && sc > 0) {
            scaleVal = String(sc);
        }
    }

    var transformVal = null;
    if (mon.transform !== undefined && mon.transform !== null && mon.transform !== "") {
        var tr = Math.round(Number(mon.transform));
        if (isFinite(tr) && tr >= 0 && tr <= 7) {
            transformVal = String(tr);
        }
    }

    return "hl.monitor(" + _luaTable([
        ["output", luaQuote(output)],
        ["mode", luaQuote(mode)],
        ["position", luaQuote(position)],
        ["scale", scaleVal],
        ["transform", transformVal]
    ]) + ")";
}
