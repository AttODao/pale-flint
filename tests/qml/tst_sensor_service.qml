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
        property var monQueryProc: null
        property var monApplyProc: null

        function _findChild(obj, name) {
            const list = obj && obj.data ? obj.data : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === name) {
                    return list[i];
                }
            }
            return null;
        }

        function _resetState() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            Profile.isPortrait = false;
            sensorService.suspended = false;
            sensorService._deferredOrientation = "";
            sensorService.orientation = "normal";
            sensorService._pendingMonName = "";
            sensorService._pendingTransform = 0;
            sensorService._monQueryBuf = "";

            monQueryProc = _findChild(sensorService, "monQueryProc");
            monApplyProc = _findChild(sensorService, "monApplyProc");
            verify(monQueryProc !== null);
            verify(monApplyProc !== null);
            monApplyProc.running = false;
            monApplyProc.command = [];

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
            sensorService._pendingMonName = "DSI-1";
            sensorService._pendingTransform = 3;
            sensorService._monQueryBuf = JSON.stringify([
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

            monQueryProc.exited(0, 0);
            compare(monApplyProc.running, false);
            compare(monApplyProc.command.length, 0);
            compare(adapter.commandLog.length, 0);
            compare(sensorService._deferredOrientation, "right-up");
        }

        function test_mon_query_skips_transform_when_suspended() {
            sensorService.suspended = true;
            sensorService.orientation = "left-up";
            sensorService._pendingMonName = "DSI-1";
            sensorService._pendingTransform = 1;
            sensorService._monQueryBuf = JSON.stringify([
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

            monQueryProc.exited(0, 0);
            compare(monApplyProc.running, false);
            compare(monApplyProc.command.length, 0);
            compare(adapter.commandLog.length, 0);
            compare(sensorService._deferredOrientation, "left-up");
        }

        function test_mon_query_applies_hyprctl_when_active_and_dpms_on() {
            sensorService.suspended = false;
            sensorService.orientation = "right-up";
            sensorService._pendingMonName = "DSI-1";
            sensorService._pendingTransform = 3;
            sensorService._monQueryBuf = JSON.stringify([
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

            monQueryProc.exited(0, 0);
            compare(monApplyProc.running, true);
            compare(monApplyProc.command, [
                "hyprctl",
                "eval",
                "hl.monitor({ output = \"DSI-1\", mode = \"2400x1600@60\", position = \"0x0\", scale = 1.5, transform = 3 })"
            ]);
            compare(adapter.commandLog.length, 0);
        }
    }
}
