// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../compositor"
import "../core/OskAutoPolicy.js" as Policy

// Auto-show / auto-hide service for OSK backends ("auto" | "futaba" | "builtin" | "wvkbd" | "squeekboard").
// Synchronizes visibility state with futaba>>visible socket2 events, drives built-in
// session TouchKeyboard for shell text inputs when futaba is absent, and dispatches
// wvkbd/squeekboard when configured.
Scope {
    id: root

    property var policyState: Policy.createState()
    readonly property alias available: daemon.available
    readonly property alias lastError: daemon.lastError
    property bool _externalFocused: false
    property bool _shellInputFocused: false
    property var _shellInputSources: ({})
    property var _shellInputTargets: ({})
    property var _shellInputOrder: []
    property var activeShellInputTarget: null
    property bool _builtinManualOpen: false
    property bool suppressed: false
    property bool dpmsOff: false
    property bool lockActive: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)
    property bool _lastEffectiveFocused: false
    property var _lastSyncedFutabaAutoShow: null
    property bool _lastNativeFutabaAutoShowDesired: false
    // Optional test hook: function(argv) -> void. When null, spawns Quickshell.Io.Process.
    property var externalCommandRunner: null

    readonly property string configuredBackend: Policy.normalizeBackend(
        (Config.tablet && Config.tablet.osk) ? Config.tablet.osk.backend : "auto"
    )
    readonly property string effectiveBackend: Policy.resolveEffectiveBackend(
        configuredBackend,
        CompositorAdapter.futabaLoaded
    )
    readonly property bool builtinActive: effectiveBackend === "builtin"
    readonly property bool showBuiltinKeyboard: builtinActive
        && !suppressed
        && !dpmsOff
        && !lockActive
        && policyState.visible
        && ((Profile.isTablet && _shellInputFocused) || _builtinManualOpen)
    readonly property bool effectiveFocused: !suppressed && (
        builtinActive ? _shellInputFocused : (_externalFocused || _shellInputFocused)
    )
    readonly property bool oskVisible: !suppressed && !dpmsOff && !lockActive && !!(policyState && policyState.visible)
    readonly property bool autoShowEnabled: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false
    readonly property bool hideOnPhysicalKeyboard: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.hideOnPhysicalKeyboard !== false
    readonly property bool nativeFutabaAutoShowDesired: Profile.isTablet
        && effectiveBackend === "futaba"
        && autoShowEnabled
        && !(hideOnPhysicalKeyboard && Profile.hardwareInputAttached)
    readonly property int hideDelayMs: (Config.tablet && Config.tablet.osk && typeof Config.tablet.osk.hideDelayMs === "number" && Config.tablet.osk.hideDelayMs >= 0)
        ? Config.tablet.osk.hideDelayMs
        : Policy.DEFAULT_HIDE_DELAY_MS
    readonly property bool watcherActive: Profile.isTablet
        && autoShowEnabled
        && !(hideOnPhysicalKeyboard && Profile.hardwareInputAttached)
        && !dpmsOff
        && !lockActive
        && effectiveBackend !== "builtin"

    signal oskFocusChanged(bool focused)

    Component.onCompleted: {
        root._lastNativeFutabaAutoShowDesired = root.nativeFutabaAutoShowDesired;
        root._syncFutabaAutoShow();
    }

    Connections {
        target: CompositorAdapter
        function onFutabaVisibilityChanged(visible) {
            if (root.effectiveBackend !== "futaba") return;
            hideTimer.stop();
            const res = Policy.onExternalVisibilityChanged(root.policyState, !!visible);
            root.policyState = res.state;
        }
        function onFutabaProbedChanged() {
            root._syncFutabaAutoShow();
        }
        function onConfigReloaded() {
            root._lastSyncedFutabaAutoShow = null;
            root._syncFutabaAutoShow();
        }
    }

    function _syncFutabaAutoShow() {
        if (!CompositorAdapter.futabaProbed || root.effectiveBackend !== "futaba") {
            return;
        }
        const desired = root.nativeFutabaAutoShowDesired;
        if (desired === root._lastSyncedFutabaAutoShow) {
            return;
        }
        CompositorAdapter.setFutabaAutoShow(desired);
        root._lastSyncedFutabaAutoShow = desired;
    }

    function setAutoShow(enabled) {
        Config.setStateValue("tablet.osk.autoShow", !!enabled);
    }

    function toggleAutoShow() {
        setAutoShow(!autoShowEnabled);
    }

    function setShellInputFocused(focused, source, target) {
        const key = String(source || "default");
        const nextMap = {};
        const cur = root._shellInputSources || {};
        for (const k in cur) {
            if (Object.prototype.hasOwnProperty.call(cur, k) && cur[k]) {
                nextMap[k] = true;
            }
        }
        const nextTargets = {};
        const curTargets = root._shellInputTargets || {};
        for (const tk in curTargets) {
            if (Object.prototype.hasOwnProperty.call(curTargets, tk) && curTargets[tk]) {
                nextTargets[tk] = curTargets[tk];
            }
        }
        const nextOrder = [];
        const curOrder = root._shellInputOrder || [];
        for (let i = 0; i < curOrder.length; i++) {
            if (curOrder[i] !== key) {
                nextOrder.push(curOrder[i]);
            }
        }
        if (focused) {
            nextMap[key] = true;
            if (target) {
                nextTargets[key] = target;
            }
            nextOrder.push(key);
        } else {
            delete nextMap[key];
            delete nextTargets[key];
        }
        root._shellInputSources = nextMap;
        root._shellInputTargets = nextTargets;
        root._shellInputOrder = nextOrder;
        root._shellInputFocused = Object.keys(nextMap).length > 0;
        let resolvedTarget = null;
        for (let j = nextOrder.length - 1; j >= 0; j--) {
            const candidate = nextTargets[nextOrder[j]];
            if (candidate) {
                resolvedTarget = candidate;
                break;
            }
        }
        root.activeShellInputTarget = resolvedTarget;
        root._syncFocus(Date.now());
    }

    function sendBuiltinKey(ch) {
        const target = root.activeShellInputTarget;
        if (!target || !ch) return false;
        const text = String(ch);
        if (typeof target.appendChar === "function") {
            target.appendChar(text);
            return true;
        }
        if (typeof target.insert === "function" && typeof target.cursorPosition === "number") {
            if (target.selectionStart !== undefined && target.selectionEnd !== undefined
                    && target.selectionStart !== target.selectionEnd
                    && typeof target.remove === "function") {
                const start = Math.min(target.selectionStart, target.selectionEnd);
                const end = Math.max(target.selectionStart, target.selectionEnd);
                target.remove(start, end);
            }
            target.insert(target.cursorPosition, text);
            return true;
        }
        return false;
    }

    function sendBuiltinBackspace() {
        const target = root.activeShellInputTarget;
        if (!target) return false;
        if (typeof target.backspace === "function") {
            target.backspace();
            return true;
        }
        if (typeof target.remove === "function" && typeof target.cursorPosition === "number") {
            if (target.selectionStart !== undefined && target.selectionEnd !== undefined
                    && target.selectionStart !== target.selectionEnd) {
                const start = Math.min(target.selectionStart, target.selectionEnd);
                const end = Math.max(target.selectionStart, target.selectionEnd);
                target.remove(start, end);
                return true;
            }
            if (target.cursorPosition > 0) {
                target.remove(target.cursorPosition - 1, target.cursorPosition);
                return true;
            }
            return true;
        }
        return false;
    }

    function sendBuiltinSubmit() {
        const target = root.activeShellInputTarget;
        if (!target) return false;
        if (typeof target.submit === "function") {
            target.submit();
            return true;
        }
        if (typeof target.accepted === "function") {
            target.accepted();
            return true;
        }
        if (typeof target.insert === "function" && typeof target.cursorPosition === "number") {
            target.insert(target.cursorPosition, "\n");
            return true;
        }
        return false;
    }

    function _dispatchBackendAction(action) {
        const backend = root.effectiveBackend;
        const act = String(action || "toggle").trim().toLowerCase();
        if (backend === "builtin") {
            if (act === "hide") {
                root._builtinManualOpen = false;
            }
            return true;
        }
        if (backend === "wvkbd" || backend === "squeekboard") {
            if (act !== "show" && act !== "hide" && act !== "toggle") {
                return false;
            }
            const argv = Policy.externalBackendCommand(backend, act);
            if (!argv) return false;
            if (typeof root.externalCommandRunner === "function") {
                root.externalCommandRunner(argv);
                return true;
            }
            externalOskProc.command = argv;
            externalOskProc.running = true;
            return true;
        }
        CompositorAdapter.oskCommand(act);
        return true;
    }

    function _syncFocus(nowMs) {
        const eff = !root.suppressed && (
            root.builtinActive ? root._shellInputFocused : (root._externalFocused || root._shellInputFocused)
        );
        if (eff === root._lastEffectiveFocused) return;
        root._lastEffectiveFocused = eff;
        root.handleFocusEvent(eff, nowMs);
    }

    onEffectiveBackendChanged: {
        if (!builtinActive) {
            root._builtinManualOpen = false;
        }
        root._syncFutabaAutoShow();
        root._syncFocus(Date.now());
    }

    onNativeFutabaAutoShowDesiredChanged: {
        const prevDesired = root._lastNativeFutabaAutoShowDesired;
        const desired = root.nativeFutabaAutoShowDesired;
        root._lastNativeFutabaAutoShowDesired = desired;
        if (prevDesired && !desired && root.effectiveBackend === "futaba"
                && root.policyState && root.policyState.visible) {
            hideTimer.stop();
            root.policyState = Policy.onSuppressed(root.policyState).state;
            root._dispatchBackendAction("hide");
        }
        root._syncFutabaAutoShow();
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
            const wasVisible = !!(root.policyState && root.policyState.visible);
            root._lastEffectiveFocused = false;
            root._builtinManualOpen = false;
            root.policyState = Policy.onSuppressed(root.policyState).state;
            if (wasVisible || wasFocused) {
                root._dispatchBackendAction("hide");
            }
            if (wasFocused) {
                root.oskFocusChanged(false);
            }
        } else {
            root._syncFocus(Date.now());
        }
    }

    Connections {
        target: Profile
        function onIsTabletChanged() {
            if (!Profile.isTablet && !root._builtinManualOpen && root.builtinActive
                    && root.policyState && root.policyState.visible) {
                hideTimer.stop();
                root.policyState = Policy.onSuppressed(root.policyState).state;
            }
        }
    }

    function handleFocusEvent(focused, nowMs) {
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        const eff = !root.suppressed && !!focused;
        const res = Policy.onFocusEvent(policyState, eff, ts, {
            enabled: autoShowEnabled,
            isTabletDevice: Profile.isTablet,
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
            root._dispatchBackendAction("show");
        }
        oskFocusChanged(eff);
        return res;
    }

    function handleManualOskCommand(action) {
        const res = Policy.onManualCommand(policyState, action);
        policyState = res.state;
        hideTimer.stop();
        if (root.effectiveBackend === "builtin") {
            const act = String(action || "toggle").trim().toLowerCase();
            if (act === "show" || act === "hide" || act === "toggle") {
                root._builtinManualOpen = !!res.state.visible;
            }
        }
        return res;
    }

    function requestOskCommand(action) {
        const act = String(action || "toggle").trim().toLowerCase();
        if (act === "show" || act === "hide" || act === "toggle") {
            root.handleManualOskCommand(act);
            if (root.effectiveBackend === "builtin") {
                return true;
            }
            return root._dispatchBackendAction(act);
        }
        if (root.effectiveBackend === "futaba") {
            CompositorAdapter.oskCommand(act);
            return true;
        }
        return false;
    }

    function _handleLine(line) {
        const raw = String(line || "").trim();
        if (!raw) return;
        try {
            const obj = JSON.parse(raw);
            if (obj && typeof obj.focused === "boolean") {
                daemon.markHealthy("pale-flint: OskAutoService active (IME focus watcher)");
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
                root._builtinManualOpen = false;
                root._dispatchBackendAction("hide");
            }
        }
    }

    Process {
        id: externalOskProc
    }

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "osk" && root.watcherActive && data && typeof data.focused === "boolean") {
                root._externalFocused = data.focused;
                root._syncFocus(Date.now());
            }
        }
    }

    DaemonProcess {
        id: daemon
        active: root.watcherActive && !root._daemonConnected
        serviceName: "OskAutoService"
        binName: "pale-flint-osk-focus-watch"
        fallbackPath: "./helpers/osk-focus-watch"
        onLineReceived: function(line) { root._handleLine(line); }
    }
}
