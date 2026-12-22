// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../core/DisplayModeModel.js" as Model

// Display Refresh Rate Switcher service (Feature M1).
// Queries monitors and applies refresh rate via CompositorAdapter.
QtObject {
    id: root

    property var powerService: null
    property bool available: false
    property string monitorName: ""
    property int currentHz: 0
    property var availableRates: []
    property var _monitorInfo: null
    property bool _queryInFlight: false
    property bool _applyInFlight: false
    property int _pendingTargetHz: 0
    property int _preferredAcHz: 0
    property int _autoAppliedBatteryHz: 0
    property bool _userOverrodeOnBattery: false
    property bool _wasOnBattery: false
    property bool _wasBattery60HzEnabled: false

    readonly property bool enabled: !Config.tablet || !Config.tablet.display || Config.tablet.display.refreshControl !== false
    readonly property bool battery60HzEnabled: !!(Config.tablet && Config.tablet.display && Config.tablet.display.battery60Hz === true)
    readonly property bool _onBattery: !!(powerService && powerService.hasBattery && !powerService.isCharging && !powerService.isFullyCharged)
    readonly property var configuredPresets: (Config.tablet && Config.tablet.display && ListUtil.isListLike(Config.tablet.display.refreshPresets))
        ? ListUtil.toArray(Config.tablet.display.refreshPresets)
        : Model.DEFAULT_REFRESH_PRESETS

    signal refreshRateChanged(int hz)

    Component.onCompleted: {
        _wasOnBattery = _onBattery;
        _wasBattery60HzEnabled = battery60HzEnabled;
        if (enabled) {
            refresh();
        }
    }

    onBattery60HzEnabledChanged: {
        _syncAutoRefreshRate(false);
    }

    onPowerServiceChanged: {
        _syncAutoRefreshRate(false);
    }

    property Connections _powerConns: Connections {
        target: root.powerService
        ignoreUnknownSignals: true
        function onHasBatteryChanged() {
            root._syncAutoRefreshRate(false);
        }
        function onIsChargingChanged() {
            root._syncAutoRefreshRate(false);
        }
        function onIsFullyChargedChanged() {
            root._syncAutoRefreshRate(false);
        }
    }

    function _syncAutoRefreshRate(fromQuery) {
        if (!root.enabled) return false;
        const nowOnBattery = root._onBattery;
        const nowEnabled = root.battery60HzEnabled;
        const leftBattery = root._wasOnBattery && !nowOnBattery;
        const disabledToggle = root._wasBattery60HzEnabled && !nowEnabled;
        root._wasOnBattery = nowOnBattery;
        root._wasBattery60HzEnabled = nowEnabled;

        if (leftBattery || disabledToggle) {
            root._userOverrodeOnBattery = false;
        }
        if (root.available && !nowOnBattery && root._preferredAcHz <= 0) {
            root._preferredAcHz = Model.pickPreferredAcRefreshRate(root.availableRates, root.currentHz, 0);
        }
        if (!root.available || root._applyInFlight) return false;

        const shouldRestore = leftBattery || disabledToggle || root._autoAppliedBatteryHz > 0;
        const decision = Model.resolveAutoRefreshTarget({
            enabled: nowEnabled,
            available: root.available,
            hasBattery: !!(root.powerService && root.powerService.hasBattery),
            onBattery: nowOnBattery,
            currentHz: root.currentHz,
            availableRates: root.availableRates,
            preferredAcHz: root._preferredAcHz,
            userOverrodeOnBattery: root._userOverrodeOnBattery,
            shouldRestore: shouldRestore
        });

        if (decision.targetHz <= 0) {
            if (!nowOnBattery || !nowEnabled) {
                root._autoAppliedBatteryHz = 0;
            }
            return false;
        }

        if (decision.reason === "battery-60hz") {
            if (root._preferredAcHz <= 0) {
                root._preferredAcHz = Model.pickPreferredAcRefreshRate(root.availableRates, root.currentHz, 0);
            }
            root._autoAppliedBatteryHz = decision.targetHz;
        } else {
            root._autoAppliedBatteryHz = 0;
        }

        if (fromQuery && root._monitorInfo) {
            return root._applyMonitorSpec(root._monitorInfo, decision.targetHz);
        }
        return root._requestRefreshRate(decision.targetHz);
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
        if (root.available && root._preferredAcHz <= 0) {
            root._preferredAcHz = root._onBattery
                ? Model.pickPreferredAcRefreshRate(root.availableRates, root.currentHz, 0)
                : (root.currentHz > 0 ? root.currentHz : Model.pickPreferredAcRefreshRate(root.availableRates, 0, 0));
        }
        if (root._pendingTargetHz > 0) {
            const pendingHz = root._pendingTargetHz;
            root._pendingTargetHz = 0;
            if (root._monitorInfo) {
                root._applyMonitorSpec(root._monitorInfo, pendingHz);
            }
        } else if (root.available && !root._applyInFlight) {
            root._syncAutoRefreshRate(true);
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
        refreshRateChanged(hz);
        return true;
    }

    function _requestRefreshRate(hz) {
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

    function setRefreshRate(hz) {
        if (!enabled || !available) return false;
        const target = Math.round(Number(hz || 0));
        if (!isFinite(target) || target <= 0) return false;
        if (_applyInFlight) return false;

        if (!_onBattery) {
            _preferredAcHz = target;
            _autoAppliedBatteryHz = 0;
        } else if (battery60HzEnabled) {
            _userOverrodeOnBattery = true;
            _autoAppliedBatteryHz = 0;
        }
        return _requestRefreshRate(target);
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
