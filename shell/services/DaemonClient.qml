// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core/ListUtil.js" as ListUtil

// Multiplexed NDJSON client for the unified Go companion daemon (`pale-flintd`)
// listening on $PALE_FLINTD_SOCK / $XDG_RUNTIME_DIR/pale-flintd.sock.
// Stays inert under PALE_FLINT_COMPOSITOR=mock unless PALE_FLINTD_SOCK is explicitly set.
Scope {
    id: root

    readonly property string _envSocketPath: String(Quickshell.env("PALE_FLINTD_SOCK") || "").trim()
    readonly property string _runtimeDir: String(Quickshell.env("XDG_RUNTIME_DIR") || "").trim()
    readonly property bool _isMockCompositor: String(Quickshell.env("PALE_FLINT_COMPOSITOR") || "").trim().toLowerCase() === "mock"

    property string socketPath: _envSocketPath.length > 0
        ? _envSocketPath
        : (_runtimeDir.length > 0 ? (_runtimeDir + "/pale-flintd.sock") : "")
    property bool enabled: (!_isMockCompositor || _envSocketPath.length > 0) && socketPath.length > 0
    property bool dpmsOff: false
    property var subscribedTopics: [
        "sleep", "osk", "sensor", "convergence",
        "tailscale", "systemd", "clipboard", "inhibitors",
        "clock.tick", "clock.statusChanged", "clock.alarmRinging",
        "clock.alarmMissed", "clock.timerExpired", "clock.focusPhaseChanged",
        "calendar.eventsChanged", "calendar.syncStateChanged", "calendar.reminderFired"
    ]

    readonly property bool connected: _connected
    property bool _connected: false
    property bool _wantConnect: true
    property int _nextReqId: 1
    property var _pendingCalls: ({})
    property int _reconnectDelayMs: 1000
    readonly property int _maxReconnectDelayMs: 30000

    signal eventReceived(string topic, var data)
    signal connectedChangedTo(bool isConnected)

    function call(method, params, cb) {
        const m = String(method || "").trim();
        if (!m) {
            if (typeof cb === "function") cb(false, null, "empty method");
            return -1;
        }
        if (!root._connected) {
            if (typeof cb === "function") cb(false, null, "not connected");
            return -1;
        }
        const id = root._nextReqId++;
        if (typeof cb === "function") {
            const next = Object.assign({}, root._pendingCalls);
            next[String(id)] = cb;
            root._pendingCalls = next;
        }
        const payload = JSON.stringify({
            id: id,
            method: m,
            params: (params && typeof params === "object") ? params : {}
        });
        daemonSocket.write(payload + "\n");
        daemonSocket.flush();
        return id;
    }

    function setDpmsOff(off) {
        const next = !!off;
        if (root.dpmsOff !== next) {
            root.dpmsOff = next;
        } else if (root._connected) {
            root.call("power.dpms", { dpmsOff: next }, null);
        }
    }

    function _failPending(reason) {
        const pending = root._pendingCalls;
        root._pendingCalls = ({});
        for (const key in pending) {
            if (Object.prototype.hasOwnProperty.call(pending, key) && typeof pending[key] === "function") {
                try {
                    pending[key](false, null, reason);
                } catch (e) {
                    // Ignore callback errors during disconnect cleanup.
                }
            }
        }
    }

    function handleLine(rawLine) {
        const line = String(rawLine === undefined || rawLine === null ? "" : rawLine).trim();
        if (line.length === 0) return;
        let obj = null;
        try {
            obj = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (!obj || typeof obj !== "object") return;

        if (typeof obj.event === "string" && obj.event.length > 0) {
            root.eventReceived(obj.event, obj.data);
            return;
        }

        if (obj.id !== undefined && obj.id !== null) {
            const key = String(obj.id);
            const cb = root._pendingCalls[key];
            if (typeof cb === "function") {
                const next = Object.assign({}, root._pendingCalls);
                delete next[key];
                root._pendingCalls = next;
                cb(!!obj.ok, obj.data !== undefined ? obj.data : null, obj.error ? String(obj.error) : "");
            }
        }
    }

    function _scheduleReconnect() {
        if (!root.enabled) return;
        root._wantConnect = false;
        reconnectTimer.interval = root._reconnectDelayMs;
        reconnectTimer.restart();
        root._reconnectDelayMs = Math.min(root._maxReconnectDelayMs, root._reconnectDelayMs * 2);
    }

    onDpmsOffChanged: {
        if (root._connected) {
            root.call("power.dpms", { dpmsOff: root.dpmsOff }, null);
        }
    }

    onEnabledChanged: {
        if (!root.enabled) {
            reconnectTimer.stop();
            root._wantConnect = false;
            if (root._connected) {
                root._connected = false;
                root._failPending("disabled");
                root.connectedChangedTo(false);
            }
        } else {
            root._reconnectDelayMs = 1000;
            root._wantConnect = true;
        }
    }

    Timer {
        id: reconnectTimer
        interval: root._reconnectDelayMs
        repeat: false
        onTriggered: {
            if (root.enabled) {
                root._wantConnect = true;
            }
        }
    }

    Socket {
        id: daemonSocket
        path: root.socketPath
        connected: root.enabled && root._wantConnect && root.socketPath.length > 0
        parser: SplitParser {
            onRead: function(line) {
                root.handleLine(line);
            }
        }
        onConnectionStateChanged: {
            const nowConn = !!daemonSocket.connected;
            if (nowConn === root._connected) return;
            root._connected = nowConn;
            if (nowConn) {
                reconnectTimer.stop();
                root._reconnectDelayMs = 1000;
                const topics = ListUtil.toArray(root.subscribedTopics);
                if (topics.length > 0) {
                    root.call("subscribe", { topics: topics }, null);
                }
                root.call("power.dpms", { dpmsOff: root.dpmsOff }, null);
            } else {
                root._failPending("disconnected");
                root._scheduleReconnect();
            }
            root.connectedChangedTo(nowConn);
        }
        onError: function() {
            if (root._connected) {
                root._connected = false;
                root._failPending("socket error");
                root.connectedChangedTo(false);
            }
            root._scheduleReconnect();
        }
    }
}
