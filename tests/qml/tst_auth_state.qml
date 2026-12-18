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
}
