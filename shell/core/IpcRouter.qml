// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool _dispatchSkipGameModeGuard: false
    readonly property bool skipGameModeGuard: _dispatchSkipGameModeGuard

    readonly property string _envSocketPath: String(Quickshell.env("PALE_FLINT_SOCK") || "").trim()
    readonly property string _runtimeDir: String(Quickshell.env("XDG_RUNTIME_DIR") || "").trim()
    readonly property bool _isMockCompositor: String(Quickshell.env("PALE_FLINT_COMPOSITOR") || "").trim().toLowerCase() === "mock"
    readonly property bool testIpcEnabled: String(Quickshell.env("PALE_FLINT_TEST_IPC") || "").trim() === "1"
    property var debugStateProvider: null
    property var debugLayoutProvider: null
    property string socketPath: _envSocketPath.length > 0
        ? _envSocketPath
        : (_runtimeDir.length > 0 ? (_runtimeDir + "/pale-flint.sock") : "")
    property bool socketEnabled: (!_isMockCompositor || _envSocketPath.length > 0) && socketPath.length > 0
    readonly property bool socketActive: ipcSocketServer.active

    signal panelToggleRequested(string name)
    signal panelOpenRequested(string name, string tab)
    signal panelCloseRequested(string name)
    signal settingsActionRequested(string action, string page)
    signal configReloadRequested()
    signal launcherOpenRequested(string mode)
    signal dockActionRequested(string action)
    signal barActionRequested(string action)
    signal homeShowRequested()
    signal navActionRequested(string action)
    signal sessionActionRequested(string action)
    signal monitorsActionRequested(string action)
    signal audioActionRequested(string action)
    signal brightnessActionRequested(string action)
    signal mediaActionRequested(string action)
    signal recorderActionRequested(string action)
    signal screenshotActionRequested(string mode)
    signal switcherActionRequested(string action)
    signal oskActionRequested(string action)
    signal profileSetRequested(string mode)
    signal themeActionRequested(string mode)
    signal windowActionRequested(string action)
    signal windowSplitRatioRequested(string ratioSpec)
    signal windowSnapCornerRequested(string cornerSpec)
    signal tabletModeRequested(string mode)
    signal tabletGameModeRequested(string mode)
    signal workspaceActionRequested(string action, int workspaceId)
    signal gestureActionRequested(string action, string arg)
    signal slideOverActionRequested(string action, string arg)
    signal noteActionRequested(string action, string text)
    signal displayHzRequested(string rateSpec)
    signal displayExtraDimRequested(string action, string arg)
    signal powerChargeLimitRequested(string action, string arg)
    signal windowPreviewRequested(string zone)
    signal lockPeekRequested(int seconds)
    signal userWakeRequested()

    // Convert camelCase and mixed-case action names to canonical kebab-case so
    // CLI/IpcHandler calls (e.g. micMute) and gesture/config strings (mic-mute)
    // share the exact same dispatch path.
    function normalizeAction(name) {
        var s = String(name === undefined || name === null ? "" : name).trim();
        if (!s) return "";
        return s.replace(/([a-z0-9])([A-Z])/g, "$1-$2").toLowerCase();
    }

    // Unified dispatcher for IpcHandler calls, internal convenience methods, and
    // gesture/hot-corner bindings. Theme.* and Profile.* mutations live ONLY here.
    function dispatch(target, action, args, opts) {
        const t = String(target === undefined || target === null ? "" : target).trim().toLowerCase();
        const act = normalizeAction(action);
        const a = (args && typeof args !== "string" && typeof args.length === "number") ? args : [];
        const skipGuard = !!(opts && opts.skipGameModeGuard);
        const prevSkip = root._dispatchSkipGameModeGuard;
        root._dispatchSkipGameModeGuard = skipGuard;
        try {
            if (t === "panel") {
                const pSub = act || "toggle";
                const pName = a.length > 0 ? String(a[0] || "") : "";
                if (pSub === "open") {
                    root.panelOpenRequested(pName, a.length > 1 ? String(a[1] || "") : "");
                } else if (pSub === "close") {
                    root.panelCloseRequested(pName);
                } else {
                    root.panelToggleRequested(pName);
                }
                return true;
            }
            if (t === "config") {
                if (act === "reload") {
                    root.configReloadRequested();
                    return true;
                }
                return false;
            }
            if (t === "settings") {
                const sAct = act || "toggle";
                if (sAct === "open") {
                    root.settingsActionRequested("open", a.length > 0 ? String(a[0] || "") : "");
                    return true;
                }
                if (sAct === "close") {
                    root.settingsActionRequested("close", "");
                    return true;
                }
                if (sAct === "toggle") {
                    root.settingsActionRequested("toggle", a.length > 0 ? String(a[0] || "") : "");
                    return true;
                }
                return false;
            }
            if (t === "launcher") {
                const lMode = (act === "open")
                    ? (a.length > 0 && a[0] ? String(a[0]) : "apps")
                    : (action ? String(action).trim() : "apps");
                root.launcherOpenRequested(lMode || "apps");
                return true;
            }
            if (t === "dock") {
                root.dockActionRequested(act || "toggle");
                return true;
            }
            if (t === "bar") {
                root.barActionRequested(act || "toggle");
                return true;
            }
            if (t === "home") {
                root.homeShowRequested();
                return true;
            }
            if (t === "nav") {
                root.navActionRequested(act || "back");
                return true;
            }
            if (t === "session") {
                if (act === "lock") {
                    root.sessionActionRequested("lock");
                } else if (act === "logout") {
                    root.sessionActionRequested("logout");
                } else if (act === "menu") {
                    root.sessionActionRequested("menu");
                } else {
                    root.panelToggleRequested("session");
                }
                return true;
            }
            if (t === "monitors") {
                root.monitorsActionRequested(act || "toggle");
                return true;
            }
            if (t === "audio") {
                root.audioActionRequested(act || "mute");
                return true;
            }
            if (t === "brightness") {
                root.brightnessActionRequested(act || "up");
                return true;
            }
            if (t === "media") {
                root.mediaActionRequested(act || "toggle");
                return true;
            }
            if (t === "recorder") {
                root.recorderActionRequested(act || "toggle");
                return true;
            }
            if (t === "screenshot") {
                root.screenshotActionRequested(act || "region");
                return true;
            }
            if (t === "switcher") {
                root.switcherActionRequested(act || "next");
                return true;
            }
            if (t === "osk") {
                root.oskActionRequested(act || "toggle");
                return true;
            }
            if (t === "profile") {
                const pMode = (act === "set")
                    ? (a.length > 0 && a[0] ? String(a[0]) : "auto")
                    : (act || "auto");
                Profile.setConvergenceOverride(pMode);
                root.profileSetRequested(pMode);
                return true;
            }
            if (t === "theme") {
                const mode = act || "toggle";
                if (mode === "dark" || mode === "light") {
                    Theme.setMode(mode);
                } else {
                    Theme.toggleMode();
                }
                root.themeActionRequested(Theme.mode);
                return true;
            }
            if (t === "window") {
                const wSub = act || "float";
                if (wSub === "split-ratio") {
                    root.windowSplitRatioRequested(a.length > 0 && a[0] ? String(a[0]) : "cycle");
                } else if (wSub === "snap-corner") {
                    root.windowSnapCornerRequested(a.length > 0 && a[0] ? String(a[0]) : "next");
                } else if (wSub === "preview") {
                    root.windowPreviewRequested(a.length > 0 && a[0] ? String(a[0]) : "maximize");
                } else {
                    root.windowActionRequested(wSub);
                }
                return true;
            }
            if (t === "tablet") {
                if (act === "game-mode") {
                    root.tabletGameModeRequested(a.length > 0 && a[0] ? String(a[0]) : "toggle");
                } else {
                    const tMode = (act === "mode")
                        ? (a.length > 0 && a[0] ? String(a[0]) : "toggle")
                        : (act || "toggle");
                    Profile.setTabletDisplayMode(tMode);
                    root.tabletModeRequested(Profile.tabletDisplayMode);
                }
                return true;
            }
            if (t === "workspace") {
                const wsSub = act || "next";
                if (wsSub === "focus") {
                    const wsId = (a.length > 0 && a[0] !== undefined && a[0] !== null && String(a[0]) !== "")
                        ? Number(a[0])
                        : 0;
                    root.workspaceActionRequested("focus", isNaN(wsId) ? 0 : wsId);
                } else {
                    root.workspaceActionRequested(wsSub, 0);
                }
                return true;
            }
            if (t === "gesture") {
                if (act === "swipe-h") {
                    const rawDir = (a.length > 0 && a[0] !== undefined && a[0] !== null)
                        ? String(a[0]).trim().toLowerCase()
                        : "next";
                    const dir = (rawDir === "prev") ? "prev" : "next";
                    root.gestureActionRequested("swipe-h", dir);
                    return true;
                }
                if (act === "home-3f" || act === "home3f") {
                    root.gestureActionRequested("home-3f", "");
                    return true;
                }
                return false;
            }
            if (t === "slideover") {
                let soArg = a.length > 0 && a[0] !== undefined && a[0] !== null ? String(a[0]) : "";
                if (act === "edge" && !soArg) soArg = "toggle";
                root.slideOverActionRequested(act || "toggle", soArg);
                return true;
            }
            if (t === "note") {
                const parts = [];
                for (let i = 0; i < a.length; i++) {
                    parts.push(String(a[i] === undefined || a[i] === null ? "" : a[i]));
                }
                root.noteActionRequested(act || "toggle", parts.join(" "));
                return true;
            }
            if (t === "display") {
                if (act === "extra-dim") {
                    root.displayExtraDimRequested(
                        a.length > 0 && a[0] ? String(a[0]) : "toggle",
                        a.length > 1 && a[1] !== undefined && a[1] !== null ? String(a[1]) : ""
                    );
                } else {
                    root.displayHzRequested(a.length > 0 && a[0] ? String(a[0]) : "cycle");
                }
                return true;
            }
            if (t === "power") {
                if (act === "charge-limit" || !act) {
                    root.powerChargeLimitRequested(
                        a.length > 0 && a[0] ? String(a[0]) : "toggle",
                        a.length > 1 && a[1] !== undefined && a[1] !== null ? String(a[1]) : ""
                    );
                    return true;
                }
                return false;
            }
            if (t === "lock") {
                if (act === "peek" || !act) {
                    const rawSec = (a.length > 0 && a[0] !== undefined && a[0] !== null && String(a[0]).trim() !== "")
                        ? Number(a[0])
                        : 0;
                    const sec = (isFinite(rawSec) && rawSec > 0) ? Math.round(rawSec) : 0;
                    root.lockPeekRequested(sec);
                    return true;
                }
                return false;
            }
            if (t === "sleep") {
                if (act === "user-wake") {
                    root.userWakeRequested();
                    return true;
                }
                return false;
            }
            return false;
        } finally {
            root._dispatchSkipGameModeGuard = prevSkip;
        }
    }

    // Convenience methods so internal surfaces can invoke the same IPC contract.
    function homeShow() { root.dispatch("home", "show", []); }
    function sessionLock() { root.dispatch("session", "lock", []); }
    function sessionLogout() { root.dispatch("session", "logout", []); }
    function dockAction(action) { root.dispatch("dock", action, []); }
    function barAction(action) { root.dispatch("bar", action, []); }
    function panelToggle(name) { root.dispatch("panel", "toggle", [name]); }
    function panelOpen(name, tab) { root.dispatch("panel", "open", [name, tab || ""]); }
    function panelClose(name) { root.dispatch("panel", "close", [name || ""]); }
    function settingsOpen(page) { root.dispatch("settings", "open", [page || ""]); }
    function settingsClose() { root.dispatch("settings", "close", []); }
    function settingsToggle(page) { root.dispatch("settings", "toggle", [page || ""]); }
    function launcherOpen(mode) { root.dispatch("launcher", "open", [mode || "apps"]); }
    function switcherAction(action) { root.dispatch("switcher", action, []); }
    function gestureSwipeH(direction) { root.dispatch("gesture", "swipe-h", [direction || "next"]); }
    function gestureHome3f() { root.dispatch("gesture", "home-3f", []); }

    IpcHandler {
        target: "panel"
        function toggle(name: string): void { root.dispatch("panel", "toggle", [name]); }
        function open(name: string, tab: string): void { root.dispatch("panel", "open", [name, tab]); }
        function close(name: string): void { root.dispatch("panel", "close", [name]); }
    }

    IpcHandler {
        target: "settings"
        function open(page: string): void { root.dispatch("settings", "open", [page || ""]); }
        function close(): void { root.dispatch("settings", "close", []); }
        function toggle(page: string): void { root.dispatch("settings", "toggle", [page || ""]); }
    }

    IpcHandler {
        target: "launcher"
        function open(mode: string): void { root.dispatch("launcher", "open", [mode || "apps"]); }
    }

    IpcHandler {
        target: "dock"
        function peek(): void { root.dispatch("dock", "peek", []); }
        function show(): void { root.dispatch("dock", "show", []); }
        function hide(): void { root.dispatch("dock", "hide", []); }
        function toggle(): void { root.dispatch("dock", "toggle", []); }
    }

    IpcHandler {
        target: "bar"
        function peek(): void { root.dispatch("bar", "peek", []); }
        function hide(): void { root.dispatch("bar", "hide", []); }
        function toggle(): void { root.dispatch("bar", "toggle", []); }
    }

    IpcHandler {
        target: "home"
        function show(): void { root.dispatch("home", "show", []); }
    }

    IpcHandler {
        target: "nav"
        function back(): void { root.dispatch("nav", "back", []); }
    }

    IpcHandler {
        target: "session"
        function lock(): void { root.dispatch("session", "lock", []); }
        function logout(): void { root.dispatch("session", "logout", []); }
        function menu(): void { root.dispatch("session", "menu", []); }
    }

    IpcHandler {
        target: "monitors"
        function on(): void { root.dispatch("monitors", "on", []); }
        function off(): void { root.dispatch("monitors", "off", []); }
        function toggle(): void { root.dispatch("monitors", "toggle", []); }
    }

    IpcHandler {
        target: "audio"
        function up(): void { root.dispatch("audio", "up", []); }
        function down(): void { root.dispatch("audio", "down", []); }
        function mute(): void { root.dispatch("audio", "mute", []); }
        function micMute(): void { root.dispatch("audio", "micMute", []); }
    }

    IpcHandler {
        target: "brightness"
        function up(): void { root.dispatch("brightness", "up", []); }
        function down(): void { root.dispatch("brightness", "down", []); }
    }

    IpcHandler {
        target: "media"
        function toggle(): void { root.dispatch("media", "toggle", []); }
        function next(): void { root.dispatch("media", "next", []); }
        function prev(): void { root.dispatch("media", "prev", []); }
    }

    IpcHandler {
        target: "recorder"
        function toggle(): void { root.dispatch("recorder", "toggle", []); }
    }

    IpcHandler {
        target: "screenshot"
        function region(): void { root.dispatch("screenshot", "region", []); }
        function annotate(): void { root.dispatch("screenshot", "annotate", []); }
        function fullscreen(): void { root.dispatch("screenshot", "fullscreen", []); }
        function previewDismiss(): void { root.dispatch("screenshot", "previewDismiss", []); }
    }

    IpcHandler {
        target: "switcher"
        function hold(): void { root.dispatch("switcher", "hold", []); }
        function next(): void { root.dispatch("switcher", "next", []); }
        function prev(): void { root.dispatch("switcher", "prev", []); }
        function confirm(): void { root.dispatch("switcher", "confirm", []); }
        function mruNext(): void { root.dispatch("switcher", "mruNext", []); }
        function mruPrev(): void { root.dispatch("switcher", "mruPrev", []); }
    }

    IpcHandler {
        target: "osk"
        function toggle(): void { root.dispatch("osk", "toggle", []); }
        function show(): void { root.dispatch("osk", "show", []); }
        function hide(): void { root.dispatch("osk", "hide", []); }
        function split(): void { root.dispatch("osk", "split", []); }
    }

    IpcHandler {
        target: "profile"
        function set(mode: string): void { root.dispatch("profile", "set", [mode]); }
    }

    IpcHandler {
        target: "theme"
        function toggle(): void { root.dispatch("theme", "toggle", []); }
        function dark(): void { root.dispatch("theme", "dark", []); }
        function light(): void { root.dispatch("theme", "light", []); }
    }

    IpcHandler {
        target: "window"
        function float(): void { root.dispatch("window", "float", []); }
        function maximize(): void { root.dispatch("window", "maximize", []); }
        function split(): void { root.dispatch("window", "split", []); }
        function splitRatio(ratio: string): void { root.dispatch("window", "splitRatio", [ratio || "cycle"]); }
        function splitSwap(): void { root.dispatch("window", "splitSwap", []); }
        function snapCorner(corner: string): void { root.dispatch("window", "snapCorner", [corner || "next"]); }
        function stash(): void { root.dispatch("window", "stash", []); }
        function unstash(): void { root.dispatch("window", "unstash", []); }
        function preview(zone: string): void { root.dispatch("window", "preview", [zone || "maximize"]); }
    }

    IpcHandler {
        target: "tablet"
        function mode(mode: string): void { root.dispatch("tablet", "mode", [mode]); }
        function gameMode(mode: string): void { root.dispatch("tablet", "gameMode", [mode || "toggle"]); }
    }

    IpcHandler {
        target: "workspace"
        function focus(id: int): void { root.dispatch("workspace", "focus", [id]); }
        function next(): void { root.dispatch("workspace", "next", []); }
        function prev(): void { root.dispatch("workspace", "prev", []); }
    }

    IpcHandler {
        target: "slideover"
        function toggle(): void { root.dispatch("slideover", "toggle", []); }
        function show(): void { root.dispatch("slideover", "show", []); }
        function hide(): void { root.dispatch("slideover", "hide", []); }
        function attach(address: string): void { root.dispatch("slideover", "attach", [address || ""]); }
        function detach(address: string): void { root.dispatch("slideover", "detach", [address || ""]); }
        function next(): void { root.dispatch("slideover", "next", []); }
        function prev(): void { root.dispatch("slideover", "prev", []); }
        function edge(side: string): void { root.dispatch("slideover", "edge", [side || "toggle"]); }
        function edgeSwipe(side: string): void { root.dispatch("slideover", "edgeSwipe", [side || ""]); }
    }

    IpcHandler {
        target: "gesture"
        function swipeH(direction: string): void { root.dispatch("gesture", "swipeH", [direction || "next"]); }
        function home3f(): void { root.dispatch("gesture", "home3f", []); }
    }

    IpcHandler {
        target: "note"
        function toggle(): void { root.dispatch("note", "toggle", []); }
        function open(): void { root.dispatch("note", "open", []); }
        function close(): void { root.dispatch("note", "close", []); }
        function append(text: string): void { root.dispatch("note", "append", [text || ""]); }
    }

    IpcHandler {
        target: "display"
        function hz(rateSpec: string): void { root.dispatch("display", "hz", [rateSpec || "cycle"]); }
        function extraDim(action: string, arg: string): void { root.dispatch("display", "extraDim", [action || "toggle", arg || ""]); }
    }

    IpcHandler {
        target: "power"
        function chargeLimit(action: string, arg: string): void { root.dispatch("power", "chargeLimit", [action || "toggle", arg || ""]); }
    }

    IpcHandler {
        target: "lock"
        function peek(seconds: string): void { root.dispatch("lock", "peek", [seconds || ""]); }
    }

    function handleSocketMessage(rawLine) {
        const line = String(rawLine === undefined || rawLine === null ? "" : rawLine).trim();
        if (line.length === 0) {
            return "{\"ok\":false,\"error\":\"empty request\"}";
        }
        let req = null;
        try {
            req = JSON.parse(line);
        } catch (e) {
            return "{\"ok\":false,\"error\":\"invalid json\"}";
        }
        if (!req || typeof req !== "object") {
            return "{\"ok\":false,\"error\":\"invalid request object\"}";
        }
        const target = String(req.target || "").trim();
        const action = String(req.action || "").trim();
        if (target.length === 0 || action.length === 0) {
            return "{\"ok\":false,\"error\":\"missing target or action\"}";
        }
        const args = (req.args && typeof req.args !== "string" && typeof req.args.length === "number")
            ? req.args
            : [];
        if (target.toLowerCase() === "debug") {
            if (!root.testIpcEnabled) {
                return "{\"ok\":false,\"error\":\"debug ipc disabled\"}";
            }
            const debugAct = root.normalizeAction(action);
            if (debugAct === "state" && typeof root.debugStateProvider === "function") {
                try {
                    const st = root.debugStateProvider();
                    if (st && typeof st === "object") {
                        st.ok = true;
                        return JSON.stringify(st);
                    }
                } catch (e) {
                    return JSON.stringify({ ok: false, error: "debug state failed: " + String(e) });
                }
            }
            if (debugAct === "layout" && typeof root.debugLayoutProvider === "function") {
                try {
                    const ly = root.debugLayoutProvider();
                    if (ly && typeof ly === "object") {
                        ly.ok = true;
                        return JSON.stringify(ly);
                    }
                } catch (e2) {
                    return JSON.stringify({ ok: false, error: "debug layout failed: " + String(e2) });
                }
            }
            return JSON.stringify({
                ok: false,
                error: "unknown debug action: " + action
            });
        }
        const ok = root.dispatch(target, action, args);
        if (ok) {
            return "{\"ok\":true}";
        }
        return JSON.stringify({
            ok: false,
            error: "unknown target or action: " + target + ":" + action
        });
    }

    SocketServer {
        id: ipcSocketServer
        active: root.socketEnabled && root.socketPath.length > 0
        path: root.socketPath
        handler: Component {
            Socket {
                id: clientSocket
                parser: SplitParser {
                    onRead: function(line) {
                        const resp = root.handleSocketMessage(line);
                        clientSocket.write(resp + "\n");
                        clientSocket.flush();
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "sleep"
        function userWake(): void { root.dispatch("sleep", "userWake", []); }
    }
}
