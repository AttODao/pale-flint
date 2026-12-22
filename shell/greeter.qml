pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "core"
import "core/ListUtil.js" as ListUtil
import "core/NotificationWakeModel.js" as NotificationWakeModel
import "core/SessionDiscovery.js" as SessionDiscovery
import "core/UserDiscovery.js" as UserDiscovery
import "compositor/HyprlandCompat.js" as HyprlandCompat
import "services"
import "surfaces"

// Standalone greetd login greeter entrypoint (quickshell -p shell/greeter.qml).
ShellRoot {
    id: root

    property string hostname: "localhost"
    property var discoveredUsers: []
    property var discoveredSessions: []
    property var selectedSession: null
    property bool _configReady: Config.loaded
    property bool _rearming: false
    property string _hyprIpcMode: "lua"
    property string _ipcProbeStdout: ""

    readonly property string configuredOutput: (Config.greeter && Config.greeter.output)
        ? String(Config.greeter.output)
        : ""
    readonly property int screenOffAfterSec: (Config.greeter && typeof Config.greeter.screenOffAfterSec === "number")
        ? Config.greeter.screenOffAfterSec
        : (Profile.isTablet ? 60 : 300)
    readonly property int suspendAfterSec: (Config.greeter && typeof Config.greeter.suspendAfterSec === "number")
        ? Config.greeter.suspendAfterSec
        : (Profile.isTablet ? 120 : 0)
    readonly property bool suspendOnAc: !(Config.greeter && Config.greeter.suspendOnAc === false)

    Component.onCompleted: {
        const cfgPath = Quickshell.env("PALE_FLINT_GREETER_CONFIG")
            || Quickshell.env("PALE_FLINT_CONFIG")
            || "/etc/pale-flint/greeter.json";
        const stPath = Quickshell.env("PALE_FLINT_GREETER_STATE") || "";
        Config.systemLocale = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        Config.configurePaths(cfgPath, stPath);
        greetdAuthService.loadLastState();

        hostProc.running = true;
        _probeHyprlandIpcMode();
        _discoverUsers();
        _discoverWaylandSessions();
    }

    function _probeHyprlandIpcMode() {
        const envOverride = (Quickshell.env("PALE_FLINT_HYPRLAND_IPC") || "").trim().toLowerCase();
        if (envOverride === "lua" || envOverride === "legacy") {
            root._hyprIpcMode = envOverride;
            return;
        }
        if (!(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "")) {
            return;
        }
        root._ipcProbeStdout = "";
        ipcProbeProc.running = true;
    }

    function _discoverUsers() {
        userScanProc.command = [
            "sh", "-c",
            "if command -v getent >/dev/null 2>&1; then getent passwd; else cat /etc/passwd; fi 2>/dev/null || true"
        ];
        userScanProc.running = true;
    }

    function _applyRawPasswdText(text) {
        const list = UserDiscovery.parsePasswd(text);
        discoveredUsers = list;
        const current = greetdAuthService.username.trim();
        const configuredDefault = (Config.greeter && Config.greeter.defaultUser)
            ? String(Config.greeter.defaultUser).trim()
            : "";
        if (current.length === 0 && configuredDefault.length === 0) {
            const picked = UserDiscovery.selectDefaultUser(list, "", "");
            if (picked.length > 0) {
                greetdAuthService.beginSession(picked);
            }
        }
    }

    function _discoverWaylandSessions() {
        const xdg = Quickshell.env("XDG_DATA_DIRS") || "";
        const extra = (Config.greeter && ListUtil.isListLike(Config.greeter.sessionDirs))
            ? ListUtil.toArray(Config.greeter.sessionDirs)
            : [];
        const dirs = SessionDiscovery.resolveSessionDirs(xdg, extra);
        // Emit JSON array of { filePath, content } from wayland-sessions dirs in priority order.
        const script = [
            "import json, os, sys",
            "out = []",
            "for d in sys.argv[1:]:",
            "    if not os.path.isdir(d): continue",
            "    for fn in sorted(os.listdir(d)):",
            "        if not fn.endswith('.desktop'): continue",
            "        fp = os.path.join(d, fn)",
            "        try:",
            "            with open(fp, 'r', encoding='utf-8', errors='replace') as f:",
            "                out.append({'filePath': fp, 'content': f.read()})",
            "        except OSError:",
            "            pass",
            "print(json.dumps(out))"
        ].join("\n");
        const cmd = ["python3", "-c", script];
        for (let i = 0; i < dirs.length; i++) {
            cmd.push(String(dirs[i]));
        }
        sessionScanProc.command = cmd;
        sessionScanProc.running = true;
    }

    function _selectPreferredSession(list) {
        const preferred = greetdAuthService.lastSessionName
            || ((Config.greeter && Config.greeter.defaultSession) ? String(Config.greeter.defaultSession) : "");
        const picked = SessionDiscovery.selectDefaultSession(list, preferred);
        selectedSession = picked;
        greetdAuthService.selectedSession = picked;
    }

    function _applyRawSessionEntries(rawList) {
        const list = SessionDiscovery.discoverSessions(rawList);
        discoveredSessions = list;
        _selectPreferredSession(list);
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

    function _handleSleepWatchLine(line) {
        const ev = NotificationWakeModel.parseSleepWatchEvent(line);
        if (!ev.valid) return;
        sleepWatchDaemon.markHealthy("pale-flint: SleepWatch active");
        if (ev.sleeping) {
            onSleepProc.running = true;
        } else if (ev.dark) {
            onResumeDarkProc.running = true;
        } else {
            onResumeProc.running = true;
            root._rearmMonitors();
        }
    }

    Connections {
        target: Config
        function onReloaded() {
            if (root.discoveredSessions.length > 0) {
                root._selectPreferredSession(root.discoveredSessions);
            }
            root._rearmMonitors();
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

    GreetdAuth {
        id: greetdAuthService
    }

    Process {
        id: hostProc
        command: ["uname", "-n"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const h = this.text.trim();
                if (h.length > 0) root.hostname = h;
            }
        }
    }

    Process {
        id: ipcProbeProc
        command: ["hyprctl", "eval", "return true"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._ipcProbeStdout = String(this.text || "")
        }
        onExited: function(exitCode) {
            root._hyprIpcMode = HyprlandCompat.parseEvalProbe(exitCode, root._ipcProbeStdout);
        }
    }

    Process {
        id: dpmsOffProc
        command: ["hyprctl", "dispatch", HyprlandCompat.dpms("off", "", root._hyprIpcMode)]
    }

    Process {
        id: dpmsOnProc
        command: ["hyprctl", "dispatch", HyprlandCompat.dpms("on", "", root._hyprIpcMode)]
    }

    DaemonProcess {
        id: sleepWatchDaemon
        objectName: "sleepWatchDaemon"
        active: true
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
        id: suspendProc
        objectName: "suspendProc"
        command: root.suspendOnAc
            ? ["pale-flint-power-toggle", "--idle-suspend"]
            : ["pale-flint-power-toggle", "--idle-suspend", "--no-suspend-on-ac"]
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                // If idle-suspend helper fails unexpectedly, leave DPMS off.
                dpmsOffProc.running = true;
            }
        }
    }

    IdleMonitor {
        id: screenOffMonitor
        enabled: root._configReady && !root._rearming && root.screenOffAfterSec > 0
        timeout: Math.max(1, root.screenOffAfterSec)
        respectInhibitors: false
        onIsIdleChanged: {
            if (isIdle) {
                dpmsOffProc.running = true;
            } else if (!Profile.isTablet) {
                dpmsOnProc.running = true;
            }
        }
    }

    IdleMonitor {
        id: suspendMonitor
        enabled: root._configReady && !root._rearming && root.suspendAfterSec > 0
        timeout: Math.max(1, root.suspendAfterSec)
        respectInhibitors: false
        onIsIdleChanged: {
            if (isIdle) {
                suspendProc.running = true;
            }
        }
    }

    Process {
        id: userScanProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._applyRawPasswdText(this.text)
        }
    }

    Process {
        id: sessionScanProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(this.text);
                    if (ListUtil.isListLike(parsed)) {
                        root._applyRawSessionEntries(ListUtil.toArray(parsed));
                    }
                } catch (e) {
                    // Fallback to start-hyprland if discovery fails.
                    root._applyRawSessionEntries([{
                        filePath: "/usr/share/wayland-sessions/hyprland.desktop",
                        content: "[Desktop Entry]\nName=Hyprland\nExec=start-hyprland\nType=Application\n"
                    }]);
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: screenWin
            required property var modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusiveZone: -1
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "pale-flint-greeter"
            WlrLayershell.keyboardFocus: isPrimaryScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: Theme.flintWell

            readonly property bool isPrimaryScreen: {
                const list = ListUtil.toArray(Quickshell.screens);
                if (root.configuredOutput.length > 0) {
                    let found = false;
                    for (let i = 0; i < list.length; i++) {
                        if (list[i] && list[i].name === root.configuredOutput) {
                            found = true;
                            break;
                        }
                    }
                    if (found) {
                        return modelData.name === root.configuredOutput;
                    }
                }
                return list.length === 0 || (list[0] && list[0].name === modelData.name);
            }

            GreeterView {
                anchors.fill: parent
                greetdAuth: greetdAuthService
                users: root.discoveredUsers
                sessions: root.discoveredSessions
                selectedSession: root.selectedSession
                isPrimary: screenWin.isPrimaryScreen
                hostname: root.hostname
                outputName: screenWin.modelData ? screenWin.modelData.name : ""
                onUserSelected: function(newUser) {
                    if (newUser && greetdAuthService.username !== newUser) {
                        greetdAuthService.beginSession(newUser);
                    }
                }
                onSessionSelected: function(sess) {
                    root.selectedSession = sess;
                    greetdAuthService.selectedSession = sess;
                }
            }
        }
    }
}
