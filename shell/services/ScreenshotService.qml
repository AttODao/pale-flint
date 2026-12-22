// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core"

// Screenshot service wrapping Nix-wrapped pale-flint-screenshot-run
// (region via grim+slurp, annotate via satty/swappy fallback, fullscreen via grim).
QtObject {
    id: root

    property bool busy: false
    property string lastPath: ""

    readonly property string outputDir: {
        const raw = (Config.integrations && Config.integrations.screenshot && Config.integrations.screenshot.directory)
            ? String(Config.integrations.screenshot.directory)
            : "";
        if (raw.length > 0) return Config.expandHome(raw);
        const home = Config.homeDir || Quickshell.env("HOME") || "";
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
        shotRunner.enqueue([
            "sh", "-c",
            "if command -v pale-flint-screenshot-run >/dev/null 2>&1; then exec pale-flint-screenshot-run \"$1\" \"$2\" \"$3\"; " +
            "elif [ -x ./helpers/screenshot-run ]; then exec ./helpers/screenshot-run \"$1\" \"$2\" \"$3\"; " +
            "else exit 127; fi",
            "sh", m, outputDir, annotator
        ], function(code, out) {
            const path = String(out || "").trim();
            root.busy = false;
            if (code === 0 && path.length > 0) {
                root.lastPath = path;
                root._notifySaved(path);
                root.screenshotSaved(path, m);
            } else {
                root.screenshotFailed(m, code);
            }
        });
    }

    function copyImage(path) {
        const p = String(path || "").trim();
        if (!p) {
            screenshotActionCompleted("copy", false);
            return false;
        }
        actionRunner.enqueue([
            "sh", "-c",
            "if [ -f \"$1\" ] && command -v wl-copy >/dev/null 2>&1; then wl-copy --type image/png < \"$1\"; else exit 1; fi",
            "sh", p
        ], function(code) {
            root.screenshotActionCompleted("copy", code === 0);
        });
        return true;
    }

    function annotateExisting(path) {
        const p = String(path || "").trim();
        if (!p) {
            screenshotActionCompleted("annotate", false);
            return false;
        }
        actionRunner.enqueue([
            "sh", "-c",
            "if command -v pale-flint-screenshot-run >/dev/null 2>&1; then exec pale-flint-screenshot-run annotate-file \"$1\" \"$2\"; " +
            "elif [ -x ./helpers/screenshot-run ]; then exec ./helpers/screenshot-run annotate-file \"$1\" \"$2\"; " +
            "else exit 127; fi",
            "sh", p, annotator
        ], function(code) {
            root.screenshotActionCompleted("annotate", code === 0);
        });
        return true;
    }

    function deleteScreenshot(path) {
        const p = String(path || "").trim();
        if (!p) {
            screenshotActionCompleted("delete", false);
            return false;
        }
        actionRunner.enqueue([
            "sh", "-c",
            "if [ -f \"$1\" ]; then rm -f -- \"$1\"; else exit 1; fi",
            "sh", p
        ], function(code) {
            root.screenshotActionCompleted("delete", code === 0);
        });
        return true;
    }

    function _notifySaved(path) {
        if (!path) return;
        notifyRunner.enqueue([
            "sh", "-c",
            "if command -v notify-send >/dev/null 2>&1; then notify-send -a 'pale-flint' 'Screenshot Saved' \"$1\"; fi",
            "sh", path
        ]);
    }

    property CommandRunner _shotRunner: CommandRunner {
        id: shotRunner
    }

    property CommandRunner _actionRunner: CommandRunner {
        id: actionRunner
    }

    property CommandRunner _notifyRunner: CommandRunner {
        id: notifyRunner
    }
}
