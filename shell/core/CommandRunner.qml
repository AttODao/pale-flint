// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell.Io
import "ListUtil.js" as ListUtil

// Reusable Process-based command runner supporting:
// - enqueue(argv, onDone): FIFO queue, never drops concurrent commands.
// - coalesce(argv, onDone): keeps only the latest pending command while one runs.
// - per-invocation stdout capture via StdioCollector.
// onDone signature: function(exitCode, stdoutText, exitStatus)
QtObject {
    id: root

    property var _queue: []
    property var _coalesced: null
    property var _activeJob: null
    property string _activeStdout: ""

    readonly property bool busy: proc.running || _activeJob !== null
    readonly property int pendingCount: _queue.length + (_coalesced ? 1 : 0)

    function _normalizeArgv(argv) {
        if (!ListUtil.isListLike(argv)) return [];
        const out = [];
        for (let i = 0; i < argv.length; i++) {
            if (argv[i] !== undefined && argv[i] !== null) {
                out.push(String(argv[i]));
            }
        }
        return out;
    }

    function enqueue(argv, onDone) {
        const cmd = _normalizeArgv(argv);
        if (cmd.length === 0) return false;
        const next = _queue.slice();
        next.push({
            argv: cmd,
            onDone: (typeof onDone === "function") ? onDone : null
        });
        _queue = next;
        _pump();
        return true;
    }

    function coalesce(argv, onDone) {
        const cmd = _normalizeArgv(argv);
        if (cmd.length === 0) return false;
        _coalesced = {
            argv: cmd,
            onDone: (typeof onDone === "function") ? onDone : null
        };
        _pump();
        return true;
    }

    function clearPending() {
        _queue = [];
        _coalesced = null;
    }

    function _pump() {
        if (proc.running || _activeJob !== null) return;
        let job = null;
        if (_queue.length > 0) {
            const next = _queue.slice();
            job = next.shift();
            _queue = next;
        } else if (_coalesced !== null) {
            job = _coalesced;
            _coalesced = null;
        }
        if (!job) return;
        _activeJob = job;
        _activeStdout = "";
        proc.command = job.argv;
        proc.running = true;
    }

    property Process _proc: Process {
        id: proc
        objectName: "commandRunnerProc"
        stdout: StdioCollector {
            id: stdoutCollector
            waitForEnd: true
            onStreamFinished: {
                root._activeStdout = String(text || "");
            }
        }
        onExited: function(exitCode, exitStatus) {
            const job = root._activeJob;
            const out = root._activeStdout;
            root._activeJob = null;
            root._activeStdout = "";
            if (proc.running) {
                proc.running = false;
            }
            if (job && job.onDone) {
                job.onDone(exitCode, out, exitStatus);
            }
            root._pump();
        }
    }
}
