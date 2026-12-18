import QtQuick
import Quickshell.Io
import "../core"
import "../core/AttosJobsModel.js" as AttosJobsModel

// Polls Config.integrations.attosJobs.statusFile (/run/attos-jobs/status.json)
// every 2-3s, exposes running jobs & shutdown-hold state, auto-opens AttosJobsPanel
// once after loginGraceSec (20s) when preparingForShutdown && items.length > 0,
// and dispatches stop/pause/resume actions via attos-jobs CLI.
QtObject {
    id: root

    readonly property bool enabled: !(Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.enabled === false)
    readonly property string statusFile: (Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.statusFile)
        ? String(Config.integrations.attosJobs.statusFile)
        : "/run/attos-jobs/status.json"
    readonly property int pollIntervalMs: (Config.integrations && Config.integrations.attosJobs && typeof Config.integrations.attosJobs.pollIntervalMs === "number")
        ? Math.max(1000, Config.integrations.attosJobs.pollIntervalMs)
        : 2500
    readonly property int loginGraceSec: (Config.integrations && Config.integrations.attosJobs && typeof Config.integrations.attosJobs.loginGraceSec === "number")
        ? Config.integrations.attosJobs.loginGraceSec
        : 20
    readonly property string cliCommand: (Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.cliCommand)
        ? String(Config.integrations.attosJobs.cliCommand)
        : "attos-jobs"

    property bool available: false
    property string host: ""
    property bool preparingForShutdown: false
    property bool paused: false
    property int shutdownCountdownSec: 0
    property var items: []
    readonly property int count: Array.isArray(items) ? items.length : 0

    property var _graceState: AttosJobsModel.createGraceState(Date.now(), loginGraceSec)

    signal autoOpenRequested()
    signal actionCompleted(string action, int exitCode)

    Component.onCompleted: {
        _graceState = AttosJobsModel.createGraceState(Date.now(), loginGraceSec);
        if (enabled) pollNow();
    }

    function pollNow() {
        if (!enabled || !statusFile) return;
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", statusFile.indexOf("file://") === 0 ? statusFile : ("file://" + statusFile), false);
            xhr.send();
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText) {
                applyRawStatus(xhr.responseText, Date.now());
            } else {
                available = false;
                items = [];
                preparingForShutdown = false;
            }
        } catch (e) {
            available = false;
            items = [];
            preparingForShutdown = false;
        }
    }

    function applyRawStatus(rawJson, nowMs) {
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
        if (!jobId) return;
        _runCli(["stop", String(jobId)], "stop:" + jobId);
    }

    function stopAll() {
        _runCli(["stop", "--all"], "stop-all");
    }

    function pause() {
        _runCli(["pause"], "pause");
    }

    function resume() {
        _runCli(["resume"], "resume");
    }

    function _runCli(args, actionTag) {
        _lastAction = actionTag;
        cliProc.command = [cliCommand].concat(args);
        cliProc.running = true;
    }

    property string _lastAction: ""

    property Timer _pollTimer: Timer {
        interval: root.pollIntervalMs
        repeat: true
        running: root.enabled
        onTriggered: root.pollNow()
    }

    property Process _cliProc: Process {
        id: cliProc
        onExited: function(code, status) {
            root.actionCompleted(root._lastAction, code);
            root.pollNow();
        }
    }
}
