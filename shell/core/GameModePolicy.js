.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure policy model for Game / Accidental-Touch Guard Mode.
// Supports automatic game app detection, fullscreen auto-activation,
// toast suppression, and double-swipe edge gesture confirmation.

var DEFAULT_AUTO_APP_PATTERNS = [
    "arcaea",
    "genshin",
    "starrail",
    "honkers",
    "steam_app_",
    "gamescope"
];

var DEFAULT_DOUBLE_SWIPE_WINDOW_MS = 2500;

var FULLSCREEN_GESTURE_ACTIONS = [
    "gesture:swipe-h",
    "gesture:home-3f",
    "mru:switch"
];

var GAME_ESCAPE_ACTIONS = [
    "home:show",
    "recents:toggle"
];

function isGameEscapeAction(action) {
    var act = String(action || "").trim().toLowerCase();
    for (var i = 0; i < GAME_ESCAPE_ACTIONS.length; i++) {
        if (GAME_ESCAPE_ACTIONS[i] === act) return true;
    }
    return false;
}

function isFullscreenGestureAction(action) {
    var act = String(action || "").trim().toLowerCase();
    for (var i = 0; i < FULLSCREEN_GESTURE_ACTIONS.length; i++) {
        if (FULLSCREEN_GESTURE_ACTIONS[i] === act) return true;
    }
    return false;
}

// Evaluate a fullscreen multi-finger gesture while Game Mode is active.
// Unlike edge gestures, fullscreen multi-finger gestures are hard-blocked
// with zero double-swipe bypass so rhythm/multi-touch gameplay cannot
// accidentally exit or switch apps.
function evaluateFullscreenGesture(action, options) {
    var opts = options || {};
    var active = (opts.active !== undefined) ? !!opts.active : true;
    var blockFullscreen = (opts.blockFullscreenGestures !== undefined) ? !!opts.blockFullscreenGestures : true;
    var act = String(action || "").trim().toLowerCase();
    if (active && blockFullscreen && isFullscreenGestureAction(act)) {
        return {
            allow: false,
            armed: false,
            blocked: true,
            reason: "game-mode-fullscreen-lock"
        };
    }
    return {
        allow: true,
        armed: false,
        blocked: false,
        reason: ""
    };
}

function createState() {
    return {
        armedAction: "",
        armedAtMs: 0
    };
}

function _isListLike(val) {
    return !!(val && typeof val !== "string" && typeof val.length === "number");
}

function matchesGameApp(toplevel, patterns) {
    if (!toplevel) return false;
    var list = (_isListLike(patterns) && patterns.length > 0)
        ? patterns
        : DEFAULT_AUTO_APP_PATTERNS;
    var haystack = (
        String(toplevel.appId || "") + " " +
        String(toplevel.className || "") + " " +
        String(toplevel.class || "") + " " +
        String(toplevel.title || "")
    ).toLowerCase();

    if (haystack.trim().length === 0) return false;

    for (var i = 0; i < list.length; i++) {
        var pat = String(list[i] || "").trim().toLowerCase();
        if (pat.length > 0 && haystack.indexOf(pat) >= 0) {
            return true;
        }
    }
    return false;
}

function isGameContentType(toplevel) {
    if (!toplevel) return false;
    return String(toplevel.contentType || "").trim().toLowerCase() === "game";
}

function shouldAutoActivate(toplevel, options) {
    var opts = options || {};
    if (opts.enabled === false) return false;
    if (!toplevel) return false;
    if (isGameContentType(toplevel)) return true;
    if (matchesGameApp(toplevel, opts.autoAppPatterns)) return true;
    if (opts.autoOnFullscreen === true && toplevel.fullscreen === true) return true;
    return false;
}

// Evaluate an edge-triggered gesture while Game Mode is active.
// When suppressTouchGestures is true:
//   - Escape actions (home:show, recents:toggle) fall through to double-swipe confirmation.
//   - All other edge actions hard-block immediately without arming double-swipe.
// When requireDoubleSwipe is true:
//   - First swipe records { armedAction: action, armedAtMs: nowMs } and returns { allow: false, armed: true, state }.
//   - Second matching swipe within windowMs returns { allow: true, armed: false, state: createState() }.
function evaluateEdgeGesture(state, action, nowMs, windowMs, options) {
    var opts = options || {};
    var active = (opts.active !== undefined) ? !!opts.active : true;
    var suppressTouchGestures = opts.suppressTouchGestures === true;
    var requireDoubleSwipe = (opts.requireDoubleSwipe !== undefined) ? !!opts.requireDoubleSwipe : true;
    var winMs = (typeof windowMs === "number" && windowMs > 0)
        ? windowMs
        : DEFAULT_DOUBLE_SWIPE_WINDOW_MS;
    var act = String(action || "");
    var now = Number(nowMs || 0);

    if (active && suppressTouchGestures && !isGameEscapeAction(act)) {
        return {
            allow: false,
            armed: false,
            blocked: true,
            state: createState()
        };
    }

    if (!active || !requireDoubleSwipe || !act) {
        return {
            allow: true,
            armed: false,
            state: createState()
        };
    }

    var st = state || createState();
    var elapsed = now - Number(st.armedAtMs || 0);
    if (st.armedAction === act && st.armedAtMs > 0 && elapsed >= 0 && elapsed <= winMs) {
        return {
            allow: true,
            armed: false,
            state: createState()
        };
    }

    return {
        allow: false,
        armed: true,
        state: {
            armedAction: act,
            armedAtMs: now
        }
    };
}
