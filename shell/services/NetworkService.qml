import QtQuick
import Quickshell
import Quickshell.Networking

// Wi-Fi & wired network status and toggle service powered by Quickshell.Networking.
Scope {
    id: root

    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiHardwareEnabled: Networking.wifiHardwareEnabled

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

    readonly property var activeNetwork: {
        for (let i = 0; i < networks.length; i++) {
            if (networks[i] && networks[i].connected) return networks[i];
        }
        return null;
    }

    readonly property string activeSsid: activeNetwork ? String(activeNetwork.name || "") : ""
    readonly property bool wifiConnected: activeNetwork !== null
    readonly property bool connected: wifiConnected || wiredConnected
    readonly property real signalStrength: activeNetwork ? Number(activeNetwork.signalStrength || 0) : 0

    readonly property string subtitle: {
        if (wifiConnected && activeSsid.length > 0) return activeSsid;
        if (wiredConnected) return "Ethernet";
        if (!wifiEnabled) return "Off";
        return "Disconnected";
    }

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

    function scan() {
        if (wifiDevice) {
            wifiDevice.scannerEnabled = true;
        }
    }

    function connectNetwork(net) {
        if (net && typeof net.connect === "function") {
            net.connect();
        }
    }

    function disconnectNetwork(net) {
        if (net && typeof net.disconnect === "function") {
            net.disconnect();
        }
    }
}
