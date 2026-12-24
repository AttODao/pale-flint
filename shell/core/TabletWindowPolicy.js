.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil
.import "AppIdentityModel.js" as AppIdentity
.import "GameModePolicy.js" as GameModePolicy

// Pure state-machine policy for Android-like default maximized windows on tablet.
// Exempts dialogs, portals, PiP, and configured floatingClassPatterns, while
// supporting 2-split (vertical in portrait, horizontal in landscape) and freeform
// transitions without fighting the default-maximize hook.

var DEFAULT_FLOATING_PATTERNS = [
    "polkit",
    "xdg-desktop-portal",
    "nm-connection-editor",
    "pinentry",
    "pavucontrol",
    "blueman",
    "picture-in-picture",
    "pip"
];

var SPLIT_RATIOS = [0.33, 0.5, 0.67];

function normalizeSplitRatio(ratio) {
    var r = Number(ratio);
    if (!isFinite(r) || r <= 0) return 0.5;
    if (r < 0.2) return 0.2;
    if (r > 0.8) return 0.8;
    return Math.round(r * 100) / 100;
}

function normalizeComplementRatio(ratio) {
    var r = normalizeSplitRatio(ratio);
    return Math.round((1 - r) * 100) / 100;
}

function formatSplitRatioLabel(ratio) {
    var r = normalizeSplitRatio(ratio);
    var p = Math.round(r * 100);
    return String(p) + ":" + String(100 - p);
}

function _cloneSplitPair(sp) {
    if (!sp) return null;
    return {
        primary: String(sp.primary || ""),
        secondary: String(sp.secondary || ""),
        orientation: String(sp.orientation || "horizontal"),
        splitRatio: normalizeSplitRatio(sp.splitRatio !== undefined ? sp.splitRatio : 0.5)
    };
}

function createState() {
    return {
        // address -> "maximized" | "freeform" | "split-primary" | "split-secondary"
        modes: {},
        // Active split pair: { primary: string, secondary: string, orientation: "horizontal" | "vertical", splitRatio: number } | null
        splitPair: null
    };
}

function _cloneModes(modes) {
    var out = {};
    if (!modes) return out;
    var keys = Object.keys(modes);
    for (var i = 0; i < keys.length; i++) {
        out[keys[i]] = modes[keys[i]];
    }
    return out;
}

function splitOrientation(isPortrait) {
    return isPortrait ? "vertical" : "horizontal";
}

function splitEdges(isPortrait) {
    return isPortrait
        ? { primary: "up", secondary: "down", orientation: "vertical" }
        : { primary: "left", secondary: "right", orientation: "horizontal" };
}

function matchesFloatingPattern(toplevel, patterns) {
    if (!toplevel) return true;
    var patArr = ListUtil.toArray(patterns);
    var list = patArr.length > 0 ? patArr : DEFAULT_FLOATING_PATTERNS;
    var haystack = (
        String(toplevel.appId || "") + " " +
        String(toplevel.className || "") + " " +
        String(toplevel.title || "")
    ).toLowerCase();

    for (var i = 0; i < list.length; i++) {
        var pat = String(list[i] || "").trim().toLowerCase();
        if (pat.length > 0 && haystack.indexOf(pat) >= 0) {
            return true;
        }
    }
    return false;
}

function isExemptFromAutoMaximize(toplevel, patterns) {
    if (!toplevel) return true;
    if (toplevel.isDialog === true || toplevel.modal === true) return true;
    if (toplevel.isPip === true || toplevel.pinned === true) return true;
    if (toplevel.transientFor && String(toplevel.transientFor).length > 0) return true;
    var role = String(toplevel.windowRole || toplevel.windowType || "").toLowerCase();
    if (role === "dialog" || role === "popup" || role === "utility" || role === "splash" || role === "pip") {
        return true;
    }
    if (toplevel.floating === true && toplevel.initialFloating === true) {
        return true;
    }
    if (matchesFloatingPattern(toplevel, patterns)) {
        return true;
    }
    return false;
}

function wantsTrueFullscreen(toplevel, options) {
    if (!toplevel) return false;
    var opts = options || {};
    if (opts.isTabletFullscreen === false) return false;
    if (opts.gameModeEnabled === false) return false;
    if (GameModePolicy.isGameContentType(toplevel)) return true;
    // Also handle un-normalized raw Hyprland payloads (numeric enum 3 / lastIpcObject).
    var rawCt = (toplevel.lastIpcObject && toplevel.lastIpcObject.contentType !== undefined && toplevel.lastIpcObject.contentType !== null)
        ? toplevel.lastIpcObject.contentType
        : toplevel.contentType;
    if (rawCt === 3) return true;
    var ctStr = String(rawCt || "").trim().toLowerCase();
    return ctStr === "game" || ctStr === "3";
}

