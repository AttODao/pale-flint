// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import "../core"
import "../core/AuthState.js" as AuthState

// Wraps Quickshell.Services.Pam (PamContext) targeting Config.lockScreen.pamService
// (default "pale-flint" registered by services.pale-flint; override to "login" for login-pin).
QtObject {
    id: root

    property string pamService: (Config.lockScreen && Config.lockScreen.pamService)
        ? String(Config.lockScreen.pamService)
        : "pale-flint"
    property string _detectedUser: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""
    property string username: (Config.lockScreen && Config.lockScreen.user)
        ? String(Config.lockScreen.user)
        : _detectedUser
    property bool pamServiceMissing: false
    property string pamPreflightWarning: ""

    property var authState: AuthState.createState({
        mode: _defaultMode(),
        maxPinLength: _maxPinLength(),
        autoSubmitPin: _autoSubmitPin(),
        responseRequired: true
    })

    readonly property bool active: pam.active
    readonly property bool busy: authState.busy
    readonly property string inputText: authState.input
    readonly property string mode: authState.mode
    readonly property int maxPinLength: authState.maxPinLength
    readonly property bool autoSubmitPin: authState.autoSubmitPin
    readonly property string errorMessage: authState.errorMessage
    readonly property string infoMessage: authState.infoMessage
    readonly property string promptMessage: authState.promptMessage
    readonly property bool responseRequired: authState.responseRequired
    readonly property bool responseVisible: authState.responseVisible

    property string _pendingResponse: ""
    property bool _hasPendingResponse: false

    signal unlocked()
    signal authFailed(string reason)

    Component.onCompleted: {
        if (username.trim().length === 0) {
            whoamiProc.running = true;
        }
        checkPamService();
    }

    onPamServiceChanged: checkPamService()

    function _defaultMode() {
        const km = (Config.lockScreen && Config.lockScreen.keypadMode)
            ? String(Config.lockScreen.keypadMode)
            : "auto";
        const enablePin = !!(Config.lockScreen && Config.lockScreen.enablePinPad === true);
        return AuthState.resolveMode(km, Profile.isTablet, enablePin);
    }

    function _maxPinLength() {
        if (Config.lockScreen && typeof Config.lockScreen.maxPinLength === "number") {
            return Math.max(0, Math.round(Config.lockScreen.maxPinLength));
        }
        return 6;
    }

    function _autoSubmitPin() {
        return !!(Config.lockScreen && Config.lockScreen.autoSubmitPin === true);
    }

    function syncAuthConfig() {
        if (authState.busy || authState.input.length > 0 || pam.active) {
            return;
        }
        const nextMode = _defaultMode();
        const nextMaxPinLength = _maxPinLength();
        const nextAutoSubmitPin = _autoSubmitPin();
        if (authState.mode !== nextMode
                || authState.maxPinLength !== nextMaxPinLength
                || authState.autoSubmitPin !== nextAutoSubmitPin) {
            authState = AuthState.syncConfig(authState, {
                mode: nextMode,
                maxPinLength: nextMaxPinLength,
                autoSubmitPin: nextAutoSubmitPin
            });
        }
    }

    function _isValidPamServiceName(name) {
        return /^[A-Za-z0-9._-]+$/.test(String(name || ""));
    }

    function checkPamService() {
        const svc = String(pamService || "").trim();
        if (!svc || !_isValidPamServiceName(svc)) {
            pamServiceMissing = true;
            pamPreflightWarning = "Invalid PAM service name: " + svc;
            console.warn("[pale-flint][pam] WARNING: " + pamPreflightWarning);
            return;
        }
        pamPreflightProc.command = ["sh", "-c", "test -e \"/etc/pam.d/$1\"", "sh", svc];
        pamPreflightProc.running = true;
    }

    function beginSession() {
        _pendingResponse = "";
        _hasPendingResponse = false;
        authState = AuthState.createState({
            mode: _defaultMode(),
            maxPinLength: _maxPinLength(),
            autoSubmitPin: _autoSubmitPin(),
            responseRequired: true
        });
        checkPamService();
        if (username.trim().length === 0) {
            const msg = "Unable to determine username for PAM authentication";
            console.warn("[pale-flint][pam] " + msg);
            authState = AuthState.onError(authState, msg);
            authFailed(msg);
            return;
        }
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
        authState = AuthState.createState({
            mode: _defaultMode(),
            maxPinLength: _maxPinLength(),
            autoSubmitPin: _autoSubmitPin()
        });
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
        if (username.trim().length === 0) {
            const msg = "Unable to determine username for PAM authentication";
            authState = AuthState.onError(authState, msg);
            authFailed(msg);
            return;
        }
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

    property Process _whoamiProc: Process {
        id: whoamiProc
        command: ["id", "-un"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const u = String(this.text || "").trim();
                if (u.length > 0) {
                    root._detectedUser = u;
                }
            }
        }
    }

    property Process _pamPreflightProc: Process {
        id: pamPreflightProc
        onExited: function(exitCode) {
            const svc = String(root.pamService || "").trim();
            if (exitCode !== 0) {
                root.pamServiceMissing = true;
                root.pamPreflightWarning = "PAM service '/etc/pam.d/" + svc + "' not found";
                console.warn("[pale-flint][pam] WARNING: " + root.pamPreflightWarning + " (enable services.pale-flint or override lockScreen.pamService)");
            } else {
                root.pamServiceMissing = false;
                root.pamPreflightWarning = "";
            }
        }
    }

    property Connections _configConn: Connections {
        target: Config

        function onReloaded() {
            root.syncAuthConfig();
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
