// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell.Io

// Shared periodic command queue, ticker, stdout collector, and action runner
// used by CustomBarModuleService and CustomTileService.
// Never spawns any process when specs is empty.
QtObject {
    id: root

    property var specs: ({})
    property bool dpmsOff: false
    property string pollCommandKey: "exec"
    property string actionCommandKey: "onClick"
    property int defaultIntervalSec: 10
    property int minIntervalSec: 2

    readonly property var itemNames: (specs && typeof specs === "object")
        ? Object.keys(specs)
        : []

    property var _lastRunMs: ({})
    property var _pollQueue: []
    property string _activeName: ""
    property string _activeStdout: ""
    property string _actionTargetName: ""

    signal pollFinished(string name, int exitCode, string stdoutText)
    signal actionStarted(string name)
    signal actionFinished(string name, int exitCode)
    signal cleared()

    onItemNamesChanged: {
        if (itemNames.length === 0) {
            _pollQueue = [];
            cleared();
            return;
        }
        refreshAll();
    }

    Component.onCompleted: {
        if (itemNames.length > 0) {
            refreshAll();
        }
    }

    function refreshAll() {
        const names = itemNames;
        if (!names || names.length === 0) return;
        for (let i = 0; i < names.length; i++) {
            enqueue(names[i]);
        }
        _pumpQueue();
    }

    function enqueue(name) {
        const key = String(name || "");
        if (key.length === 0) return;
        if (_activeName === key) return;
        if (_pollQueue.indexOf(key) !== -1) return;
        const next = _pollQueue.slice();
        next.push(key);
        _pollQueue = next;
    }

    function runAction(name) {
        const key = String(name || "");
        const spec = (specs && specs[key]) ? specs[key] : null;
        const cmd = spec ? spec[actionCommandKey] : "";
        if (!spec || !cmd || String(cmd).trim().length === 0) return false;
        if (_actionProc.running) return false;
        _actionTargetName = key;
        actionStarted(key);
        _actionProc.command = ["sh", "-c", String(cmd)];
        _actionProc.running = true;
        return true;
    }

    function _tick() {
        const names = itemNames;
        if (!names || names.length === 0) return;
        const now = Date.now();
        for (let i = 0; i < names.length; i++) {
            const name = names[i];
            const spec = specs[name];
            const cmd = spec ? spec[pollCommandKey] : "";
            if (!spec || !cmd || String(cmd).trim().length === 0) continue;
            const intervalSec = (typeof spec.intervalSec === "number" && !isNaN(spec.intervalSec))
                ? Math.max(minIntervalSec, spec.intervalSec)
                : defaultIntervalSec;
            const last = _lastRunMs[name] || 0;
            if (now - last >= intervalSec * 1000) {
                enqueue(name);
            }
        }
        _pumpQueue();
    }

    function _pumpQueue() {
        if (_pollProc.running || _pollQueue.length === 0) return;
        const nextQueue = _pollQueue.slice();
        const name = nextQueue.shift();
        _pollQueue = nextQueue;

        const spec = specs ? specs[name] : null;
        const cmd = spec ? spec[pollCommandKey] : "";
        if (!spec || !cmd || String(cmd).trim().length === 0) {
            _pumpQueue();
            return;
        }

        _activeName = name;
        _activeStdout = "";
        _lastRunMs[name] = Date.now();
        _pollProc.command = ["sh", "-c", String(cmd)];
        _pollProc.running = true;
    }

    function _finishPoll(code) {
        const name = _activeName;
        const raw = _activeStdout;
        _activeName = "";
        _activeStdout = "";

        if (name.length > 0 && specs && specs[name]) {
            pollFinished(name, code, raw);
        }
        _pumpQueue();
    }

    property Timer _tickTimer: Timer {
        interval: 1000
        repeat: true
        running: root.itemNames.length > 0 && !root.dpmsOff
        onTriggered: root._tick()
    }

    property Process _pollProc: Process {
        stdout: StdioCollector {
            onStreamFinished: root._activeStdout = text
        }
        onExited: function(code, status) {
            root._finishPoll(code);
        }
    }

    property Process _actionProc: Process {
        onExited: function(code, status) {
            const target = root._actionTargetName;
            root._actionTargetName = "";
            if (target.length > 0) {
                root.actionFinished(target, code);
                root.enqueue(target);
                root._pumpQueue();
            }
        }
    }
}
