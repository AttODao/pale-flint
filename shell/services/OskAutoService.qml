// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core"
import "../compositor"
import "../core/OskAutoPolicy.js" as Policy

// Auto-show / auto-hide service for futaba OSK driven by pale-flint-osk-focus-watch
// (fcitx5 D-Bus text-input focus watcher). Suppressed when a physical keyboard is
// attached, debounced on focus-out to prevent flicker, and logs transitions once.
Scope {
    id: root

    property var policyState: Policy.createState()
    readonly property alias available: daemon.available
    readonly property alias lastError: daemon.lastError
    property bool _externalFocused: false
    property bool _shellInputFocused: false
    property var _shellInputSources: ({})
    property bool suppressed: false
    property bool dpmsOff: false
    property bool lockActive: false
    property bool _lastEffectiveFocused: false

    readonly property bool effectiveFocused: !suppressed && (_externalFocused || _shellInputFocused)
    readonly property bool autoShowEnabled: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false
    readonly property bool hideOnPhysicalKeyboard: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.hideOnPhysicalKeyboard !== false
    readonly property int hideDelayMs: (Config.tablet && Config.tablet.osk && typeof Config.tablet.osk.hideDelayMs === "number" && Config.tablet.osk.hideDelayMs >= 0)
        ? Config.tablet.osk.hideDelayMs
        : Policy.DEFAULT_HIDE_DELAY_MS
    readonly property bool watcherActive: Profile.isTabletDevice && autoShowEnabled && !dpmsOff && !lockActive

    signal oskFocusChanged(bool focused)

    function setAutoShow(enabled) {
        Config.setStateValue("tablet.osk.autoShow", !!enabled);
    }

    function toggleAutoShow() {
        setAutoShow(!autoShowEnabled);
    }

    function setShellInputFocused(focused, source) {
        const key = String(source || "default");
        const nextMap = {};
        const cur = root._shellInputSources || {};
        for (const k in cur) {
            if (Object.prototype.hasOwnProperty.call(cur, k) && cur[k]) {
                nextMap[k] = true;
            }
        }
        if (focused) {
            nextMap[key] = true;
        } else {
            delete nextMap[key];
        }
        root._shellInputSources = nextMap;
        root._shellInputFocused = Object.keys(nextMap).length > 0;
        root._syncFocus(Date.now());
    }

    function _syncFocus(nowMs) {
        const eff = !root.suppressed && (root._externalFocused || root._shellInputFocused);
        if (eff === root._lastEffectiveFocused) return;
        root._lastEffectiveFocused = eff;
        root.handleFocusEvent(eff, nowMs);
    }

    onWatcherActiveChanged: {
        if (!watcherActive) {
            root._externalFocused = false;
            root._syncFocus(Date.now());
        }
    }

    onSuppressedChanged: {
        if (root.suppressed) {
            hideTimer.stop();
            const wasFocused = root._lastEffectiveFocused;
            root._lastEffectiveFocused = false;
            root.policyState = Policy.onSuppressed(root.policyState).state;
            CompositorAdapter.oskCommand("hide");
            if (wasFocused) {
                root.oskFocusChanged(false);
            }
        } else {
            root._syncFocus(Date.now());
        }
    }

    function handleFocusEvent(focused, nowMs) {
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        const eff = !root.suppressed && !!focused;
        const res = Policy.onFocusEvent(policyState, eff, ts, {
            enabled: autoShowEnabled,
            isTabletDevice: Profile.isTabletDevice,
            hideOnPhysicalKbd: hideOnPhysicalKeyboard,
            hardwareInputAttached: Profile.hardwareInputAttached
        });
        policyState = res.state;
        if (res.cancelHideTimer) {
            hideTimer.stop();
        }
        if (res.startHideTimer) {
            hideTimer.interval = Math.max(0, hideDelayMs);
            hideTimer.restart();
        }
        if (res.action === "show") {
            CompositorAdapter.oskCommand("show");
        }
        oskFocusChanged(eff);
        return res;
    }

    function handleManualOskCommand(action) {
        const res = Policy.onManualCommand(policyState, action);
        policyState = res.state;
        hideTimer.stop();
    }

    function _handleLine(line) {
        const raw = String(line || "").trim();
        if (!raw) return;
        try {
            const obj = JSON.parse(raw);
            if (obj && typeof obj.focused === "boolean") {
                daemon.markHealthy("pale-flint: OskAutoService active (fcitx5 focus watcher)");
                root._externalFocused = obj.focused;
                root._syncFocus(Date.now());
            }
        } catch (e) {
            // Ignore malformed JSON lines.
        }
    }

    Timer {
        id: hideTimer
        interval: root.hideDelayMs
        repeat: false
        onTriggered: {
            const res = Policy.onHideTimerExpired(root.policyState);
            root.policyState = res.state;
            if (res.action === "hide") {
                CompositorAdapter.oskCommand("hide");
            }
        }
    }

    DaemonProcess {
        id: daemon
        active: root.watcherActive
        serviceName: "OskAutoService"
        binName: "pale-flint-osk-focus-watch"
        fallbackPath: "./helpers/osk-focus-watch"
        onLineReceived: function(line) { root._handleLine(line); }
    }
}
