// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import "../core"
import "../core/FileIO.js" as FileIO
import "../core/ListUtil.js" as ListUtil
import "../core/AuthState.js" as AuthState

// Wraps Quickshell.Services.Greetd (createSession -> authMessage -> respond ->
// readyToLaunch -> launch) with PALE_FLINT_GREETD=mock support and last-used
// user/session persistence in Config.greeter.stateFile.
QtObject {
    id: root

    property bool mockMode: Quickshell.env("PALE_FLINT_GREETD") === "mock"
    property string stateFile: (Config.greeter && Config.greeter.stateFile)
        ? String(Config.greeter.stateFile)
        : "/var/lib/pale-flint-greeter/last-session.json"

    property string username: (Config.greeter && Config.greeter.defaultUser)
        ? String(Config.greeter.defaultUser)
        : ""
    property string lastSessionName: (Config.greeter && Config.greeter.defaultSession)
        ? String(Config.greeter.defaultSession)
        : "Hyprland (pale-flint)"
    property var selectedSession: null

    property var authState: AuthState.createState({
        mode: _defaultMode(),
        maxPinLength: _maxPinLength(),
        autoSubmitPin: _autoSubmitPin(),
        responseRequired: true
    })

    readonly property bool available: mockMode || Greetd.available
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
    property bool _sessionCreated: false
    property string _activeSessionUser: ""
    property string _recreateTargetUser: ""

    property Timer _recreateSessionTimer: Timer {
        id: recreateSessionTimer
        interval: 0
        repeat: false
        onTriggered: root._createDeferredSession()
    }

    signal sessionLaunched(string sessionName)
    signal authFailed(string reason)

    Component.onCompleted: {
        loadLastState();
        const trimmed = username.trim();
        if (!mockMode && Greetd.available && trimmed.length > 0
            && (!_sessionCreated || _activeSessionUser !== trimmed)) {
            beginSession(trimmed);
        }
    }

    // Create the greetd session only once the connection is back to Inactive.
    // Quickshell emits authFailure/state changes before it tears the connection
    // down, so creating a session synchronously there races the teardown.
    function _createDeferredSession() {
        if (mockMode || !Greetd.available) return;
        const user = String(root._recreateTargetUser || root.username || "").trim();
        if (user.length === 0) {
            root._recreateTargetUser = "";
            return;
        }
        if (Greetd.state !== GreetdState.Inactive) {
            recreateSessionTimer.interval = 25;
            recreateSessionTimer.restart();
            return;
        }
        recreateSessionTimer.stop();
        recreateSessionTimer.interval = 0;
        root._recreateTargetUser = "";
        root._sessionCreated = true;
        root._activeSessionUser = user;
        Greetd.createSession(user);
    }

    function loadLastState() {
        if (!stateFile || stateFile.length === 0) return;
        const parsed = FileIO.readJson(stateFile);
        if (parsed && typeof parsed === "object") {
            if (typeof parsed.lastUser === "string" && parsed.lastUser.length > 0) {
                username = parsed.lastUser;
            }
            if (typeof parsed.lastSession === "string" && parsed.lastSession.length > 0) {
                lastSessionName = parsed.lastSession;
            }
        }
    }

    function saveLastState() {
        if (!stateFile || stateFile.length === 0) return;
        const payload = JSON.stringify({
            lastUser: username,
            lastSession: selectedSession ? selectedSession.name : lastSessionName
        }, null, 2) + "\n";
        stateWriter.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && tmp=$(mktemp \"$(dirname \"$1\")/.state.XXXXXX\") && printf '%s' \"$2\" > \"$tmp\" && mv -f \"$tmp\" \"$1\"",
            "sh", stateFile, payload
        ];
        stateWriter.running = true;
    }

    function _defaultMode() {
        const km = (Config.greeter && Config.greeter.keypadMode)
            ? String(Config.greeter.keypadMode)
            : ((Config.lockScreen && Config.lockScreen.keypadMode) ? String(Config.lockScreen.keypadMode) : "auto");
        const enablePin = (Config.greeter && typeof Config.greeter.enablePinPad === "boolean")
            ? Config.greeter.enablePinPad
            : !!(Config.lockScreen && Config.lockScreen.enablePinPad === true);
        return AuthState.resolveMode(km, Profile.isTablet, enablePin);
    }

    function _maxPinLength() {
        if (Config.greeter && typeof Config.greeter.maxPinLength === "number") {
            return Math.max(0, Math.round(Config.greeter.maxPinLength));
        }
        if (Config.lockScreen && typeof Config.lockScreen.maxPinLength === "number") {
            return Math.max(0, Math.round(Config.lockScreen.maxPinLength));
        }
        return 6;
    }

    function _autoSubmitPin() {
        if (Config.greeter && typeof Config.greeter.autoSubmitPin === "boolean") {
            return Config.greeter.autoSubmitPin;
        }
        return !!(Config.lockScreen && Config.lockScreen.autoSubmitPin === true);
    }

    function syncAuthConfig() {
        if (!authState.busy && authState.input.length === 0) {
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
        if (!_sessionCreated && _recreateTargetUser.length === 0 && !mockMode
            && Greetd.available && username.trim().length > 0) {
            const trimmed = username.trim();
            _sessionCreated = true;
            _activeSessionUser = trimmed;
            Greetd.createSession(trimmed);
        }
    }

    function beginSession(user) {
        if (typeof user === "string") {
            const trimmed = user.trim();
            if (trimmed.length > 0) {
                username = trimmed;
            }
        }
        _pendingResponse = "";
        _hasPendingResponse = false;
        authState = AuthState.createState({
            mode: _defaultMode(),
            maxPinLength: _maxPinLength(),
            autoSubmitPin: _autoSubmitPin(),
            responseRequired: true
        });
        if (username.trim().length === 0) {
            _sessionCreated = false;
            _activeSessionUser = "";
            _recreateTargetUser = "";
            return;
        }
        const targetUser = username.trim();
        if (mockMode) {
            _sessionCreated = true;
            _activeSessionUser = targetUser;
            _recreateTargetUser = "";
            return;
        }
        if (!Greetd.available) return;
        // Already authenticating for this user: never cancel + recreate, that
        // triggers quickshell's cancel_session off-by-one and launches early.
        if (_sessionCreated && _activeSessionUser === targetUser
            && Greetd.state === GreetdState.Authenticating) {
            syncAuthConfig();
            return;
        }
        if (Greetd.state !== GreetdState.Inactive) {
            _sessionCreated = false;
            _activeSessionUser = "";
            _recreateTargetUser = targetUser;
            Greetd.cancelSession();
            recreateSessionTimer.interval = 0;
            recreateSessionTimer.restart();
            return;
        }
        _sessionCreated = true;
        _activeSessionUser = targetUser;
        _recreateTargetUser = "";
        Greetd.createSession(targetUser);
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

    function _launchSelectedSession() {
        const sess = selectedSession;
        const execArgv = (sess && ListUtil.isListLike(sess.execArgv)) ? ListUtil.toArray(sess.execArgv) : [];
        const cmd = execArgv.length > 0 ? execArgv : ["start-hyprland"];
        const env = [];
        const desktopNames = (sess && ListUtil.isListLike(sess.desktopNames)) ? ListUtil.toArray(sess.desktopNames) : [];
        if (desktopNames.length > 0) {
            env.push("XDG_CURRENT_DESKTOP=" + desktopNames.join(":"));
            env.push("XDG_SESSION_DESKTOP=" + desktopNames[0]);
        }
        env.push("XDG_SESSION_TYPE=wayland");
        saveLastState();
        if (mockMode) {
            authState = AuthState.onSuccess(authState);
            sessionLaunched(sess ? sess.name : "start-hyprland");
            return;
        }
        Greetd.launch(cmd, env, true);
    }

    function submit() {
        if (username.trim().length === 0) {
            authState = AuthState.onError(authState, "Enter username");
            authFailed(authState.errorMessage);
            return;
        }

        const res = AuthState.beginSubmit(authState);
        authState = res.state;
        if (!res.accepted) return;

        if (mockMode) {
            if (res.value === "0000" || res.value === "fail") {
                authState = AuthState.onError(authState, "Mock authentication failed");
                authFailed(authState.errorMessage);
            } else {
                _launchSelectedSession();
            }
            return;
        }

        if (!Greetd.available) {
            authState = AuthState.onError(authState, "greetd socket unavailable");
            authFailed(authState.errorMessage);
            return;
        }

        if (Greetd.state === GreetdState.ReadyToLaunch) {
            _launchSelectedSession();
            return;
        }

        if (Greetd.state === GreetdState.Inactive || !_sessionCreated) {
            _pendingResponse = res.value;
            _hasPendingResponse = true;
            _sessionCreated = true;
            _activeSessionUser = username.trim();
            _recreateTargetUser = "";
            Greetd.createSession(username.trim());
            return;
        }

        Greetd.respond(res.value);
    }

    property Process _stateWriter: Process {
        id: stateWriter
    }

    property Connections _configConn: Connections {
        target: Config

        function onReloaded() {
            root.syncAuthConfig();
        }
    }

    property Connections _greetdConn: Connections {
        target: Greetd

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            root.authState = AuthState.onPrompt(
                root.authState,
                message,
                error,
                responseRequired,
                echoResponse
            );
            if (responseRequired && root._hasPendingResponse) {
                const pending = root._pendingResponse;
                root._pendingResponse = "";
                root._hasPendingResponse = false;
                Greetd.respond(pending);
            }
        }

        function onAuthFailure(message) {
            root._pendingResponse = "";
            root._hasPendingResponse = false;
            root._sessionCreated = false;
            root._activeSessionUser = "";
            root._recreateTargetUser = root.username.trim();
            const reason = message || "Incorrect PIN or password";
            root.authState = AuthState.onError(root.authState, reason);
            root.authFailed(reason);
            // Re-create the greetd session once quickshell finishes deactivating
            // the failed connection; a synchronous createSession() here races it.
            recreateSessionTimer.interval = 0;
            recreateSessionTimer.restart();
        }

        function onStateChanged() {
            if (Greetd.state === GreetdState.Inactive
                && root._recreateTargetUser.length > 0) {
                root._createDeferredSession();
            }
        }

        function onReadyToLaunch() {
            root._pendingResponse = "";
            root._hasPendingResponse = false;
            root.authState = AuthState.onSuccess(root.authState);
            root._launchSelectedSession();
        }

        function onLaunched() {
            root.sessionLaunched(root.selectedSession ? root.selectedSession.name : "");
        }

        function onError(err) {
            root._pendingResponse = "";
            root._hasPendingResponse = false;
            root._sessionCreated = false;
            root._activeSessionUser = "";
            root.authState = AuthState.onError(root.authState, err || "greetd error");
            root.authFailed(root.authState.errorMessage);
        }
    }
}
