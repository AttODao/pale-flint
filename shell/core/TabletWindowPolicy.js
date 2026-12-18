.pragma library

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

function createState() {
    return {
        // address -> "maximized" | "freeform" | "split-primary" | "split-secondary"
        modes: {},
        // Active split pair: { primary: string, secondary: string, orientation: "horizontal" | "vertical" } | null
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
    var list = (Array.isArray(patterns) && patterns.length > 0) ? patterns : DEFAULT_FLOATING_PATTERNS;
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

function isInSplit(state, address) {
    if (!state || !state.splitPair || !address) return false;
    return state.splitPair.primary === address || state.splitPair.secondary === address;
}

// Evaluate what action TabletWindowService should take when a toplevel opens.
// Returns { action: "maximize" | "none", reason: string, state: nextState }.
function evaluateOpened(state, toplevel, options) {
    var st = state || createState();
    var opts = options || {};
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: st.splitPair ? {
            primary: st.splitPair.primary,
            secondary: st.splitPair.secondary,
            orientation: st.splitPair.orientation
        } : null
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

    // Already maximized or true fullscreen: record mode, no redundant dispatch needed.
    if (toplevel.fullscreen === true || toplevel.maximized === true) {
        next.modes[addr] = "maximized";
        return { action: "none", reason: "already-maximized", state: next };
    }

    next.modes[addr] = "maximized";
    return { action: "maximize", reason: "default-maximized", state: next };
}

function transitionMaximize(state, address) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: st.splitPair ? {
            primary: st.splitPair.primary,
            secondary: st.splitPair.secondary,
            orientation: st.splitPair.orientation
        } : null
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

function transitionEnterSplit(state, addrA, addrB, isPortrait) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: null
    };
    var primary = String(addrA || "");
    var secondary = String(addrB || "");
    if (!primary) return { commands: [], state: next };

    var edges = splitEdges(!!isPortrait);
    next.splitPair = {
        primary: primary,
        secondary: secondary,
        orientation: edges.orientation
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
    if (secondary && secondary !== primary) {
        commands.push({ type: "unmaximizeIfMaximized", address: secondary });
        commands.push({ type: "unfloatIfFloating", address: secondary });
        commands.push({ type: "snap", address: secondary, edge: edges.secondary });
    }
    return { commands: commands, state: next, orientation: edges.orientation };
}

function transitionToggleFreeform(state, address, currentlyFloating) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: st.splitPair ? {
            primary: st.splitPair.primary,
            secondary: st.splitPair.secondary,
            orientation: st.splitPair.orientation
        } : null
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

function onWindowClosed(state, address) {
    var st = state || createState();
    var next = {
        modes: _cloneModes(st.modes),
        splitPair: st.splitPair ? {
            primary: st.splitPair.primary,
            secondary: st.splitPair.secondary,
            orientation: st.splitPair.orientation
        } : null
    };
    var addr = String(address || "");
    if (addr && next.modes[addr] !== undefined) {
        delete next.modes[addr];
    }
    if (next.splitPair && (next.splitPair.primary === addr || next.splitPair.secondary === addr)) {
        next.splitPair = null;
    }
    return next;
}
