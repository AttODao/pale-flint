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

        property var queryProc: null
        property var applyProc: null

        function _findChild(obj, name) {
            if (!obj) return null;
            if (obj._queryProc && obj._queryProc.objectName === name) return obj._queryProc;
            if (obj._applyProc && obj._applyProc.objectName === name) return obj._applyProc;
            const list = obj.data ? obj.data : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === name) {
                    return list[i];
                }
            }
            return null;
        }

        function _resetState() {
            Config.resetToDefaults();
            queryProc = _findChild(displayModeService, "queryProc");
            applyProc = _findChild(displayModeService, "applyProc");
            verify(queryProc !== null);
            verify(applyProc !== null);
            applyProc.running = false;
            applyProc.command = [];
            displayModeService.available = false;
            displayModeService.monitorName = "";
            displayModeService.currentHz = 0;
            displayModeService.availableRates = [];
            displayModeService._monitorInfo = null;
            displayModeService._queryBuf = "";
            displayModeService._pendingTargetHz = 0;
            hzSpy.clear();
        }

        function init() {
            _resetState();
        }

        function cleanup() {
            _resetState();
        }

        function test_apply_monitor_spec_uses_hl_monitor_eval() {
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
            compare(applyProc.running, true);
            compare(applyProc.command, [
                "hyprctl",
                "eval",
                "hl.monitor({ output = \"DSI-1\", mode = \"3200x2136@120\", position = \"0x0\", scale = 2, transform = 1 })"
            ]);
            compare(displayModeService.currentHz, 120);
            compare(hzSpy.count, 1);
            compare(hzSpy.signalArguments[0][0], 120);
        }

        function test_apply_monitor_spec_rejects_invalid_monitor() {
            compare(displayModeService._applyMonitorSpec(null, 120), false);
            compare(displayModeService._applyMonitorSpec({ name: "DSI-1", width: 0, height: 2136 }, 120), false);
            compare(displayModeService._applyMonitorSpec({ name: "DSI-1", width: 3200, height: 2136 }, 0), false);
            compare(applyProc.running, false);
            compare(applyProc.command.length, 0);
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

            displayModeService._queryBuf = JSON.stringify([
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

            queryProc.exited(0, 0);
            compare(displayModeService.available, true);
            compare(displayModeService.monitorName, "DSI-1");
            compare(displayModeService.availableRates.length, 2);
            compare(displayModeService.availableRates[0], 60);
            compare(displayModeService.availableRates[1], 120);
        }
    }
}
