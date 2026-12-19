import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import "../core"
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
        mode: Profile.isTablet ? "pin" : "password",
        responseRequired: true
    })

    readonly property bool available: mockMode || Greetd.available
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
    property bool _sessionCreated: false

    signal sessionLaunched(string sessionName)
    signal authFailed(string reason)

    Component.onCompleted: {
        loadLastState();
        if (!mockMode && Greetd.available && username.trim().length > 0) {
            beginSession(username);
        }
    }

    function loadLastState() {
        if (!stateFile || stateFile.length === 0) return;
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", stateFile.indexOf("file://") === 0 ? stateFile : ("file://" + stateFile), false);
            xhr.send();
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText && xhr.responseText.trim().length > 0) {
                const parsed = JSON.parse(xhr.responseText);
                if (parsed && typeof parsed === "object") {
                    if (typeof parsed.lastUser === "string" && parsed.lastUser.length > 0) {
                        username = parsed.lastUser;
                    }
                    if (typeof parsed.lastSession === "string" && parsed.lastSession.length > 0) {
                        lastSessionName = parsed.lastSession;
                    }
                }
            }
        } catch (e) {
            // Optional greeter state file may not exist yet on first boot.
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

    function beginSession(user) {
        if (user && typeof user === "string") {
            username = user;
        }
        _pendingResponse = "";
        _hasPendingResponse = false;
        authState = AuthState.createState({
            mode: Profile.isTablet ? "pin" : "password",
            responseRequired: true
        });
        if (mockMode) {
            _sessionCreated = true;
            return;
        }
        if (!Greetd.available) return;
        if (Greetd.state !== GreetdState.Inactive) {
            Greetd.cancelSession();
        }
        _sessionCreated = true;
        Greetd.createSession(username);
    }

    function appendChar(ch) {
        authState = AuthState.appendChar(authState, ch);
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
        const cmd = (sess && Array.isArray(sess.execArgv) && sess.execArgv.length > 0)
            ? sess.execArgv
            : ["start-hyprland"];
        const env = [];
        if (sess && Array.isArray(sess.desktopNames) && sess.desktopNames.length > 0) {
            env.push("XDG_CURRENT_DESKTOP=" + sess.desktopNames.join(":"));
            env.push("XDG_SESSION_DESKTOP=" + sess.desktopNames[0]);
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
            Greetd.createSession(username);
            return;
        }

        Greetd.respond(res.value);
    }

    property Process _stateWriter: Process {
        id: stateWriter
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
            const reason = message || "Incorrect PIN or password";
            root.authState = AuthState.onError(root.authState, reason);
            root.authFailed(reason);
            // Re-create greetd session so next attempt works seamlessly.
            Greetd.createSession(root.username);
            root._sessionCreated = true;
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
            root.authState = AuthState.onError(root.authState, err || "greetd error");
            root.authFailed(root.authState.errorMessage);
        }
    }
}
