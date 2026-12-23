// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core"
import "../core/DisplayModeModel.js" as DisplayModeModel
import "../compositor"

// Auto-rotation service backed by `pale-flint-sensor-watch` (steinerd / iio-sensor-proxy).
// Respects `rotationLocked` persisted in state.json, applies Hyprland monitor
// transforms via CompositorAdapter, updates Profile.isPortrait, and logs each
// state transition once (never spams logs on failure).
Scope {
    id: root

    property string orientation: "normal"
    readonly property alias available: daemon.available
    readonly property alias lastError: daemon.lastError
    property bool suspended: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)
    property string _deferredOrientation: ""
    property bool _monQueryInFlight: false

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
        Config.setStateValue("tablet.autoRotate", !locked);
    }

    function toggleRotationLock() {
        setRotationLocked(!rotationLocked);
    }

    function _handleMonitorsQueryResult(targetMon, targetTransform, ok, rawJson) {
        if (root.suspended) {
            root._deferredOrientation = root.orientation;
            return;
        }
        if (ok && rawJson && targetMon) {
            const parsed = DisplayModeModel.parseMonitorModes(rawJson, targetMon, []);
            if (parsed.available && parsed.monitor) {
                if (parsed.monitor.dpmsStatus === false) {
                    root._deferredOrientation = root.orientation;
                    return;
                }
                const updated = Object.assign({}, parsed.monitor, { transform: targetTransform });
                if (CompositorAdapter.applyMonitorConfig(updated)) {
                    return;
                }
            }
        }
        if (targetMon) {
            CompositorAdapter.setMonitorTransform(targetMon, targetTransform);
        }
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
            if (CompositorAdapter.backend === "hyprland" && (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "")) {
                if (!_monQueryInFlight) {
                    _monQueryInFlight = true;
                    CompositorAdapter.queryMonitorsJson(function(ok, text) {
                        root._monQueryInFlight = false;
                        root._handleMonitorsQueryResult(monName, transform, ok, text);
                    });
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
                daemon.markHealthy("pale-flint: SensorService active (orientation=" + obj.orientation + ")");
                applyOrientation(String(obj.orientation));
            }
        } catch (e) {
            // Ignore malformed lines.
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

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "sensor" && root.enabled && data && data.orientation) {
                root.applyOrientation(String(data.orientation));
            }
        }
    }

    DaemonProcess {
        id: daemon
        active: root.enabled && !root.suspended && !root._daemonConnected
        serviceName: "SensorService"
        binName: "pale-flint-sensor-watch"
        fallbackPath: "./helpers/sensor-watch"
        onLineReceived: function(line) { root._handleLine(line); }
    }
}
