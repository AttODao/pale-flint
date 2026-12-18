import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ConvergenceModel.js" as ConvergenceModel

// Watches hardware keyboard/pointer attachment via `hyprctl devices -j` when
// running on a tablet device with convergence auto-switch enabled. Explicitly
// ignores `futaba` virtual keyboard and non-user-input devices.
Scope {
    id: root

    property int physicalKeyboardCount: 0
    property int physicalPointerCount: 0
    property var attachedKeyboards: []
    property var attachedPointers: []
    property string _buf: ""

    readonly property bool autoSwitchEnabled: Profile.autoSwitchEnabled
    readonly property bool keepTabletGestures: Profile.keepTabletGestures
    readonly property bool hardwareInputAttached: Profile.hardwareInputAttached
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
        if (probeProc.running) return;
        _buf = "";
        probeProc.running = true;
    }

    Component.onCompleted: {
        if (Profile.isTabletDevice && autoSwitchEnabled) {
            refresh();
        }
    }

    Timer {
        id: pollTimer
        interval: 3000
        repeat: true
        running: Profile.isTabletDevice && root.autoSwitchEnabled
        onTriggered: root.refresh()
    }

    Process {
        id: probeProc
        command: ["hyprctl", "devices", "-j"]
        stdout: SplitParser {
            onRead: function(line) {
                root._buf += line + "\n";
            }
        }
        onExited: function(code) {
            if (code === 0 && root._buf.trim().length > 0) {
                try {
                    const parsed = JSON.parse(root._buf);
                    root.applyDevicesObject(parsed);
                } catch (e) {
                    // Ignore parse errors when Hyprland is not running.
                }
            }
            root._buf = "";
        }
    }
}
