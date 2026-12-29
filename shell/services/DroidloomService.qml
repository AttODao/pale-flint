// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil

// Waydroid-native Android integration backed by the `pale-flint-android-ctl` helper:
// - system unit `waydroid-container.service`, watched through the daemon `systemd` topic,
// - status/start/stop/set-display/launch/remove via `pale-flint-android-ctl`
//   (fallbacks: `waydroid status`, `waydroid session start|stop`, `waydroid app launch|remove`),
// - exported .desktop entries `~/.local/share/applications/waydroid.*.desktop` (`X-WayDroid-App`).
Scope {
    id: root

    property var appRegistry: null
    property var notificationService: null

    // Waydroid status surface. `running` mirrors the Waydroid session state.
    property bool sessionRunning: false
    property bool containerRunning: false
    property bool initialized: false
    readonly property bool running: sessionRunning
    property bool busy: false
    property bool available: false
    property bool uninstallBusy: false
    property string lastUninstallError: ""
    property string statusText: "Stopped"
    property string displayPreset: root.configuredDisplayPreset
    property int displayWidth: 0
    property int displayHeight: 0
    property string _statusBuf: ""
    property string _uninstallAppId: ""
    property string _uninstallStdout: ""
    property string _uninstallStderr: ""
    property bool _unitConfirmedAbsent: false
    property bool suspended: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)

    readonly property var _androidCfg: (Config.mergedData && Config.tablet && Config.tablet.android && typeof Config.tablet.android === "object")
        ? Config.tablet.android
        : null
    readonly property bool _androidCfgEnabled: !!(_androidCfg && _androidCfg.enable === true)
    readonly property string provider: "waydroid"
    readonly property bool enabled: _androidCfgEnabled
    readonly property bool shouldPoll: enabled && Profile.isTabletDevice && !_unitConfirmedAbsent && !suspended && !_daemonConnected
    readonly property string unitName: (_androidCfg && _androidCfg.enable === true && _androidCfg.unitName)
        ? String(_androidCfg.unitName)
        : "waydroid-container.service"
    readonly property string configuredDesktopDir: (_androidCfg && _androidCfg.enable === true && _androidCfg.desktopDir)
        ? String(_androidCfg.desktopDir)
        : ""
    readonly property bool multiWindows: !!(_androidCfg && _androidCfg.enable === true && _androidCfg.multiWindows === true)
    readonly property string configuredDisplayPreset: {
        const cfg = root._androidCfg;
        if (cfg && cfg.enable === true) {
            const p = String(cfg.displayPreset || "").trim();
            if (p.length > 0) return p;
        }
        return "native";
    }
    readonly property int configuredDisplayWidth: (_androidCfg && _androidCfg.enable === true)
        ? Math.max(0, Math.round(Number(_androidCfg.displayWidth) || 0))
        : 0
    readonly property int configuredDisplayHeight: (_androidCfg && _androidCfg.enable === true)
        ? Math.max(0, Math.round(Number(_androidCfg.displayHeight) || 0))
        : 0
    readonly property var notificationAppPatterns: {
        const cfg = root._androidCfg;
        if (cfg && cfg.enable === true && ListUtil.isListLike(cfg.notificationAppPatterns)) {
            const arr = ListUtil.toArray(cfg.notificationAppPatterns);
            if (arr.length > 0) return arr;
        }
        return ["waydroid", "android"];
    }

    readonly property var androidApps: {
        const list = (appRegistry && ListUtil.isListLike(appRegistry.apps)) ? ListUtil.toArray(appRegistry.apps) : [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isAndroid) {
                out.push(list[i]);
            }
        }
        return out;
    }

    signal statusChanged(bool isRunning)
    signal uninstallFinished(string appId, bool ok, string message)

    function _resolveDesktopDir() {
        const raw = configuredDesktopDir;
        if (raw && raw.length > 0) {
            return Config.expandHome(raw);
        }
        // Fallback optional subdirectory in addition to standard ~/.local/share/applications/
        // (which Quickshell DesktopEntries already scans for waydroid.*.desktop).
        const sub = "waydroid";
        const fallback = Config.expandHome("~/.local/share/applications/" + sub);
        if (fallback.indexOf("~/") !== 0) return fallback;
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? (home + "/.local/share/applications/" + sub) : "";
    }

    function _syncHooks() {
        if (appRegistry) {
            const extraDir = _resolveDesktopDir();
            appRegistry.extraDesktopDirs = (enabled && extraDir.length > 0) ? [extraDir] : [];
        }
        if (notificationService) {
            notificationService.isAndroidResolver = function(entry) {
                return root.isAndroidNotification(entry);
            };
            notificationService.badgeKeyResolver = function(entry) {
                return root.resolveBadgeKey(entry);
            };
        }
    }

    function isAndroidNotification(entry) {
        if (!entry) return false;
        const de = String(entry.desktopEntry || "").toLowerCase();
        if (de.indexOf("waydroid.") === 0 || de.indexOf("waydroid-") === 0 || de.indexOf("waydroid") >= 0) {
            return true;
        }
        const appName = String(entry.appName || "").toLowerCase();
        const appId = String(entry.appId || "").toLowerCase();
        const patterns = notificationAppPatterns;
        for (let i = 0; i < patterns.length; i++) {
            const p = String(patterns[i] || "").trim().toLowerCase();
            if (p.length > 0 && (de.indexOf(p) >= 0 || appName.indexOf(p) >= 0 || appId.indexOf(p) >= 0)) {
                return true;
            }
        }
        const apps = androidApps;
        for (let j = 0; j < apps.length; j++) {
            const a = apps[j];
            if (!a) continue;
            const aid = String(a.id || "").toLowerCase();
            const aname = String(a.name || "").toLowerCase();
            if ((de && de === aid) || (appName && aname && appName === aname)) {
                return true;
            }
        }
        return false;
    }

    function resolveBadgeKey(entry) {
        if (!entry) return "";
        const de = String(entry.desktopEntry || "").trim();
        if (de.length > 0) return de.toLowerCase();
        return String(entry.appId || entry.appName || "").toLowerCase();
    }

    function _pickBool(obj, keys, fallback) {
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (obj && typeof obj[k] === "boolean") return obj[k];
        }
        return fallback;
    }

    function _pickString(obj, keys, fallback) {
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (obj && obj[k] !== undefined && obj[k] !== null) {
                const s = String(obj[k]).trim();
                if (s.length > 0) return s;
            }
        }
        return fallback;
    }

    function _pickInt(obj, keys, fallback) {
        if (!obj) return fallback;
        for (let i = 0; i < keys.length; i++) {
            const n = Number(obj[keys[i]]);
            if (isFinite(n) && n >= 0) return Math.round(n);
        }
        return fallback;
    }

    function _applyStatusJson(raw) {
        const text = String(raw || "").trim();
        let data = null;
        if (text.length > 0) {
            try {
                data = JSON.parse(text);
            } catch (e) {
                data = null;
            }
        }
        if (!data || typeof data !== "object") {
            // Legacy tab-separated fallback: "available\tactive"
            const parts = text.split("\t");
            if (parts.length >= 2) {
                const active = (parts[1] === "active" || parts[1] === "activating");
                data = {
                    available: parts[0] === "available",
                    sessionRunning: active,
                    containerRunning: active
                };
            } else {
                data = { available: false, sessionRunning: false, containerRunning: false };
            }
        }

        const nextAvailable = _pickBool(data, ["available", "installed", "present"], false);
        const nextSession = _pickBool(data, ["sessionRunning", "session_running", "session"], false);
        const nextContainer = _pickBool(data, ["containerRunning", "container_running", "container"], nextSession);

        root.available = nextAvailable;
        root._unitConfirmedAbsent = !nextAvailable;
        root.sessionRunning = nextSession;
        root.containerRunning = nextContainer;
        root.initialized = _pickBool(data, ["initialized", "initDone", "booted"], nextSession && nextContainer);
        root.displayPreset = _pickString(data, ["displayPreset", "display_preset", "preset"], root.configuredDisplayPreset);
        root.displayWidth = _pickInt(data, ["displayWidth", "display_width", "width"], root.configuredDisplayWidth);
        root.displayHeight = _pickInt(data, ["displayHeight", "display_height", "height"], root.configuredDisplayHeight);
        root.statusText = _pickString(
            data,
            ["statusText", "status_text", "status"],
            nextSession ? "Running" : (nextAvailable ? "Stopped" : "Not installed")
        );
    }

    function refreshStatus(force) {
        if (!enabled || (!force && (!Profile.isTabletDevice || _unitConfirmedAbsent)) || statusProc.running) return;
        _statusBuf = "";
        statusProc.command = [
            "sh", "-c",
            "if command -v pale-flint-android-ctl >/dev/null 2>&1; then " +
            "  pale-flint-android-ctl status --json; " +
            "elif command -v waydroid >/dev/null 2>&1; then " +
            "  if waydroid status 2>/dev/null | grep -qi \"RUNNING\"; then " +
            "    printf '%s\\n' '{\"available\":true,\"sessionRunning\":true,\"containerRunning\":true,\"initialized\":true,\"statusText\":\"Running\"}'; " +
            "  else " +
            "    printf '%s\\n' '{\"available\":true,\"sessionRunning\":false,\"containerRunning\":false,\"initialized\":false,\"statusText\":\"Stopped\"}'; " +
            "  fi; " +
            "else " +
            "  printf '%s\\n' '{\"available\":false,\"sessionRunning\":false,\"containerRunning\":false,\"initialized\":false,\"statusText\":\"Not installed\"}'; " +
            "fi"
        ];
        statusProc.running = true;
    }

    function start() {
        if (!enabled || actionProc.running) return;
        _unitConfirmedAbsent = false;
        busy = true;
        statusText = "Starting…";
        const args = ["start"];
        args.push(multiWindows ? "--multi-windows" : "--no-multi-windows");
        const preset = configuredDisplayPreset;
        if (preset.length > 0) {
            args.push("--display-preset", preset);
        }
        if (configuredDisplayWidth > 0 && configuredDisplayHeight > 0) {
            args.push("--width", String(configuredDisplayWidth));
            args.push("--height", String(configuredDisplayHeight));
        }
        actionProc.command = [
            "sh", "-c",
            "if command -v pale-flint-android-ctl >/dev/null 2>&1; then " +
            "  exec pale-flint-android-ctl \"$@\"; " +
            "fi; " +
            "waydroid session start",
            "sh"
        ].concat(args);
        actionProc.running = true;
    }

    function stop() {
        if (!enabled || actionProc.running) return;
        _unitConfirmedAbsent = false;
        busy = true;
        statusText = "Stopping…";
        actionProc.command = [
            "sh", "-c",
            "if command -v pale-flint-android-ctl >/dev/null 2>&1; then " +
            "  exec pale-flint-android-ctl stop; " +
            "fi; " +
            "waydroid session stop",
            "sh"
        ];
        actionProc.running = true;
    }

    function setDisplayPreset(preset) {
        const p = String(preset || "").trim();
        if (!enabled || actionProc.running) return false;
        if (!p || p.charAt(0) === "-" || p.length > 64 || !/^[A-Za-z0-9._-]+$/.test(p)) return false;
        busy = true;
        statusText = "Applying display preset…";
        displayPreset = p;
        actionProc.command = [
            "sh", "-c",
            "if command -v pale-flint-android-ctl >/dev/null 2>&1; then " +
            "  exec pale-flint-android-ctl set-display \"$1\"; " +
            "fi",
            "sh", p
        ];
        actionProc.running = true;
        return true;
    }

    function toggle() {
        if (running) stop();
        else start();
    }

    function resolveAndroidPackage(appEntry) {
        if (!appEntry || !appEntry.isAndroid) return "";
        const directPkg = String(appEntry.androidPackage || "").trim();
        if (directPkg.length > 0) return directPkg;
        const candidates = [
            String(appEntry.id || "").trim(),
            String(appEntry.startupWMClass || "").trim(),
            String(appEntry.appId || "").trim()
        ];
        for (let i = 0; i < candidates.length; i++) {
            const raw = candidates[i];
            const lower = raw.toLowerCase();
            if (lower.indexOf("waydroid.") === 0) {
                return raw.slice("waydroid.".length).trim();
            }
            if (lower.indexOf("waydroid-") === 0) {
                return raw.slice("waydroid-".length).trim();
            }
        }
        return "";
    }

    function launchApp(appEntry) {
        if (!enabled || launchProc.running) return false;
        const pkg = resolveAndroidPackage(appEntry);
        if (!pkg || pkg.charAt(0) === "-" || pkg.length > 255 || !/^[A-Za-z0-9._-]+$/.test(pkg)) {
            return false;
        }
        launchProc.command = [
            "sh", "-c",
            "if command -v pale-flint-android-ctl >/dev/null 2>&1; then " +
            "  exec pale-flint-android-ctl launch \"$1\"; " +
            "fi; " +
            "waydroid app launch \"$1\"",
            "sh", pkg
        ];
        launchProc.running = true;
        return true;
    }

    function clearUninstallError() {
        lastUninstallError = "";
    }

    function uninstallApp(appEntry) {
        const appId = (appEntry && appEntry.id) ? String(appEntry.id) : "";
        if (!appEntry || !appEntry.isAndroid) {
            const msg = "Only Android container apps can be uninstalled.";
            lastUninstallError = msg;
            uninstallFinished(appId, false, msg);
            return false;
        }
        if (uninstallBusy || uninstallProc.running) {
            return false;
        }
        const pkg = resolveAndroidPackage(appEntry);
        if (!pkg || pkg.charAt(0) === "-" || pkg.length > 255 || !/^[A-Za-z0-9._-]+$/.test(pkg)) {
            const errMsg = "Missing or invalid Android package name.";
            lastUninstallError = errMsg;
            uninstallFinished(appId, false, errMsg);
            return false;
        }
        lastUninstallError = "";
        _uninstallStdout = "";
        _uninstallStderr = "";
        _uninstallAppId = appId;
        uninstallBusy = true;
        uninstallProc.command = [
            "sh", "-c",
            "if command -v pale-flint-android-ctl >/dev/null 2>&1; then " +
            "  exec pale-flint-android-ctl remove \"$1\"; " +
            "fi; " +
            "waydroid app remove \"$1\"",
            "sh", pkg
        ];
        uninstallProc.running = true;
        return true;
    }

    onRunningChanged: statusChanged(running)
    onAppRegistryChanged: _syncHooks()
    onNotificationServiceChanged: _syncHooks()
    onConfiguredDesktopDirChanged: _syncHooks()
    onSuspendedChanged: {
        if (!suspended && enabled) {
            refreshStatus(true);
        }
    }

    onEnabledChanged: {
        _syncHooks();
        if (enabled && !suspended) {
            refreshStatus();
        }
    }

    Component.onCompleted: {
        _syncHooks();
        if (!suspended) {
            refreshStatus();
        }
    }

    function applyDaemonUnitStatus(data) {
        if (!data || typeof data !== "object") return;
        if (String(data.unit || "") !== root.unitName) return;
        const nextAvailable = !!data.available;
        const nextContainer = !!data.running;
        const changed = (root.available !== nextAvailable) || (root.containerRunning !== nextContainer);
        root.available = nextAvailable;
        root._unitConfirmedAbsent = !nextAvailable;
        root.containerRunning = nextContainer;
        if (changed) {
            root.refreshStatus(true);
        }
    }

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "systemd" && root.enabled) {
                root.applyDaemonUnitStatus(data);
            }
        }
        function onConnectedChangedTo(isConnected) {
            if (isConnected && root.enabled && !root.suspended) {
                root.daemonClient.call("systemd.watch", {
                    unit: root.unitName,
                    scope: "system"
                }, function(ok, data) {
                    if (ok && data) root.applyDaemonUnitStatus(data);
                });
            }
        }
    }

    Timer {
        interval: 15000
        repeat: true
        running: root.shouldPoll
        onTriggered: root.refreshStatus(false)
    }

    Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: {
                root._statusBuf = String(text || "");
            }
        }
        onExited: function() {
            root._applyStatusJson(root._statusBuf);
        }
    }

    Process {
        id: actionProc
        onExited: function() {
            root.busy = false;
            root.refreshStatus(true);
            if (root.appRegistry) {
                root.appRegistry.refreshExtraApps();
            }
        }
    }

    Process {
        id: launchProc
        onExited: function() {
            root.refreshStatus(true);
        }
    }

    Process {
        id: uninstallProc
        stdout: SplitParser {
            onRead: function(line) {
                const text = String(line || "").trim();
                if (!text) return;
                root._uninstallStdout = root._uninstallStdout.length > 0
                    ? (root._uninstallStdout + "\n" + text)
                    : text;
            }
        }
        stderr: SplitParser {
            onRead: function(line) {
                const text = String(line || "").trim();
                if (!text) return;
                root._uninstallStderr = root._uninstallStderr.length > 0
                    ? (root._uninstallStderr + "\n" + text)
                    : text;
            }
        }
        onExited: function(exitCode) {
            const appId = root._uninstallAppId;
            const outMsg = root._uninstallStdout.trim();
            const errMsg = root._uninstallStderr.trim();
            root._uninstallAppId = "";
            root._uninstallStdout = "";
            root._uninstallStderr = "";
            root.uninstallBusy = false;
            if (exitCode === 0) {
                root.lastUninstallError = "";
                if (root.appRegistry && typeof root.appRegistry.refreshExtraApps === "function") {
                    root.appRegistry.refreshExtraApps();
                }
                root.uninstallFinished(appId, true, outMsg || "Uninstalled.");
            } else {
                const failure = errMsg || outMsg || ("Uninstall failed (exit " + exitCode + ").");
                root.lastUninstallError = failure;
                root.uninstallFinished(appId, false, failure);
            }
        }
    }
}
