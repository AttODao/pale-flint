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
        property var lockDpmsMonitor: null
        property var lockMonitor: null
        property var suspendMonitor: null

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
            idleService.locked = false;
            idleService.inhibited = false;
            lockMonitor = _findChild(idleService, "lockMonitor");
            dpmsMonitor = _findChild(idleService, "dpmsMonitor");
            lockDpmsMonitor = _findChild(idleService, "lockDpmsMonitor");
            suspendMonitor = _findChild(idleService, "suspendMonitor");
            verify(lockMonitor !== null);
            verify(dpmsMonitor !== null);
            verify(lockDpmsMonitor !== null);
            verify(suspendMonitor !== null);
            lockMonitor.isIdle = false;
            dpmsMonitor.isIdle = false;
            lockDpmsMonitor.isIdle = false;
            suspendMonitor.isIdle = false;
            wait(20);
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

        function test_lock_dpms_monitor_defaults_and_inhibitor_bypass() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(20);
            compare(idleService.lockScreenOffAfterSec, 30);
            compare(lockDpmsMonitor.timeout, 30);
            compare(lockDpmsMonitor.respectInhibitors, false);
            compare(lockDpmsMonitor.enabled, false);

            idleService.locked = true;
            compare(lockDpmsMonitor.enabled, true);

            // Background fullscreen / manual inhibitor must not disable lockDpmsMonitor
            idleService.inhibited = true;
            compare(lockDpmsMonitor.enabled, true);
            compare(dpmsMonitor.enabled, false);

            // Tablet turns DPMS off while locked and never wakes on idle exit
            lockDpmsMonitor.isIdle = true;
            compare(adapter.commandLog.length, 1);
            compare(adapter.commandLog[0].command, "setMonitorPower");
            compare(adapter.commandLog[0].args.on, false);
            compare(dpmsSpy.count, 1);
            compare(dpmsSpy.signalArguments[0][0], false);

            adapter.commandLog = [];
            dpmsSpy.clear();
            lockDpmsMonitor.isIdle = false;
            compare(adapter.commandLog.length, 0);
            compare(dpmsSpy.count, 0);

            // Desktop/laptop default disables lockDpmsMonitor unless explicitly configured
            _resetState();
            Config.loadConfigObject({ profile: "desktop" });
            wait(20);
            compare(idleService.lockScreenOffAfterSec, 0);
            idleService.locked = true;
            compare(lockDpmsMonitor.enabled, false);
        }

        function test_lock_dpms_monitor_override_and_desktop_wake() {
            Config.loadConfigObject({
                profile: "desktop",
                idle: { lockScreenOffAfterSec: 45 }
            });
            wait(20);
            idleService.locked = true;
            compare(idleService.lockScreenOffAfterSec, 45);
            compare(lockDpmsMonitor.timeout, 45);
            compare(lockDpmsMonitor.enabled, true);

            lockDpmsMonitor.isIdle = true;
            compare(adapter.commandLog.length, 1);
            compare(adapter.commandLog[0].args.on, false);

            lockDpmsMonitor.isIdle = false;
            compare(adapter.commandLog.length, 2);
            compare(adapter.commandLog[1].args.on, true);

            // Explicit 0 disables even on tablet
            Config.loadConfigObject({
                profile: "tablet",
                idle: { lockScreenOffAfterSec: 0 }
            });
            wait(20);
            compare(idleService.lockScreenOffAfterSec, 0);
            compare(lockDpmsMonitor.enabled, false);
        }

        function test_config_reload_rearms_idle_monitors() {
            Config.loadConfigObject({
                profile: "tablet",
                idle: {
                    lockAfterSec: 120,
                    screenOffAfterSec: 45,
                    lockScreenOffAfterSec: 20,
                    suspendAfterSec: 300
                }
            });
            wait(20);
            idleService.locked = true;
            compare(lockMonitor.timeout, 120);
            compare(dpmsMonitor.timeout, 45);
            compare(lockDpmsMonitor.timeout, 20);
            compare(suspendMonitor.timeout, 300);
            compare(lockMonitor.enabled, true);
            compare(dpmsMonitor.enabled, true);
            compare(lockDpmsMonitor.enabled, true);
            compare(suspendMonitor.enabled, true);
        }
    }
}
