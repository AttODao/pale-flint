// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Services.UPower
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
        PowerProfiles.profile = nextProfile;
    }

    function setPowerProfileByKey(key) {
        const k = String(key || "").trim().toLowerCase();
        if (k === "saver" || k === "power-saver" || k === "powersaver") {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        } else if (k === "performance" && hasPerformanceProfile) {
            PowerProfiles.profile = PowerProfile.Performance;
        } else {
            PowerProfiles.profile = PowerProfile.Balanced;
        }
    }

    function cyclePowerProfile() {
        if (PowerProfiles.profile === PowerProfile.PowerSaver) {
            PowerProfiles.profile = PowerProfile.Balanced;
        } else if (PowerProfiles.profile === PowerProfile.Balanced && hasPerformanceProfile) {
            PowerProfiles.profile = PowerProfile.Performance;
        } else {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        }
    }
}
