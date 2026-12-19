import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../compositor"

// Idle management using Quickshell.Wayland.IdleMonitor + IdleInhibitor:
// - lockAfterSec (default 600s) -> emits lockRequested()
// - screenOffAfterSec (default 660s) -> CompositorAdapter.setMonitorPower("", false) / restores on wake (desktop/laptop only; tablet wakes explicitly via Power Button)
// - suspendAfterSec (0 / 900s on laptop) -> lockRequested() + systemctl suspend
Scope {
    id: root

    property bool inhibited: false
    property var inhibitorWindow: null

    readonly property int lockAfterSec: {
        if (!Config.idle) return 600;
        if (typeof Config.idle.lockAfterSec === "number") return Config.idle.lockAfterSec;
        if (typeof Config.idle.lockSeconds === "number") return Config.idle.lockSeconds;
        return 600;
    }
    readonly property int screenOffAfterSec: {
        if (!Config.idle) return 660;
        if (typeof Config.idle.screenOffAfterSec === "number") return Config.idle.screenOffAfterSec;
        if (typeof Config.idle.dpmsSeconds === "number") return Config.idle.dpmsSeconds;
        return 660;
    }
    readonly property int suspendAfterSec: {
        if (!Config.idle) return 0;
        if (typeof Config.idle.suspendAfterSec === "number") return Config.idle.suspendAfterSec;
        if (typeof Config.idle.suspendSeconds === "number") return Config.idle.suspendSeconds;
        return 0;
    }
    readonly property bool respectInhibitors: !(Config.idle && Config.idle.respectInhibitors === false)

    signal lockRequested()
    signal dpmsChanged(bool on)

    function toggleInhibit() {
        inhibited = !inhibited;
    }

    function setInhibited(val) {
        inhibited = !!val;
    }

    IdleInhibitor {
        id: idleInhibitor
        enabled: root.inhibited && root.inhibitorWindow !== null
        window: root.inhibitorWindow
    }

    IdleMonitor {
        id: lockMonitor
        enabled: root.lockAfterSec > 0 && !root.inhibited
        timeout: Math.max(1, root.lockAfterSec)
        respectInhibitors: root.respectInhibitors
        onIsIdleChanged: {
            if (isIdle && !root.inhibited) {
                root.lockRequested();
            }
        }
    }

    IdleMonitor {
        id: dpmsMonitor
        objectName: "dpmsMonitor"
        enabled: root.screenOffAfterSec > 0 && !root.inhibited
        timeout: Math.max(1, root.screenOffAfterSec)
        respectInhibitors: root.respectInhibitors
        onIsIdleChanged: {
            if (isIdle && !root.inhibited) {
                CompositorAdapter.setMonitorPower("", false);
                root.dpmsChanged(false);
            } else if (!isIdle && !Profile.isTablet) {
                CompositorAdapter.setMonitorPower("", true);
                root.dpmsChanged(true);
            }
        }
    }

    IdleMonitor {
        id: suspendMonitor
        enabled: root.suspendAfterSec > 0 && !root.inhibited
        timeout: Math.max(1, root.suspendAfterSec)
        respectInhibitors: root.respectInhibitors
        onIsIdleChanged: {
            if (isIdle && !root.inhibited) {
                root.lockRequested();
                CompositorAdapter.setMonitorPower("", false);
                root.dpmsChanged(false);
                suspendProc.running = true;
            }
        }
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                CompositorAdapter.setMonitorPower("", true);
                root.dpmsChanged(true);
            }
        }
    }
}
