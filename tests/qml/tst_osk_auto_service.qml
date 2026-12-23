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

    TextInput {
        id: sampleInput
        width: 120
        height: 24
        property int acceptedCount: 0
        onAccepted: acceptedCount++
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

        function _futabaAutoShowCommands() {
            const out = [];
            for (let i = 0; i < adapter.commandLog.length; i++) {
                if (adapter.commandLog[i].command === "setFutabaAutoShow") {
                    out.push(adapter.commandLog[i].args.enabled);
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
            adapter.futabaLoaded = true;
            adapter.futabaProbed = true;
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
            oskAutoService._shellInputTargets = ({});
            oskAutoService._shellInputOrder = [];
            oskAutoService.activeShellInputTarget = null;
            oskAutoService._builtinManualOpen = false;
            oskAutoService._shellInputFocused = false;
            oskAutoService._lastEffectiveFocused = false;
            oskAutoService._lastSyncedFutabaAutoShow = null;
            oskAutoService._lastNativeFutabaAutoShowDesired = oskAutoService.nativeFutabaAutoShowDesired;
            oskAutoService.externalCommandRunner = null;
            oskAutoService.policyState = ({
                focused: false,
                visible: false,
                manualOverride: "",
                pendingHide: false,
                lastEventMs: 0
            });
            sampleInput.text = "";
            sampleInput.acceptedCount = 0;
            adapter.futabaAutoShow = null;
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

        function test_auto_falls_back_to_builtin_and_forwards_input_target() {
            adapter.futabaLoaded = false;
            compare(oskAutoService.effectiveBackend, "builtin");
            compare(oskAutoService.builtinActive, true);
            compare(oskAutoService.watcherActive, false);
            verify(!oskAutoService.showBuiltinKeyboard);

            // External app focus does not trigger built-in keyboard or futaba commands.
            oskAutoService._handleLine('{"focused":true}');
            verify(!oskAutoService.showBuiltinKeyboard);
            compare(_oskCommands().length, 0);

            // Shell input focus mounts built-in keyboard and routes keystrokes.
            oskAutoService.setShellInputFocused(true, "launcher", sampleInput);
            verify(oskAutoService.showBuiltinKeyboard);
            compare(_oskCommands().length, 0);

            verify(oskAutoService.sendBuiltinKey("h"));
            verify(oskAutoService.sendBuiltinKey("i"));
            compare(sampleInput.text, "hi");
            verify(oskAutoService.sendBuiltinBackspace());
            compare(sampleInput.text, "h");
            verify(oskAutoService.sendBuiltinSubmit());
            compare(sampleInput.acceptedCount, 1);

            // Manual toggle hides built-in keyboard cleanly without calling futaba.
            oskAutoService.requestOskCommand("toggle");
            verify(!oskAutoService.showBuiltinKeyboard);
            compare(_oskCommands().length, 0);

            // Manual toggle with no focus re-opens built-in keyboard.
            oskAutoService.setShellInputFocused(false, "launcher", null);
            oskAutoService.requestOskCommand("toggle");
            verify(oskAutoService.showBuiltinKeyboard);
            oskAutoService.requestOskCommand("hide");
            verify(!oskAutoService.showBuiltinKeyboard);
        }

        function test_futaba_visibility_event_syncs_policy() {
            adapter.futabaLoaded = true;
            oskAutoService.setShellInputFocused(true, "launcher", sampleInput);
            compare(_oskCommands(), ["show"]);
            verify(oskAutoService.policyState.visible);

            // Simulate futaba dismissed from its own UI while input remains focused.
            adapter.futabaVisibilityChanged(false);
            verify(!oskAutoService.policyState.visible);
            compare(oskAutoService.policyState.manualOverride, "hide");

            // Manual toggle now accurately sends "toggle" and marks visible = true.
            adapter.commandLog = [];
            oskAutoService.requestOskCommand("toggle");
            compare(_oskCommands(), ["toggle"]);
            verify(oskAutoService.policyState.visible);
        }

        function test_wvkbd_and_squeekboard_backends() {
            const dispatched = [];
            oskAutoService.externalCommandRunner = function(argv) {
                dispatched.push(argv);
            };
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { osk: { backend: "wvkbd", autoShow: true, hideDelayMs: 40 } }
            });
            compare(oskAutoService.effectiveBackend, "wvkbd");
            oskAutoService.requestOskCommand("show");
            compare(dispatched.length, 1);
            verify(dispatched[0][2].indexOf("wvkbd-mobintl") >= 0);
            compare(_oskCommands().length, 0);

            Config.loadConfigObject({
                profile: "tablet",
                tablet: { osk: { backend: "squeekboard", autoShow: true, hideDelayMs: 40 } }
            });
            compare(oskAutoService.effectiveBackend, "squeekboard");
            oskAutoService.requestOskCommand("hide");
            compare(dispatched.length, 2);
            compare(dispatched[1][0], "busctl");
            compare(dispatched[1][dispatched[1].length - 1], "false");
            compare(_oskCommands().length, 0);
        }

        function test_native_futaba_auto_show_sync_and_reload() {
            adapter.futabaLoaded = true;
            adapter.futabaProbed = false;
            oskAutoService._lastSyncedFutabaAutoShow = null;
            adapter.commandLog = [];

            // No sync before futabaProbed becomes true.
            oskAutoService._syncFutabaAutoShow();
            compare(_futabaAutoShowCommands(), []);

            // Probing completes -> syncs true immediately.
            adapter.futabaProbed = true;
            compare(_futabaAutoShowCommands(), [true]);
            compare(adapter.futabaAutoShow, true);

            // Redundant call is deduplicated.
            adapter.commandLog = [];
            oskAutoService._syncFutabaAutoShow();
            compare(_futabaAutoShowCommands(), []);

            // Simulate native futaba visible while watcher exited (no _externalFocused).
            adapter.futabaVisibilityChanged(true);
            verify(oskAutoService.oskVisible);
            verify(!oskAutoService.effectiveFocused);

            // Disabling autoShow syncs false, hides visible OSK, and clears oskVisible.
            adapter.commandLog = [];
            oskAutoService.setAutoShow(false);
            compare(_futabaAutoShowCommands(), [false]);
            compare(adapter.futabaAutoShow, false);
            compare(_oskCommands(), ["hide"]);
            verify(!oskAutoService.oskVisible);
            compare(oskAutoService.watcherActive, false);

            // configReloaded resets cache and immediately re-syncs current desired state (false).
            adapter.commandLog = [];
            adapter.configReloaded();
            compare(_futabaAutoShowCommands(), [false]);

            // Re-enabling autoShow syncs true again.
            adapter.commandLog = [];
            oskAutoService.setAutoShow(true);
            compare(_futabaAutoShowCommands(), [true]);
            compare(adapter.futabaAutoShow, true);
            compare(oskAutoService.watcherActive, true);

            // Physical keyboard attached while futaba is visible pauses watcher, syncs false, and hides OSK.
            adapter.futabaVisibilityChanged(true);
            verify(oskAutoService.oskVisible);
            adapter.commandLog = [];
            Profile.hardwareInputAttached = true;
            compare(oskAutoService.nativeFutabaAutoShowDesired, false);
            compare(oskAutoService.watcherActive, false);
            compare(_futabaAutoShowCommands(), [false]);
            compare(_oskCommands(), ["hide"]);
            verify(!oskAutoService.oskVisible);

            // configReloaded preserves physical-keyboard suppression.
            adapter.commandLog = [];
            adapter.configReloaded();
            compare(_futabaAutoShowCommands(), [false]);

            // Detaching keyboard restores auto_show and watcher.
            adapter.commandLog = [];
            Profile.hardwareInputAttached = false;
            compare(oskAutoService.nativeFutabaAutoShowDesired, true);
            compare(oskAutoService.watcherActive, true);
            compare(_futabaAutoShowCommands(), [true]);
        }

        function test_osk_visible_reflects_futaba_events_and_guards() {
            adapter.futabaLoaded = true;
            verify(!oskAutoService.oskVisible);

            adapter.futabaVisibilityChanged(true);
            verify(oskAutoService.oskVisible);
            verify(!oskAutoService.effectiveFocused);

            oskAutoService.dpmsOff = true;
            verify(!oskAutoService.oskVisible);
            oskAutoService.dpmsOff = false;
            verify(oskAutoService.oskVisible);

            oskAutoService.lockActive = true;
            verify(!oskAutoService.oskVisible);
            oskAutoService.lockActive = false;
            verify(oskAutoService.oskVisible);

            adapter.futabaVisibilityChanged(false);
            verify(!oskAutoService.oskVisible);
        }

        function test_suppressed_skips_hide_when_already_hidden_but_hides_when_visible() {
            adapter.futabaLoaded = true;
            verify(!oskAutoService.policyState.visible);
            verify(!oskAutoService._lastEffectiveFocused);
            adapter.commandLog = [];
            focusSpy.clear();

            // Already hidden and unfocused -> no spurious hide command.
            oskAutoService.suppressed = true;
            compare(_oskCommands(), []);
            compare(focusSpy.count, 0);

            oskAutoService.suppressed = false;
            adapter.commandLog = [];

            // Visible solely via native futaba>>visible,1 -> suppressed dispatches hide and clears oskVisible.
            adapter.futabaVisibilityChanged(true);
            verify(oskAutoService.oskVisible);
            verify(!oskAutoService._lastEffectiveFocused);
            oskAutoService.suppressed = true;
            compare(_oskCommands(), ["hide"]);
            verify(!oskAutoService.oskVisible);
            verify(!oskAutoService.policyState.visible);
        }

        function test_desktop_override_on_tablet_device_blocks_auto_show_but_allows_manual() {
            adapter.futabaLoaded = false;
            Config.loadConfigObject({
                profile: "tablet",
                convergence: {
                    autoSwitch: false,
                    override: "desktop"
                },
                tablet: {
                    osk: {
                        autoShow: true,
                        hideOnPhysicalKeyboard: true,
                        hideDelayMs: 40
                    }
                }
            });
            compare(Profile.configuredProfile, "tablet");
            compare(Profile.isTabletDevice, true);
            compare(Profile.activeProfile, "desktop");
            compare(Profile.isTablet, false);
            compare(oskAutoService.effectiveBackend, "builtin");
            compare(oskAutoService.nativeFutabaAutoShowDesired, false);
            compare(oskAutoService.watcherActive, false);

            // Focusing Launcher text field on desktop override must NOT auto-show built-in OSK.
            oskAutoService.setShellInputFocused(true, "launcher", sampleInput);
            verify(!oskAutoService.showBuiltinKeyboard);
            verify(!oskAutoService.oskVisible);
            verify(!oskAutoService.policyState.visible);

            // Explicit manual show/toggle/hide still works on desktop/laptop.
            verify(oskAutoService.requestOskCommand("show"));
            verify(oskAutoService.showBuiltinKeyboard);
            verify(oskAutoService.requestOskCommand("toggle"));
            verify(!oskAutoService.showBuiltinKeyboard);
            verify(oskAutoService.requestOskCommand("toggle"));
            verify(oskAutoService.showBuiltinKeyboard);
            verify(oskAutoService.requestOskCommand("hide"));
            verify(!oskAutoService.showBuiltinKeyboard);

            // Switching from active tablet auto-shown OSK back to desktop override hides auto-shown built-in OSK.
            oskAutoService.setShellInputFocused(false, "launcher", null);
            Profile.setConvergenceOverride("tablet");
            compare(Profile.isTablet, true);
            oskAutoService.setShellInputFocused(true, "launcher", sampleInput);
            verify(oskAutoService.showBuiltinKeyboard);
            Profile.setConvergenceOverride("desktop");
            compare(Profile.isTablet, false);
            verify(!oskAutoService.showBuiltinKeyboard);
            verify(!oskAutoService.oskVisible);
        }
    }
}
