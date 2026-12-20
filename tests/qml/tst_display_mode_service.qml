import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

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
            displayModeService.available = false;
            displayModeService.monitorName = "";
            displayModeService.currentHz = 0;
            displayModeService.availableRates = [];
            displayModeService._monitorInfo = null;
            displayModeService._queryInFlight = false;
            displayModeService._applyInFlight = false;
            displayModeService._pendingTargetHz = 0;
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
    }
}
