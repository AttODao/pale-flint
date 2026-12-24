// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../core"
import "../core/PeripheralBatteryModel.js" as PeripheralBatteryModel

Scope {
    id: root

    readonly property var displayDevice: UPower.displayDevice
    readonly property bool hasBattery: !!(displayDevice && displayDevice.isPresent && displayDevice.isLaptopBattery)
    readonly property int percentage: (displayDevice && displayDevice.isPresent)
        ? Math.max(0, Math.min(100, Math.round(displayDevice.percentage * 100)))
        : 100
    readonly property int state: displayDevice ? displayDevice.state : UPowerDeviceState.Unknown
    readonly property bool isCharging: state === UPowerDeviceState.Charging || state === UPowerDeviceState.PendingCharge
    readonly property bool isFullyCharged: state === UPowerDeviceState.FullyCharged
    readonly property bool onBattery: UPower.onBattery
    readonly property bool acOnline: hasBattery ? !UPower.onBattery : true
    readonly property real timeToEmpty: displayDevice ? displayDevice.timeToEmpty : 0
    readonly property real timeToFull: displayDevice ? displayDevice.timeToFull : 0
    readonly property var peripheralBatteries: PeripheralBatteryModel.extractPeripheralBatteries(
        UPower.devices ? UPower.devices.values : []
    )
    readonly property bool hasPeripheralBatteries: peripheralBatteries.length > 0

    readonly property int powerProfile: PowerProfiles.profile
    readonly property bool hasPerformanceProfile: PowerProfiles.hasPerformanceProfile
    readonly property bool isPerformanceProfile: powerProfile === PowerProfile.Performance
    readonly property string powerProfileLabel: {
        if (powerProfile === PowerProfile.PowerSaver) return "Power Saver";
        if (powerProfile === PowerProfile.Performance) return "Performance";
        return "Balanced";
    }
    readonly property string powerProfileKey: {
        if (powerProfile === PowerProfile.PowerSaver) return "saver";
        if (powerProfile === PowerProfile.Performance) return "performance";
        return "balanced";
    }
    readonly property string persistedProfileKey: {
        const raw = (Config.tablet && Config.tablet.power
            && Config.tablet.power.powerProfile !== null
            && Config.tablet.power.powerProfile !== undefined)
            ? String(Config.tablet.power.powerProfile).trim().toLowerCase()
            : "";
        if (raw === "saver" || raw === "balanced" || raw === "performance") return raw;
        return "";
    }
    property string _lastAppliedPersistedKey: ""
    property bool _writingPersistedKey: false
    property bool _hadPersistedOverride: false

    Component.onCompleted: {
        _syncFromConfig(false);
    }

    property Connections _configConns: Connections {
        target: Config
        function onReloaded() {
            root._syncFromConfig(false);
        }
        function onStateKeyChanged(key) {
            if (root._matchesPowerProfileKey(key)) {
                root._syncFromConfig(true);
            }
        }
    }

    function _matchesPowerProfileKey(key) {
        const k = String(key || "");
        return k === "tablet.power.powerProfile"
            || k === "tablet.power"
            || k === "tablet.power."
            || k === "tablet"
            || k === "tablet."
            || k === "*";
    }

    function _normalizeProfileKey(key) {
        const k = String(key || "").trim().toLowerCase();
        if (k === "saver" || k === "power-saver" || k === "powersaver") {
            return "saver";
        }
        if (k === "performance") {
            return hasPerformanceProfile ? "performance" : "balanced";
        }
        return "balanced";
    }

    function _applyProfileKeyOnly(key) {
        const resolved = _normalizeProfileKey(key);
        if (resolved === "saver") {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        } else if (resolved === "performance") {
            PowerProfiles.profile = PowerProfile.Performance;
        } else {
            PowerProfiles.profile = PowerProfile.Balanced;
        }
        return resolved;
    }

    function _persistProfileKey(resolvedKey) {
        _lastAppliedPersistedKey = resolvedKey;
        _hadPersistedOverride = true;
        if (!Config.tablet || !Config.tablet.power || Config.tablet.power.powerProfile !== resolvedKey) {
            _writingPersistedKey = true;
            Config.setStateValue("tablet.power.powerProfile", resolvedKey);
            _writingPersistedKey = false;
        }
    }

    function _syncFromConfig(isReset) {
        if (_writingPersistedKey || !Config.loaded) return;
        const key = persistedProfileKey;
        if (key.length > 0) {
            _hadPersistedOverride = true;
            if (isReset || key !== _lastAppliedPersistedKey) {
                _lastAppliedPersistedKey = key;
                _applyProfileKeyOnly(key);
            }
        } else if (isReset && _hadPersistedOverride) {
            _hadPersistedOverride = false;
            _lastAppliedPersistedKey = "";
            _applyProfileKeyOnly("balanced");
        } else {
            _hadPersistedOverride = false;
            _lastAppliedPersistedKey = "";
        }
    }

    readonly property string batteryIcon: {
        if (!hasBattery) return "󰚥";
        if (isCharging) return "󰂄";
        if (percentage >= 90) return "󰁹";
        if (percentage >= 70) return "󰂀";
        if (percentage >= 50) return "󰁾";
        if (percentage >= 25) return "󰁼";
        return "󰁺";
    }

    function setPowerProfile(nextProfile) {
        let key = "balanced";
        if (nextProfile === PowerProfile.PowerSaver) {
            key = "saver";
        } else if (nextProfile === PowerProfile.Performance) {
            key = "performance";
        }
        const resolved = _applyProfileKeyOnly(key);
        _persistProfileKey(resolved);
    }

    function setPowerProfileByKey(key) {
        const resolved = _applyProfileKeyOnly(key);
        _persistProfileKey(resolved);
    }

    function cyclePowerProfile() {
        let nextKey = "saver";
        if (PowerProfiles.profile === PowerProfile.PowerSaver) {
            nextKey = "balanced";
        } else if (PowerProfiles.profile === PowerProfile.Balanced && hasPerformanceProfile) {
            nextKey = "performance";
        } else {
            nextKey = "saver";
        }
        const resolved = _applyProfileKeyOnly(nextKey);
        _persistProfileKey(resolved);
    }
}
