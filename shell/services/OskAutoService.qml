import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../compositor"
import "../core/OskAutoPolicy.js" as Policy

// Auto-show / auto-hide service for futaba OSK driven by pale-flint-osk-focus-watch
// (fcitx5 D-Bus text-input focus watcher). Suppressed when a physical keyboard is
// attached, debounced on focus-out to prevent flicker, and logs transitions once.
Scope {
    id: root

    property var policyState: Policy.createState()
    property bool available: false
    property string lastError: ""
    property bool _externalFocused: false
    property bool _shellInputFocused: false
    property var _shellInputSources: ({})
    property bool suppressed: false
    property bool _lastEffectiveFocused: false
    property bool _loggedRunning: false
    property bool _loggedFailure: false
    property int _retryCount: 0
    readonly property int maxRetries: 8
    readonly property var _backoffDelaysMs: [2000, 4000, 8000, 16000, 30000]

    readonly property bool effectiveFocused: !suppressed && (_externalFocused || _shellInputFocused)
    readonly property bool autoShowEnabled: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false
    readonly property bool hideOnPhysicalKeyboard: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.hideOnPhysicalKeyboard !== false
    readonly property int hideDelayMs: (Config.tablet && Config.tablet.osk && typeof Config.tablet.osk.hideDelayMs === "number" && Config.tablet.osk.hideDelayMs >= 0)
        ? Config.tablet.osk.hideDelayMs
        : Policy.DEFAULT_HIDE_DELAY_MS
    readonly property bool watcherActive: Profile.isTabletDevice && autoShowEnabled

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
                available = true;
                lastError = "";
                _retryCount = 0;
                retryTimer.stop();
                if (!_loggedRunning) {
                    _loggedRunning = true;
                    _loggedFailure = false;
                    console.log("pale-flint: OskAutoService active (fcitx5 focus watcher)");
                }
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

    onWatcherActiveChanged: {
        if (!watcherActive) {
            retryTimer.stop();
            _retryCount = 0;
        }
    }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: {
            if (root.watcherActive && !watchProc.running) {
                watchProc.running = true;
            }
        }
    }

    Process {
        id: watchProc
        running: root.watcherActive
        command: [
            "sh", "-c",
            "if command -v pale-flint-osk-focus-watch >/dev/null 2>&1; then exec pale-flint-osk-focus-watch; " +
            "elif [ -x ./helpers/osk-focus-watch ]; then exec ./helpers/osk-focus-watch; " +
            "else exit 127; fi"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                root._handleLine(line);
            }
        }
        onExited: function(code) {
            root.available = false;
            if (root.watcherActive && code !== 0) {
                root.lastError = "osk-focus-watch exited (" + code + ")";
                if (!root._loggedFailure) {
                    root._loggedFailure = true;
                    root._loggedRunning = false;
                    console.warn("pale-flint: OskAutoService unavailable (" + root.lastError + ")");
                }
                if (code !== 127 && root._retryCount < root.maxRetries) {
                    const idx = Math.min(root._retryCount, root._backoffDelaysMs.length - 1);
                    retryTimer.interval = root._backoffDelaysMs[idx];
                    root._retryCount += 1;
                    retryTimer.restart();
                }
            }
        }
    }
}
