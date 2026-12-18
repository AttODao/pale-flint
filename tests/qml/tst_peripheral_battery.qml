import QtQuick
import QtTest
import "../../shell/core/PeripheralBatteryModel.js" as PeripheralBatteryModel

TestCase {
    id: testCase
    name: "PeripheralBatteryTests"

    function test_filtersAcAndSystemBatteryAndKeepsPeripherals() {
        const devices = [
            // Excluded: AC line power
            { nativePath: "AC0", type: 1, powerSupply: true, isPresent: true, percentage: 1.0, model: "AC Adapter" },
            // Excluded: Laptop primary battery
            { nativePath: "BAT0", type: 2, isLaptopBattery: true, powerSupply: true, isPresent: true, percentage: 0.82, model: "Internal Battery" },
            // Excluded: Display device
            { nativePath: "DisplayDevice", type: 2, isDisplayDevice: true, isPresent: true, percentage: 0.82 },
            // Excluded: Absent peripheral
            { nativePath: "hid-absent", type: 5, powerSupply: false, isPresent: false, percentage: 0.50, model: "Ghost Mouse" },
            // Included: Bluetooth headset (normal)
            { nativePath: "bluez-headset", type: 17, powerSupply: false, isPresent: true, percentage: 0.744, state: 2, model: "WH-1000XM5" },
            // Included: Keyboard (low battery <= 20%)
            { nativePath: "hid-kbd", type: 6, powerSupply: false, isPresent: true, percentage: 0.15, state: 2, model: "HHKB Studio" },
            // Included: Mouse (charging)
            { nativePath: "hid-mouse", type: 5, powerSupply: false, isPresent: true, percentage: 0.60, state: 1, model: "MX Master 3S" },
            // Included: Stylus (low battery)
            { nativePath: "wacom-pen", type: 13, powerSupply: false, isPresent: true, percentage: 0.18, state: 2, model: "S Pen" }
        ];

        const res = PeripheralBatteryModel.extractPeripheralBatteries(devices);
        compare(res.length, 4);

        // Low-battery peripherals sorted first, alphabetically: HHKB Studio (15%), S Pen (18%)
        compare(res[0].name, "HHKB Studio");
        compare(res[0].kind, "keyboard");
        compare(res[0].percentage, 15);
        compare(res[0].low, true);
        compare(res[0].charging, false);
        compare(res[0].iconText, "󰌌");

        compare(res[1].name, "S Pen");
        compare(res[1].kind, "stylus");
        compare(res[1].percentage, 18);
        compare(res[1].low, true);
        compare(res[1].iconText, "󰏪");

        // Remaining peripherals sorted alphabetically: MX Master 3S (60%, charging), WH-1000XM5 (74%)
        compare(res[2].name, "MX Master 3S");
        compare(res[2].kind, "mouse");
        compare(res[2].percentage, 60);
        compare(res[2].low, false);
        compare(res[2].charging, true);
        compare(res[2].iconText, "󰍽");

        compare(res[3].name, "WH-1000XM5");
        compare(res[3].kind, "headset");
        compare(res[3].percentage, 74);
        compare(res[3].low, false);
        compare(res[3].charging, false);
        compare(res[3].iconText, "󰋎");
    }

    function test_handlesObjectModelShapeAndCompactSummary() {
        const model = {
            values: [
                { id: "p1", type: 19, powerSupply: false, isPresent: true, percentage: 0.90, model: "AirPods" },
                { id: "p2", type: 12, powerSupply: false, isPresent: true, percentage: 0.45, model: "DualSense" },
                { id: "p3", type: 14, powerSupply: false, isPresent: true, percentage: 0.80, model: "Magic Trackpad" }
            ]
        };

        const res = PeripheralBatteryModel.extractPeripheralBatteries(model);
        compare(res.length, 3);
        compare(res[0].iconText, "󰋋");
        compare(res[1].iconText, "󰊴");
        compare(res[2].iconText, "󰟸");

        const summary = PeripheralBatteryModel.formatCompactSummary(res);
        compare(summary, "󰋋 90%  󰊴 45% +1");
        compare(PeripheralBatteryModel.formatCompactSummary([]), "");
    }
}
