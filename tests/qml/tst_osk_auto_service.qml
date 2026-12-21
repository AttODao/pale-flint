import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

    OskAutoService {
        id: oskAutoService
    }

    SignalSpy {
        id: focusSpy
        target: oskAutoService
        signalName: "oskFocusChanged"
    }

    TestCase {
        name: "OskAutoServiceTests"

        property var adapter: null

        function _oskCommands() {
            const out = [];
            for (let i = 0; i < adapter.commandLog.length; i++) {
                if (adapter.commandLog[i].command === "oskCommand") {
                    out.push(adapter.commandLog[i].args.action);
                }
            }
            return out;
        }

        function _resetState() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                tablet: {
                    osk: {
                        autoShow: true,
                        hideOnPhysicalKeyboard: true,
                        hideDelayMs: 40
                    }
                }
            });
            Profile.hardwareInputAttached = false;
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
            oskAutoService.suppressed = false;
            oskAutoService.dpmsOff = false;
            oskAutoService.lockActive = false;
            oskAutoService._externalFocused = false;
            oskAutoService._shellInputSources = ({});
            oskAutoService._shellInputFocused = false;
            oskAutoService._lastEffectiveFocused = false;
            oskAutoService.policyState = ({
                focused: false,
                visible: false,
                manualOverride: "",
                pendingHide: false,
                lastEventMs: 0
            });
            adapter.commandLog = [];
            focusSpy.clear();
        }

        function init() {
            _resetState();
        }

        function cleanup() {
            _resetState();
        }

        function test_external_focus_shows_and_debounced_hides() {
            oskAutoService._handleLine('{"focused":true}');
            compare(_oskCommands(), ["show"]);
            compare(focusSpy.count, 1);
            compare(focusSpy.signalArguments[0][0], true);

            oskAutoService._handleLine('{"focused":false}');
            // Still waiting on hide debounce timer
            compare(_oskCommands(), ["show"]);
            tryCompare(oskAutoService.policyState, "visible", true);
            wait(80);
            compare(_oskCommands(), ["show", "hide"]);
            compare(focusSpy.count, 2);
            compare(focusSpy.signalArguments[1][0], false);
        }

        function test_shell_input_and_external_focus_are_combined() {
            oskAutoService.setShellInputFocused(true, "wifi-drawer");
            compare(_oskCommands(), ["show"]);
            verify(oskAutoService.effectiveFocused);

            // External unfocused event must not hide while shell input still has focus
            oskAutoService._handleLine('{"focused":false}');
            wait(80);
            compare(_oskCommands(), ["show"]);
            verify(oskAutoService.effectiveFocused);

            // Second shell input source keeps OSK open after first blurs
            oskAutoService.setShellInputFocused(true, "launcher");
            oskAutoService.setShellInputFocused(false, "wifi-drawer");
            wait(80);
            compare(_oskCommands(), ["show"]);
            verify(oskAutoService.effectiveFocused);

            // Clearing the last source hides OSK
            oskAutoService.setShellInputFocused(false, "launcher");
            wait(80);
            compare(_oskCommands(), ["show", "hide"]);
            verify(!oskAutoService.effectiveFocused);
        }

        function test_suppressed_hides_immediately_and_blocks_show_until_cleared() {
            oskAutoService.setShellInputFocused(true, "quick-note");
            compare(_oskCommands(), ["show"]);

            adapter.commandLog = [];
            focusSpy.clear();

            oskAutoService.suppressed = true;
            compare(oskAutoService.watcherActive, true);
            compare(_oskCommands(), ["hide"]);
            compare(focusSpy.count, 1);
            compare(focusSpy.signalArguments[0][0], false);

            // Both external and shell focus remain blocked while suppressed
            adapter.commandLog = [];
            oskAutoService._handleLine('{"focused":true}');
            oskAutoService.setShellInputFocused(true, "launcher");
            compare(_oskCommands().length, 0);

            // Clearing suppression re-evaluates active focus and shows OSK
            oskAutoService.suppressed = false;
            compare(oskAutoService.watcherActive, true);
            compare(_oskCommands(), ["show"]);
        }

        function test_watcher_stops_on_dpms_off_or_lock_active() {
            compare(oskAutoService.watcherActive, true);
            oskAutoService._handleLine('{"focused":true}');
            compare(oskAutoService._externalFocused, true);

            oskAutoService.dpmsOff = true;
            compare(oskAutoService.watcherActive, false);
            compare(oskAutoService._externalFocused, false);

            oskAutoService.dpmsOff = false;
            compare(oskAutoService.watcherActive, true);

            oskAutoService.lockActive = true;
            compare(oskAutoService.watcherActive, false);

            oskAutoService.lockActive = false;
            compare(oskAutoService.watcherActive, true);
        }
    }
}