function isInSplit(state, address) {
    if (!state || !state.splitPair || !address) return false;
    return state.splitPair.primary === address || state.splitPair.secondary === address;
}

function isAwaitingSplitPartner(state) {
    if (!state || !state.splitPair || !state.splitPair.primary) return false;
    var sec = state.splitPair.secondary ? String(state.splitPair.secondary) : "";
    return sec.length === 0;
}

function isSplitPaired(state) {
    if (!state || !state.splitPair || !state.splitPair.primary) return false;
    var sec = state.splitPair.secondary ? String(state.splitPair.secondary) : "";
    return sec.length > 0 && sec !== String(state.splitPair.primary);
}

function transitionUpdateSplitOrientation(state, isPortrait) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    if (!next.splitPair || !next.splitPair.primary) {
        return { state: next, changed: false, orientation: splitOrientation(!!isPortrait) };
    }
    var target = splitOrientation(!!isPortrait);
    var changed = next.splitPair.orientation !== target;
    next.splitPair.orientation = target;
    return { state: next, changed: changed, orientation: target };
}

function transitionCancelSplitPairing(state, autoMaximizePrimary) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    if (!isAwaitingSplitPartner(next)) {
        return { commands: [], state: next, primary: "", canceled: false };
    }
    var primary = String(next.splitPair.primary);
    next.splitPair = null;
    var commands = [];
    if (autoMaximizePrimary) {
        next.modes[primary] = "maximized";
        commands.push({ type: "unfloatIfFloating", address: primary });
        commands.push({ type: "maximize", address: primary });
    } else if (next.modes[primary] === "split-primary") {
        delete next.modes[primary];
    }
    return { commands: commands, state: next, primary: primary, canceled: true };
}

function _isSpecialWorkspaceEntry(win) {
    if (!win || typeof win !== "object") return false;
    var wsName = "";
    if (win.workspaceName !== undefined && win.workspaceName !== null) {
        wsName = String(win.workspaceName);
    } else if (win.workspace && win.workspace.name !== undefined && win.workspace.name !== null) {
        wsName = String(win.workspace.name);
    }
    return wsName.indexOf("special:") === 0;
}

function filterRunningSplitPartners(toplevels, primaryAddress) {
    var list = ListUtil.toArray(toplevels);
    var pri = String(primaryAddress || "");
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var w = list[i];
        if (!w || !w.address) continue;
        var addr = String(w.address);
        if (pri && addr === pri) continue;
        if (_isSpecialWorkspaceEntry(w)) continue;
        out.push(w);
    }
    return out;
}

function _appMatchesToplevelIdentity(app, win) {
    if (!app || !win) return false;
    var keys = [];
    if (win.appId) keys.push(String(win.appId));
    if (win.className) keys.push(String(win.className));
    if (win.initialClass) keys.push(String(win.initialClass));
    var aliasSet = {};
    for (var i = 0; i < keys.length; i++) {
        var aliases = AppIdentity.expandAliases(keys[i], true);
        for (var j = 0; j < aliases.length; j++) {
            aliasSet[aliases[j]] = true;
        }
    }
    var appIdNorm = AppIdentity.stripDesktop(app.id || "");
    var appStem = AppIdentity.stem(app.id || "");
    var wmNorm = AppIdentity.stripDesktop(app.startupWMClass || app.startupClass || "");
    var wmStem = wmNorm ? AppIdentity.stem(wmNorm) : "";
    var bin = AppIdentity.execBasename(app.execString || "");
    if (appIdNorm && aliasSet[appIdNorm]) return true;
    if (appStem && aliasSet[appStem]) return true;
    if (wmNorm && aliasSet[wmNorm]) return true;
    if (wmStem && aliasSet[wmStem]) return true;
    if (bin && aliasSet[bin]) return true;
    return false;
}

function filterInstalledSplitPartners(apps, primaryWin) {
    var list = ListUtil.toArray(apps);
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var app = list[i];
        if (!app || !app.id) continue;
        if (primaryWin && _appMatchesToplevelIdentity(app, primaryWin)) continue;
        out.push(app);
    }
    return out;
}

