// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/AttosJobsModel.js" as AttosJobsModel

// Monitors Config.integrations.attosJobs.statusFile (/run/attos-jobs/status.json)
// when attosJobs is enabled, or falls back to systemd-logind ListInhibitors
// (via busctl / systemd-inhibit --list --json=short) when attosJobs is disabled.
QtObject {
    id: root

    readonly property bool enabled: !!(Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.enabled === true)
    readonly property bool inhibitorFallbackEnabled: !enabled && (!Config.integrations || !Config.integrations.inhibitors || Config.integrations.inhibitors.enabled !== false)
    readonly property string source: enabled ? "attos-jobs" : (inhibitorFallbackEnabled ? "systemd-inhibit" : "none")
    readonly property string statusFile: (Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.statusFile)
        ? String(Config.integrations.attosJobs.statusFile)
        : "/run/attos-jobs/status.json"
    readonly property int pollIntervalMs: (Config.integrations && Config.integrations.attosJobs && typeof Config.integrations.attosJobs.pollIntervalMs === "number")
        ? Math.max(1000, Config.integrations.attosJobs.pollIntervalMs)
        : 2500
    readonly property int inhibitorPollIntervalMs: Math.max(10000, pollIntervalMs)
    readonly property int loginGraceSec: (Config.integrations && Config.integrations.attosJobs && typeof Config.integrations.attosJobs.loginGraceSec === "number")
        ? Config.integrations.attosJobs.loginGraceSec
        : 20
    readonly property string cliCommand: (Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.cliCommand)
        ? String(Config.integrations.attosJobs.cliCommand)
        : "attos-jobs"

    property bool dpmsOff: false
    property var daemonClient: null
    readonly property bool _daemonConnected: !!(daemonClient && daemonClient.connected)
    property bool available: false
    property bool usingInhibitors: false
    property bool _inhibitorUnavailable: false
    property string _inhibitorBuf: ""
    property string _prepShutdownBuf: ""
    property string host: ""
    property bool preparingForShutdown: false
    property bool paused: false
    property int shutdownCountdownSec: 0
    property var items: []
    readonly property int count: ListUtil.isListLike(items) ? items.length : 0

    property var _graceState: AttosJobsModel.createGraceState(Date.now(), loginGraceSec)

    signal autoOpenRequested()
    signal actionCompleted(string action, int exitCode)

    onDpmsOffChanged: {
        if (!dpmsOff && (enabled || inhibitorFallbackEnabled)) {
            pollNow();
        }
    }

    Component.onCompleted: {
        _graceState = AttosJobsModel.createGraceState(Date.now(), loginGraceSec);
        if (!dpmsOff && (enabled || inhibitorFallbackEnabled)) pollNow();
    }

    function pollNow() {
        if (enabled) {
            usingInhibitors = false;
            if (!statusFile) return;
            statusFileView.reload();
            return;
        }
        if (inhibitorFallbackEnabled && !_inhibitorUnavailable) {
            if (_daemonConnected) {
                daemonClient.call("inhibitors.list", {}, function(ok, data) {
                    if (ok && data) {
                        root.applyInhibitorsJson(JSON.stringify(data.inhibitors || []), !!data.preparingForShutdown, Date.now());
                    }
                });
                return;
            }
            _pollInhibitors();
        } else {
            available = false;
            usingInhibitors = false;
            items = [];
            preparingForShutdown = false;
        }
    }

    function _pollInhibitors() {
        if (inhibitorProc.running) return;
        _inhibitorBuf = "";
        _prepShutdownBuf = "";
        inhibitorProc.command = [
            "sh", "-c",
            "if command -v busctl >/dev/null 2>&1; then " +
            "  busctl --system --json=short call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager ListInhibitors 2>/dev/null || exit 2; " +
            "  printf '\\n__PF_PREP__\\n'; " +
            "  busctl --system --json=short get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager PreparingForShutdown 2>/dev/null || printf '{}'; " +
            "elif command -v systemd-inhibit >/dev/null 2>&1; then " +
            "  systemd-inhibit --list --json=short 2>/dev/null || exit 2; " +
            "else " +
            "  exit 127; " +
            "fi"
        ];
        inhibitorProc.running = true;
    }

    function applyInhibitorsJson(rawJson, prepJsonOrBool, nowMs) {
        const prep = (typeof prepJsonOrBool === "boolean")
            ? prepJsonOrBool
            : AttosJobsModel.parsePreparingForShutdownJson(String(prepJsonOrBool || ""));
        const parsed = AttosJobsModel.parseInhibitorsJson(rawJson, prep);
        usingInhibitors = parsed.valid;
        available = parsed.valid;
        host = parsed.host;
        preparingForShutdown = parsed.preparingForShutdown;
        paused = false;
        shutdownCountdownSec = 0;
        items = parsed.items;

        const evalRes = AttosJobsModel.evaluateAutoOpen(_graceState, parsed, nowMs !== undefined ? nowMs : Date.now());
        _graceState = evalRes.state;
        if (evalRes.shouldOpen) {
            autoOpenRequested();
        }
    }

    function applyRawStatus(rawJson, nowMs) {
        usingInhibitors = false;
        const parsed = AttosJobsModel.parseStatusJson(rawJson);
        available = parsed.valid;
        host = parsed.host;
        preparingForShutdown = parsed.preparingForShutdown;
        paused = parsed.paused;
        shutdownCountdownSec = parsed.shutdownCountdownSec;
        items = parsed.items;

        const evalRes = AttosJobsModel.evaluateAutoOpen(_graceState, parsed, nowMs !== undefined ? nowMs : Date.now());
        _graceState = evalRes.state;
        if (evalRes.shouldOpen) {
            autoOpenRequested();
        }
    }

    function stopJob(jobId) {
        if (!enabled || !jobId) return;
        _runCli(["stop", String(jobId)], "stop:" + jobId);
    }

    function stopAll() {
        if (!enabled) return;
        _runCli(["stop", "--all"], "stop-all");
    }

    function pause() {
        if (!enabled) return;
        _runCli(["pause"], "pause");
    }

    function resume() {
        if (!enabled) return;
        _runCli(["resume"], "resume");
    }

    function _runCli(args, actionTag) {
        _lastAction = actionTag;
        cliProc.command = [cliCommand].concat(args);
        cliProc.running = true;
    }

    property string _lastAction: ""

    property FileView _statusFileView: FileView {
        id: statusFileView
        path: root.enabled ? root.statusFile : ""
        watchChanges: root.enabled && !root.dpmsOff
        printErrors: false
        onLoaded: {
            const raw = String(statusFileView.text() || "");
            if (raw.length > 0) {
                root.applyRawStatus(raw, Date.now());
            } else {
                root.available = false;
                root.items = [];
                root.preparingForShutdown = false;
            }
        }
        onLoadFailed: {
            root.available = false;
            root.items = [];
            root.preparingForShutdown = false;
        }
        onFileChanged: {
            if (root.enabled && !root.dpmsOff) {
                statusFileView.reload();
            }
        }
    }

    property Connections _daemonConn: Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "inhibitors" && !root.enabled && root.inhibitorFallbackEnabled && !root.dpmsOff && data) {
                root.applyInhibitorsJson(JSON.stringify(data.inhibitors || []), !!data.preparingForShutdown, Date.now());
            }
        }
    }

    property Timer _pollTimer: Timer {
        interval: root.inhibitorPollIntervalMs
        repeat: true
        running: !root.dpmsOff && !root.enabled && root.inhibitorFallbackEnabled && !root._inhibitorUnavailable && !root._daemonConnected
        onTriggered: root.pollNow()
    }

    property Process _inhibitorProc: Process {
        id: inhibitorProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "");
                const sep = "\n__PF_PREP__\n";
                const idx = raw.indexOf(sep);
                if (idx >= 0) {
                    root._inhibitorBuf = raw.slice(0, idx).trim();
                    root._prepShutdownBuf = raw.slice(idx + sep.length).trim();
                } else {
                    root._inhibitorBuf = raw.trim();
                    root._prepShutdownBuf = "";
                }
            }
        }
        onExited: function(code) {
            if (code === 127) {
                root._inhibitorUnavailable = true;
                root.usingInhibitors = false;
                root.available = false;
                root.items = [];
                return;
            }
            if (code === 0 && root._inhibitorBuf.length > 0) {
                root.applyInhibitorsJson(root._inhibitorBuf, root._prepShutdownBuf, Date.now());
            } else {
                root.available = false;
                root.usingInhibitors = false;
                root.items = [];
            }
        }
    }

    property Process _cliProc: Process {
        id: cliProc
        onExited: function(code, status) {
            root.actionCompleted(root._lastAction, code);
            root.pollNow();
        }
    }
}
