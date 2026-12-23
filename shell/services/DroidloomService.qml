// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil

// Android container/runtime integration supporting Waydroid (default) and Droidloom:
// - Waydroid: system unit `waydroid-container.service`, CLI `waydroid session start|stop`,
//   exported .desktop entries `~/.local/share/applications/waydroid.*.desktop` (`X-WayDroid-App`),
//   and package removal via `waydroid app remove <pkg>`.
// - Droidloom (backwards-compatible via `tablet.droidloom.*` or `tablet.android.provider = "droidloom"`):
//   user unit `droidloom.service`, CLI `droidloomctl start|stop`,
//   `~/.local/share/applications/droidloom-*.desktop` (`X-Droidloom-Managed=true`),
//   and uninstall helper `pale-flint-droidloom-uninstall <pkg>`.
Scope {
    id: root

    property var appRegistry: null
    property var notificationService: null

    property bool running: false
    property bool busy: false
    property bool available: false
    property bool uninstallBusy: false
    property string lastUninstallError: ""
    property string statusText: "Stopped"
    property string _statusBuf: ""
    property string _uninstallAppId: ""
    property string _uninstallStdout: ""
    property string _uninstallStderr: ""
    property bool _unitConfirmedAbsent: false
    property bool suspended: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)

    readonly property bool _androidCfgEnabled: !!(Config.tablet && Config.tablet.android && Config.tablet.android.enable === true)
    readonly property bool _droidloomCfgEnabled: !!(Config.tablet && Config.tablet.droidloom && Config.tablet.droidloom.enabled === true)
    readonly property string provider: {
        if (_androidCfgEnabled) {
            return (String(Config.tablet.android.provider || "waydroid").toLowerCase() === "droidloom")
                ? "droidloom"
                : "waydroid";
        }
        if (_droidloomCfgEnabled) {
            return "droidloom";
        }
        const raw = (Config.tablet && Config.tablet.android && Config.tablet.android.provider)
            ? String(Config.tablet.android.provider).toLowerCase()
            : "waydroid";
        return raw === "droidloom" ? "droidloom" : "waydroid";
    }
    readonly property bool enabled: _androidCfgEnabled || _droidloomCfgEnabled
    readonly property bool shouldPoll: enabled && Profile.isTabletDevice && !_unitConfirmedAbsent && !suspended && !_daemonConnected
    readonly property string unitName: {
        if (_androidCfgEnabled && Config.tablet.android.unitName) {
            return String(Config.tablet.android.unitName);
        }
        if (provider === "droidloom") {
            return (Config.tablet && Config.tablet.droidloom && Config.tablet.droidloom.unitName)
                ? String(Config.tablet.droidloom.unitName)
                : "droidloom.service";
        }
        return "waydroid-container.service";
    }
    readonly property string configuredDesktopDir: {
        if (_androidCfgEnabled && Config.tablet.android.desktopDir) {
            return String(Config.tablet.android.desktopDir);
        }
        if (Config.tablet && Config.tablet.droidloom && Config.tablet.droidloom.desktopDir) {
            return String(Config.tablet.droidloom.desktopDir);
        }
        return "";
    }
    readonly property var notificationAppPatterns: {
        if (_androidCfgEnabled && Config.tablet.android && ListUtil.isListLike(Config.tablet.android.notificationAppPatterns)) {
            const arr = ListUtil.toArray(Config.tablet.android.notificationAppPatterns);
            if (arr.length > 0) return arr;
        }
        if (provider === "droidloom" && Config.tablet && Config.tablet.droidloom && ListUtil.isListLike(Config.tablet.droidloom.notificationAppPatterns)) {
            return ListUtil.toArray(Config.tablet.droidloom.notificationAppPatterns);
        }
        return provider === "droidloom" ? ["droidloom", "android"] : ["waydroid", "android"];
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
        // (which Quickshell DesktopEntries already scans for waydroid.*.desktop and droidloom-*.desktop).
        const sub = (provider === "droidloom") ? "droidloom" : "waydroid";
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
        if (de.indexOf("droidloom-") === 0 || de.indexOf("droidloom") >= 0
                || de.indexOf("waydroid.") === 0 || de.indexOf("waydroid-") === 0 || de.indexOf("waydroid") >= 0) {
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

    function refreshStatus(force) {
        if (!enabled || (!force && (!Profile.isTabletDevice || _unitConfirmedAbsent)) || statusProc.running) return;
        _statusBuf = "";
        if (provider === "waydroid") {
            statusProc.command = [
                "sh", "-c",
                "if systemctl cat \"$1\" >/dev/null 2>&1; then " +
                "  state=$(systemctl is-active \"$1\" 2>/dev/null || true); " +
                "  printf 'available\\t%s\\n' \"$state\"; " +
                "elif command -v waydroid >/dev/null 2>&1; then " +
                "  if waydroid status 2>/dev/null | grep -qi \"RUNNING\"; then " +
                "    printf 'available\\tactive\\n'; " +
                "  else " +
                "    printf 'available\\tinactive\\n'; " +
                "  fi; " +
                "else " +
                "  printf 'unavailable\\tinactive\\n'; " +
                "fi",
                "sh", unitName
            ];
        } else {
            statusProc.command = [
                "sh", "-c",
                "if systemctl --user cat \"$1\" >/dev/null 2>&1; then " +
                "  state=$(systemctl --user is-active \"$1\" 2>/dev/null || true); " +
                "  printf 'available\\t%s\\n' \"$state\"; " +
                "elif command -v droidloomctl >/dev/null 2>&1; then " +
                "  printf 'available\\tinactive\\n'; " +
                "else " +
                "  printf 'unavailable\\tinactive\\n'; " +
                "fi",
                "sh", unitName
            ];
        }
        statusProc.running = true;
    }

    function start() {
        if (!enabled || actionProc.running) return;
        _unitConfirmedAbsent = false;
        busy = true;
        statusText = "Starting…";
        if (provider === "waydroid") {
            actionProc.command = [
                "sh", "-c",
                "if command -v waydroid >/dev/null 2>&1; then waydroid session start; " +
                "else systemctl start \"$1\"; fi",
                "sh", unitName
            ];
        } else {
            actionProc.command = [
                "sh", "-c",
                "if command -v droidloomctl >/dev/null 2>&1; then droidloomctl start; " +
                "else systemctl --user start \"$1\"; fi",
                "sh", unitName
            ];
        }
        actionProc.running = true;
    }

    function stop() {
        if (!enabled || actionProc.running) return;
        _unitConfirmedAbsent = false;
        busy = true;
        statusText = "Stopping…";
        if (provider === "waydroid") {
            actionProc.command = [
                "sh", "-c",
                "if command -v waydroid >/dev/null 2>&1; then waydroid session stop; " +
                "else systemctl stop \"$1\"; fi",
                "sh", unitName
            ];
        } else {
            actionProc.command = [
                "sh", "-c",
                "if command -v droidloomctl >/dev/null 2>&1; then droidloomctl stop; " +
                "else systemctl --user stop \"$1\"; fi",
                "sh", unitName
            ];
        }
        actionProc.running = true;
    }

    function toggle() {
        if (running) stop();
        else start();
    }

    function resolveAndroidPackage(appEntry) {
        if (!appEntry || !appEntry.isAndroid) return "";
        const directPkg = String(appEntry.androidPackage || "").trim();
        if (directPkg.length > 0) return directPkg;
        const appId = String(appEntry.id || "").trim();
        const lowerId = appId.toLowerCase();
        if (lowerId.indexOf("droidloom-") === 0) {
            return appId.slice("droidloom-".length).trim();
        }
        if (lowerId.indexOf("waydroid.") === 0) {
            return appId.slice("waydroid.".length).trim();
        }
        return "";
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
        if (provider === "waydroid" || appId.toLowerCase().indexOf("waydroid.") === 0) {
            uninstallProc.command = ["waydroid", "app", "remove", pkg];
        } else {
            uninstallProc.command = ["pale-flint-droidloom-uninstall", pkg];
        }
        uninstallProc.running = true;
        return true;
    }

    onAppRegistryChanged: _syncHooks()
    onNotificationServiceChanged: _syncHooks()
    onConfiguredDesktopDirChanged: _syncHooks()
    onProviderChanged: {
        _unitConfirmedAbsent = false;
        _syncHooks();
        if (enabled && !suspended) {
            refreshStatus(true);
        }
    }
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
        root.available = !!data.available;
        root._unitConfirmedAbsent = !root.available;
        const active = !!data.running;
        const changed = (root.running !== active);
        root.running = active;
        root.statusText = active ? "Running" : (root.available ? "Stopped" : "Not installed");
        if (changed) {
            root.statusChanged(active);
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
                    scope: root.provider === "waydroid" ? "system" : "user"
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
        stdout: SplitParser {
            onRead: function(line) {
                root._statusBuf = String(line || "").trim();
            }
        }
        onExited: function() {
            const parts = root._statusBuf.split("\t");
            root.available = (parts[0] === "available");
            if (parts[0] === "unavailable") {
                root._unitConfirmedAbsent = true;
            } else if (root.available) {
                root._unitConfirmedAbsent = false;
            }
            const active = (parts[1] === "active" || parts[1] === "activating");
            const changed = (root.running !== active);
            root.running = active;
            root.statusText = active ? "Running" : (root.available ? "Stopped" : "Not installed");
            if (changed) {
                root.statusChanged(active);
            }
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
