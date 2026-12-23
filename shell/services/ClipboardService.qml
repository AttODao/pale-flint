// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/AppSearch.js" as AppSearch
import "../core/ClipboardModel.js" as ClipboardModel

// Clipboard history service backed by helpers/clipboard-daemon + wl-copy.
Scope {
    id: root

    property var entries: []
    property bool daemonRunning: false
    property var daemonClient: null
    readonly property bool daemonConnected: !!(daemonClient && daemonClient.connected)

    readonly property var pinnedIds: (Config.stateData
        && Config.stateData.clipboard
        && ListUtil.isListLike(Config.stateData.clipboard.pinnedIds))
        ? ListUtil.toArray(Config.stateData.clipboard.pinnedIds)
        : []

    readonly property string daemonBin: Quickshell.env("PALE_FLINT_CLIPBOARD_DAEMON") || "pale-flint-clipboard-daemon"

    signal copied(string preview)

    Component.onCompleted: {
        startWatcher();
        refresh();
    }

    function startWatcher() {
        if (daemonConnected) {
            if (watchProc.running) watchProc.running = false;
            root.daemonRunning = true;
            return;
        }
        if (!watchProc.running) {
            watchProc.command = [daemonBin, "watch"];
            watchProc.running = true;
        }
    }

    function refresh() {
        if (daemonConnected) {
            daemonClient.call("clipboard.list", {}, function(ok, data) {
                if (ok && data && ListUtil.isListLike(data.entries)) {
                    root.entries = ListUtil.toArray(data.entries);
                }
            });
            return;
        }
        listRunner.coalesce([daemonBin, "list"], function(code, out) {
            const raw = String(out || "").trim();
            if (code !== 0 || !raw) {
                root.entries = [];
                return;
            }
            try {
                const parsed = JSON.parse(raw);
                root.entries = ListUtil.isListLike(parsed) ? ListUtil.toArray(parsed) : [];
            } catch (e) {
                root.entries = [];
            }
        });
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
        if (daemonConnected) {
            daemonClient.call("clipboard.pin", { id: target }, null);
        }
    }

    function search(query) {
        const q = String(query || "").trim();
        const pins = pinnedIds;
        if (!ListUtil.isListLike(entries) || entries.length === 0) return [];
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
        if (daemonConnected) {
            daemonClient.call("clipboard.copy", { id: String(id) }, null);
        } else {
            actionRunner.enqueue([daemonBin, "copy", String(id)], function() {
                root.refresh();
            });
        }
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
        if (daemonConnected) {
            daemonClient.call("clipboard.copy", { text: value }, null);
        } else {
            actionRunner.enqueue(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", value], function() {
                root.refresh();
            });
        }
        copied(value.slice(0, 64));
    }

    function deleteEntry(id) {
        if (!id) return;
        if (isPinned(id)) {
            Config.setStateValue("clipboard.pinnedIds", ClipboardModel.togglePin(pinnedIds, id));
        }
        if (daemonConnected) {
            daemonClient.call("clipboard.delete", { id: String(id) }, null);
            return;
        }
        actionRunner.enqueue([daemonBin, "delete", String(id)], function() {
            root.refresh();
        });
    }

    function clearAll(includePinned) {
        if (daemonConnected) {
            if (includePinned === true && pinnedIds.length > 0) {
                Config.setStateValue("clipboard.pinnedIds", []);
            }
            daemonClient.call("clipboard.clear", { includePinned: includePinned === true }, null);
            return;
        }
        if (includePinned === true || pinnedIds.length === 0) {
            if (includePinned === true && pinnedIds.length > 0) {
                Config.setStateValue("clipboard.pinnedIds", []);
            }
            actionRunner.enqueue([daemonBin, "clear"], function() {
                root.refresh();
            });
            return;
        }
        const idsToDelete = ClipboardModel.filterUnpinnedForClear(entries, pinnedIds, false);
        if (idsToDelete.length === 0) return;
        const cmd = ["sh", "-c", "bin=\"$1\"; shift; for id in \"$@\"; do \"$bin\" delete \"$id\"; done", "sh", daemonBin];
        for (let i = 0; i < idsToDelete.length; i++) {
            cmd.push(String(idsToDelete[i]));
        }
        actionRunner.enqueue(cmd, function() {
            root.refresh();
        });
    }

    onDaemonConnectedChanged: {
        if (root.daemonConnected) {
            if (watchProc.running) watchProc.running = false;
            root.daemonRunning = true;
            root.refresh();
        } else {
            root.startWatcher();
        }
    }

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "clipboard" && data && ListUtil.isListLike(data.entries)) {
                root.entries = ListUtil.toArray(data.entries);
            }
        }
    }

    Process {
        id: watchProc
        onRunningChanged: root.daemonRunning = running || root.daemonConnected
    }

    CommandRunner {
        id: listRunner
    }

    CommandRunner {
        id: actionRunner
    }
}
