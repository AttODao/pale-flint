import QtQuick
import QtTest
import "../../shell/core/DisplayModeModel.js" as DisplayMode
import "../../shell/core/ChargeLimitModel.js" as ChargeLimit

TestCase {
    id: tc
    name: "DisplayPowerControls"

    function test_parse_monitor_modes_and_cycle_refresh_rate() {
        const sample = JSON.stringify([
            {
                name: "DSI-1",
                width: 2400,
                height: 1600,
                refreshRate: 60.02,
                x: 0,
                y: 0,
                scale: 1.5,
                transform: 1,
                focused: true,
                availableModes: [
                    "2400x1600@60.00Hz",
                    "2400x1600@90.00Hz",
                    "2400x1600@120.00Hz",
                    "2400x1600@144.00Hz",
                    "1920x1200@60.00Hz"
                ]
            }
        ]);

        const res = DisplayMode.parseMonitorModes(sample, "", [60, 90, 120, 144]);
        compare(res.available, true);
        compare(res.monitor.name, "DSI-1");
        compare(res.currentHz, 60);
        compare(res.availableRates.length, 4);
        compare(res.availableRates[0], 60);
        compare(res.availableRates[1], 90);
        compare(res.availableRates[2], 120);
        compare(res.availableRates[3], 144);

        compare(DisplayMode.nextRefreshRate(60, res.availableRates), 90);
        compare(DisplayMode.nextRefreshRate(144, res.availableRates), 60);

        const spec = DisplayMode.buildHyprlandMonitorSpec(res.monitor, 120);
        compare(spec, "DSI-1,2400x1600@120,0x0,1.5,transform,1");
    }

    function test_parse_monitor_modes_invalid_input() {
        const empty = DisplayMode.parseMonitorModes("not-json", "", [60, 120]);
        compare(empty.available, false);
        compare(empty.availableRates.length, 0);
        compare(DisplayMode.buildHyprlandMonitorSpec(null, 120), "");
    }

    function test_qvariantlist_like_inputs() {
        const monList = {
            0: {
                name: "DSI-1",
                width: 3200,
                height: 2136,
                refreshRate: 60,
                x: 0,
                y: 0,
                scale: 2,
                transform: 0,
                focused: true,
                availableModes: {
                    0: "3200x2136@60.00Hz",
                    1: "3200x2136@120.00Hz",
                    2: "3200x2136@144.00Hz",
                    length: 3
                }
            },
            length: 1
        };
        const presetList = { 0: 60, 1: 120, length: 2 };

        const res = DisplayMode.parseMonitorModes(monList, "", presetList);
        compare(res.available, true);
        compare(res.availableRates.length, 2);
        compare(res.availableRates[0], 60);
        compare(res.availableRates[1], 120);

        const rateList = { 0: 60, 1: 120, length: 2 };
        compare(DisplayMode.nextRefreshRate(60, rateList), 120);
        compare(DisplayMode.nextRefreshRate(120, rateList), 60);
    }

    function test_parse_monitor_modes_preserves_dpms_status() {
        const off = DisplayMode.parseMonitorModes(JSON.stringify([
            { name: "DSI-1", width: 2400, height: 1600, refreshRate: 60, focused: true, dpmsStatus: false }
        ]), "DSI-1", []);
        compare(off.available, true);
        compare(off.monitor.dpmsStatus, false);

        const on = DisplayMode.parseMonitorModes(JSON.stringify([
            { name: "DSI-1", width: 2400, height: 1600, refreshRate: 60, focused: true, dpmsStatus: true }
        ]), "DSI-1", []);
        compare(on.available, true);
        compare(on.monitor.dpmsStatus, true);

        const omitted = DisplayMode.parseMonitorModes(JSON.stringify([
            { name: "DSI-1", width: 2400, height: 1600, refreshRate: 60, focused: true }
        ]), "DSI-1", []);
        compare(omitted.available, true);
        compare(omitted.monitor.dpmsStatus, true);
    }

    function test_charge_limit_parsing_clamping_and_subtitle() {
        compare(ChargeLimit.clampLimit(30), 50);
        compare(ChargeLimit.clampLimit(80), 80);
        compare(ChargeLimit.clampLimit(120), 100);
        compare(ChargeLimit.clampLimit("bad"), 80);

        const th = ChargeLimit.parseStatusJson(JSON.stringify({
            supported: true,
            backend: "threshold",
            limit: 80,
            enabled: true,
            path: "/sys/class/power_supply/BAT0/charge_control_end_threshold",
            writable: true
        }));
        compare(th.supported, true);
        compare(th.backend, "threshold");
        compare(th.limit, 80);
        compare(th.enabled, true);
        compare(th.writable, true);
        compare(ChargeLimit.formatTileSubtitle(th, 80), "80% 上限");

        const cons = ChargeLimit.parseStatusJson({
            supported: true,
            backend: "conservation",
            limit: 80,
            enabled: true,
            path: "/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode",
            writable: true
        });
        compare(ChargeLimit.formatTileSubtitle(cons, 80), "保全モード");

        const off = ChargeLimit.parseStatusJson({
            supported: true,
            backend: "threshold",
            limit: 100,
            enabled: false,
            writable: true
        });
        compare(ChargeLimit.formatTileSubtitle(off, 80), "100%");

        const unsup = ChargeLimit.parseStatusJson("{bad json");
        compare(unsup.supported, false);
        compare(unsup.error, "invalid_json");
        compare(ChargeLimit.formatTileSubtitle(unsup, 80), "未対応");
    }

    function test_is_hyprland_session_locked() {
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: ["LOCK", "WINDOWED"] }
        ])), true);
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: ["WINDOWED"] },
            { name: "HDMI-A-1", solitaryBlockedBy: ["LOCK"] }
        ])), true);
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: ["not opaque", "other overlays"] }
        ])), false);
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: null }
        ])), false);
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1" }
        ])), false);

        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: "LOCK,WINDOWED" }
        ])), true);
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: "WINDOWED, LOCK" }
        ])), true);
        compare(DisplayMode.isHyprlandSessionLocked(JSON.stringify([
            { name: "DSI-1", solitaryBlockedBy: "UNLOCKED" }
        ])), false);

        compare(DisplayMode.isHyprlandSessionLocked(""), false);
        compare(DisplayMode.isHyprlandSessionLocked(null), false);
        compare(DisplayMode.isHyprlandSessionLocked(undefined), false);
        compare(DisplayMode.isHyprlandSessionLocked("{bad json"), false);
        compare(DisplayMode.isHyprlandSessionLocked("{}"), false);
        compare(DisplayMode.isHyprlandSessionLocked("[]"), false);

        const qvList = {
            0: {
                name: "DSI-1",
                solitaryBlockedBy: { 0: "WINDOWED", 1: "LOCK", length: 2 }
            },
            length: 1
        };
        compare(DisplayMode.isHyprlandSessionLocked(qvList), true);
    }
}