// Evaluate what action TabletWindowService should take when a toplevel opens.
// Returns { action: "maximize" | "none", reason: string, state: nextState }.
function evaluateOpened(state, toplevel, options) {
    var st = state || createState();
    var opts = options || {};
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };

    var isTablet = !!opts.isTablet;
    var defaultMode = String(opts.defaultWindowMode || "maximized");
    if (!isTablet || defaultMode !== "maximized") {
        return { action: "none", reason: "policy-inactive", state: next };
    }

    if (!toplevel || !toplevel.address) {
        return { action: "none", reason: "invalid-toplevel", state: next };
    }

    var addr = String(toplevel.address);

    // If this window was explicitly placed into split or freeform, do not fight it.
    if (next.modes[addr] === "freeform") {
        return { action: "none", reason: "explicit-freeform", state: next };
    }
    if (isInSplit(next, addr)) {
        return { action: "none", reason: "in-split-pair", state: next };
    }

    // If an active 2-split is already open on the same workspace and the user opens
    // a partner window to fill the second slot (secondary === ""), bind it instead of maximizing.
    if (next.splitPair && !next.splitPair.secondary && next.splitPair.primary !== addr) {
        next.splitPair.secondary = addr;
        next.modes[addr] = "split-secondary";
        return { action: "none", reason: "joined-split-pair", state: next };
    }

    if (isExemptFromAutoMaximize(toplevel, opts.floatingClassPatterns)) {
        next.modes[addr] = "freeform";
        return { action: "none", reason: "exempt-floating", state: next };
    }

    // Already maximized or true fullscreen: record mode, upgrade game windows
    // still sitting at internal=1 to true fullscreen (internal=2).
    if (toplevel.fullscreen === true || toplevel.maximized === true) {
        next.modes[addr] = "maximized";
        if (wantsTrueFullscreen(toplevel, opts) && toplevel.trueFullscreen !== true) {
            return { action: "maximize", reason: "game-true-fullscreen", state: next };
        }
        return { action: "none", reason: "already-maximized", state: next };
    }

    next.modes[addr] = "maximized";
    return { action: "maximize", reason: "default-maximized", state: next };
}

function transitionMaximize(state, address) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    var addr = String(address || "");
    if (!addr) return { commands: [], state: next };

    if (isInSplit(next, addr)) {
        next.splitPair = null;
    }
    next.modes[addr] = "maximized";
    return {
        commands: [
            { type: "unfloatIfFloating", address: addr },
            { type: "maximize", address: addr }
        ],
        state: next
    };
}

function transitionEnterSplit(state, addrA, addrB, isPortrait, preferredRatio) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: null
    };
    var primary = String(addrA || "");
    var secondary = String(addrB || "");
    if (!primary) return { commands: [], state: next };
    if (secondary === primary) {
        secondary = "";
    }

    var edges = splitEdges(!!isPortrait);
    var defaultRatio = normalizeSplitRatio(
        (preferredRatio !== undefined && preferredRatio !== null)
            ? preferredRatio
            : ((st.splitPair && st.splitPair.splitRatio !== undefined) ? st.splitPair.splitRatio : 0.5)
    );
    next.splitPair = {
        primary: primary,
        secondary: secondary,
        orientation: edges.orientation,
        splitRatio: defaultRatio
    };
    next.modes[primary] = "split-primary";
    if (secondary) {
        next.modes[secondary] = "split-secondary";
    }

    var commands = [
        { type: "unmaximizeIfMaximized", address: primary },
        { type: "unfloatIfFloating", address: primary },
        { type: "snap", address: primary, edge: edges.primary }
    ];
    if (secondary) {
        commands.push({ type: "unmaximizeIfMaximized", address: secondary });
        commands.push({ type: "unfloatIfFloating", address: secondary });
        commands.push({ type: "snap", address: secondary, edge: edges.secondary });
        commands.push({ type: "splitRatio", address: primary, ratio: defaultRatio });
        commands.push({ type: "splitRatio", address: secondary, ratio: normalizeComplementRatio(defaultRatio) });
    }
    return { commands: commands, state: next, orientation: edges.orientation };
}

