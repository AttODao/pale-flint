import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/AppSearch.js" as AppSearch
import "../core/ClipboardModel.js" as ClipboardModel

// Clipboard history service backed by helpers/clipboard-daemon + wl-copy.
Scope {
    id: root

    property var entries: []
    property bool daemonRunning: false

    readonly property var pinnedIds: (Config.stateData
        && Config.stateData.clipboard
        && Array.isArray(Config.stateData.clipboard.pinnedIds))
        ? Config.stateData.clipboard.pinnedIds
        : []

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

    function isPinned(id) {
        const target = String(id === undefined || id === null ? "" : id).trim();
        if (target.length === 0) return false;
        const pins = pinnedIds;
        for (let i = 0; i < pins.length; i++) {
            if (String(pins[i]) === target) return true;
        }
        return false;
    }

    function togglePin(id) {
        const target = String(id === undefined || id === null ? "" : id).trim();
        if (target.length === 0) return;
        const next = ClipboardModel.togglePin(pinnedIds, target);
        Config.setStateValue("clipboard.pinnedIds", next);
    }

    function search(query) {
        const q = String(query || "").trim();
        const pins = pinnedIds;
        if (!Array.isArray(entries) || entries.length === 0) return [];
        if (q.length === 0) return ClipboardModel.orderEntries(entries, pins);
        const out = [];
        for (let i = 0; i < entries.length; i++) {
            const item = entries[i];
            if (!item) continue;
            const hay = String(item.text || item.preview || "");
            if (AppSearch.fuzzyScore(q, hay) > 0) {
                out.push(item);
            }
        }
        return ClipboardModel.orderEntries(out, pins);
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
        if (isPinned(id)) {
            Config.setStateValue("clipboard.pinnedIds", ClipboardModel.togglePin(pinnedIds, id));
        }
        actionProc.command = [daemonBin, "delete", String(id)];
        actionProc.running = true;
    }

    function clearAll(includePinned) {
        if (includePinned === true || pinnedIds.length === 0) {
            if (includePinned === true && pinnedIds.length > 0) {
                Config.setStateValue("clipboard.pinnedIds", []);
            }
            actionProc.command = [daemonBin, "clear"];
            actionProc.running = true;
            return;
        }
        const idsToDelete = ClipboardModel.filterUnpinnedForClear(entries, pinnedIds, false);
        if (idsToDelete.length === 0) return;
        const cmd = ["sh", "-c", "bin=\"$1\"; shift; for id in \"$@\"; do \"$bin\" delete \"$id\"; done", "sh", daemonBin];
        for (let i = 0; i < idsToDelete.length; i++) {
            cmd.push(String(idsToDelete[i]));
        }
        actionProc.command = cmd;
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
