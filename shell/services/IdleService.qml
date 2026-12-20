import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../compositor"

// Idle management using Quickshell.Wayland.IdleMonitor + IdleInhibitor:
// - lockAfterSec (default 600s) -> emits lockRequested()
// - screenOffAfterSec (default 660s) -> CompositorAdapter.setMonitorPower("", false) / restores on wake (desktop/laptop only; tablet wakes explicitly via Power Button)
// - lockScreenOffAfterSec (default 30s on tablet, 0 otherwise) -> ignores inhibitors while locked so background apps cannot keep LockScreen awake
// - suspendAfterSec (0 / 900s on laptop) -> lockRequested() + systemctl suspend
Scope {
    id: root

    property bool inhibited: false
    property bool locked: false
    property var inhibitorWindow: null
    property bool _configReady: Config.loaded
    property bool _rearming: false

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
    readonly property int lockScreenOffAfterSec: {
        if (Config.idle && typeof Config.idle.lockScreenOffAfterSec === "number" && Config.idle.lockScreenOffAfterSec >= 0) {
            return Config.idle.lockScreenOffAfterSec;
        }
        return Profile.isTablet ? 30 : 0;
    }
    readonly property int suspendAfterSec: {
        if (!Config.idle) return 0;
        if (typeof Config.idle.suspendAfterSec === "number") return Config.idle.suspendAfterSec;
        if (typeof Config.idle.suspendSeconds === "number") return Config.idle.suspendSeconds;
        return 0;
    }
    readonly property bool respectInhibitors: !(Config.idle && Config.idle.respectInhibitors === false)
    readonly property string powerResumeStampFile: Quickshell.env("PALE_FLINT_POWER_STAMP_FILE")
        || ((Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/pale-flint-power-resume-ts")

    signal lockRequested()
    signal dpmsChanged(bool on)

    function toggleInhibit() {
        inhibited = !inhibited;
    }

    function setInhibited(val) {
        inhibited = !!val;
    }

    function _rearmMonitors() {
        if (!root._configReady) {
            root._configReady = true;
            configReadyFallbackTimer.stop();
            return;
        }
        root._rearming = true;
        rearmTimer.restart();
    }

    Connections {
        target: Config
        function onConfigFileReloaded() {
            root._rearmMonitors();
        }
        function onStateKeyChanged(key) {
            if (key === "profile" || String(key || "").indexOf("idle.") === 0) {
                root._rearmMonitors();
            }
        }
    }

    Timer {
        id: configReadyFallbackTimer
        interval: 1500
        running: !root._configReady
        repeat: false
        onTriggered: root._configReady = true
    }

    Timer {
        id: rearmTimer
        interval: 0
        repeat: false
        onTriggered: root._rearming = false
    }

    IdleInhibitor {
        id: idleInhibitor
        enabled: root.inhibited && root.inhibitorWindow !== null
        window: root.inhibitorWindow
    }

    IdleMonitor {
        id: lockMonitor
        objectName: "lockMonitor"
        enabled: root._configReady && !root._rearming && root.lockAfterSec > 0 && !root.inhibited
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
        enabled: root._configReady && !root._rearming && root.screenOffAfterSec > 0 && !root.inhibited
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
        id: lockDpmsMonitor
        objectName: "lockDpmsMonitor"
        enabled: root._configReady && !root._rearming && root.locked && root.lockScreenOffAfterSec > 0
        timeout: Math.max(1, root.lockScreenOffAfterSec)
        respectInhibitors: false
        onIsIdleChanged: {
            if (isIdle && root.locked) {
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
        objectName: "suspendMonitor"
        enabled: root._configReady && !root._rearming && root.suspendAfterSec > 0 && !root.inhibited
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
        id: resumeStampProc
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                resumeStampProc.command = [
                    "sh", "-c",
                    "mkdir -p \"$(dirname \"$1\")\" && date +%s > \"$1\"",
                    "sh", root.powerResumeStampFile
                ];
                resumeStampProc.running = true;
                CompositorAdapter.setMonitorPower("", true);
                root.dpmsChanged(true);
            }
        }
    }
}
