//@ pragma AppId cc.attodao.PaleFlint.Lock
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "core/ListUtil.js" as ListUtil
import "services"
import "surfaces"

// Standalone isolated LockScreen entrypoint (pale-flint-lock).
// Holds Wayland ext-session-lock-v1 in its own process so a shell.qml restart
// cannot drop an active session lock. Exits cleanly upon lockReleased.
ShellRoot {
    id: root

    property string _snapshotPath: ""
    property var _snapshotHistory: []
    property bool _quittingAfterUnlock: false

    function _quitAfterUnlock() {
        if (root._quittingAfterUnlock) return;
        root._quittingAfterUnlock = true;
        unlockQuitTimer.stop();
        Qt.callLater(Qt.quit);
    }

    Component.onCompleted: {
        const homeDir = Quickshell.env("HOME") || "";
        Config.homeDir = homeDir;
        Config.systemLocale = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        const xdgConfig = Quickshell.env("XDG_CONFIG_HOME") || (homeDir ? (homeDir + "/.config") : "");
        const xdgState = Quickshell.env("XDG_STATE_HOME") || (homeDir ? (homeDir + "/.local/state") : "");

        const cfgPath = Quickshell.env("PALE_FLINT_CONFIG")
            || (xdgConfig ? (xdgConfig + "/pale-flint/config.json") : "");
        const stPath = Quickshell.env("PALE_FLINT_STATE")
            || (xdgState ? (xdgState + "/pale-flint/state.json") : "");
        Config.configurePaths(cfgPath, stPath);

        root._snapshotPath = Quickshell.env("PALE_FLINT_LOCK_SNAPSHOT")
            || (xdgState ? (xdgState + "/pale-flint/lock-snapshot.json") : "");

        const isOffscreen = Quickshell.env("QT_QPA_PLATFORM") === "offscreen"
            || Quickshell.env("PALE_FLINT_COMPOSITOR") === "mock";
        if (!isOffscreen) {
            lockScreen.lock();
        }
    }

    function _parseSnapshotText(raw) {
        if (!raw || raw.length === 0) return;
        try {
            const parsed = JSON.parse(String(raw));
            if (parsed && ListUtil.isListLike(parsed.history)) {
                root._snapshotHistory = ListUtil.toArray(parsed.history);
            }
        } catch (e) {
            // Keep previous snapshot on malformed input.
        }
    }

    FileView {
        id: configWatcher
        path: Config.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: Config.reload()
    }

    FileView {
        id: stateWatcher
        path: Config.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: Config.reload()
    }

    FileView {
        id: snapshotWatcher
        path: root._snapshotPath
        watchChanges: true
        printErrors: false
        onLoaded: root._parseSnapshotText(snapshotWatcher.text())
        onFileChanged: snapshotWatcher.reload()
    }

    QtObject {
        id: snapshotNotificationProxy
        readonly property var history: root._snapshotHistory
    }

    MprisService {
        id: mprisSvc
    }

    DaemonClient {
        id: daemonClientSvc
    }

    ClockCalendarService {
        id: clockCalSvc
        daemonClient: daemonClientSvc
    }

    Timer {
        id: peekTimer
        repeat: false
        onTriggered: {
            lockScreen.dpmsOff = true;
        }
    }

    // Best-effort non-blocking refresh of pale-flint-user-wake-ts on unlock so
    // any stale WoWLAN dark lease is cancelled even if shell.qml is restarting.
    // Bounded by unlockQuitTimer (1000ms < shell.qml's 2000ms stop timer) so
    // pale-flint-lock always exits cleanly even if the helper fails or stalls.
    Process {
        id: unlockUserWakeProc
        objectName: "lockUnlockUserWakeProc"
        command: ["pale-flint-power-toggle", "--user-wake"]
        onExited: function() {
            root._quitAfterUnlock();
        }
    }

    Timer {
        id: unlockQuitTimer
        objectName: "lockUnlockQuitTimer"
        interval: 1000
        repeat: false
        onTriggered: root._quitAfterUnlock()
    }

    IpcHandler {
        target: "lock"

        function peek(seconds: int): void {
            const sec = Number(seconds);
            lockScreen.dpmsOff = false;
            lockScreen.prepareForNotificationPeek();
            if (sec > 0 && isFinite(sec)) {
                peekTimer.interval = Math.round(sec * 1000);
                peekTimer.restart();
            } else {
                peekTimer.stop();
            }
        }

        function unlockNotify(): void {
            peekTimer.stop();
            if (lockScreen.locked) {
                lockScreen.unlock();
            } else if (!unlockUserWakeProc.running && !root._quittingAfterUnlock) {
                Qt.callLater(Qt.quit);
            }
        }

        function togglePowerMenu(): void {
            lockScreen.togglePowerMenu();
        }
    }

    LockScreen {
        id: lockScreen
        mprisService: mprisSvc
        notificationService: snapshotNotificationProxy
        clockCalendarService: clockCalSvc
        onUserInteracted: {
            peekTimer.stop();
            lockScreen.dpmsOff = false;
        }
        onLockReleased: {
            peekTimer.stop();
            if (root._quittingAfterUnlock || unlockUserWakeProc.running) {
                return;
            }
            unlockQuitTimer.restart();
            unlockUserWakeProc.running = true;
        }
    }
}
