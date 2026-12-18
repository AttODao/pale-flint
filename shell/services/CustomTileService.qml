import QtQuick
import Quickshell.Io
import "../core"

// Polls user-configured quickSettings.customTiles.<name> status commands and executes
// execToggle on tap. Never spawns any process when customTiles is empty.
QtObject {
    id: root

    readonly property var customTiles: (Config.quickSettings && Config.quickSettings.customTiles && typeof Config.quickSettings.customTiles === "object")
        ? Config.quickSettings.customTiles
        : ({})
    readonly property var tileNames: Object.keys(customTiles)

    // Reactive map: { [name]: { active: bool, subtitle: string, busy: bool } }
    property var states: ({})

    property var _lastRunMs: ({})
    property var _pollQueue: []
    property string _activeName: ""
    property string _activeStdout: ""
    property string _toggleTargetName: ""

    onTileNamesChanged: {
        if (tileNames.length === 0) {
            _pollQueue = [];
            states = ({});
            return;
        }
        refreshAll();
    }

    Component.onCompleted: {
        if (tileNames.length > 0) {
            refreshAll();
        }
    }

    function tileState(name) {
        const key = String(name || "");
        if (states && Object.prototype.hasOwnProperty.call(states, key)) {
            return states[key];
        }
        return {
            active: false,
            subtitle: "Off",
            busy: false
        };
    }

    function tileSpec(name) {
        const key = String(name || "");
        return (customTiles && customTiles[key]) ? customTiles[key] : null;
    }

    function refreshAll() {
        const names = tileNames;
        if (!names || names.length === 0) return;
        for (let i = 0; i < names.length; i++) {
            _enqueue(names[i]);
        }
        _pumpQueue();
    }

    function _enqueue(name) {
        const key = String(name || "");
        if (key.length === 0) return;
        if (_activeName === key) return;
        if (_pollQueue.indexOf(key) !== -1) return;
        const next = _pollQueue.slice();
        next.push(key);
        _pollQueue = next;
    }

    function _tick() {
        const names = tileNames;
        if (!names || names.length === 0) return;
        const now = Date.now();
        for (let i = 0; i < names.length; i++) {
            const name = names[i];
            const spec = customTiles[name];
            if (!spec || !spec.execStatus || String(spec.execStatus).trim().length === 0) continue;
            const intervalSec = (typeof spec.intervalSec === "number" && !isNaN(spec.intervalSec))
                ? Math.max(2, spec.intervalSec)
                : 15;
            const last = _lastRunMs[name] || 0;
            if (now - last >= intervalSec * 1000) {
                _enqueue(name);
            }
        }
        _pumpQueue();
    }

    function _pumpQueue() {
        if (_statusProc.running || _pollQueue.length === 0) return;
        const nextQueue = _pollQueue.slice();
        const name = nextQueue.shift();
        _pollQueue = nextQueue;

        const spec = customTiles[name];
        if (!spec || !spec.execStatus || String(spec.execStatus).trim().length === 0) {
            _pumpQueue();
            return;
        }

        _activeName = name;
        _activeStdout = "";
        _lastRunMs[name] = Date.now();
        _statusProc.command = ["sh", "-c", String(spec.execStatus)];
        _statusProc.running = true;
    }

    function _finishStatus(code) {
        const name = _activeName;
        const raw = _activeStdout;
        _activeName = "";
        _activeStdout = "";

        if (name.length > 0 && customTiles[name]) {
            const isActive = code === 0;
            const firstLine = String(raw || "").split(/\r?\n/)[0].trim();
            const nextStates = Object.assign({}, states);
            nextStates[name] = {
                active: isActive,
                subtitle: firstLine.length > 0 ? firstLine : (isActive ? "On" : "Off"),
                busy: false
            };
            states = nextStates;
        }
        _pumpQueue();
    }

    function toggleTile(name) {
        const key = String(name || "");
        const spec = customTiles[key];
        if (!spec || !spec.execToggle || String(spec.execToggle).trim().length === 0) return;
        if (_toggleProc.running) return;
        _toggleTargetName = key;
        const prev = tileState(key);
        const nextStates = Object.assign({}, states);
        nextStates[key] = {
            active: prev.active,
            subtitle: prev.subtitle,
            busy: true
        };
        states = nextStates;
        _toggleProc.command = ["sh", "-c", String(spec.execToggle)];
        _toggleProc.running = true;
    }

    property Timer _tickTimer: Timer {
        interval: 1000
        repeat: true
        running: root.tileNames.length > 0
        onTriggered: root._tick()
    }

    property Process _statusProc: Process {
        stdout: StdioCollector {
            onStreamFinished: root._activeStdout = text
        }
        onExited: function(code, status) {
            root._finishStatus(code);
        }
    }

    property Process _toggleProc: Process {
        onExited: function(code, status) {
            const target = root._toggleTargetName;
            root._toggleTargetName = "";
            if (target.length > 0) {
                root._enqueue(target);
                root._pumpQueue();
            }
        }
    }
}
