import QtQuick
import Quickshell
import Quickshell.Io
import "../core/AppSearch.js" as AppSearch

// Clipboard history service backed by helpers/clipboard-daemon + wl-copy.
Scope {
    id: root

    property var entries: []
    property bool daemonRunning: false

    readonly property string daemonBin: Quickshell.env("PALE_FLINT_CLIPBOARD_DAEMON") || "pale-flint-clipboard-daemon"

    signal copied(string preview)

    Component.onCompleted: {
        startWatcher();
        refresh();
    }

    function startWatcher() {
        if (!watchProc.running) {
            watchProc.command = [daemonBin, "watch"];
            watchProc.running = true;
        }
    }

    function refresh() {
        if (!listProc.running) {
            listProc.command = [daemonBin, "list"];
            listProc.running = true;
        }
    }

    function search(query) {
        const q = String(query || "").trim();
        if (!Array.isArray(entries) || entries.length === 0) return [];
        if (q.length === 0) return entries;
        const out = [];
        for (let i = 0; i < entries.length; i++) {
            const item = entries[i];
            if (!item) continue;
            const hay = String(item.text || item.preview || "");
            if (AppSearch.fuzzyScore(q, hay) > 0) {
                out.push(item);
            }
        }
        return out;
    }

    function copyEntry(id) {
        if (!id) return;
        actionProc.command = [daemonBin, "copy", String(id)];
        actionProc.running = true;
        for (let i = 0; i < entries.length; i++) {
            if (entries[i] && entries[i].id === id) {
                copied(String(entries[i].preview || ""));
                break;
            }
        }
    }

    function copyText(text) {
        const value = String(text || "");
        if (value.length === 0) return;
        copyTextProc.command = ["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", value];
        copyTextProc.running = true;
        copied(value.slice(0, 64));
    }

    function deleteEntry(id) {
        if (!id) return;
        actionProc.command = [daemonBin, "delete", String(id)];
        actionProc.running = true;
    }

    function clearAll() {
        actionProc.command = [daemonBin, "clear"];
        actionProc.running = true;
    }

    Process {
        id: watchProc
        onRunningChanged: root.daemonRunning = running
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(this.text || "").trim();
                if (!raw) {
                    root.entries = [];
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    root.entries = Array.isArray(parsed) ? parsed : [];
                } catch (e) {
                    root.entries = [];
                }
            }
        }
    }

    Process {
        id: actionProc
        onExited: function() {
            root.refresh();
        }
    }

    Process {
        id: copyTextProc
        onExited: function() {
            root.refresh();
        }
    }
}
