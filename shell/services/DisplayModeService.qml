import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../core/DisplayModeModel.js" as Model

// Display Refresh Rate Switcher service (Feature M1).
// Queries monitors and applies refresh rate via CompositorAdapter.
QtObject {
    id: root

    property bool available: false
    property string monitorName: ""
    property int currentHz: 0
    property var availableRates: []
    property var _monitorInfo: null
    property bool _loggedUnavailable: false
    property bool _queryInFlight: false
    property bool _applyInFlight: false
    property int _pendingTargetHz: 0

    readonly property bool enabled: !Config.tablet || !Config.tablet.display || Config.tablet.display.refreshControl !== false
    readonly property var configuredPresets: (Config.tablet && Config.tablet.display && ListUtil.isListLike(Config.tablet.display.refreshPresets))
        ? ListUtil.toArray(Config.tablet.display.refreshPresets)
        : Model.DEFAULT_REFRESH_PRESETS

    signal refreshRateChanged(int hz)

    Component.onCompleted: {
        if (enabled) {
            refresh();
        }
    }

    function _handleMonitorsQueryResult(ok, rawJson) {
        if (!ok || !rawJson) {
            root.available = false;
            root.availableRates = [];
            return;
        }
        const focusedName = (CompositorAdapter.focusedMonitor && CompositorAdapter.focusedMonitor.name)
            ? String(CompositorAdapter.focusedMonitor.name)
            : "";
        const parsed = Model.parseMonitorModes(rawJson, focusedName, root.configuredPresets);
        root.available = !!parsed.available;
        root._monitorInfo = parsed.monitor;
        root.monitorName = parsed.monitor ? String(parsed.monitor.name || "") : "";
        root.currentHz = Number(parsed.currentHz || 0);
        root.availableRates = ListUtil.isListLike(parsed.availableRates)
            ? ListUtil.toArray(parsed.availableRates)
            : [];
        if (root._pendingTargetHz > 0) {
            const pendingHz = root._pendingTargetHz;
            root._pendingTargetHz = 0;
            if (root._monitorInfo) {
                root._applyMonitorSpec(root._monitorInfo, pendingHz);
            }
        }
    }

    function refresh() {
        if (!enabled) {
            available = false;
            return;
        }
        if (_queryInFlight) return;
        _queryInFlight = true;
        CompositorAdapter.queryMonitorsJson(function(ok, text) {
            root._queryInFlight = false;
            root._handleMonitorsQueryResult(ok, text);
        });
    }

    function _applyMonitorSpec(monInfo, target) {
        if (!monInfo || !monInfo.name) return false;
        const w = Math.round(Number(monInfo.width || 0));
        const h = Math.round(Number(monInfo.height || 0));
        const hz = Math.round(Number(target || 0));
        if (!isFinite(w) || w <= 0 || !isFinite(h) || h <= 0 || !isFinite(hz) || hz <= 0) return false;
        if (_applyInFlight) return false;
        const spec = Object.assign({}, monInfo, { refreshRate: hz });
        _applyInFlight = true;
        const dispatched = CompositorAdapter.applyMonitorConfig(spec, function(ok) {
            root._applyInFlight = false;
            if (ok) {
                refreshAfterApplyTimer.restart();
            }
        });
        if (!dispatched) {
            _applyInFlight = false;
            return false;
        }
        currentHz = hz;
        Config.setStateValue("tablet.display.preferredHz", hz);
        refreshRateChanged(hz);
        return true;
    }

    function setRefreshRate(hz) {
        if (!enabled || !available) return false;
        const target = Math.round(Number(hz || 0));
        if (!isFinite(target) || target <= 0) return false;
        if (_applyInFlight) return false;

        _pendingTargetHz = target;
        if (!_queryInFlight) {
            _queryInFlight = true;
            CompositorAdapter.queryMonitorsJson(function(ok, text) {
                root._queryInFlight = false;
                root._handleMonitorsQueryResult(ok, text);
            });
        }
        return true;
    }

    function cycleRefreshRate() {
        if (!enabled || !available || !availableRates || availableRates.length <= 1) return false;
        const nextHz = Model.nextRefreshRate(currentHz, availableRates);
        if (nextHz <= 0 || nextHz === currentHz) return false;
        return setRefreshRate(nextHz);
    }

    property Timer _refreshAfterApplyTimer: Timer {
        id: refreshAfterApplyTimer
        interval: 350
        repeat: false
        onTriggered: root.refresh()
    }
}
