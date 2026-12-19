import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Bluetooth adapter & device service powered by Quickshell.Bluetooth with
// strict-argv bluetoothctl fallbacks for pairing, trusting, connecting, and removal.
Scope {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool enabled: adapter ? !!adapter.enabled : false
    readonly property bool discovering: adapter ? !!adapter.discovering : false

    property string busyAddress: ""
    property string lastError: ""
    property var _btQueue: []
    property string _pendingPairAddress: ""
    property string _activePairFallbackAddr: ""
    property bool _runningPairHelper: false
    property string _activeConnectFallbackAddr: ""
    property bool _runningConnectFallback: false

    function _isValidMac(addr) {
        return /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(String(addr || ""));
    }

    readonly property var devices: {
        const src = (adapter && adapter.devices && adapter.devices.values)
            ? adapter.devices.values
            : ((Bluetooth.devices && Bluetooth.devices.values) ? Bluetooth.devices.values : []);
        const list = [];
        for (let i = 0; i < src.length; i++) {
            if (src[i]) list.push(src[i]);
        }
        list.sort(function(a, b) {
            if (!!b.connected !== !!a.connected) return b.connected ? 1 : -1;
            if (!!b.paired !== !!a.paired) return b.paired ? 1 : -1;
            const na = String(a.name || a.address || "").toLowerCase();
            const nb = String(b.name || b.address || "").toLowerCase();
            return na < nb ? -1 : (na > nb ? 1 : 0);
        });
        return list;
    }

    readonly property var connectedDevices: {
        const out = [];
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && devices[i].connected) out.push(devices[i]);
        }
        return out;
    }

    readonly property string subtitle: {
        if (!available) return "Unavailable";
        if (!enabled) return "Off";
        if (connectedDevices.length === 1) {
            return String(connectedDevices[0].name || connectedDevices[0].address || "Connected");
        }
        if (connectedDevices.length > 1) {
            return connectedDevices.length + " connected";
        }
        return "On";
    }

    readonly property string statusText: subtitle

    readonly property string iconText: enabled ? "󰂯" : "󰂲"

    function setEnabled(on) {
        if (adapter) {
            adapter.enabled = !!on;
        }
    }

    function toggleEnabled() {
        if (adapter) {
            adapter.enabled = !adapter.enabled;
        }
    }

    function startDiscovery() {
        lastError = "";
        if (adapter && adapter.enabled) {
            adapter.discovering = true;
        }
    }

    function stopDiscovery() {
        if (adapter && adapter.discovering) {
            adapter.discovering = false;
        }
    }

    function toggleDiscovering() {
        if (adapter) {
            if (adapter.discovering) {
                stopDiscovery();
            } else {
                startDiscovery();
            }
        }
    }

    function _enqueueBtCommands(commands, addr) {
        if (!Array.isArray(commands) || commands.length === 0) return;
        busyAddress = String(addr || "");
        _btQueue = _btQueue.concat(commands);
        _runNextBtCommand();
    }

    function _runNextBtCommand() {
        if (_btProc.running) return;
        if (_btQueue.length === 0) {
            busyAddress = "";
            return;
        }
        const nextCmd = _btQueue[0];
        _btQueue = _btQueue.slice(1);
        _btProc._errText = "";
        _btProc._outText = "";
        _btProc.command = nextCmd;
        _btProc.running = true;
    }

    function _findDeviceByAddress(addr) {
        const key = String(addr || "");
        if (!key) return null;
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && String(devices[i].address || "") === key) {
                return devices[i];
            }
        }
        return null;
    }

    function connectDevice(dev) {
        if (!dev) return;
        const addr = String(dev.address || "");
        lastError = "";
        busyAddress = addr;
        if (_isValidMac(addr)) {
            _activeConnectFallbackAddr = (typeof dev.connect === "function") ? addr : "";
            _runningConnectFallback = true;
            _enqueueBtCommands([["bluetoothctl", "connect", addr]], addr);
        } else if (typeof dev.connect === "function") {
            dev.connect();
            _busyClearTimer.restart();
        } else {
            busyAddress = "";
        }
    }

    function disconnectDevice(dev) {
        if (!dev) return;
        const addr = String(dev.address || "");
        lastError = "";
        busyAddress = addr;
        if (typeof dev.disconnect === "function") {
            dev.disconnect();
            _busyClearTimer.restart();
        } else if (addr) {
            _enqueueBtCommands([["bluetoothctl", "disconnect", addr]], addr);
        } else {
            busyAddress = "";
        }
    }

    function pairAndConnect(dev) {
        if (!dev) return;
        const addr = String(dev.address || "");
        lastError = "";
        busyAddress = addr;

        if (dev.paired) {
            try {
                if ("trusted" in dev) dev.trusted = true;
            } catch (e) {
                // Ignore read-only or unavailable property errors and rely on connect / fallback.
            }
            if (_isValidMac(addr)) {
                _activeConnectFallbackAddr = (typeof dev.connect === "function") ? addr : "";
                _runningConnectFallback = true;
                _enqueueBtCommands([
                    ["bluetoothctl", "trust", addr],
                    ["bluetoothctl", "connect", addr]
                ], addr);
            } else if (typeof dev.connect === "function") {
                dev.connect();
                _busyClearTimer.restart();
            } else {
                busyAddress = "";
            }
            return;
        }

        if (_isValidMac(addr)) {
            _activePairFallbackAddr = (typeof dev.pair === "function") ? addr : "";
            _runningPairHelper = true;
            _enqueueBtCommands([[
                "sh", "-c",
                "if command -v pale-flint-bt-pair >/dev/null 2>&1; then exec pale-flint-bt-pair \"$1\"; " +
                "elif [ -x ./helpers/bt-pair ]; then exec ./helpers/bt-pair \"$1\"; " +
                "else exit 127; fi",
                "sh", addr
            ]], addr);
        } else if (typeof dev.pair === "function") {
            _pendingPairAddress = addr;
            dev.pair();
            try {
                if ("trusted" in dev) dev.trusted = true;
            } catch (e) {
                // Fall through; timer handles follow-up connect.
            }
            _pairFollowupTimer.restart();
        } else {
            lastError = "Invalid Bluetooth address";
            busyAddress = "";
        }
    }

    function forgetDevice(dev) {
        if (!dev) return;
        const addr = String(dev.address || "");
        lastError = "";
        busyAddress = addr;
        if (typeof dev.forget === "function") {
            dev.forget();
            _busyClearTimer.restart();
        } else if (addr) {
            _enqueueBtCommands([["bluetoothctl", "remove", addr]], addr);
        } else {
            busyAddress = "";
        }
    }

    property Timer _busyClearTimer: Timer {
        interval: 1500
        repeat: false
        onTriggered: {
            if (!root._btProc.running && root._btQueue.length === 0) {
                root.busyAddress = "";
            }
        }
    }

    property Timer _pairFollowupTimer: Timer {
        interval: 1200
        repeat: false
        onTriggered: {
            const addr = root._pendingPairAddress;
            root._pendingPairAddress = "";
            if (!addr) return;
            const dev = root._findDeviceByAddress(addr);
            if (dev && dev.paired) {
                try {
                    if ("trusted" in dev) dev.trusted = true;
                } catch (e) {}
                if (!dev.connected && typeof dev.connect === "function") {
                    dev.connect();
                }
            }
            root._busyClearTimer.restart();
        }
    }

    property Process _btProc: Process {
        id: btProc
        property string _errText: ""
        property string _outText: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root._btProc._outText = String(text || "").trim();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                root._btProc._errText = String(text || "").trim();
            }
        }
        onExited: function(exitCode) {
            const wasPairHelper = root._runningPairHelper;
            const fallbackAddr = root._activePairFallbackAddr;
            const wasConnectFallback = root._runningConnectFallback;
            const connectFallbackAddr = root._activeConnectFallbackAddr;
            root._runningPairHelper = false;
            root._activePairFallbackAddr = "";

            if (exitCode === 127 && wasPairHelper && fallbackAddr.length > 0) {
                root._runningConnectFallback = false;
                root._activeConnectFallbackAddr = "";
                const dev = root._findDeviceByAddress(fallbackAddr);
                if (dev && typeof dev.pair === "function") {
                    root._btProc._errText = "";
                    root._btProc._outText = "";
                    root._btQueue = [];
                    root._pendingPairAddress = fallbackAddr;
                    dev.pair();
                    try {
                        if ("trusted" in dev) dev.trusted = true;
                    } catch (e) {}
                    root._pairFollowupTimer.restart();
                    return;
                }
            }

            if (exitCode === 127 && wasConnectFallback && connectFallbackAddr.length > 0) {
                root._runningConnectFallback = false;
                root._activeConnectFallbackAddr = "";
                const dev = root._findDeviceByAddress(connectFallbackAddr);
                if (dev && typeof dev.connect === "function") {
                    root._btProc._errText = "";
                    root._btProc._outText = "";
                    root._btQueue = [];
                    dev.connect();
                    root._busyClearTimer.restart();
                    return;
                }
            }

            const errText = root._btProc._errText.length > 0
                ? root._btProc._errText
                : root._btProc._outText;
            root._btProc._errText = "";
            root._btProc._outText = "";

            if (exitCode !== 0) {
                root._runningConnectFallback = false;
                root._activeConnectFallbackAddr = "";
                root.lastError = errText.length > 0
                    ? errText
                    : "Bluetooth command failed";
                root._btQueue = [];
                root.busyAddress = "";
                return;
            }
            if (root._btQueue.length === 0) {
                root._runningConnectFallback = false;
                root._activeConnectFallbackAddr = "";
            }
            root._runNextBtCommand();
        }
    }
}
