import QtQuick
import QtTest
import "../../shell/core/NetworkListModel.js" as NetworkListModel

TestCase {
    name: "NetworkListModelTests"

    function test_split_escaped_colons_and_backslashes() {
        const fields = NetworkListModel.splitNmcliTerseLine("*:Home\\:5GHz:WPA2\\ WPA3:82");
        compare(fields.length, 4);
        compare(fields[0], "*");
        compare(fields[1], "Home:5GHz");
        compare(fields[2], "WPA2 WPA3");
        compare(fields[3], "82");

        const fields2 = NetworkListModel.splitNmcliTerseLine("My\\\\Net:802-11-wireless");
        compare(fields2.length, 2);
        compare(fields2[0], "My\\Net");
        compare(fields2[1], "802-11-wireless");
    }

    function test_parse_saved_connections() {
        const output = [
            "Home\\:5GHz:802-11-wireless",
            "Wired connection 1:802-3-ethernet",
            "CafeWifi:wifi",
            "wg0:wireguard"
        ].join("\n");
        const saved = NetworkListModel.parseSavedConnections(output);
        compare(Boolean(saved["Home:5GHz"]), true);
        compare(Boolean(saved["CafeWifi"]), true);
        compare(Boolean(saved["Wired connection 1"]), false);
        compare(Boolean(saved["wg0"]), false);
    }

    function test_parse_wifi_list_dedup_hidden_and_flags() {
        const saved = { "Home:5GHz": true };
        const output = [
            " :Home\\:5GHz:WPA2:40",
            "*:Home\\:5GHz:WPA2 WPA3:88",
            " ::WPA2:70",
            " :FreeCafe:--:65",
            " :NeighborNet:WPA2:92"
        ].join("\n");
        const list = NetworkListModel.parseWifiList(output, saved);
        compare(list.length, 3);

        const home = list[0];
        compare(home.ssid, "Home:5GHz");
        compare(home.active, true);
        compare(home.signal, 88);
        compare(home.secured, true);
        compare(home.saved, true);

        const cafe = list[1];
        compare(cafe.ssid, "FreeCafe");
        compare(cafe.secured, false);
        compare(cafe.saved, false);

        const neighbor = list[2];
        compare(neighbor.ssid, "NeighborNet");
        compare(neighbor.secured, true);
        compare(neighbor.saved, false);
    }

    function test_merge_and_sort_order() {
        const nmcliList = [
            { ssid: "Zebra", security: "WPA2", secured: true, signal: 95, active: false, saved: false },
            { ssid: "SavedWeak", security: "WPA2", secured: true, signal: 30, active: false, saved: true },
            { ssid: "ActiveMid", security: "WPA2", secured: true, signal: 55, active: true, saved: true }
        ];
        const qsNets = [
            { name: "ActiveMid", signalStrength: 0.72, connected: true, security: "WPA2" },
            { name: "AlphaOpen", signalStrength: 0.60, connected: false, security: "Open" }
        ];
        const merged = NetworkListModel.mergeAndSortNetworks(nmcliList, qsNets, { "SavedWeak": true });
        compare(merged.length, 4);
        compare(merged[0].ssid, "ActiveMid");
        compare(merged[0].signal, 72);
        verify(merged[0].qsNetwork !== null);
        compare(merged[1].ssid, "SavedWeak");
        compare(merged[2].ssid, "Zebra");
        compare(merged[3].ssid, "AlphaOpen");
        compare(merged[3].secured, false);
    }

    function test_signal_icon_and_strict_argv_builders() {
        compare(NetworkListModel.signalIcon(90), "󰤨");
        compare(NetworkListModel.signalIcon(60), "󰤥");
        compare(NetworkListModel.signalIcon(30), "󰤢");
        compare(NetworkListModel.signalIcon(10), "󰤟");
        compare(NetworkListModel.signalIcon(0), "󰤯");

        const unsavedArgv = NetworkListModel.buildConnectArgv("Office;rm -rf /", "p@ss word", false, "WPA2");
        compare(unsavedArgv[0], "sh");
        compare(unsavedArgv[1], "-c");
        compare(unsavedArgv[3], "sh");
        compare(unsavedArgv[4], "Office;rm -rf /");
        compare(unsavedArgv[5], "0");
        compare(unsavedArgv[6], "wpa-psk");
        verify(unsavedArgv.join(" ").indexOf("p@ss word") === -1, "password must never appear in argv");
        verify(unsavedArgv[2].indexOf("passwd-file") >= 0);
        verify(unsavedArgv[2].indexOf("chmod 600") >= 0);

        const savedArgv = NetworkListModel.buildConnectArgv("AttO's LAN", "p$ss;1", true, "WPA3 SAE");
        compare(savedArgv[4], "AttO's LAN");
        compare(savedArgv[5], "1");
        compare(savedArgv[6], "sae");
        verify(savedArgv.join(" ").indexOf("p$ss;1") === -1, "password must never appear in argv");

        compare(NetworkListModel.formatPasswdStdin("secret\r\nline"), "secretline\n");
        compare(NetworkListModel.resolveKeyMgmt("WPA2 WPA3"), "wpa-psk");
        compare(NetworkListModel.resolveKeyMgmt("WPA3"), "sae");
        compare(NetworkListModel.resolveKeyMgmt("WPA2"), "wpa-psk");

        compare(
            NetworkListModel.buildConnectArgv("Home:5GHz", "", true),
            ["nmcli", "connection", "up", "id", "Home:5GHz"]
        );
        compare(
            NetworkListModel.buildConnectArgv("OpenCafe", "", false),
            ["nmcli", "device", "wifi", "connect", "OpenCafe"]
        );
        compare(
            NetworkListModel.buildDisconnectArgv("Home:5GHz"),
            ["nmcli", "connection", "down", "id", "Home:5GHz"]
        );
        compare(
            NetworkListModel.buildForgetArgv("Home:5GHz"),
            ["nmcli", "connection", "delete", "id", "Home:5GHz"]
        );
    }

    function test_is_auth_failure() {
        compare(NetworkListModel.isAuthFailure(false, "Activation failed"), true);
        compare(NetworkListModel.isAuthFailure(true, "Secrets were required"), true);
        compare(NetworkListModel.isAuthFailure(true, "4-Way Handshake failed"), true);
        compare(NetworkListModel.isAuthFailure(true, "No agents were available"), true);
        compare(NetworkListModel.isAuthFailure(true, "Device 'wlan0' not found"), false);
    }
}
