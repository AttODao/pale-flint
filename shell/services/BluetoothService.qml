import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Bluetooth adapter & device service powered by Quickshell.Bluetooth.
Scope {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool enabled: adapter ? !!adapter.enabled : false
    readonly property bool discovering: adapter ? !!adapter.discovering : false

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

    function toggleDiscovering() {
        if (adapter) {
            adapter.discovering = !adapter.discovering;
        }
    }

    function connectDevice(dev) {
        if (dev && typeof dev.connect === "function") {
            dev.connect();
        }
    }

    function disconnectDevice(dev) {
        if (dev && typeof dev.disconnect === "function") {
            dev.disconnect();
        }
    }
}
