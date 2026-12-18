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
    signal screenshotActionCompleted(string action, bool ok)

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

    function copyImage(path) {
        const p = String(path || "").trim();
        if (!p) {
            screenshotActionCompleted("copy", false);
            return false;
        }
        _actionName = "copy";
        actionProc.command = [
            "sh", "-c",
            "if [ -f \"$1\" ] && command -v wl-copy >/dev/null 2>&1; then wl-copy --type image/png < \"$1\"; else exit 1; fi",
            "sh", p
        ];
        actionProc.running = true;
        return true;
    }

    function annotateExisting(path) {
        const p = String(path || "").trim();
        if (!p) {
            screenshotActionCompleted("annotate", false);
            return false;
        }
        _actionName = "annotate";
        actionProc.command = [
            "sh", "-c",
            "if [ ! -f \"$1\" ]; then exit 1; fi; if command -v satty >/dev/null 2>&1; then exec satty --filename \"$1\" --output-filename \"$1\"; elif command -v swappy >/dev/null 2>&1; then exec swappy -f \"$1\" -o \"$1\"; else exit 127; fi",
            "sh", p
        ];
        actionProc.running = true;
        return true;
    }

    function deleteScreenshot(path) {
        const p = String(path || "").trim();
        if (!p) {
            screenshotActionCompleted("delete", false);
            return false;
        }
        _actionName = "delete";
        actionProc.command = [
            "sh", "-c",
            "if [ -f \"$1\" ]; then rm -f -- \"$1\"; else exit 1; fi",
            "sh", p
        ];
        actionProc.running = true;
        return true;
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
    property string _actionName: ""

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

    property Process _actionProc: Process {
        id: actionProc
        onExited: function(code, status) {
            const act = root._actionName;
            root._actionName = "";
            root.screenshotActionCompleted(act, code === 0);
        }
    }

    property Process _notifyProc: Process {
        id: notifyProc
    }
}
