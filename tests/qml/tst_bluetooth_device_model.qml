import QtQuick
import QtTest
import "../../shell/core/BluetoothDeviceModel.js" as BluetoothDeviceModel

TestCase {
    name: "BluetoothDeviceModelTests"

    function test_is_mac_like_name() {
        compare(BluetoothDeviceModel.isMacLikeName("", "AA:BB:CC:DD:EE:FF"), true);
        compare(BluetoothDeviceModel.isMacLikeName("   ", "AA:BB:CC:DD:EE:FF"), true);
        compare(BluetoothDeviceModel.isMacLikeName(null, "AA:BB:CC:DD:EE:FF"), true);
        compare(BluetoothDeviceModel.isMacLikeName(undefined, ""), true);

        compare(BluetoothDeviceModel.isMacLikeName("4A-1F-9B-02-E4-7C", "4A:1F:9B:02:E4:7C"), true);
        compare(BluetoothDeviceModel.isMacLikeName("4A:1F:9B:02:E4:7C", "4A:1F:9B:02:E4:7C"), true);
        compare(BluetoothDeviceModel.isMacLikeName("aa-bb-cc-dd-ee-ff", "AA:BB:CC:DD:EE:FF"), true);
        compare(BluetoothDeviceModel.isMacLikeName("12:34:56:78:9a:bc", ""), true);

        // Case-insensitive and delimiter-normalized match against non-standard address
        compare(BluetoothDeviceModel.isMacLikeName("dev-01-02", "DEV:01:02"), true);

        // Real device names
        compare(BluetoothDeviceModel.isMacLikeName("Nothing Headphone (1)", "AA:BB:CC:DD:EE:01"), false);
        compare(BluetoothDeviceModel.isMacLikeName("Keychron K2", "AA:BB:CC:DD:EE:02"), false);
        compare(BluetoothDeviceModel.isMacLikeName("MX Master 3S", "AA:BB:CC:DD:EE:03"), false);
    }

    function test_device_priority_and_icons() {
        verify(BluetoothDeviceModel.devicePriority({ icon: "audio-headphones" }) >
               BluetoothDeviceModel.devicePriority({ icon: "input-keyboard" }));
        verify(BluetoothDeviceModel.devicePriority({ icon: "input-keyboard" }) >
               BluetoothDeviceModel.devicePriority({ icon: "phone" }));
        verify(BluetoothDeviceModel.devicePriority({ icon: "phone" }) >
               BluetoothDeviceModel.devicePriority({ icon: "" }));

        compare(BluetoothDeviceModel.devicePriority({ icon: "audio-headset-symbolic" }), 3);
        compare(BluetoothDeviceModel.devicePriority({ icon: "audio-card" }), 3);
        compare(BluetoothDeviceModel.devicePriority({ icon: "audio-speakers" }), 3);
        compare(BluetoothDeviceModel.devicePriority({ icon: "input-mouse" }), 2);
        compare(BluetoothDeviceModel.devicePriority({ icon: "input-gaming" }), 2);
        compare(BluetoothDeviceModel.devicePriority({ icon: "input-tablet" }), 2);
        compare(BluetoothDeviceModel.devicePriority({ icon: "computer" }), 1);
        compare(BluetoothDeviceModel.devicePriority({ icon: "bluetooth" }), 0);

        compare(BluetoothDeviceModel.deviceIcon({ icon: "audio-headphones" }), "󰋋");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "audio-card" }), "󰋋");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "audio-headset-symbolic" }), "󰋎");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "audio-speakers" }), "󰓃");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "input-keyboard" }), "󰌌");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "input-mouse" }), "󰍽");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "input-gaming" }), "󰊴");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "input-tablet" }), "󰏪");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "phone" }), "󰏲");
        compare(BluetoothDeviceModel.deviceIcon({ icon: "unknown" }), "󰂯");
        compare(BluetoothDeviceModel.deviceIcon(null), "󰂯");
    }

    function test_filter_unnamed_keep_known_and_blocked() {
        const raw = [
            // Unpaired noisy beacons (should be filtered when showUnnamed === false)
            { name: "4A-1F-9B-02-E4-7C", deviceName: "", address: "4A:1F:9B:02:E4:7C", connected: false, paired: false, trusted: false, icon: "" },
            { name: "AA:BB:CC:DD:EE:01", deviceName: "AA:BB:CC:DD:EE:01", address: "AA:BB:CC:DD:EE:01", connected: false, paired: false, trusted: false, icon: "" },
            { name: "", deviceName: "", address: "AA:BB:CC:DD:EE:02", connected: false, paired: false, trusted: false, icon: "" },
            // Blocked device (always excluded and not counted)
            { name: "Blocked Beacon", deviceName: "", address: "AA:BB:CC:DD:EE:03", blocked: true, connected: false, paired: false, trusted: false, icon: "" },
            { name: "BB:BB:BB:BB:BB:BB", deviceName: "", address: "BB:BB:BB:BB:BB:BB", blocked: true, connected: false, paired: false, trusted: false, icon: "" },
            // Connected / paired / trusted MAC-named devices (ALWAYS kept)
            { name: "CC:CC:CC:CC:CC:01", deviceName: "", address: "CC:CC:CC:CC:CC:01", connected: true, paired: false, trusted: false, icon: "" },
            { name: "CC:CC:CC:CC:CC:02", deviceName: "", address: "CC:CC:CC:CC:CC:02", connected: false, paired: true, trusted: false, icon: "" },
            { name: "CC:CC:CC:CC:CC:03", deviceName: "", address: "CC:CC:CC:CC:CC:03", connected: false, paired: false, trusted: true, icon: "" },
            // Named peripherals
            { name: "Generic Tag", deviceName: "Generic Tag", address: "DD:DD:DD:DD:DD:01", connected: false, paired: false, trusted: false, icon: "" },
            { name: "MX Master 3S", deviceName: "MX Master 3S", address: "DD:DD:DD:DD:DD:02", connected: false, paired: false, trusted: false, icon: "input-mouse" },
            { name: "Keychron K2", deviceName: "Keychron K2", address: "DD:DD:DD:DD:DD:03", connected: false, paired: false, trusted: false, icon: "input-keyboard" },
            { name: "Nothing Headphone (1)", deviceName: "Nothing Headphone (1)", address: "DD:DD:DD:DD:DD:04", connected: false, paired: false, trusted: false, icon: "audio-headphones" }
        ];

        compare(BluetoothDeviceModel.countHiddenUnnamed(raw), 3);

        const filtered = BluetoothDeviceModel.filterAndSortDevices(raw, false);
        const filteredAddrs = filtered.map(function(d) { return d.address; });
        compare(filteredAddrs, [
            "CC:CC:CC:CC:CC:01", // connected
            "CC:CC:CC:CC:CC:02", // paired
            "DD:DD:DD:DD:DD:04", // audio-headphones
            "DD:DD:DD:DD:DD:03", // input-keyboard (alpha before mouse)
            "DD:DD:DD:DD:DD:02", // input-mouse
            "DD:DD:DD:DD:DD:01", // generic named
            "CC:CC:CC:CC:CC:03"  // trusted MAC-named (always kept, after named generic)
        ]);

        const revealed = BluetoothDeviceModel.filterAndSortDevices(raw, true);
        compare(revealed.length, 10); // all except 2 blocked
        const revealedAddrs = revealed.map(function(d) { return d.address; });
        compare(revealedAddrs, [
            "CC:CC:CC:CC:CC:01",
            "CC:CC:CC:CC:CC:02",
            "DD:DD:DD:DD:DD:04",
            "DD:DD:DD:DD:DD:03",
            "DD:DD:DD:DD:DD:02",
            "DD:DD:DD:DD:DD:01",
            "4A:1F:9B:02:E4:7C",
            "AA:BB:CC:DD:EE:01",
            "AA:BB:CC:DD:EE:02",
            "CC:CC:CC:CC:CC:03"
        ]);
    }

    function test_qvariantlist_like_array_object() {
        const qListLike = {
            length: 3,
            0: { name: "11-22-33-44-55-66", deviceName: "", address: "11:22:33:44:55:66", connected: false, paired: false, trusted: false, icon: "" },
            1: { name: "Pixel Buds", deviceName: "Pixel Buds", address: "11:22:33:44:55:77", connected: false, paired: false, trusted: false, icon: "audio-headset" },
            2: null
        };
        compare(Array.isArray(qListLike), false);
        compare(BluetoothDeviceModel.toList(qListLike).length, 3);
        compare(BluetoothDeviceModel.toList("not-a-list").length, 0);
        compare(BluetoothDeviceModel.toList(null).length, 0);

        compare(BluetoothDeviceModel.countHiddenUnnamed(qListLike), 1);
        const filtered = BluetoothDeviceModel.filterAndSortDevices(qListLike, false);
        compare(filtered.length, 1);
        compare(filtered[0].name, "Pixel Buds");

        const revealed = BluetoothDeviceModel.filterAndSortDevices(qListLike, true);
        compare(revealed.length, 2);
        compare(revealed[0].name, "Pixel Buds");
        compare(revealed[1].address, "11:22:33:44:55:66");
    }
}
