import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../compositor"

// Auto-rotation service backed by `pale-flint-sensor-watch` (iio-sensor-proxy).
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

    readonly property bool rotationLocked: Profile.rotationLocked
    readonly property bool enabled: Profile.isTabletDevice && !rotationLocked

    signal orientationChangedTo(string orientation, int transform, bool portrait)

    function transformForOrientation(orient) {
        switch (String(orient || "normal")) {
        case "right-up":
            return 1;
        case "bottom-up":
            return 2;
        case "left-up":
            return 3;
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

        const transform = transformForOrientation(normalized);
        const mon = CompositorAdapter.focusedMonitor;
        const monName = mon ? String(mon.name || "") : "";
        if (monName.length > 0) {
            CompositorAdapter.setMonitorTransform(monName, transform);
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
            }
        }
    }
}
