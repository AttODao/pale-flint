import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/components"
import "../../shell/surfaces"

Item {
    id: root
    width: 400
    height: 400

    TailscaleService {
        id: tailscaleSvc
    }

    DroidloomService {
        id: droidloomSvc
    }

    ConvergenceService {
        id: convergenceSvc
    }

    ClockHero {
        id: clockHero
    }

    CalendarPopover {
        id: calendarPopover
        visible: false
    }

    TestCase {
        name: "DpmsGatingTests"

        property var adapter: null

        function _findTimer(obj, matchFn) {
            const kids = obj && obj.resources ? obj.resources : [];
            for (let i = 0; i < kids.length; i++) {
                if (kids[i] && matchFn(kids[i])) return kids[i];
            }
            const dataKids = obj && obj.data ? obj.data : [];
            for (let j = 0; j < dataKids.length; j++) {
                if (dataKids[j] && matchFn(dataKids[j])) return dataKids[j];
            }
            return null;
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                convergence: { autoSwitch: true },
                integrations: { tailscale: { enabled: true, pollIntervalSec: 10 } },
                tablet: { droidloom: { enabled: true } }
            });
            Profile.hardwareInputAttached = false;
            adapter = CompositorAdapter.selectBackend("mock");
            adapter.loadFixtureObject({
                monitors: [{ id: 0, name: "DSI-1", width: 2400, height: 1600, transform: 0, focused: true, activeWorkspaceId: 1, dpmsStatus: true }],
                workspaces: [{ id: 1, name: "1", monitorName: "DSI-1", active: true }],
                toplevels: []
            });
            tailscaleSvc.suspended = false;
            tailscaleSvc._binaryAbsent = false;
            droidloomSvc.suspended = false;
            droidloomSvc._unitConfirmedAbsent = false;
            convergenceSvc.suspended = false;
            convergenceSvc._queryInFlight = false;
            clockHero.dpmsOff = false;
            clockHero.liveClock = true;
            calendarPopover.visible = false;
            calendarPopover.dpmsOff = false;
        }

        function test_tailscale_suspended_and_exit_node_allow_lan_access() {
            compare(tailscaleSvc.shouldPoll, true);
            compare(tailscaleSvc._pollTimer.running, true);

            tailscaleSvc.suspended = true;
            compare(tailscaleSvc.shouldPoll, false);
            compare(tailscaleSvc._pollTimer.running, false);

            tailscaleSvc.suspended = false;
            compare(tailscaleSvc.shouldPoll, true);
            compare(tailscaleSvc._pollTimer.running, true);

            // Setting an exit node passes --exit-node-allow-lan-access=true.
            tailscaleSvc._actionRunner._proc.running = false;
            tailscaleSvc._actionRunner._queue = [];
            tailscaleSvc._actionRunner._activeJob = null;
            tailscaleSvc.setExitNode("100.64.0.1");
            compare(tailscaleSvc._actionRunner._activeJob.argv, [
                "tailscale", "set", "--exit-node=100.64.0.1", "--exit-node-allow-lan-access=true"
            ]);

            // Clearing exit node omits --exit-node-allow-lan-access.
            tailscaleSvc._actionRunner._proc.running = false;
            tailscaleSvc._actionRunner._queue = [];
            tailscaleSvc._actionRunner._activeJob = null;
            tailscaleSvc.clearExitNode();
            compare(tailscaleSvc._actionRunner._activeJob.argv, [
                "tailscale", "set", "--exit-node="
            ]);
        }

        function test_droidloom_and_convergence_pause_and_refresh_on_wake() {
            compare(droidloomSvc.shouldPoll, true);
            const dlTimer = _findTimer(droidloomSvc, function(o) { return o.interval === 15000; });
            verify(dlTimer !== null);
            compare(dlTimer.running, true);

            droidloomSvc.suspended = true;
            compare(droidloomSvc.shouldPoll, false);
            compare(dlTimer.running, false);

            droidloomSvc.suspended = false;
            compare(droidloomSvc.shouldPoll, true);
            compare(dlTimer.running, true);

            const convTimer = _findTimer(convergenceSvc, function(o) { return o.interval === 3000; });
            verify(convTimer !== null);
            compare(convTimer.running, true);

            convergenceSvc.suspended = true;
            compare(convTimer.running, false);

            adapter.commandLog = [];
            convergenceSvc.suspended = false;
            compare(convTimer.running, true);
            verify(adapter.commandLog.some(function(c) { return c.command === "queryDevicesJson"; }));
        }

        function test_clock_hero_and_calendar_popover_gate_timers() {
            const heroTimer = _findTimer(clockHero, function(o) { return o.interval === 5000; });
            verify(heroTimer !== null);
            compare(heroTimer.running, true);
            clockHero.dpmsOff = true;
            compare(heroTimer.running, false);
            clockHero.dpmsOff = false;
            compare(heroTimer.running, true);

            const calTimer = _findTimer(calendarPopover, function(o) { return o.interval === 60000; });
            verify(calTimer !== null);
            compare(calTimer.running, false);
            calendarPopover.visible = true;
            compare(calTimer.running, true);
            calendarPopover.dpmsOff = true;
            compare(calTimer.running, false);
            calendarPopover.dpmsOff = false;
            compare(calTimer.running, true);
        }
    }
}
