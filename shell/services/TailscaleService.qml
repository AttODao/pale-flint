// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil

// Polls `tailscale status --json` and `tailscale debug prefs` to list peers
// (attofort, attodesk, attolap, attobox), toggle up/down, and switch exit nodes.
// Stops polling once the `tailscale` binary is confirmed absent until an explicit action.
QtObject {
    id: root

    readonly property bool enabled: !!(Config.integrations && Config.integrations.tailscale && Config.integrations.tailscale.enabled === true)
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
    property bool suspended: false
    property bool _binaryAbsent: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)

    readonly property bool shouldPoll: enabled && !_binaryAbsent && !suspended && !_daemonConnected

    onSuspendedChanged: {
        if (!suspended && enabled) {
            refresh();
        }
    }

    Component.onCompleted: {
        if (enabled && !suspended) refresh();
    }

    function applyDaemonStatus(data) {
        if (!data || typeof data !== "object") return;
        _binaryAbsent = false;
        available = !!data.available;
        backendState = String(data.backendState || "");
        connected = !!data.connected;
        selfNode = (data.selfNode && typeof data.selfNode === "object") ? data.selfNode : null;
        peers = ListUtil.isListLike(data.peers) ? ListUtil.toArray(data.peers) : [];
        activeExitNodeId = String(data.activeExitNodeId || "");
        activeExitNodeName = String(data.activeExitNodeName || "");
    }

    function refresh(force) {
        if (!enabled || (!force && _binaryAbsent)) return;
        if (_daemonConnected) {
            daemonClient.call("tailscale.status", {}, function(ok, data) {
                if (ok && data) root.applyDaemonStatus(data);
            });
            return;
        }
        statusRunner.coalesce([
            "sh", "-c",
            "if command -v tailscale >/dev/null 2>&1; then exec tailscale status --json; else exit 127; fi"
        ], function(code, out) {
            if (code === 127) {
                root._binaryAbsent = true;
                root.available = false;
                root.connected = false;
                return;
            }
            if (code === 0) {
                root._binaryAbsent = false;
                root._parseStatus(out);
            } else {
                root._parseStatus(out);
            }
        });
        prefsRunner.coalesce([
            "sh", "-c",
            "if command -v tailscale >/dev/null 2>&1; then exec tailscale debug prefs; else exit 127; fi"
        ], function(code, out) {
            if (code === 127) {
                root._binaryAbsent = true;
                return;
            }
            root._parsePrefs(out);
        });
    }

    function setUp(up) {
        _binaryAbsent = false;
        busy = true;
        actionRunner.enqueue(["tailscale", up ? "up" : "down"], function() {
            root.busy = actionRunner.busy || actionRunner.pendingCount > 0;
            root.refresh(true);
        });
    }

    function toggleUp() {
        setUp(!connected);
    }

    function setExitNode(nodeIpOrId) {
        _binaryAbsent = false;
        busy = true;
        const target = String(nodeIpOrId || "");
        const cmd = target.length > 0
            ? ["tailscale", "set", "--exit-node=" + target, "--exit-node-allow-lan-access=true"]
            : ["tailscale", "set", "--exit-node="];
        actionRunner.enqueue(cmd, function() {
            root.busy = actionRunner.busy || actionRunner.pendingCount > 0;
            root.refresh(true);
        });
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
                const ips = ListUtil.isListLike(obj.Self.TailscaleIPs) ? ListUtil.toArray(obj.Self.TailscaleIPs) : [];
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
                    const ips = ListUtil.isListLike(p.TailscaleIPs) ? ListUtil.toArray(p.TailscaleIPs) : [];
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

    property Connections _daemonConn: Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "tailscale" && root.enabled && !root.suspended) {
                root.applyDaemonStatus(data);
            }
        }
    }

    property Timer _pollTimer: Timer {
        interval: root.pollIntervalMs
        repeat: true
        running: root.shouldPoll
        onTriggered: root.refresh(false)
    }

    property CommandRunner _statusRunner: CommandRunner {
        id: statusRunner
    }

    property CommandRunner _prefsRunner: CommandRunner {
        id: prefsRunner
    }

    property CommandRunner _actionRunner: CommandRunner {
        id: actionRunner
    }
}
