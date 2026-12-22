// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Screen recorder controller wrapping Nix-wrapped pale-flint-recorder-run
// (gpu-screen-recorder with configurable source, codec="hevc", directory=~/Videos/Recordings).
QtObject {
    id: root

    readonly property bool enabled: !!(Config.integrations && Config.integrations.recorder && Config.integrations.recorder.enabled === true)
    property bool recording: false
    property int elapsedSec: 0
    property string lastOutputPath: ""

    readonly property string elapsedText: {
        const m = Math.floor(elapsedSec / 60);
        const s = elapsedSec % 60;
        return (m < 10 ? "0" + m : String(m)) + ":" + (s < 10 ? "0" + s : String(s));
    }

    readonly property string sourceTarget: (Config.integrations && Config.integrations.recorder && Config.integrations.recorder.source)
        ? String(Config.integrations.recorder.source)
        : "focused"
    readonly property string codec: (Config.integrations && Config.integrations.recorder && Config.integrations.recorder.codec)
        ? String(Config.integrations.recorder.codec)
        : "hevc"
    readonly property string outputDir: {
        const raw = (Config.integrations && Config.integrations.recorder && Config.integrations.recorder.directory)
            ? String(Config.integrations.recorder.directory)
            : "";
        if (raw.length > 0) return Config.expandHome(raw);
        const home = Config.homeDir || Quickshell.env("HOME") || "";
        return home ? (home + "/Videos/Recordings") : "/tmp";
    }

    signal recordingStarted(string path)
    signal recordingStopped(string path)
    signal recordingFailed(string reason)

    function toggle() {
        if (recording) stop();
        else start();
    }

    function start() {
        if (!enabled || recording) return;
        _pendingOp = "start";
        recProc.command = [
            "sh", "-c",
            "if command -v pale-flint-recorder-run >/dev/null 2>&1; then exec pale-flint-recorder-run start \"$1\" \"$2\" \"$3\"; " +
            "elif [ -x ./helpers/recorder-run ]; then exec ./helpers/recorder-run start \"$1\" \"$2\" \"$3\"; " +
            "else exit 127; fi",
            "sh", sourceTarget, codec, outputDir
        ];
        recProc.running = true;
    }

    function stop() {
        if (!recording) return;
        _pendingOp = "stop";
        recProc.command = [
            "sh", "-c",
            "if command -v pale-flint-recorder-run >/dev/null 2>&1; then exec pale-flint-recorder-run stop; " +
            "elif [ -x ./helpers/recorder-run ]; then exec ./helpers/recorder-run stop; " +
            "else exit 127; fi"
        ];
        recProc.running = true;
    }

    function _notifySaved(path) {
        if (!path) return;
        notifyProc.command = [
            "sh", "-c",
            "if command -v notify-send >/dev/null 2>&1; then notify-send -a 'pale-flint' 'Recording Saved' \"$1\"; fi",
            "sh", path
        ];
        notifyProc.running = true;
    }

    property string _pendingOp: ""
    property string _stdoutBuf: ""

    property Timer _elapsedTimer: Timer {
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root.elapsedSec += 1
    }

    property Process _recProc: Process {
        id: recProc
        stdout: StdioCollector {
            onStreamFinished: root._stdoutBuf = text.trim()
        }
        onExited: function(code, status) {
            const op = root._pendingOp;
            const out = root._stdoutBuf;
            root._pendingOp = "";
            root._stdoutBuf = "";
            if (op === "start") {
                if (code === 0) {
                    root.recording = true;
                    root.elapsedSec = 0;
                    if (out.length > 0 && out !== "already-running") {
                        root.lastOutputPath = out;
                    }
                    root.recordingStarted(root.lastOutputPath);
                } else {
                    root.recording = false;
                    root.recordingFailed("recorder start failed (exit=" + code + ")");
                }
            } else if (op === "stop") {
                root.recording = false;
                root.elapsedSec = 0;
                const saved = out.length > 0 ? out : root.lastOutputPath;
                root.lastOutputPath = saved;
                root._notifySaved(saved);
                root.recordingStopped(saved);
            }
        }
    }

    property Process _notifyProc: Process {
        id: notifyProc
    }
}
