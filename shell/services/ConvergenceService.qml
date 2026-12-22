// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core"
import "../core/ConvergenceModel.js" as ConvergenceModel
import "../compositor"

// Watches hardware keyboard/pointer attachment via CompositorAdapter.queryDevicesJson
// when running on a tablet device with convergence auto-switch enabled. Explicitly
// ignores `futaba` virtual keyboard and non-user-input devices.
Scope {
    id: root

    property int physicalKeyboardCount: 0
    property int physicalPointerCount: 0
    property var attachedKeyboards: []
    property var attachedPointers: []
    property bool _queryInFlight: false
    property bool suspended: false

    readonly property bool autoSwitchEnabled: Profile.autoSwitchEnabled
    readonly property bool keepTabletGestures: Profile.keepTabletGestures
    readonly property bool hardwareInputAttached: Profile.hardwareInputAttached
    readonly property bool isConverged: Profile.isConverged
    readonly property bool convergedToWindowed: Profile.isConverged && Profile.isTabletWindowed
    readonly property bool convergedToLaptop: Profile.isTabletDevice && Profile.isLaptop

    signal convergenceChanged(bool hardwareAttached, string effectiveProfile)

    function setAutoSwitch(enabled) {
        Config.setStateValue("convergence.autoSwitch", !!enabled);
        if (enabled) {
            refresh();
        }
    }

    function setOverride(mode) {
        Profile.setConvergenceOverride(mode);
        convergenceChanged(Profile.hardwareInputAttached, Profile.activeProfile);
    }

    function applyDevicesObject(devicesObj) {
        const info = ConvergenceModel.classifyDevices(devicesObj);
        physicalKeyboardCount = info.physicalKeyboardCount;
        physicalPointerCount = info.physicalPointerCount;
        attachedKeyboards = info.keyboards;
        attachedPointers = info.pointers;

        const prev = Profile.hardwareInputAttached;
        Profile.hardwareInputAttached = info.hardwareInputAttached;
        if (prev !== info.hardwareInputAttached) {
            convergenceChanged(info.hardwareInputAttached, Profile.activeProfile);
        }
        return info;
    }

    function refresh() {
        if (!Profile.isTabletDevice || !autoSwitchEnabled) return;
        if (_queryInFlight) return;
        _queryInFlight = true;
        CompositorAdapter.queryDevicesJson(function(ok, text) {
            root._queryInFlight = false;
            if (ok && String(text || "").trim().length > 0) {
                try {
                    const parsed = JSON.parse(text);
                    root.applyDevicesObject(parsed);
                } catch (e) {
                    // Ignore parse errors when compositor is unavailable.
                }
            }
        });
    }

    onSuspendedChanged: {
        if (!suspended && Profile.isTabletDevice && autoSwitchEnabled) {
            refresh();
        }
    }

    Component.onCompleted: {
        if (Profile.isTabletDevice && autoSwitchEnabled && !suspended) {
            refresh();
        }
    }

    Timer {
        id: pollTimer
        interval: 3000
        repeat: true
        running: Profile.isTabletDevice && root.autoSwitchEnabled && !root.suspended
        onTriggered: root.refresh()
    }
}
