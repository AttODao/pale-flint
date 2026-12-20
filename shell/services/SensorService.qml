import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/DisplayModeModel.js" as DisplayModeModel
import "../compositor"
import "../compositor/HyprlandLua.js" as HyprlandLua

// Auto-rotation service backed by `pale-flint-sensor-watch` (steinerd / iio-sensor-proxy).
// Respects `rotationLocked` persisted in state.json, applies Hyprland monitor
// transforms via CompositorAdapter, updates Profile.isPortrait, and logs each
// state transition once (never spams logs on failure).
Scope {
    id: root

    property string orientation: "normal"
    property bool available: false
    property string lastError: ""
    property bool _loggedRunning: false
    property bool _loggedFailure: false
    property int _retryCount: 0
    readonly property int maxRetries: 8
    readonly property var _backoffDelaysMs: [2000, 4000, 8000, 16000, 30000]
    property string _pendingMonName: ""
    property int _pendingTransform: 0
    property string _monQueryBuf: ""
    property bool suspended: false
    property string _deferredOrientation: ""

    readonly property bool rotationLocked: Profile.rotationLocked
    readonly property bool enabled: Profile.isTabletDevice && !rotationLocked

    signal orientationChangedTo(string orientation, int transform, bool portrait)

    function transformForOrientation(orient) {
        switch (String(orient || "normal")) {
        case "right-up":
            return 3;
        case "bottom-up":
            return 2;
        case "left-up":
            return 1;
        case "normal":
        default:
            return 0;
        }
    }

    function isPortraitOrientation(orient) {
        const o = String(orient || "normal");
        return o === "right-up" || o === "left-up";
    }

    function setRotationLocked(locked) {
        const next = !!locked;
        Config.setStateValue("tablet.rotationLocked", next);
        Config.setStateValue("tablet.autoRotate", !next);
    }

    function toggleRotationLock() {
        setRotationLocked(!rotationLocked);
    }

    function applyOrientation(orient) {
        const normalized = String(orient || "normal");
        if (normalized !== "normal" && normalized !== "right-up"
                && normalized !== "bottom-up" && normalized !== "left-up") {
            return;
        }
        orientation = normalized;
        if (rotationLocked) return;
        if (suspended) {
            _deferredOrientation = normalized;
            return;
        }

        const transform = transformForOrientation(normalized);
        const mon = CompositorAdapter.focusedMonitor;
        const monName = mon ? String(mon.name || "") : "";
        if (monName.length > 0) {
            const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
            if (sig) {
                _pendingMonName = monName;
                _pendingTransform = transform;
                if (!monQueryProc.running) {
                    _monQueryBuf = "";
                    monQueryProc.command = ["hyprctl", "monitors", "-j"];
                    monQueryProc.running = true;
                }
            } else {
                CompositorAdapter.setMonitorTransform(monName, transform);
            }
        }
        const portrait = isPortraitOrientation(normalized);
        Profile.isPortrait = portrait;
        orientationChangedTo(normalized, transform, portrait);
    }

    function _handleLine(line) {
        const raw = String(line || "").trim();
        if (!raw) return;
        try {
            const obj = JSON.parse(raw);
            if (obj && obj.orientation) {
                available = true;
                lastError = "";
                _retryCount = 0;
                retryTimer.stop();
                if (!_loggedRunning) {
                    _loggedRunning = true;
                    _loggedFailure = false;
                    console.log("pale-flint: SensorService active (orientation=" + obj.orientation + ")");
                }
                applyOrientation(String(obj.orientation));
            }
        } catch (e) {
            // Ignore malformed lines.
        }
    }

    onEnabledChanged: {
        if (!enabled) {
            retryTimer.stop();
            _retryCount = 0;
        }
    }

    onSuspendedChanged: {
        if (!suspended && _deferredOrientation.length > 0) {
            const pending = _deferredOrientation;
            _deferredOrientation = "";
            if (!rotationLocked) {
                applyOrientation(pending);
            }
        }
    }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: {
            if (root.enabled && !watchProc.running) {
                watchProc.running = true;
            }
        }
    }

    Process {
        id: monQueryProc
        objectName: "monQueryProc"
        stdout: StdioCollector {
            onStreamFinished: root._monQueryBuf = text
        }
        onExited: function(code) {
            const targetMon = root._pendingMonName;
            const targetTransform = root._pendingTransform;
            root._pendingMonName = "";
            if (root.suspended) {
                root._monQueryBuf = "";
                root._deferredOrientation = root.orientation;
                return;
            }
            if (code === 0 && root._monQueryBuf && targetMon) {
                const parsed = DisplayModeModel.parseMonitorModes(root._monQueryBuf, targetMon, []);
                root._monQueryBuf = "";
                if (parsed.available && parsed.monitor) {
                    if (parsed.monitor.dpmsStatus === false) {
                        root._deferredOrientation = root.orientation;
                        return;
                    }
                    const updated = Object.assign({}, parsed.monitor, { transform: targetTransform });
                    const luaExpr = HyprlandLua.monitor(updated, updated.refreshRate);
                    if (luaExpr) {
                        monApplyProc.command = ["hyprctl", "eval", luaExpr];
                        monApplyProc.running = true;
                        return;
                    }
                }
            }
            root._monQueryBuf = "";
            if (targetMon) {
                CompositorAdapter.setMonitorTransform(targetMon, targetTransform);
            }
        }
    }

    Process {
        id: monApplyProc
        objectName: "monApplyProc"
    }

    Process {
        id: watchProc
        running: root.enabled
        command: [
            "sh", "-c",
            "if command -v pale-flint-sensor-watch >/dev/null 2>&1; then exec pale-flint-sensor-watch; " +
            "elif [ -x ./helpers/sensor-watch ]; then exec ./helpers/sensor-watch; " +
            "else exit 127; fi"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                root._handleLine(line);
            }
        }
        onExited: function(code) {
            root.available = false;
            if (root.enabled && code !== 0) {
                root.lastError = "sensor-watch exited (" + code + ")";
                if (!root._loggedFailure) {
                    root._loggedFailure = true;
                    root._loggedRunning = false;
                    console.warn("pale-flint: SensorService unavailable (" + root.lastError + ")");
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
