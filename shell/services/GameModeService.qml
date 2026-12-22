// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../compositor"
import "../core/GameModePolicy.js" as Policy

// Game / Accidental-Touch Guard Service.
// Pure QtObject (zero Quickshell imports) so qmltestrunner tests it directly.
// Tracks manual toggle (state.json tablet.gameModeManual) + auto-detection on
// CompositorAdapter.activeToplevel, suppresses non-critical toasts when active,
// and gates edge gestures behind double-swipe confirmation.
QtObject {
    id: root

    property var _guardState: Policy.createState()
    property bool isHomeVisible: false

    readonly property bool enabled: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.enable !== false
    readonly property bool manualActive: !!(Config.tablet && Config.tablet.gameModeManual === true)
    readonly property var autoAppPatterns: (Config.tablet && Config.tablet.gameMode && Config.tablet.gameMode.autoAppPatterns && typeof Config.tablet.gameMode.autoAppPatterns !== "string" && typeof Config.tablet.gameMode.autoAppPatterns.length === "number")
        ? Config.tablet.gameMode.autoAppPatterns
        : Policy.DEFAULT_AUTO_APP_PATTERNS
    readonly property bool autoOnFullscreen: !!(Config.tablet && Config.tablet.gameMode && Config.tablet.gameMode.autoOnFullscreen === true)
    readonly property bool requireDoubleSwipe: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.requireDoubleSwipe !== false
    readonly property bool blockFullscreenGestures: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.blockFullscreenGestures !== false
    readonly property int doubleSwipeWindowMs: (Config.tablet && Config.tablet.gameMode && typeof Config.tablet.gameMode.doubleSwipeWindowMs === "number" && Config.tablet.gameMode.doubleSwipeWindowMs > 0)
        ? Config.tablet.gameMode.doubleSwipeWindowMs
        : Policy.DEFAULT_DOUBLE_SWIPE_WINDOW_MS
    readonly property bool suppressToastsConfig: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.suppressToasts !== false
    readonly property bool suppressTouchGesturesConfig: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.suppressTouchGestures !== false

    readonly property bool desktopAutoEnable: !!(Config.tablet && Config.tablet.gameMode && Config.tablet.gameMode.desktopAutoEnable === true)
    readonly property bool autoEligible: Profile.isTablet || desktopAutoEnable

    readonly property bool autoActive: enabled && autoEligible && !isHomeVisible && Policy.shouldAutoActivate(CompositorAdapter.activeToplevel, {
        enabled: enabled,
        autoAppPatterns: autoAppPatterns,
        autoOnFullscreen: autoOnFullscreen
    })

    readonly property bool active: enabled && (manualActive || autoActive)
    readonly property bool suppressToasts: active && suppressToastsConfig
    readonly property bool suppressTouchGestures: active && suppressTouchGesturesConfig

    signal doubleSwipeArmed(string action, string hintText)
    signal gameModeChanged(bool active, bool manual)

    onActiveChanged: {
        if (!active) {
            _guardState = Policy.createState();
        }
        gameModeChanged(active, manualActive);
    }

    function resetGuard() {
        _guardState = Policy.createState();
    }

    function setManual(mode) {
        let next = manualActive;
        if (mode === true || mode === "on" || mode === "true") {
            next = true;
        } else if (mode === false || mode === "off" || mode === "false") {
            next = false;
        } else {
            next = !manualActive;
        }
        Config.setStateValue("tablet.gameModeManual", next);
        if (!next) {
            _guardState = Policy.createState();
        }
        return next;
    }

    function toggle() {
        return setManual("toggle");
    }

    function isFullscreenGestureBlocked() {
        return active && blockFullscreenGestures;
    }

    // Hard-blocks fullscreen multi-finger gestures (3-finger swipes, etc.)
    // when Game Mode is active and blockFullscreenGestures is enabled.
    function checkFullscreenGesture(action) {
        const res = Policy.evaluateFullscreenGesture(action, {
            active: active,
            blockFullscreenGestures: blockFullscreenGestures
        });
        return res.allow;
    }

    // Returns true if the edge-triggered action may execute now, or false if
    // it was intercepted on the first swipe (and emits doubleSwipeArmed).
    function checkEdgeGesture(action, nowMs) {
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        const res = Policy.evaluateEdgeGesture(_guardState, action, ts, doubleSwipeWindowMs, {
            active: active,
            requireDoubleSwipe: requireDoubleSwipe,
            suppressTouchGestures: suppressTouchGesturesConfig
        });
        _guardState = res.state;
        if (!res.allow && res.armed) {
            doubleSwipeArmed(String(action || ""), "もう一度スワイプで操作");
        }
        return res.allow;
    }
}
