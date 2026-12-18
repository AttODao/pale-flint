import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Screenshot service wrapping Nix-wrapped pale-flint-screenshot-run
// (region via grim+slurp, annotate via satty/swappy fallback, fullscreen via grim).
QtObject {
    id: root

    property bool busy: false
    property string lastPath: ""

    readonly property string outputDir: {
        if (Config.integrations && Config.integrations.screenshot && Config.integrations.screenshot.directory) {
            return String(Config.integrations.screenshot.directory);
        }
        const home = Quickshell.env("HOME") || "";
        return home ? (home + "/Pictures/Screenshots") : "/tmp";
    }
    readonly property string annotator: (Config.integrations && Config.integrations.screenshot && Config.integrations.screenshot.annotator)
        ? String(Config.integrations.screenshot.annotator)
        : "auto"

    signal screenshotSaved(string path, string mode)
    signal screenshotFailed(string mode, int exitCode)

    function capture(mode) {
        if (busy) return;
        const m = (mode === "fullscreen" || mode === "annotate") ? mode : "region";
        busy = true;
        _activeMode = m;
        _stdoutBuf = "";
        shotProc.command = [
            "sh", "-c",
            "if command -v pale-flint-screenshot-run >/dev/null 2>&1; then exec pale-flint-screenshot-run \"$1\" \"$2\" \"$3\"; else exit 127; fi",
            "sh", m, outputDir, annotator
        ];
        shotProc.running = true;
    }

    function _notifySaved(path) {
        if (!path) return;
        notifyProc.command = [
            "sh", "-c",
            "if command -v notify-send >/dev/null 2>&1; then notify-send -a 'pale-flint' 'Screenshot Saved' \"$1\"; fi",
            "sh", path
        ];
        notifyProc.running = true;
    }

    property string _activeMode: ""
    property string _stdoutBuf: ""

    property Process _shotProc: Process {
        id: shotProc
        stdout: StdioCollector {
            onStreamFinished: root._stdoutBuf = text.trim()
        }
        onExited: function(code, status) {
            const m = root._activeMode;
            const path = root._stdoutBuf;
            root.busy = false;
            root._activeMode = "";
            root._stdoutBuf = "";
            if (code === 0 && path.length > 0) {
                root.lastPath = path;
                root._notifySaved(path);
                root.screenshotSaved(path, m);
            } else {
                root.screenshotFailed(m, code);
            }
        }
    }

    property Process _notifyProc: Process {
        id: notifyProc
    }
}
