import QtQuick
import Quickshell.Io
import "../core"

// Polls `tailscale status --json` and `tailscale debug prefs` to list peers
// (attofort, attodesk, attolap, attobox), toggle up/down, and switch exit nodes.
QtObject {
    id: root

    readonly property bool enabled: !(Config.integrations && Config.integrations.tailscale && Config.integrations.tailscale.enabled === false)
    readonly property int pollIntervalMs: (Config.integrations && Config.integrations.tailscale && typeof Config.integrations.tailscale.pollIntervalSec === "number")
        ? Math.max(3, Config.integrations.tailscale.pollIntervalSec) * 1000
        : 10000

    property bool available: false
    property bool connected: false
    property string backendState: ""
    property var selfNode: null
    property var peers: []
    property string activeExitNodeId: ""
    property string activeExitNodeName: ""
    property bool busy: false

    Component.onCompleted: {
        if (enabled) refresh();
    }

    function refresh() {
        if (!enabled) return;
        if (!statusProc.running) {
            statusProc.command = ["tailscale", "status", "--json"];
            statusProc.running = true;
        }
        if (!prefsProc.running) {
            prefsProc.command = ["tailscale", "debug", "prefs"];
            prefsProc.running = true;
        }
    }

    function setUp(up) {
        busy = true;
        actionProc.command = ["tailscale", up ? "up" : "down"];
        actionProc.running = true;
    }

    function toggleUp() {
        setUp(!connected);
    }

    function setExitNode(nodeIpOrId) {
        busy = true;
        const target = String(nodeIpOrId || "");
        actionProc.command = ["tailscale", "set", "--exit-node=" + target];
        actionProc.running = true;
    }

    function clearExitNode() {
        setExitNode("");
    }

    function _parseStatus(raw) {
        try {
            const obj = JSON.parse(raw);
            if (!obj || typeof obj !== "object") return;
            available = true;
            backendState = String(obj.BackendState || "");
            connected = backendState === "Running";

            if (obj.Self && typeof obj.Self === "object") {
                const ips = Array.isArray(obj.Self.TailscaleIPs) ? obj.Self.TailscaleIPs : [];
                selfNode = {
                    id: String(obj.Self.ID || ""),
                    name: String(obj.Self.HostName || ""),
                    ip: ips.length > 0 ? String(ips[0]) : "",
                    online: true
                };
            }

            const out = [];
            let activeExitName = "";
            if (obj.Peer && typeof obj.Peer === "object") {
                for (const key in obj.Peer) {
                    if (!Object.prototype.hasOwnProperty.call(obj.Peer, key)) continue;
                    const p = obj.Peer[key];
                    if (!p) continue;
                    const ips = Array.isArray(p.TailscaleIPs) ? p.TailscaleIPs : [];
                    const isExitActive = !!p.ExitNode;
                    const name = String(p.HostName || p.DNSName || key);
                    if (isExitActive) activeExitName = name;
                    out.push({
                        id: String(p.ID || key),
                        name: name,
                        ip: ips.length > 0 ? String(ips[0]) : "",
                        online: !!p.Online,
                        exitNodeOption: !!p.ExitNodeOption,
                        exitNodeActive: isExitActive
                    });
                }
            }
            out.sort(function(a, b) {
                if (a.exitNodeActive !== b.exitNodeActive) return a.exitNodeActive ? -1 : 1;
                if (a.online !== b.online) return a.online ? -1 : 1;
                return a.name.localeCompare(b.name);
            });
            peers = out;
            activeExitNodeName = activeExitName;
        } catch (e) {
            available = false;
            connected = false;
        }
    }

    function _parsePrefs(raw) {
        try {
            const obj = JSON.parse(raw);
            if (obj && typeof obj === "object") {
                activeExitNodeId = String(obj.ExitNodeID || obj.ExitNodeIP || "");
            }
        } catch (e) {
            // Optional prefs inspection
        }
    }

    property Timer _pollTimer: Timer {
        interval: root.pollIntervalMs
        repeat: true
        running: root.enabled
        onTriggered: root.refresh()
    }

    property Process _statusProc: Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: root._parseStatus(text)
        }
    }

    property Process _prefsProc: Process {
        id: prefsProc
        stdout: StdioCollector {
            onStreamFinished: root._parsePrefs(text)
        }
    }

    property Process _actionProc: Process {
        id: actionProc
        onExited: function(code, status) {
            root.busy = false;
            root.refresh();
        }
    }
}
