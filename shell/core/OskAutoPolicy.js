.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure state & debounce policy for futaba auto-show / auto-hide on text input focus.
// Suppresses auto-show when a physical keyboard is attached and debounces focus-out
// hides so switching between two text fields never flickers the OSK.

var DEFAULT_HIDE_DELAY_MS = 250;
var VALID_BACKENDS = ["auto", "futaba", "builtin", "wvkbd", "squeekboard"];

function normalizeBackend(raw) {
    var b = (raw === null || raw === undefined) ? "" : String(raw).trim().toLowerCase();
    for (var i = 0; i < VALID_BACKENDS.length; i++) {
        if (VALID_BACKENDS[i] === b) {
            return b;
        }
    }
    return "auto";
}

function resolveEffectiveBackend(configuredBackend, futabaLoaded) {
    var cfg = normalizeBackend(configuredBackend);
    if (cfg === "auto") {
        return futabaLoaded ? "futaba" : "builtin";
    }
    return cfg;
}

function externalBackendCommand(backend, action) {
    var b = normalizeBackend(backend);
    var act = String(action || "toggle").trim().toLowerCase();
    if (act !== "show" && act !== "hide" && act !== "toggle") {
        act = "toggle";
    }
    if (b === "wvkbd") {
        if (act === "show") {
            return [
                "sh", "-c",
                "if pgrep -x wvkbd-mobintl >/dev/null 2>&1; then pkill -USR2 -x wvkbd-mobintl; else wvkbd-mobintl >/dev/null 2>&1 & fi"
            ];
        }
        if (act === "hide") {
            return ["sh", "-c", "pkill -USR1 -x wvkbd-mobintl 2>/dev/null || true"];
        }
        return [
            "sh", "-c",
            "if pgrep -x wvkbd-mobintl >/dev/null 2>&1; then pkill -RTMIN -x wvkbd-mobintl; else wvkbd-mobintl >/dev/null 2>&1 & fi"
        ];
    }
    if (b === "squeekboard") {
        if (act === "show") {
            return [
                "busctl", "--user", "set-property",
                "sm.puri.OSK0", "/sm/puri/OSK0", "sm.puri.OSK0", "Visible", "b", "true"
            ];
        }
        if (act === "hide") {
            return [
                "busctl", "--user", "set-property",
                "sm.puri.OSK0", "/sm/puri/OSK0", "sm.puri.OSK0", "Visible", "b", "false"
            ];
        }
        return [
            "sh", "-c",
            "cur=$(busctl --user get-property sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 Visible 2>/dev/null | awk '{print $2}'); " +
            "if [ \"$cur\" = \"true\" ]; then next=false; else next=true; fi; " +
            "busctl --user set-property sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 Visible b \"$next\""
        ];
    }
    return null;
}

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

function onExternalVisibilityChanged(state, visible) {
    var st = state || createState();
    var isVisible = !!visible;
    var next = {
        focused: !!st.focused,
        visible: isVisible,
        manualOverride: String(st.manualOverride || ""),
        pendingHide: false,
        lastEventMs: Number(st.lastEventMs || 0)
    };

    if (isVisible) {
        if (next.manualOverride === "hide") {
            next.manualOverride = "";
        }
    } else if (next.focused) {
        // Dismissed externally (e.g. futaba's own close button, swipe, or physical key)
        // while text input remains focused: keep suppressed until next focus-in.
        next.manualOverride = "hide";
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
