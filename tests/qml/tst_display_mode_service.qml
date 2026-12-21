import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/DisplayModeModel.js" as Model

Item {
    id: root
    width: 200
    height: 200

    QtObject {
        id: mockPower
        property bool hasBattery: false
        property bool isCharging: false
        property bool isFullyCharged: false
    }

    DisplayModeService {
        id: displayModeService
    }

    SignalSpy {
        id: hzSpy
        target: displayModeService
        signalName: "refreshRateChanged"
    }

    TestCase {
        name: "DisplayModeServiceTests"

        property var adapter: null

        function _resetState() {
            Config.resetToDefaults();
            adapter = CompositorAdapter.selectBackend("mock");
            verify(adapter !== null);
            adapter.loadFixtureObject({
                monitors: [],
                workspaces: [],
                toplevels: []
            });
            adapter.mockMonitorsQueryOk = true;
            adapter.mockMonitorsJson = "";
            displayModeService.powerService = null;
            mockPower.hasBattery = false;
            mockPower.isCharging = false;
            mockPower.isFullyCharged = false;
            displayModeService.available = false;
            displayModeService.monitorName = "";
            displayModeService.currentHz = 0;
            displayModeService.availableRates = [];
            displayModeService._monitorInfo = null;
            displayModeService._queryInFlight = false;
            displayModeService._applyInFlight = false;
            displayModeService._pendingTargetHz = 0;
            displayModeService._preferredAcHz = 0;
            displayModeService._autoAppliedBatteryHz = 0;
            displayModeService._userOverrodeOnBattery = false;
            displayModeService._wasOnBattery = false;
            displayModeService._wasBattery60HzEnabled = false;
            hzSpy.clear();
        }

        function init() {
            _resetState();
        }

        function cleanup() {
            _resetState();
        }

        function test_apply_monitor_spec_uses_compositor_adapter_hl_monitor() {
            const mon = {
                name: "DSI-1",
                width: 3200,
                height: 2136,
                refreshRate: 60,
                x: 0,
                y: 0,
                scale: 2,
                transform: 1
            };

            const ok = displayModeService._applyMonitorSpec(mon, 120);
            compare(ok, true);
            compare(adapter.commandLog.length, 1);
            compare(adapter.commandLog[0].command, "applyMonitorConfig");
            compare(
                adapter.commandLog[0].args.luaExpr,
                "hl.monitor({ output = \"DSI-1\", mode = \"3200x2136@120\", position = \"0x0\", scale = 2, transform = 1 })"
            );
            compare(displayModeService.currentHz, 120);
            compare(hzSpy.count, 1);
            compare(hzSpy.signalArguments[0][0], 120);
        }

        function test_apply_monitor_spec_rejects_invalid_monitor() {
            compare(displayModeService._applyMonitorSpec(null, 120), false);
            compare(displayModeService._applyMonitorSpec({ name: "DSI-1", width: 0, height: 2136 }, 120), false);
            compare(displayModeService._applyMonitorSpec({ name: "DSI-1", width: 3200, height: 2136 }, 0), false);
            compare(adapter.commandLog.length, 0);
        }

        function test_configured_presets_from_config() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: {
                    display: {
                        refreshControl: true,
                        refreshPresets: [60, 120]
                    }
                }
            });

            compare(displayModeService.configuredPresets.length, 2);
            compare(displayModeService.configuredPresets[0], 60);
            compare(displayModeService.configuredPresets[1], 120);

            adapter.mockMonitorsJson = JSON.stringify([
                {
                    name: "DSI-1",
                    width: 3200,
                    height: 2136,
                    refreshRate: 60,
                    x: 0,
                    y: 0,
                    scale: 2,
                    transform: 0,
                    focused: true,
                    availableModes: [
                        "3200x2136@60.00Hz",
                        "3200x2136@90.00Hz",
                        "3200x2136@120.00Hz",
                        "3200x2136@144.00Hz"
                    ]
                }
            ]);

            displayModeService.refresh();
            compare(displayModeService.available, true);
            compare(displayModeService.monitorName, "DSI-1");
            compare(displayModeService.availableRates.length, 2);
            compare(displayModeService.availableRates[0], 60);
            compare(displayModeService.availableRates[1], 120);
        }

        function test_battery60Hz_model_helpers() {
            compare(Model.pickBatteryRefreshRate([60, 90, 120, 144]), 60);
            compare(Model.pickBatteryRefreshRate([48, 90, 120]), 48);
            compare(Model.pickBatteryRefreshRate([90, 120, 144]), 0);
            compare(Model.pickBatteryRefreshRate([]), 0);

            compare(Model.pickPreferredAcRefreshRate([60, 90, 120, 144], 60, 0), 144);
            compare(Model.pickPreferredAcRefreshRate([60, 90, 120, 144], 120, 0), 120);
            compare(Model.pickPreferredAcRefreshRate([60, 90, 120, 144], 60, 120), 120);

            compare(Model.resolveAutoRefreshTarget({
                enabled: true, available: true, hasBattery: true, onBattery: true,
                currentHz: 144, availableRates: [60, 120, 144], preferredAcHz: 144,
                userOverrodeOnBattery: false, shouldRestore: false
            }).targetHz, 60);

            compare(Model.resolveAutoRefreshTarget({
                enabled: true, available: true, hasBattery: true, onBattery: true,
                currentHz: 120, availableRates: [60, 120, 144], preferredAcHz: 144,
                userOverrodeOnBattery: true, shouldRestore: false
            }).targetHz, 0);

            compare(Model.resolveAutoRefreshTarget({
                enabled: false, available: true, hasBattery: true, onBattery: true,
                currentHz: 60, availableRates: [60, 120, 144], preferredAcHz: 144,
                userOverrodeOnBattery: false, shouldRestore: true
            }).targetHz, 144);

            compare(Model.resolveAutoRefreshTarget({
                enabled: false, available: true, hasBattery: true, onBattery: true,
                currentHz: 60, availableRates: [60, 120, 144], preferredAcHz: 144,
                userOverrodeOnBattery: false, shouldRestore: false
            }).targetHz, 0);
        }

        function test_battery60Hz_service_switches_restores_and_respects_override() {
            const makeMonitorsJson = function(hz) {
                return JSON.stringify([
                    {
                        name: "DSI-1",
                        width: 3200,
                        height: 2136,
                        refreshRate: hz,
                        x: 0,
                        y: 0,
                        scale: 2,
                        transform: 0,
                        focused: true,
                        availableModes: [
                            "3200x2136@60.00Hz",
                            "3200x2136@90.00Hz",
                            "3200x2136@120.00Hz",
                            "3200x2136@144.00Hz"
                        ]
                    }
                ]);
            };

            const applyCmds = function() {
                return adapter.commandLog.filter(function(c) { return c.command === "applyMonitorConfig"; });
            };
            Config.loadConfigObject({
                profile: "tablet",
                tablet: {
                    display: {
                        refreshControl: true,
                        refreshPresets: [60, 90, 120, 144],
                        battery60Hz: false
                    }
                }
            });
            mockPower.hasBattery = true;
            mockPower.isCharging = true;
            mockPower.isFullyCharged = false;
            displayModeService.powerService = mockPower;
            adapter.mockMonitorsJson = makeMonitorsJson(144);
            displayModeService.refresh();
            compare(displayModeService.currentHz, 144);
            compare(applyCmds().length, 0);

            // Manual AC preference updates _preferredAcHz.
            displayModeService.setRefreshRate(120);
            compare(displayModeService._preferredAcHz, 120);
            adapter.mockMonitorsJson = makeMonitorsJson(120);
            adapter.commandLog = [];

            // Enable battery60Hz on AC -> stays at 120 Hz.
            Config.loadConfigObject({
                profile: "tablet",
                tablet: {
                    display: {
                        refreshControl: true,
                        refreshPresets: [60, 90, 120, 144],
                        battery60Hz: true
                    }
                }
            });
            compare(applyCmds().length, 0);
            compare(displayModeService.currentHz, 120);

            // Unplug AC -> auto-switches to 60 Hz.
            mockPower.isCharging = false;
            compare(displayModeService.currentHz, 60);
            compare(applyCmds().length, 1);
            adapter.mockMonitorsJson = makeMonitorsJson(60);
            adapter.commandLog = [];

            // Manual override on battery (90 Hz) is preserved for this battery session.
            displayModeService.setRefreshRate(90);
            compare(displayModeService._userOverrodeOnBattery, true);
            compare(displayModeService.currentHz, 90);
            adapter.mockMonitorsJson = makeMonitorsJson(90);
            adapter.commandLog = [];
            displayModeService.refresh();
            compare(displayModeService.currentHz, 90);
            compare(applyCmds().length, 0);

            // Reconnect AC -> clears override and restores preferred AC rate (120 Hz).
            mockPower.isCharging = true;
            compare(displayModeService._userOverrodeOnBattery, false);
            compare(displayModeService.currentHz, 120);
            adapter.mockMonitorsJson = makeMonitorsJson(120);
            adapter.commandLog = [];

            // Unplug AC again -> switches back to 60 Hz; toggling feature off restores 120 Hz.
            mockPower.isCharging = false;
            compare(displayModeService.currentHz, 60);
            adapter.mockMonitorsJson = makeMonitorsJson(60);
            adapter.commandLog = [];
            Config.loadConfigObject({
                profile: "tablet",
                tablet: {
                    display: {
                        refreshControl: true,
                        refreshPresets: [60, 90, 120, 144],
                        battery60Hz: false
                    }
                }
            });
            compare(displayModeService.currentHz, 120);
        }
    }
}