function transitionEnterFreeform(state, address) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    var addr = String(address || "");
    if (!addr) return { commands: [], state: next, mode: "freeform" };

    if (isInSplit(next, addr)) {
        next.splitPair = null;
    }
    next.modes[addr] = "freeform";
    return {
        commands: [
            { type: "unmaximizeIfMaximized", address: addr },
            { type: "floatIfTiled", address: addr }
        ],
        state: next,
        mode: "freeform"
    };
}

function transitionToggleFreeform(state, address, currentlyFloating) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    var addr = String(address || "");
    if (!addr) return { commands: [], state: next, mode: "maximized" };

    var currentMode = next.modes[addr] || (currentlyFloating ? "freeform" : "maximized");
    if (currentMode === "freeform") {
        if (isInSplit(next, addr)) {
            next.splitPair = null;
        }
        next.modes[addr] = "maximized";
        return {
            commands: [
                { type: "unfloatIfFloating", address: addr },
                { type: "maximize", address: addr }
            ],
            state: next,
            mode: "maximized"
        };
    }

    if (isInSplit(next, addr)) {
        next.splitPair = null;
    }
    next.modes[addr] = "freeform";
    return {
        commands: [
            { type: "unmaximizeIfMaximized", address: addr },
            { type: "floatIfTiled", address: addr }
        ],
        state: next,
        mode: "freeform"
    };
}

function transitionWindowClosed(state, address, autoMaximizeSurvivor) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    var addr = String(address || "");
    if (addr && next.modes[addr] !== undefined) {
        delete next.modes[addr];
    }
    var survivor = "";
    var commands = [];
    if (next.splitPair && (next.splitPair.primary === addr || next.splitPair.secondary === addr)) {
        var other = (next.splitPair.primary === addr) ? next.splitPair.secondary : next.splitPair.primary;
        if (other && other !== addr) {
            survivor = other;
        }
        next.splitPair = null;
        if (survivor && autoMaximizeSurvivor) {
            next.modes[survivor] = "maximized";
            commands.push({ type: "unfloatIfFloating", address: survivor });
            commands.push({ type: "maximize", address: survivor });
        }
    }
    return {
        state: next,
        commands: commands,
        survivor: survivor
    };
}

function onWindowClosed(state, address) {
    return transitionWindowClosed(state, address, false).state;
}

function transitionSetSplitRatio(state, ratio) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    var r = normalizeSplitRatio(ratio);
    if (!next.splitPair || !next.splitPair.primary) {
        return { commands: [], state: next, ratio: r };
    }
    next.splitPair.splitRatio = r;
    var commands = [
        { type: "splitRatio", address: next.splitPair.primary, ratio: r }
    ];
    if (next.splitPair.secondary && next.splitPair.secondary !== next.splitPair.primary) {
        commands.push({
            type: "splitRatio",
            address: next.splitPair.secondary,
            ratio: normalizeComplementRatio(r)
        });
    }
    return {
        commands: commands,
        state: next,
        ratio: r
    };
}

function transitionCycleSplitRatio(state, presets) {
    var st = state || createState();
    var presetArr = ListUtil.toArray(presets);
    var list = presetArr.length > 0 ? presetArr : SPLIT_RATIOS;
    var cur = (st.splitPair && st.splitPair.splitRatio !== undefined)
        ? normalizeSplitRatio(st.splitPair.splitRatio)
        : 0.5;
    var idx = -1;
    for (var i = 0; i < list.length; i++) {
        if (Math.abs(normalizeSplitRatio(list[i]) - cur) < 0.02) {
            idx = i;
            break;
        }
    }
    var nextRatio = normalizeSplitRatio(list[(idx + 1) % list.length]);
    return transitionSetSplitRatio(st, nextRatio);
}

function transitionSwapSplit(state) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: _cloneSplitPair(st.splitPair)
    };
    if (!next.splitPair || !next.splitPair.primary) {
        return { commands: [], state: next };
    }
    var oldPrimary = next.splitPair.primary;
    var oldSecondary = next.splitPair.secondary;
    var orientation = next.splitPair.orientation;

    next.splitPair.primary = oldSecondary || oldPrimary;
    next.splitPair.secondary = oldSecondary ? oldPrimary : "";

    if (next.splitPair.primary) {
        next.modes[next.splitPair.primary] = "split-primary";
    }
    if (next.splitPair.secondary) {
        next.modes[next.splitPair.secondary] = "split-secondary";
    }

    return {
        commands: [
            {
                type: "swapSplit",
                primary: oldPrimary,
                secondary: oldSecondary,
                orientation: orientation
            }
        ],
        state: next
    };
}
