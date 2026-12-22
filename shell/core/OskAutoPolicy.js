.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure state & debounce policy for futaba auto-show / auto-hide on text input focus.
// Suppresses auto-show when a physical keyboard is attached and debounces focus-out
// hides so switching between two text fields never flickers the OSK.

var DEFAULT_HIDE_DELAY_MS = 250;

function createState() {
    return {
        focused: false,
        visible: false,
        manualOverride: "",
        pendingHide: false,
        lastEventMs: 0
    };
}

function shouldAutoShow(enabled, isTabletDevice, hideOnPhysicalKbd, hardwareInputAttached, manualOverride) {
    if (!enabled) return false;
    if (!isTabletDevice) return false;
    if (hideOnPhysicalKbd && hardwareInputAttached) return false;
    if (String(manualOverride || "") === "hide") return false;
    return true;
}

function onFocusEvent(state, focused, nowMs, options) {
    var st = state || createState();
    var opts = options || {};
    var isFocused = !!focused;
    var now = Number(nowMs || 0);

    var next = {
        focused: isFocused,
        visible: !!st.visible,
        manualOverride: "",
        pendingHide: false,
        lastEventMs: now
    };

    if (isFocused) {
        var allow = shouldAutoShow(
            opts.enabled !== false,
            opts.isTabletDevice !== false,
            opts.hideOnPhysicalKbd !== false,
            !!opts.hardwareInputAttached,
            ""
        );
        if (allow && !next.visible) {
            next.visible = true;
            return {
                action: "show",
                startHideTimer: false,
                cancelHideTimer: true,
                state: next
            };
        }
        return {
            action: "none",
            startHideTimer: false,
            cancelHideTimer: true,
            state: next
        };
    }

    // Focus lost: defer hide until hideDelayMs expires so rapid focus-out -> focus-in
    // between two inputs does not flicker futaba.
    if (next.visible) {
        next.pendingHide = true;
        return {
            action: "none",
            startHideTimer: true,
            cancelHideTimer: false,
            state: next
        };
    }

    return {
        action: "none",
        startHideTimer: false,
        cancelHideTimer: false,
        state: next
    };
}

function onHideTimerExpired(state) {
    var st = state || createState();
    var next = {
        focused: !!st.focused,
        visible: !!st.visible,
        manualOverride: String(st.manualOverride || ""),
        pendingHide: false,
        lastEventMs: Number(st.lastEventMs || 0)
    };

    if (st.pendingHide && !st.focused && st.visible) {
        next.visible = false;
        return {
            action: "hide",
            state: next
        };
    }

    return {
        action: "none",
        state: next
    };
}

function onManualCommand(state, command) {
    var st = state || createState();
    var cmd = String(command || "toggle");
    var next = {
        focused: !!st.focused,
        visible: !!st.visible,
        manualOverride: String(st.manualOverride || ""),
        pendingHide: false,
        lastEventMs: Number(st.lastEventMs || 0)
    };

    if (cmd === "hide") {
        next.visible = false;
        next.manualOverride = "hide";
    } else if (cmd === "show") {
        next.visible = true;
        next.manualOverride = "show";
    } else if (cmd === "toggle") {
        next.visible = !next.visible;
        next.manualOverride = next.visible ? "show" : "hide";
    }

    return {
        state: next
    };
}

function onSuppressed(state) {
    var st = state || createState();
    return {
        action: "hide",
        state: {
            focused: false,
            visible: false,
            manualOverride: "",
            pendingHide: false,
            lastEventMs: Number(st.lastEventMs || 0)
        }
    };
}
