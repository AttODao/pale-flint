// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil

// Radicale CalDAV calendar fetcher backed by Nix-wrapped pale-flint-caldav-fetch.
// Reads runtime passwordFile inside helper (never Nix store, never logged) and
// logs per-source success <-> failure state transitions only.
QtObject {
    id: root

    readonly property bool enabled: !!(Config.integrations && Config.integrations.caldav && Config.integrations.caldav.enabled)
    readonly property var sources: (Config.integrations && Config.integrations.caldav && ListUtil.isListLike(Config.integrations.caldav.sources))
        ? ListUtil.toArray(Config.integrations.caldav.sources)
        : []
    readonly property int pollIntervalMs: (Config.integrations && Config.integrations.caldav && typeof Config.integrations.caldav.pollIntervalSec === "number")
        ? Math.max(30, Config.integrations.caldav.pollIntervalSec) * 1000
        : 300000

    property var events: []
    property bool refreshing: false
    property string lastSyncTime: ""
    property string lastSyncSummary: "未同期"

    property int _queueIndex: 0
    property var _pendingEvents: []
    property int _runOkCount: 0
    property int _runFailCount: 0
    property var _sourceHealth: ({}) // sourceName -> "ok" | "fail"

    Component.onCompleted: {
        if (enabled && sources.length > 0) {
            refresh();
        }
    }

    function refresh() {
        if (!enabled || sources.length === 0) {
            events = [];
            lastSyncSummary = enabled ? "ソース未設定" : "無効";
            return;
        }
        if (refreshing) return;
        refreshing = true;
        _queueIndex = 0;
        _pendingEvents = [];
        _runOkCount = 0;
        _runFailCount = 0;
        _fetchNext();
    }

    function _recordSourceTransition(sourceName, ok, detail) {
        if (ok) _runOkCount += 1;
        else _runFailCount += 1;
        const prev = _sourceHealth[sourceName];
        const next = ok ? "ok" : "fail";
        if (prev !== next) {
            _sourceHealth[sourceName] = next;
            if (ok) {
                console.log("[pale-flint][caldav] source '" + sourceName + "' synced (" + detail + ")");
            } else {
                console.warn("[pale-flint][caldav] source '" + sourceName + "' failed (" + detail + ")");
            }
        }
    }

    function _fetchNext() {
        if (_queueIndex >= sources.length) {
            events = _pendingEvents.slice();
            const now = new Date();
            const hh = now.getHours() < 10 ? ("0" + now.getHours()) : String(now.getHours());
            const mm = now.getMinutes() < 10 ? ("0" + now.getMinutes()) : String(now.getMinutes());
            lastSyncTime = hh + ":" + mm;
            if (_runFailCount === 0 && _runOkCount > 0) {
                lastSyncSummary = "成功 (" + _runOkCount + "件 · " + lastSyncTime + ")";
            } else if (_runOkCount > 0 && _runFailCount > 0) {
                lastSyncSummary = "一部失敗 (OK " + _runOkCount + " / NG " + _runFailCount + " · " + lastSyncTime + ")";
            } else if (_runFailCount > 0) {
                lastSyncSummary = "失敗 (" + _runFailCount + "件 · " + lastSyncTime + ")";
            } else {
                lastSyncSummary = "スキップ (" + lastSyncTime + ")";
            }
            refreshing = false;
            return;
        }
        const src = sources[_queueIndex];
        if (!src || !src.url || !src.passwordFile) {
            _queueIndex += 1;
            _fetchNext();
            return;
        }
        const name = String(src.name || ("calendar-" + _queueIndex));
        const url = String(src.url);
        const username = String(src.username || "");
        const passwordFile = String(src.passwordFile);
        const allowInsecureHttp = src.allowInsecureHttp === true;
        _currentSourceName = name;
        _currentSourceColor = String(src.color || "");
        fetchProc.command = allowInsecureHttp
            ? [
                "sh", "-c",
                "if command -v pale-flint-caldav-fetch >/dev/null 2>&1; then exec pale-flint-caldav-fetch --allow-insecure-http \"$1\" \"$2\" \"$3\" \"$4\"; else exit 127; fi",
                "sh", url, username, passwordFile, name
            ]
            : [
                "sh", "-c",
                "if command -v pale-flint-caldav-fetch >/dev/null 2>&1; then exec pale-flint-caldav-fetch \"$1\" \"$2\" \"$3\" \"$4\"; else exit 127; fi",
                "sh", url, username, passwordFile, name
            ];
        fetchProc.running = true;
    }

    property string _currentSourceName: ""
    property string _currentSourceColor: ""
    property string _lastStdout: ""

    property Timer _pollTimer: Timer {
        interval: root.pollIntervalMs
        repeat: true
        running: root.enabled && root.sources.length > 0
        onTriggered: root.refresh()
    }

    property Process _fetchProc: Process {
        id: fetchProc
        stdout: StdioCollector {
            onStreamFinished: {
                root._lastStdout = text;
            }
        }
        onExited: function(code, status) {
            const name = root._currentSourceName;
            if (code === 0) {
                try {
                    const parsed = JSON.parse(root._lastStdout || "[]");
                    if (ListUtil.isListLike(parsed)) {
                        for (let i = 0; i < parsed.length; i++) {
                            const ev = parsed[i];
                            if (ev && typeof ev === "object" && !ev.color && root._currentSourceColor) {
                                root._pendingEvents.push(Object.assign({}, ev, { color: root._currentSourceColor }));
                            } else {
                                root._pendingEvents.push(ev);
                            }
                        }
                        root._recordSourceTransition(name, true, parsed.length + " events");
                    } else {
                        root._recordSourceTransition(name, false, "invalid json");
                    }
                } catch (e) {
                    root._recordSourceTransition(name, false, "parse error");
                }
            } else {
                root._recordSourceTransition(name, false, "exit=" + code);
            }
            root._lastStdout = "";
            root._queueIndex += 1;
            root._fetchNext();
        }
    }
}
