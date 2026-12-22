// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ChargeLimitModel.js" as Model

// Battery Charge Limit / Conservation Mode service (Feature M2).
// Wraps `pale-flint-charge-limit` helper for sysfs probing and writing.
QtObject {
    id: root

    property bool supported: false
    property string backend: "none"
    property bool writable: false
    property bool enabled: false
    property int currentLimit: 100
    property string sysfsDetectedPath: ""
    property string lastError: ""

    readonly property bool featureEnabled: !Config.tablet || !Config.tablet.power || Config.tablet.power.chargeLimitEnable !== false
    readonly property bool desiredActive: !!(Config.tablet && Config.tablet.power && Config.tablet.power.chargeLimitActive === true)
    readonly property int targetLimit: (Config.tablet && Config.tablet.power && typeof Config.tablet.power.chargeLimitPercent === "number")
        ? Model.clampLimit(Config.tablet.power.chargeLimitPercent)
        : Model.DEFAULT_TARGET_LIMIT
    readonly property string configuredSysfsPath: (Config.tablet && Config.tablet.power && Config.tablet.power.sysfsPath)
        ? String(Config.tablet.power.sysfsPath)
        : ""
    readonly property string tileSubtitle: Model.formatTileSubtitle({
        supported: supported,
        backend: backend,
        limit: currentLimit,
        enabled: enabled
    }, targetLimit)

    signal statusUpdated()

    property string _helperBin: ""
    property string _statusOutBuf: ""
    property string _setOutBuf: ""
    property bool _autoApplyDone: false
    property int _probeRetries: 0
    readonly property int _maxProbeRetries: 5
    property string _probedSysfsPath: ""
    property bool _configLoadedSeen: false
    property bool _lastFeatureEnabled: true

    Component.onCompleted: {
        _helperBin = _resolveHelper();
        _configLoadedSeen = Config.loaded;
        _lastFeatureEnabled = featureEnabled;
        if (featureEnabled) {
            refresh();
        }
    }

    function _resolveHelper() {
        const fromEnv = Quickshell.env("PALE_FLINT_CHARGE_LIMIT_BIN");
        if (fromEnv && fromEnv.length > 0) return fromEnv;
        return "pale-flint-charge-limit";
    }

    function _applyParsedStatus(raw) {
        const parsed = Model.parseStatusJson(raw);
        supported = parsed.supported;
        backend = parsed.backend;
        writable = parsed.writable;
        enabled = parsed.enabled;
        currentLimit = parsed.limit;
        sysfsDetectedPath = parsed.path;
        lastError = parsed.error;
        statusUpdated();
    }

    function _maybeAutoApply() {
        if (_autoApplyDone || !Config.loaded || !featureEnabled || !supported || !writable) {
            return;
        }
        const plan = Model.shouldAutoApply({
            supported: supported,
            backend: backend,
            limit: currentLimit,
            enabled: enabled,
            writable: writable
        }, desiredActive, targetLimit);
        _autoApplyDone = true;
        if (plan.apply && !setProc.running) {
            _setOutBuf = "";
            const args = [_helperBin, "set", plan.value];
            if (configuredSysfsPath.length > 0) {
                args.push(configuredSysfsPath);
            }
            setProc.command = args;
            setProc.running = true;
        }
    }

    function refresh() {
        if (!featureEnabled) {
            probeRetryTimer.stop();
            supported = false;
            return;
        }
        if (statusProc.running) return;
        _statusOutBuf = "";
        _probedSysfsPath = configuredSysfsPath;
        const args = [_helperBin, "status"];
        if (configuredSysfsPath.length > 0) {
            args.push(configuredSysfsPath);
        }
        statusProc.command = args;
        statusProc.running = true;
    }

    function setLimit(pct) {
        if (!featureEnabled) return false;
        const clamped = Model.clampLimit(pct);
        _autoApplyDone = true;
        Config.setStateValue("tablet.power.chargeLimitPercent", clamped);
        Config.setStateValue("tablet.power.chargeLimitActive", clamped < 100);
        if (!supported || setProc.running) return false;
        _setOutBuf = "";
        const args = [_helperBin, "set", String(clamped)];
        if (configuredSysfsPath.length > 0) {
            args.push(configuredSysfsPath);
        }
        setProc.command = args;
        setProc.running = true;
        return true;
    }

    function setEnabled(on) {
        if (!featureEnabled) return false;
        const wantOn = !!on;
        _autoApplyDone = true;
        Config.setStateValue("tablet.power.chargeLimitActive", wantOn);
        if (!supported || !writable || setProc.running) return false;
        const val = (backend === "conservation")
            ? (wantOn ? "1" : "0")
            : (wantOn ? String(targetLimit) : "100");
        _setOutBuf = "";
        const args = [_helperBin, "set", val];
        if (configuredSysfsPath.length > 0) {
            args.push(configuredSysfsPath);
        }
        setProc.command = args;
        setProc.running = true;
        return true;
    }

    function toggle() {
        return setEnabled(!enabled);
    }

    property Timer _probeRetryTimer: Timer {
        id: probeRetryTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (root.featureEnabled && (!root.supported || !root.writable)) {
                root.refresh();
            }
        }
    }

    property Connections _configConn: Connections {
        target: Config
        function onReloaded() {
            if (!Config.loaded) return;
            const firstLoad = !root._configLoadedSeen;
            root._configLoadedSeen = true;
            const featChanged = (root.featureEnabled !== root._lastFeatureEnabled);
            root._lastFeatureEnabled = root.featureEnabled;

            if (!root.featureEnabled) {
                probeRetryTimer.stop();
                root.supported = false;
                return;
            }
            if (firstLoad || featChanged || root.configuredSysfsPath !== root._probedSysfsPath) {
                root._probeRetries = 0;
                root.refresh();
            }
        }
    }

    property Process _statusProc: Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: root._statusOutBuf = text
        }
        onExited: function(code, status) {
            if (code === 0 && root._statusOutBuf.trim().length > 0) {
                root._applyParsedStatus(root._statusOutBuf);
            } else {
                root.supported = false;
            }
            root._statusOutBuf = "";

            if (root.featureEnabled && root.configuredSysfsPath !== root._probedSysfsPath) {
                root._probeRetries = 0;
                Qt.callLater(root.refresh);
                return;
            }

            if (root.featureEnabled && (!root.supported || !root.writable) && root._probeRetries < root._maxProbeRetries) {
                root._probeRetries += 1;
                probeRetryTimer.restart();
            } else {
                probeRetryTimer.stop();
                root._maybeAutoApply();
            }
        }
    }

    property Process _setProc: Process {
        id: setProc
        stdout: StdioCollector {
            onStreamFinished: root._setOutBuf = text
        }
        onExited: function(code, status) {
            if (root._setOutBuf.trim().length > 0) {
                root._applyParsedStatus(root._setOutBuf);
            } else if (code !== 0) {
                root.lastError = "helper_failed";
            }
            root._setOutBuf = "";
        }
    }
}
