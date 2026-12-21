import QtQuick
import Quickshell
import Quickshell.Services.Pam
import "../core"
import "../core/AuthState.js" as AuthState

// Wraps Quickshell.Services.Pam (PamContext) targeting Config.lockScreen.pamService
// (default "login" for modules.login-pin pam_userdb + pam_faillock + try_first_pass fallback).
QtObject {
    id: root

    property string pamService: (Config.lockScreen && Config.lockScreen.pamService)
        ? String(Config.lockScreen.pamService)
        : "login"
    property string username: (Config.lockScreen && Config.lockScreen.user)
        ? String(Config.lockScreen.user)
        : (Quickshell.env("USER") || "attodao")

    property var authState: AuthState.createState({
        mode: _defaultMode(),
        responseRequired: true
    })

    readonly property bool active: pam.active
    readonly property bool busy: authState.busy
    readonly property string inputText: authState.input
    readonly property string mode: authState.mode
    readonly property string errorMessage: authState.errorMessage
    readonly property string infoMessage: authState.infoMessage
    readonly property string promptMessage: authState.promptMessage
    readonly property bool responseRequired: authState.responseRequired
    readonly property bool responseVisible: authState.responseVisible

    property string _pendingResponse: ""
    property bool _hasPendingResponse: false

    signal unlocked()
    signal authFailed(string reason)

    function _defaultMode() {
        const km = (Config.lockScreen && Config.lockScreen.keypadMode)
            ? String(Config.lockScreen.keypadMode)
            : "auto";
        if (km === "pin-pad") return "pin";
        if (km === "password" || km === "input") return "password";
        return Profile.isTablet ? "pin" : "password";
    }

    function beginSession() {
        _pendingResponse = "";
        _hasPendingResponse = false;
        authState = AuthState.createState({
            mode: _defaultMode(),
            responseRequired: true
        });
        if (pam.active) {
            pam.abort();
        }
        pam.start();
    }

    function endSession() {
        _pendingResponse = "";
        _hasPendingResponse = false;
        if (pam.active) {
            pam.abort();
        }
        authState = AuthState.createState({ mode: _defaultMode() });
    }

    function appendChar(ch) {
        authState = AuthState.appendChar(authState, ch);
        if (AuthState.shouldAutoSubmit(authState)) {
            submit();
        }
    }

    function backspace() {
        authState = AuthState.backspace(authState);
    }

    function setInput(text) {
        authState = AuthState.setInput(authState, text);
    }

    function toggleMode() {
        authState = AuthState.toggleMode(authState);
    }

    function submit() {
        const res = AuthState.beginSubmit(authState);
        authState = res.state;
        if (!res.accepted) return;

        if (!pam.active) {
            _pendingResponse = res.value;
            _hasPendingResponse = true;
            if (!pam.start()) {
                _pendingResponse = "";
                _hasPendingResponse = false;
                authState = AuthState.onError(authState, "Unable to start PAM session");
                authFailed(authState.errorMessage);
            }
            return;
        }

        if (pam.responseRequired) {
            pam.respond(res.value);
        } else {
            _pendingResponse = res.value;
            _hasPendingResponse = true;
        }
    }

    property PamContext _pam: PamContext {
        id: pam
        config: root.pamService
        user: root.username

        onPamMessage: {
            root.authState = AuthState.onPrompt(
                root.authState,
                pam.message,
                pam.messageIsError,
                pam.responseRequired,
                pam.responseVisible
            );
            if (pam.responseRequired && root._hasPendingResponse) {
                const pending = root._pendingResponse;
                root._pendingResponse = "";
                root._hasPendingResponse = false;
                pam.respond(pending);
            }
        }

        onCompleted: function(result) {
            root._pendingResponse = "";
            root._hasPendingResponse = false;
            if (result === PamResult.Success) {
                root.authState = AuthState.onSuccess(root.authState);
                root.unlocked();
            } else {
                const reason = (result === PamResult.MaxTries)
                    ? "Too many attempts — try again or use password"
                    : (root.authState.errorMessage || "Incorrect PIN or password");
                root.authState = AuthState.onError(root.authState, reason);
                root.authFailed(reason);
                // Re-arm a fresh PAM conversation so the user is never stuck.
                pam.start();
            }
        }

        onError: function(err) {
            root._pendingResponse = "";
            root._hasPendingResponse = false;
            const msg = PamError.toString(err) || "PAM error";
            root.authState = AuthState.onError(root.authState, msg);
            root.authFailed(msg);
        }
    }
}
