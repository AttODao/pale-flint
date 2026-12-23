// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core"
import "../core/ListUtil.js" as ListUtil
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
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)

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

    function applyDaemonConvergence(data) {
        if (!data || typeof data !== "object") return;
        const kbs = ListUtil.isListLike(data.keyboards) ? ListUtil.toArray(data.keyboards) : [];
        const ptrs = ListUtil.isListLike(data.pointers) ? ListUtil.toArray(data.pointers) : [];
        physicalKeyboardCount = typeof data.physicalKeyboardCount === "number" ? data.physicalKeyboardCount : kbs.length;
        physicalPointerCount = typeof data.physicalPointerCount === "number" ? data.physicalPointerCount : ptrs.length;
        attachedKeyboards = kbs;
        attachedPointers = ptrs;
        const attached = (typeof data.hardwareInputAttached === "boolean")
            ? data.hardwareInputAttached
            : (physicalKeyboardCount > 0 || physicalPointerCount > 0);
        const prev = Profile.hardwareInputAttached;
        Profile.hardwareInputAttached = attached;
        if (prev !== attached) {
            convergenceChanged(attached, Profile.activeProfile);
        }
    }

    function refresh() {
        if (!Profile.isTabletDevice || !autoSwitchEnabled) return;
        if (_daemonConnected) {
            daemonClient.call("convergence.status", {}, function(ok, data) {
                if (ok && data) root.applyDaemonConvergence(data);
            });
            return;
        }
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

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "convergence" && Profile.isTabletDevice && root.autoSwitchEnabled && !root.suspended) {
                root.applyDaemonConvergence(data);
            }
        }
    }

    Timer {
        id: pollTimer
        interval: 3000
        repeat: true
        running: Profile.isTabletDevice && root.autoSwitchEnabled && !root.suspended && !root._daemonConnected
        onTriggered: root.refresh()
    }
}
