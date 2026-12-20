import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil

// Droidloom Android container/runtime integration verified against denialwm/droidloom:
// - User systemd unit: `droidloom.service` (configurable via `tablet.droidloom.unitName`),
//   companion `droidloom-applications.service`, CLI `droidloomctl start|stop`.
// - Exported .desktop files live in `~/.local/share/applications/droidloom-*.desktop`
//   with `Categories=X-Droidloom;` and `X-Droidloom-Managed=true` (plus optional
//   configurable `tablet.droidloom.desktopDir`, e.g. `~/.local/share/applications/droidloom`).
// - Forwarded Android notifications arrive on `org.freedesktop.Notifications` with
//   `desktop-entry` hint `"droidloom-<app_id>"` (and configurable `notificationAppPatterns`).
Scope {
    id: root

    property var appRegistry: null
    property var notificationService: null

    property bool running: false
    property bool busy: false
    property bool available: false
    property string statusText: "Stopped"
    property string _statusBuf: ""
    property bool _unitConfirmedAbsent: false

    readonly property bool enabled: !Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.enabled !== false
    readonly property bool shouldPoll: enabled && Profile.isTabletDevice && !_unitConfirmedAbsent
    readonly property string unitName: (Config.tablet && Config.tablet.droidloom && Config.tablet.droidloom.unitName)
        ? String(Config.tablet.droidloom.unitName)
        : "droidloom.service"
    readonly property string configuredDesktopDir: (Config.tablet && Config.tablet.droidloom && Config.tablet.droidloom.desktopDir)
        ? String(Config.tablet.droidloom.desktopDir)
        : ""
    readonly property var notificationAppPatterns: (Config.tablet && Config.tablet.droidloom && ListUtil.isListLike(Config.tablet.droidloom.notificationAppPatterns))
        ? ListUtil.toArray(Config.tablet.droidloom.notificationAppPatterns)
        : ["droidloom", "android"]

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

    function _resolveDesktopDir() {
        const raw = configuredDesktopDir;
        if (raw && raw.length > 0) {
            return Config.expandHome(raw);
        }
        // Fallback optional subdirectory in addition to standard ~/.local/share/applications/
        // (which Quickshell DesktopEntries already scans for droidloom-*.desktop).
        const fallback = Config.expandHome("~/.local/share/applications/droidloom");
        if (fallback.indexOf("~/") !== 0) return fallback;
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? (home + "/.local/share/applications/droidloom") : "";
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
        if (de.indexOf("droidloom-") === 0 || de.indexOf("droidloom") >= 0) {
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
        statusProc.running = true;
    }

    function start() {
        if (!enabled || actionProc.running) return;
        _unitConfirmedAbsent = false;
        busy = true;
        statusText = "Starting…";
        actionProc.command = [
            "sh", "-c",
            "if command -v droidloomctl >/dev/null 2>&1; then droidloomctl start; " +
            "else systemctl --user start \"$1\"; fi",
            "sh", unitName
        ];
        actionProc.running = true;
    }

    function stop() {
        if (!enabled || actionProc.running) return;
        _unitConfirmedAbsent = false;
        busy = true;
        statusText = "Stopping…";
        actionProc.command = [
            "sh", "-c",
            "if command -v droidloomctl >/dev/null 2>&1; then droidloomctl stop; " +
            "else systemctl --user stop \"$1\"; fi",
            "sh", unitName
        ];
        actionProc.running = true;
    }

    function toggle() {
        if (running) stop();
        else start();
    }

    onAppRegistryChanged: _syncHooks()
    onNotificationServiceChanged: _syncHooks()
    onConfiguredDesktopDirChanged: _syncHooks()
    onEnabledChanged: {
        _syncHooks();
        refreshStatus();
    }

    Component.onCompleted: {
        _syncHooks();
        refreshStatus();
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
}
