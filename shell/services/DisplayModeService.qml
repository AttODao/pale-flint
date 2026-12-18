import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../compositor"
import "../core/DisplayModeModel.js" as Model

// Display Refresh Rate Switcher service (Feature M1).
// Queries `hyprctl monitors -j` and applies refresh rate via `hyprctl keyword monitor`.
QtObject {
    id: root

    property bool available: false
    property string monitorName: ""
    property int currentHz: 0
    property var availableRates: []
    property var _monitorInfo: null
    property string _queryBuf: ""
    property bool _loggedUnavailable: false
    property int _pendingTargetHz: 0

    readonly property bool enabled: !Config.tablet || !Config.tablet.display || Config.tablet.display.refreshControl !== false
    readonly property var configuredPresets: (Config.tablet && Config.tablet.display && Array.isArray(Config.tablet.display.refreshPresets))
        ? Config.tablet.display.refreshPresets
        : Model.DEFAULT_REFRESH_PRESETS

    signal refreshRateChanged(int hz)

    Component.onCompleted: {
        if (enabled) {
            refresh();
        }
    }

    function refresh() {
        if (!enabled) {
            available = false;
            return;
        }
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) {
            available = false;
            availableRates = [];
            return;
        }
        if (queryProc.running) return;
        _queryBuf = "";
        queryProc.command = ["hyprctl", "monitors", "-j"];
        queryProc.running = true;
    }

    function _applyMonitorSpec(monInfo, target) {
        const spec = Model.buildHyprlandMonitorSpec(monInfo, target);
        if (!spec || applyProc.running) return false;
        applyProc.command = ["hyprctl", "keyword", "monitor", spec];
        applyProc.running = true;
        currentHz = target;
        Config.setStateValue("tablet.display.preferredHz", target);
        refreshRateChanged(target);
        return true;
    }

    function setRefreshRate(hz) {
        if (!enabled || !available) return false;
        const target = Math.round(Number(hz || 0));
        if (!isFinite(target) || target <= 0) return false;
        if (applyProc.running) return false;

        // Query live `hyprctl monitors -j` first so current scale/transform/position are preserved.
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (sig) {
            _pendingTargetHz = target;
            if (!queryProc.running) {
                _queryBuf = "";
                queryProc.command = ["hyprctl", "monitors", "-j"];
                queryProc.running = true;
            }
            return true;
        }
        return _monitorInfo ? _applyMonitorSpec(_monitorInfo, target) : false;
    }

    function cycleRefreshRate() {
        if (!enabled || !available || !availableRates || availableRates.length <= 1) return false;
        const nextHz = Model.nextRefreshRate(currentHz, availableRates);
        if (nextHz <= 0 || nextHz === currentHz) return false;
        return setRefreshRate(nextHz);
    }

    property Process _queryProc: Process {
        id: queryProc
        stdout: StdioCollector {
            onStreamFinished: root._queryBuf = text
        }
        onExited: function(code, status) {
            if (code !== 0 || !root._queryBuf) {
                root.available = false;
                root.availableRates = [];
                root._queryBuf = "";
                return;
            }
            const focusedName = (CompositorAdapter.focusedMonitor && CompositorAdapter.focusedMonitor.name)
                ? String(CompositorAdapter.focusedMonitor.name)
                : "";
            const parsed = Model.parseMonitorModes(root._queryBuf, focusedName, root.configuredPresets);
            root._queryBuf = "";
            root.available = !!parsed.available;
            root._monitorInfo = parsed.monitor;
            root.monitorName = parsed.monitor ? String(parsed.monitor.name || "") : "";
            root.currentHz = Number(parsed.currentHz || 0);
            root.availableRates = Array.isArray(parsed.availableRates) ? parsed.availableRates : [];
            if (root._pendingTargetHz > 0) {
                const pendingHz = root._pendingTargetHz;
                root._pendingTargetHz = 0;
                if (root._monitorInfo) {
                    root._applyMonitorSpec(root._monitorInfo, pendingHz);
                }
            }
        }
    }

    property Process _applyProc: Process {
        id: applyProc
        onExited: function(code, status) {
            if (code === 0) {
                refreshAfterApplyTimer.restart();
            }
        }
    }

    property Timer _refreshAfterApplyTimer: Timer {
        id: refreshAfterApplyTimer
        interval: 350
        repeat: false
        onTriggered: root.refresh()
    }
}
