import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

    SensorService {
        id: sensorService
    }

    SignalSpy {
        id: orientSpy
        target: sensorService
        signalName: "orientationChangedTo"
    }

    TestCase {
        name: "SensorServiceTests"

        property var adapter: null

        function _resetState() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            Profile.isPortrait = false;
            sensorService.suspended = false;
            sensorService._deferredOrientation = "";
            sensorService.orientation = "normal";
            sensorService._monQueryInFlight = false;

            adapter = CompositorAdapter.selectBackend("mock");
            verify(adapter !== null);
            adapter.loadFixtureObject({
                monitors: [
                    { id: 0, name: "DSI-1", width: 2400, height: 1600, transform: 0, focused: true, activeWorkspaceId: 1, dpmsStatus: true }
                ],
                workspaces: [
                    { id: 1, name: "1", monitorName: "DSI-1", active: true }
                ],
                toplevels: []
            });
            orientSpy.clear();
        }

        function init() {
            _resetState();
        }

        function cleanup() {
            _resetState();
        }

        function test_transform_for_orientation() {
            compare(sensorService.transformForOrientation("normal"), 0);
            compare(sensorService.transformForOrientation("right-up"), 3);
            compare(sensorService.transformForOrientation("bottom-up"), 2);
            compare(sensorService.transformForOrientation("left-up"), 1);
            compare(sensorService.transformForOrientation(""), 0);
            compare(sensorService.transformForOrientation("unknown"), 0);
        }

        function test_suspended_defers_orientation_and_applies_on_resume() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { rotationLocked: false, autoRotate: true }
            });
            sensorService.suspended = true;

            sensorService.applyOrientation("right-up");
            compare(sensorService.orientation, "right-up");
            compare(sensorService._deferredOrientation, "right-up");
            compare(adapter.commandLog.length, 0);
            compare(Profile.isPortrait, false);
            compare(orientSpy.count, 0);

            sensorService.suspended = false;
            compare(sensorService._deferredOrientation, "");
            compare(adapter.commandLog.length, 1);
            compare(adapter.commandLog[0].command, "setMonitorTransform");
            compare(adapter.commandLog[0].args.monitorName, "DSI-1");
            compare(adapter.commandLog[0].args.transform, 3);
            compare(Profile.isPortrait, true);
            compare(orientSpy.count, 1);
        }

        function test_suspended_resume_respects_rotation_locked() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { rotationLocked: false, autoRotate: true }
            });
            sensorService.suspended = true;

            sensorService.applyOrientation("left-up");
            compare(sensorService._deferredOrientation, "left-up");

            Config.setStateValue("tablet.rotationLocked", true);
            sensorService.suspended = false;
            compare(sensorService._deferredOrientation, "");
            compare(adapter.commandLog.length, 0);
        }

        function test_mon_query_skips_transform_when_dpms_off() {
            sensorService.suspended = false;
            sensorService.orientation = "right-up";
            const rawJson = JSON.stringify([
                {
                    name: "DSI-1",
                    width: 2400,
                    height: 1600,
                    refreshRate: 60,
                    x: 0,
                    y: 0,
                    scale: 1.5,
                    transform: 0,
                    dpmsStatus: false
                }
            ]);

            sensorService._handleMonitorsQueryResult("DSI-1", 3, true, rawJson);
            compare(adapter.commandLog.length, 0);
            compare(sensorService._deferredOrientation, "right-up");
        }

        function test_mon_query_skips_transform_when_suspended() {
            sensorService.suspended = true;
            sensorService.orientation = "left-up";
            const rawJson = JSON.stringify([
                {
                    name: "DSI-1",
                    width: 2400,
                    height: 1600,
                    refreshRate: 60,
                    x: 0,
                    y: 0,
                    scale: 1.5,
                    transform: 0,
                    dpmsStatus: true
                }
            ]);

            sensorService._handleMonitorsQueryResult("DSI-1", 1, true, rawJson);
            compare(adapter.commandLog.length, 0);
            compare(sensorService._deferredOrientation, "left-up");
        }

        function test_mon_query_applies_monitor_config_when_active_and_dpms_on() {
            sensorService.suspended = false;
            sensorService.orientation = "right-up";
            const rawJson = JSON.stringify([
                {
                    name: "DSI-1",
                    width: 2400,
                    height: 1600,
                    refreshRate: 60,
                    x: 0,
                    y: 0,
                    scale: 1.5,
                    transform: 0,
                    dpmsStatus: true
                }
            ]);

            sensorService._handleMonitorsQueryResult("DSI-1", 3, true, rawJson);
            compare(adapter.commandLog.length, 1);
            compare(adapter.commandLog[0].command, "applyMonitorConfig");
            compare(
                adapter.commandLog[0].args.luaExpr,
                "hl.monitor({ output = \"DSI-1\", mode = \"2400x1600@60\", position = \"0x0\", scale = 1.5, transform = 3 })"
            );
        }

        function test_set_rotation_locked_writes_only_auto_rotate() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { autoRotate: true }
            });
            sensorService.setRotationLocked(true);
            compare(Config.stateData.tablet.autoRotate, false);
            compare(Config.stateData.tablet.rotationLocked, undefined);
            compare(Profile.rotationLocked, true);

            sensorService.setRotationLocked(false);
            compare(Config.stateData.tablet.autoRotate, true);
            compare(Config.stateData.tablet.rotationLocked, undefined);
            compare(Profile.rotationLocked, false);
        }

        function test_daemon_stops_when_suspended() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { autoRotate: true }
            });
            let daemon = null;
            const list = sensorService.data || [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].binName === "pale-flint-sensor-watch") {
                    daemon = list[i];
                    break;
                }
            }
            verify(daemon !== null);
            compare(daemon.active, true);
            sensorService.suspended = true;
            compare(daemon.active, false);
            sensorService.suspended = false;
            compare(daemon.active, true);
        }
    }
}
