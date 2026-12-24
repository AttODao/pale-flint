// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../core/NotificationWakeModel.js" as NotificationWakeModel
import "../compositor"

// Idle management using Quickshell.Wayland.IdleMonitor + IdleInhibitor:
// - lockAfterSec (default 600s) -> emits lockRequested()
// - screenOffAfterSec (default 660s) -> CompositorAdapter.setMonitorPower("", false) / restores on wake (desktop/laptop only; tablet wakes explicitly via Power Button)
// - lockScreenOffAfterSec (default 30s on tablet, 0 otherwise) -> ignores inhibitors while locked so background apps cannot keep LockScreen awake
// - suspendAfterSec (0 / 900s on laptop) -> lockRequested() + pale-flint-power-toggle --idle-suspend
Scope {
    id: root

    property bool enabled: true
    property bool inhibited: false
    property bool locked: false
    property bool isCharging: false
    property bool acOnline: false
    readonly property bool _onAcPower: acOnline || isCharging
    property bool notificationPeekActive: false
    property var inhibitorWindow: null
    property bool _configReady: Config.loaded
    property bool _rearming: false
    property bool _darkResumeActive: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)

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
    readonly property bool suspendOnAc: !(Config.idle && Config.idle.suspendOnAc === false)

    signal lockRequested()
    signal dpmsChanged(bool on)
    signal darkResumed(string reason)

    function toggleInhibit() {
        inhibited = !inhibited;
    }

    function setInhibited(val) {
        inhibited = !!val;
    }

    function cancelDarkResumeSafety() {
        darkResumeSafetyTimer.stop();
        root._darkResumeActive = false;
    }

    function userInteracted() {
        cancelDarkResumeSafety();
    }

    function markUserWake() {
        cancelDarkResumeSafety();
        userWakeProc.running = false;
        userWakeProc.running = true;
    }

    onDpmsChanged: function(on) {
        if (on) {
            root.cancelDarkResumeSafety();
        }
    }

    onEnabledChanged: {
        if (!enabled) {
            root.cancelDarkResumeSafety();
        }
    }

    function startNotificationPeek(seconds) {
        const sec = Math.max(2, Math.min(30, Number(seconds) || 6));
        root.notificationPeekActive = true;
        CompositorAdapter.setMonitorPower("", true);
        root.dpmsChanged(true);
        notifyPeekTimer.interval = sec * 1000;
        notifyPeekTimer.restart();
    }

    function cancelNotificationPeek(keepDisplayOn) {
        notifyPeekTimer.stop();
        root.notificationPeekActive = false;
        if (keepDisplayOn) {
            root.markUserWake();
            root._rearmMonitors();
        } else {
            CompositorAdapter.setMonitorPower("", false);
            root.dpmsChanged(false);
        }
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
                if (root.suspendOnAc || !root._onAcPower) {
                    suspendProc.running = false;
                    suspendProc.running = true;
                }
            }
        }
    }

    function _handleSleepWatchLine(line) {
        const ev = NotificationWakeModel.parseSleepWatchEvent(line);
        if (!ev.valid) return;
        sleepWatchDaemon.markHealthy("pale-flint: SleepWatch active");
        if (ev.sleeping) {
            notifyPeekTimer.stop();
            root.notificationPeekActive = false;
            root.cancelDarkResumeSafety();
            onSleepProc.running = true;
            root.dpmsChanged(false);
        } else if (ev.dark) {
            notifyPeekTimer.stop();
            root.notificationPeekActive = false;
            onResumeDarkProc.running = true;
            if (root.enabled) {
                root._darkResumeActive = true;
                darkResumeSafetyTimer.restart();
            }
            root.darkResumed(ev.reason);
        } else {
            notifyPeekTimer.stop();
            root.notificationPeekActive = false;
            root.cancelDarkResumeSafety();
            onResumeProc.running = true;
            root.dpmsChanged(true);
            root._rearmMonitors();
        }
    }

    Timer {
        id: darkResumeSafetyTimer
        objectName: "darkResumeSafetyTimer"
        interval: 90000
        repeat: false
        onTriggered: {
            if (!root.enabled || !root._darkResumeActive) return;
            root._darkResumeActive = false;
            if (root.inhibited) return;
            if (!(root.suspendOnAc || !root._onAcPower)) return;
            const args = ["pale-flint-power-toggle", "--idle-suspend"];
            if (!root.suspendOnAc) {
                args.push("--no-suspend-on-ac");
            }
            darkResumeSuspendProc.command = args;
            darkResumeSuspendProc.running = false;
            darkResumeSuspendProc.running = true;
        }
    }

    Timer {
        id: notifyPeekTimer
        objectName: "notifyPeekTimer"
        interval: 6000
        repeat: false
        onTriggered: {
            if (root.locked && root.notificationPeekActive) {
                root.cancelNotificationPeek(false);
            }
        }
    }

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "sleep" && data) {
                root._handleSleepWatchLine(JSON.stringify(data));
            }
        }
    }

    DaemonProcess {
        id: sleepWatchDaemon
        objectName: "sleepWatchDaemon"
        active: !root._daemonConnected
        serviceName: "SleepWatch"
        binName: "pale-flint-sleep-watch"
        fallbackPath: "./helpers/sleep-watch"
        onLineReceived: function(line) { root._handleSleepWatchLine(line); }
    }

    Process {
        id: onSleepProc
        objectName: "onSleepProc"
        command: ["pale-flint-power-toggle", "--on-sleep"]
    }

    Process {
        id: onResumeProc
        objectName: "onResumeProc"
        command: ["pale-flint-power-toggle", "--on-resume"]
    }

    Process {
        id: onResumeDarkProc
        objectName: "onResumeDarkProc"
        command: ["pale-flint-power-toggle", "--on-resume", "--dark"]
    }

    Process {
        id: userWakeProc
        objectName: "userWakeProc"
        command: ["pale-flint-power-toggle", "--user-wake"]
    }

    Process {
        id: darkResumeSuspendProc
        objectName: "darkResumeSuspendProc"
        command: ["pale-flint-power-toggle", "--idle-suspend"]
    }

    Process {
        id: suspendProc
        objectName: "suspendProc"
        command: root.suspendOnAc
            ? ["pale-flint-power-toggle", "--idle-suspend"]
            : ["pale-flint-power-toggle", "--idle-suspend", "--no-suspend-on-ac"]
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                CompositorAdapter.setMonitorPower("", false);
                root.dpmsChanged(false);
            }
        }
    }
}
