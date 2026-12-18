pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "core"
import "core/SessionDiscovery.js" as SessionDiscovery
import "services"
import "surfaces"

// Standalone greetd login greeter entrypoint (quickshell -p shell/greeter.qml).
ShellRoot {
    id: root

    property string hostname: "attos"
    property var discoveredSessions: []
    property var selectedSession: null

    readonly property string configuredOutput: (Config.greeter && Config.greeter.output)
        ? String(Config.greeter.output)
        : ""

    Component.onCompleted: {
        const cfgPath = Quickshell.env("PALE_FLINT_GREETER_CONFIG")
            || Quickshell.env("PALE_FLINT_CONFIG")
            || "/etc/pale-flint/greeter.json";
        const stPath = Quickshell.env("PALE_FLINT_GREETER_STATE") || "";
        Config.configurePaths(cfgPath, stPath);

        hostProc.running = true;
        _discoverWaylandSessions();
    }

    function _discoverWaylandSessions() {
        const xdg = Quickshell.env("XDG_DATA_DIRS") || "";
        const extra = (Config.greeter && Array.isArray(Config.greeter.sessionDirs))
            ? Config.greeter.sessionDirs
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
        sessionScanProc.command = ["python3", "-c", script].concat(dirs);
        sessionScanProc.running = true;
    }

    function _applyRawSessionEntries(rawList) {
        const list = SessionDiscovery.discoverSessions(rawList);
        discoveredSessions = list;
        const preferred = greetdAuthService.lastSessionName
            || ((Config.greeter && Config.greeter.defaultSession) ? String(Config.greeter.defaultSession) : "");
        const picked = SessionDiscovery.selectDefaultSession(list, preferred);
        selectedSession = picked;
        greetdAuthService.selectedSession = picked;
    }

    GreetdAuth {
        id: greetdAuthService
    }

    Process {
        id: hostProc
        command: ["hostname"]
        stdout: StdioCollector {
            onStreamFinished: {
                const h = text.trim();
                if (h.length > 0) root.hostname = h;
            }
        }
    }

    Process {
        id: sessionScanProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (Array.isArray(parsed)) {
                        root._applyRawSessionEntries(parsed);
                    }
                } catch (e) {
                    // Fallback to Hyprland if discovery fails.
                    root._applyRawSessionEntries([{
                        filePath: "/usr/share/wayland-sessions/hyprland.desktop",
                        content: "[Desktop Entry]\nName=Hyprland\nExec=Hyprland\nType=Application\n"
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
            color: Theme.canvas

            readonly property bool isPrimaryScreen: {
                if (root.configuredOutput.length > 0) {
                    return modelData.name === root.configuredOutput;
                }
                const list = Quickshell.screens;
                return list.length === 0 || list[0].name === modelData.name;
            }

            GreeterView {
                anchors.fill: parent
                greetdAuth: greetdAuthService
                sessions: root.discoveredSessions
                selectedSession: root.selectedSession
                isPrimary: screenWin.isPrimaryScreen
                hostname: root.hostname
                outputName: screenWin.modelData ? screenWin.modelData.name : ""
                onSessionSelected: function(sess) {
                    root.selectedSession = sess;
                    greetdAuthService.selectedSession = sess;
                }
            }
        }
    }
}
