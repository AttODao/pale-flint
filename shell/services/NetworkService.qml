// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../core/NetworkListModel.js" as NetworkListModel

// Wi-Fi & wired network status, scanning, and nmcli-backed WPA management
// alongside Quickshell.Networking.
Scope {
    id: root

    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiHardwareEnabled: Networking.wifiHardwareEnabled

    signal authRequired(string ssid)

    property string connectingSsid: ""
    property bool scanning: false
    property int scanLeaseMs: 25000
    property string lastError: ""
    property var _trackedWifiDevice: null
    property var _nmcliWifiList: []
    property var _savedMap: ({})
    property bool _actionInFlight: false
    property string _lastAttemptSsid: ""
    property bool _lastAttemptHadPassword: false

    Timer {
        id: scanLeaseTimer
        objectName: "scanLeaseTimer"
        interval: Math.max(1, root.scanLeaseMs)
        repeat: false
        onTriggered: root.stopScan()
    }

    Component.onCompleted: {
        _trackedWifiDevice = wifiDevice;
        if (wifiDevice) {
            wifiDevice.scannerEnabled = false;
        }
        refreshWifiList();
    }

    Component.onDestruction: {
        stopScan();
    }

    onWifiEnabledChanged: {
        if (wifiEnabled) {
            refreshWifiList();
        } else {
            stopScan();
        }
    }

    onWifiDeviceChanged: {
        if (_trackedWifiDevice && _trackedWifiDevice !== wifiDevice) {
            _trackedWifiDevice.scannerEnabled = false;
        }
        _trackedWifiDevice = wifiDevice;
        stopScan();
    }

    readonly property var devices: (Networking.devices && Networking.devices.values)
        ? Networking.devices.values
        : []

    readonly property var wifiDevice: {
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && devices[i].type === DeviceType.Wifi) {
                return devices[i];
            }
        }
        return null;
    }

    readonly property bool hasWifi: wifiDevice !== null

    readonly property bool wiredConnected: {
        for (let i = 0; i < devices.length; i++) {
            const dev = devices[i];
            if (dev && dev.type === DeviceType.Wired && dev.connected) {
                return true;
            }
        }
        return false;
    }

    readonly property var networks: {
        if (!wifiDevice || !wifiDevice.networks || !wifiDevice.networks.values) return [];
        const raw = wifiDevice.networks.values;
        const list = [];
        for (let i = 0; i < raw.length; i++) {
            if (raw[i] && raw[i].name) list.push(raw[i]);
        }
        list.sort(function(a, b) {
            if (!!b.connected !== !!a.connected) return b.connected ? 1 : -1;
            const sa = Number(a.signalStrength || 0);
            const sb = Number(b.signalStrength || 0);
            return sb - sa;
        });
        return list;
    }

    readonly property var wifiEntries: NetworkListModel.mergeAndSortNetworks(
        _nmcliWifiList,
        networks,
        _savedMap
    )

    readonly property var activeNetwork: {
        for (let i = 0; i < networks.length; i++) {
            if (networks[i] && networks[i].connected) return networks[i];
        }
        return null;
    }

    readonly property var _activeNmcliEntry: {
        const list = Array.isArray(_nmcliWifiList) ? _nmcliWifiList : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].active) return list[i];
        }
        return null;
    }

    readonly property string activeSsid: activeNetwork
        ? String(activeNetwork.name || "")
        : (_activeNmcliEntry ? String(_activeNmcliEntry.ssid || "") : "")
    readonly property bool wifiConnected: activeNetwork !== null || _activeNmcliEntry !== null
    readonly property bool connected: wifiConnected || wiredConnected
    readonly property real signalStrength: activeNetwork
        ? Number(activeNetwork.signalStrength || 0)
        : (_activeNmcliEntry ? Number(_activeNmcliEntry.signalStrength || 0) : 0)

    readonly property string subtitle: {
        if (wifiConnected && activeSsid.length > 0) return activeSsid;
        if (wiredConnected) return "Ethernet";
        if (!wifiEnabled) return "Off";
        return "Disconnected";
    }

    readonly property string statusText: subtitle

    readonly property string iconText: {
        if (wiredConnected && !wifiConnected) return "󰈀";
        if (!wifiEnabled) return "󰖪";
        if (!wifiConnected) return "󰤯";
        if (signalStrength > 0.75) return "󰤨";
        if (signalStrength > 0.5) return "󰤥";
        if (signalStrength > 0.25) return "󰤢";
        return "󰤟";
    }

    function setWifiEnabled(on) {
        Networking.wifiEnabled = !!on;
    }

    function toggleWifi() {
        Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function refreshWifiList() {
        if (!_savedProc.running) {
            _savedProc.command = ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"];
            _savedProc.running = true;
        }
    }

    function setScanning(active) {
        if (active && wifiDevice && wifiEnabled) {
            _trackedWifiDevice = wifiDevice;
            wifiDevice.scannerEnabled = true;
            scanLeaseTimer.restart();
        } else {
            stopScan();
        }
    }

    function stopScan() {
        scanLeaseTimer.stop();
        if (wifiDevice) {
            wifiDevice.scannerEnabled = false;
        }
        if (_trackedWifiDevice && _trackedWifiDevice !== wifiDevice) {
            _trackedWifiDevice.scannerEnabled = false;
        }
        _trackedWifiDevice = wifiDevice;
        scanning = false;
    }

    function scan() {
        lastError = "";
        if (!wifiEnabled) {
            stopScan();
            return;
        }
        setScanning(true);
        scanning = true;
        if (!_rescanProc.running) {
            _rescanProc.command = ["nmcli", "device", "wifi", "rescan"];
            _rescanProc.running = true;
        } else {
            refreshWifiList();
        }
    }

    function connectNetwork(net) {
        if (net && typeof net.connect === "function") {
            net.connect();
            return;
        }
        const ssid = net ? String(net.ssid || net.name || "") : "";
        if (ssid) {
            connectWithPassword(ssid, "");
        }
    }

    function disconnectNetwork(net) {
        if (net && typeof net.disconnect === "function") {
            net.disconnect();
            return;
        }
        const ssid = net ? String(net.ssid || net.name || "") : "";
        if (ssid) {
            disconnectWifi(ssid);
        }
    }

    function connectWithPassword(ssid, password) {
        const name = String(ssid || "");
        if (!name || _actionInFlight) return;
        const isSaved = Boolean(_savedMap && _savedMap[name]);
        let security = "";
        const list = Array.isArray(_nmcliWifiList) ? _nmcliWifiList : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].ssid === name) {
                security = String(list[i].security || "");
                break;
            }
        }
        const pw = String(password || "");
        const argv = NetworkListModel.buildConnectArgv(name, pw, isSaved, security);
        if (argv.length === 0) return;
        lastError = "";
        connectingSsid = name;
        _lastAttemptSsid = name;
        _lastAttemptHadPassword = pw.length > 0;
        _actionInFlight = true;
        _actionProc._errText = "";
        _actionProc._outText = "";
        _actionProc.command = argv;
        _actionProc.running = true;
        if (_lastAttemptHadPassword) {
            _actionProc.write(NetworkListModel.formatPasswdStdin(pw));
        }
    }

    function disconnectWifi(ssid) {
        const name = String(ssid || activeSsid || "");
        if (!name || _actionInFlight) return;
        const argv = NetworkListModel.buildDisconnectArgv(name);
        if (argv.length === 0) return;
        lastError = "";
        connectingSsid = name;
        _lastAttemptSsid = "";
        _lastAttemptHadPassword = false;
        _actionInFlight = true;
        _actionProc._errText = "";
        _actionProc._outText = "";
        _actionProc.command = argv;
        _actionProc.running = true;
    }

    function forgetNetwork(ssid) {
        const name = String(ssid || "");
        if (!name || _actionInFlight) return;
        const argv = NetworkListModel.buildForgetArgv(name);
        if (argv.length === 0) return;
        lastError = "";
        connectingSsid = name;
        _lastAttemptSsid = "";
        _lastAttemptHadPassword = false;
        _actionInFlight = true;
        _actionProc._errText = "";
        _actionProc._outText = "";
        _actionProc.command = argv;
        _actionProc.running = true;
    }

    property Process _savedProc: Process {
        id: savedProc
        stdout: StdioCollector {
            id: savedStdout
            onStreamFinished: {
                root._savedMap = NetworkListModel.parseSavedConnections(text);
            }
        }
        onExited: function() {
            if (!root._wifiListProc.running) {
                root._wifiListProc.command = [
                    "nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL", "device", "wifi", "list"
                ];
                root._wifiListProc.running = true;
            }
        }
    }

    property Process _wifiListProc: Process {
        id: wifiListProc
        stdout: StdioCollector {
            id: wifiListStdout
            onStreamFinished: {
                root._nmcliWifiList = NetworkListModel.parseWifiList(text, root._savedMap);
            }
        }
        onExited: function() {
            root.scanning = false;
        }
    }

    property Process _rescanProc: Process {
        id: rescanProc
        onExited: function() {
            root.refreshWifiList();
        }
    }

    property Process _actionProc: Process {
        id: actionProc
        stdinEnabled: true
        property string _errText: ""
        property string _outText: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root._actionProc._outText = String(text || "").trim();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                root._actionProc._errText = String(text || "").trim();
            }
        }
        onExited: function(exitCode) {
            const failedSsid = root._lastAttemptSsid;
            const hadPassword = root._lastAttemptHadPassword;
            root._lastAttemptSsid = "";
            root._lastAttemptHadPassword = false;
            root._actionInFlight = false;
            root.connectingSsid = "";
            const errText = root._actionProc._errText.length > 0
                ? root._actionProc._errText
                : root._actionProc._outText;
            root._actionProc._errText = "";
            root._actionProc._outText = "";
            if (exitCode !== 0) {
                root.lastError = errText.length > 0
                    ? errText
                    : "Wi-Fi command failed";
                if (failedSsid.length > 0 && NetworkListModel.isAuthFailure(hadPassword, errText)) {
                    root.authRequired(failedSsid);
                }
            } else {
                root.lastError = "";
            }
            root.refreshWifiList();
        }
    }
}
