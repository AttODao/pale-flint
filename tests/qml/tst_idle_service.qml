import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

    IdleService {
        id: idleService
    }

    SignalSpy {
        id: dpmsSpy
        target: idleService
        signalName: "dpmsChanged"
    }

    TestCase {
        name: "IdleServiceTests"

        property var adapter: null
        property var dpmsMonitor: null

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
            dpmsMonitor = _findChild(idleService, "dpmsMonitor");
            verify(dpmsMonitor !== null);
            dpmsMonitor.isIdle = false;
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
            dpmsSpy.clear();
        }

        function init() {
            _resetState();
        }

        function cleanup() {
            _resetState();
        }

        function test_tablet_does_not_wake_dpms_on_idle_exit() {
            Config.loadConfigObject({ profile: "tablet" });
            verify(Profile.isTablet);

            dpmsMonitor.isIdle = true;
            compare(adapter.commandLog.length, 1);
            compare(adapter.commandLog[0].command, "setMonitorPower");
            compare(adapter.commandLog[0].args.monitorName, "");
            compare(adapter.commandLog[0].args.on, false);
            compare(dpmsSpy.count, 1);
            compare(dpmsSpy.signalArguments[0][0], false);

            adapter.commandLog = [];
            dpmsSpy.clear();

            dpmsMonitor.isIdle = false;
            compare(adapter.commandLog.length, 0);
            compare(dpmsSpy.count, 0);
        }

        function test_desktop_and_laptop_wake_dpms_on_idle_exit() {
            const profiles = ["desktop", "laptop"];
            for (let i = 0; i < profiles.length; i++) {
                _resetState();
                Config.loadConfigObject({ profile: profiles[i] });
                verify(!Profile.isTablet);

                dpmsMonitor.isIdle = true;
                compare(adapter.commandLog.length, 1);
                compare(adapter.commandLog[0].command, "setMonitorPower");
                compare(adapter.commandLog[0].args.on, false);
                compare(dpmsSpy.count, 1);
                compare(dpmsSpy.signalArguments[0][0], false);

                dpmsMonitor.isIdle = false;
                compare(adapter.commandLog.length, 2);
                compare(adapter.commandLog[1].command, "setMonitorPower");
                compare(adapter.commandLog[1].args.monitorName, "");
                compare(adapter.commandLog[1].args.on, true);
                compare(dpmsSpy.count, 2);
                compare(dpmsSpy.signalArguments[1][0], true);
            }
        }
    }
}
