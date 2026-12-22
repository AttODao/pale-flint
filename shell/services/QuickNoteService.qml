// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/QuickNoteModel.js" as Model

// Quick Note Markdown Scratchpad service (Feature J2).
// Loads and atomically saves a markdown file with debounced auto-save.
QtObject {
    id: root

    property string content: ""
    property bool dirty: false
    property bool saving: false
    property bool loaded: false

    readonly property bool enabled: !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false
    readonly property int autoSaveMs: (Config.integrations && Config.integrations.quickNote && typeof Config.integrations.quickNote.autoSaveMs === "number" && Config.integrations.quickNote.autoSaveMs >= 100)
        ? Math.round(Config.integrations.quickNote.autoSaveMs)
        : Model.DEFAULT_AUTO_SAVE_MS
    readonly property string configuredPath: (Config.integrations && Config.integrations.quickNote && Config.integrations.quickNote.filePath)
        ? String(Config.integrations.quickNote.filePath)
        : ""
    readonly property string notePath: Model.resolveNotePath(
        configuredPath,
        Quickshell.env("HOME") || "",
        Quickshell.env("XDG_DATA_HOME") || ""
    )
    readonly property var stats: Model.textStats(content)

    signal saved(string path)
    signal loadedContent()
    signal copied()

    property string _readBuf: ""
    property bool _pendingSaveAfterWrite: false

    Component.onCompleted: {
        if (enabled) {
            load();
        }
    }

    function load() {
        if (!notePath || readProc.running) return;
        _readBuf = "";
        readProc.command = [
            "sh", "-c",
            "if [ -f \"$1\" ]; then cat -- \"$1\"; fi",
            "sh", notePath
        ];
        readProc.running = true;
    }

    function setContent(text) {
        const next = String(text !== undefined && text !== null ? text : "");
        if (next === content) return;
        content = next;
        dirty = true;
        saveDebounce.restart();
    }

    function appendText(text) {
        const next = Model.appendEntry(content, text, new Date());
        content = next;
        dirty = true;
        saveNow();
        return next;
    }

    function insertTimestamp() {
        const next = Model.appendEntry(content, "", new Date());
        content = next;
        dirty = true;
        saveDebounce.restart();
        return next;
    }

    function copyAll() {
        if (!content || content.length === 0) return false;
        copyProc.command = [
            "sh", "-c",
            "if command -v wl-copy >/dev/null 2>&1; then printf '%s' \"$1\" | wl-copy; else exit 1; fi",
            "sh", content
        ];
        copyProc.running = true;
        return true;
    }

    function clearAll() {
        content = "";
        dirty = true;
        saveNow();
    }

    function saveNow() {
        saveDebounce.stop();
        if (!dirty || !notePath) return;
        if (writeProc.running) {
            _pendingSaveAfterWrite = true;
            return;
        }
        saving = true;
        dirty = false;
        _pendingSaveAfterWrite = false;
        writeProc.command = [
            "sh", "-c",
            "dir=$(dirname \"$1\") && mkdir -p \"$dir\" && tmp=$(mktemp \"$dir/.quick-note.XXXXXX\") && printf '%s' \"$2\" > \"$tmp\" && mv -f \"$tmp\" \"$1\"",
            "sh", notePath, content
        ];
        writeProc.running = true;
    }

    property Timer _saveDebounce: Timer {
        id: saveDebounce
        interval: root.autoSaveMs
        repeat: false
        onTriggered: root.saveNow()
    }

    property Process _readProc: Process {
        id: readProc
        stdout: StdioCollector {
            onStreamFinished: root._readBuf = text
        }
        onExited: function(code, status) {
            if (code === 0 && !root.dirty) {
                root.content = root._readBuf;
            }
            root._readBuf = "";
            root.loaded = true;
            root.loadedContent();
        }
    }

    property Process _writeProc: Process {
        id: writeProc
        onExited: function(code, status) {
            root.saving = false;
            if (code === 0) {
                root.saved(root.notePath);
            }
            if (root._pendingSaveAfterWrite || root.dirty) {
                root._pendingSaveAfterWrite = false;
                root.saveNow();
            }
        }
    }

    property Process _copyProc: Process {
        id: copyProc
        onExited: function(code, status) {
            if (code === 0) root.copied();
        }
    }
}
