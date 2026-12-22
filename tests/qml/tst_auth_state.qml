import QtQuick
import QtTest
import "../../shell/core/AuthState.js" as AuthState

TestCase {
    name: "AuthStateTests"

    function test_pin_entry_backspace_and_submit() {
        let s = AuthState.createState({ mode: "pin", maxPinLength: 6 });
        s = AuthState.appendChar(s, "1");
        s = AuthState.appendChar(s, "2");
        s = AuthState.appendChar(s, "3");
        s = AuthState.appendChar(s, "4");
        compare(s.input, "1234");

        s = AuthState.backspace(s);
        compare(s.input, "123");

        s = AuthState.appendChar(s, "9");
        compare(s.input, "1239");

        const sub = AuthState.beginSubmit(s);
        verify(sub.accepted);
        compare(sub.value, "1239");
        compare(sub.state.busy, true);
        compare(sub.state.input, "");
    }

    function test_empty_submit_rejected_when_response_required() {
        const s = AuthState.createState({ mode: "pin", responseRequired: true });
        const sub = AuthState.beginSubmit(s);
        compare(sub.accepted, false);
        compare(sub.state.busy, false);
        verify(sub.state.errorMessage.length > 0);
    }

    function test_error_resets_input_and_typing_clears_error() {
        let s = AuthState.createState({ mode: "password" });
        s = AuthState.setInput(s, "wrongpass");
        const sub = AuthState.beginSubmit(s);
        s = AuthState.onError(sub.state, "Account locked (faillock)");
        compare(s.busy, false);
        compare(s.input, "");
        compare(s.attempts, 1);
        compare(s.errorMessage, "Account locked (faillock)");

        // Typing clears stale error message immediately.
        s = AuthState.appendChar(s, "5");
        compare(s.errorMessage, "");
        compare(s.input, "5");
    }

    function test_prompt_and_success_transitions() {
        let s = AuthState.createState({ mode: "pin" });
        s = AuthState.onPrompt(s, "PIN or Password:", false, true, false);
        compare(s.promptMessage, "PIN or Password:");
        compare(s.responseRequired, true);
        compare(s.responseVisible, false);

        s = AuthState.onPrompt(s, "2 attempts remaining", false, false, false);
        compare(s.infoMessage, "2 attempts remaining");

        s = AuthState.onSuccess(s);
        compare(s.authenticated, true);
        compare(s.busy, false);
        compare(s.errorMessage, "");
        compare(s.input, "");
    }

    function test_mode_toggle() {
        let s = AuthState.createState({ mode: "pin" });
        s = AuthState.toggleMode(s);
        compare(s.mode, "password");
        s = AuthState.toggleMode(s);
        compare(s.mode, "pin");
    }

    function test_resolve_mode_defaults_safe_password_first() {
        compare(AuthState.resolveMode("auto", false, false), "password");
        compare(AuthState.resolveMode("auto", true, false), "password");
        compare(AuthState.resolveMode("auto", true, true), "pin");
        compare(AuthState.resolveMode("pin-pad", false, false), "pin");
        compare(AuthState.resolveMode("pin", false, false), "pin");
        compare(AuthState.resolveMode("input", true, true), "password");
        compare(AuthState.resolveMode("password", true, true), "password");
    }

    function test_default_pin_length_capped_at_6_and_zero_uncapped() {
        let pin = AuthState.createState({ mode: "pin" });
        compare(pin.maxPinLength, 6);
        compare(pin.autoSubmitPin, false);
        const digits = ["1", "2", "3", "4", "5", "6", "7", "8"];
        for (let i = 0; i < digits.length; i++) {
            pin = AuthState.appendChar(pin, digits[i]);
        }
        compare(pin.input, "123456");
        compare(pin.input.length, 6);

        let uncapped = AuthState.createState({ mode: "pin", maxPinLength: 0 });
        for (let k = 0; k < 10; k++) {
            uncapped = AuthState.appendChar(uncapped, String(k));
        }
        compare(uncapped.input.length, 10);

        let pw = AuthState.createState({ mode: "password" });
        for (let j = 0; j < 24; j++) {
            pw = AuthState.appendChar(pw, "a");
        }
        compare(pw.input.length, 24);
    }

    function test_should_auto_submit() {
        compare(AuthState.shouldAutoSubmit(null), false);
        compare(AuthState.shouldAutoSubmit(undefined), false);

        // Default autoSubmitPin=false never auto-submits, preventing accidental faillock lockouts.
        let safePin = AuthState.createState({ mode: "pin", maxPinLength: 6 });
        safePin = AuthState.setInput(safePin, "123456");
        compare(AuthState.shouldAutoSubmit(safePin), false);

        // Explicit autoSubmitPin=true auto-submits strictly at maxPinLength.
        let pin = AuthState.createState({ mode: "pin", maxPinLength: 6, autoSubmitPin: true });
        compare(AuthState.shouldAutoSubmit(pin), false);
        const digits = ["1", "2", "3", "4", "5"];
        for (let i = 0; i < digits.length; i++) {
            pin = AuthState.appendChar(pin, digits[i]);
            compare(AuthState.shouldAutoSubmit(pin), false);
        }

        pin = AuthState.appendChar(pin, "6");
        compare(AuthState.shouldAutoSubmit(pin), true);

        const busyPin = Object.assign({}, pin, { busy: true });
        compare(AuthState.shouldAutoSubmit(busyPin), false);

        const zeroMax = AuthState.createState({ mode: "pin", maxPinLength: 0, autoSubmitPin: true });
        compare(AuthState.shouldAutoSubmit(zeroMax), false);

        let pw = AuthState.createState({ mode: "password", maxPinLength: 6, autoSubmitPin: true });
        pw = AuthState.setInput(pw, "1234567");
        compare(AuthState.shouldAutoSubmit(pw), false);
    }

    function test_sync_config_preserves_metadata_and_guards_active_input() {
        let s = AuthState.createState({
            mode: "password",
            maxPinLength: 6,
            autoSubmitPin: false,
            promptMessage: "PIN:",
            responseRequired: true,
            responseVisible: false
        });
        s = AuthState.onPrompt(s, "2 attempts remaining", false, false, false);
        s = AuthState.onError(s, "Wrong PIN");
        s.authenticated = false;
        s.promptMessage = "PIN:";
        s.responseRequired = false;
        s.responseVisible = true;

        const synced = AuthState.syncConfig(s, {
            mode: "pin",
            maxPinLength: 4,
            autoSubmitPin: true
        });
        compare(synced.mode, "pin");
        compare(synced.maxPinLength, 4);
        compare(synced.autoSubmitPin, true);
        compare(synced.promptMessage, "PIN:");
        compare(synced.errorMessage, "Wrong PIN");
        compare(synced.infoMessage, "2 attempts remaining");
        compare(synced.responseRequired, false);
        compare(synced.responseVisible, true);
        compare(synced.attempts, 1);
        compare(synced.authenticated, false);

        // Non-empty input is never overwritten or reconfigured.
        const withInput = AuthState.appendChar(synced, "1");
        const blockedInput = AuthState.syncConfig(withInput, {
            mode: "password",
            maxPinLength: 8,
            autoSubmitPin: false
        });
        compare(blockedInput.input, "1");
        compare(blockedInput.mode, "pin");
        compare(blockedInput.maxPinLength, 4);
        compare(blockedInput.autoSubmitPin, true);

        // Busy state is never reconfigured.
        const busyState = Object.assign({}, synced, { busy: true });
        const blockedBusy = AuthState.syncConfig(busyState, {
            mode: "password",
            maxPinLength: 8,
            autoSubmitPin: false
        });
        compare(blockedBusy.busy, true);
        compare(blockedBusy.mode, "pin");
        compare(blockedBusy.maxPinLength, 4);
        compare(blockedBusy.autoSubmitPin, true);
    }
}
