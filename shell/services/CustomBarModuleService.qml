import QtQuick
import Quickshell.Io
import "../core"
import "../core/BarLayoutModel.js" as BarLayoutModel

// Polls user-configured bar.customModules.<name> shell commands on their intervalSec
// (min 2s, default 10s). Never spawns any process when customModules is empty.
QtObject {
    id: root

    readonly property var customModules: (Config.bar && Config.bar.customModules && typeof Config.bar.customModules === "object")
        ? Config.bar.customModules
        : ({})
    readonly property var moduleNames: Object.keys(customModules)

    // Reactive map: { [name]: { text, tooltip, ok, icon, clickable } }
    property var outputs: ({})

    property var _lastRunMs: ({})
    property var _pollQueue: []
    property string _activeName: ""
    property string _activeStdout: ""
    property string _clickTargetName: ""

    onModuleNamesChanged: {
        if (moduleNames.length === 0) {
            _pollQueue = [];
            outputs = ({});
            return;
        }
        refreshAll();
    }

    Component.onCompleted: {
        if (moduleNames.length > 0) {
            refreshAll();
        }
    }

    function moduleOutput(name) {
        const key = String(name || "");
        if (outputs && Object.prototype.hasOwnProperty.call(outputs, key)) {
            return outputs[key];
        }
        const spec = customModules[key];
        return {
            text: "",
            tooltip: "",
            ok: false,
            icon: (spec && spec.icon) ? String(spec.icon) : "",
            clickable: !!(spec && spec.onClick && String(spec.onClick).trim().length > 0)
        };
    }

    function refreshAll() {
        const names = moduleNames;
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
        const names = moduleNames;
        if (!names || names.length === 0) return;
        const now = Date.now();
        for (let i = 0; i < names.length; i++) {
            const name = names[i];
            const spec = customModules[name];
            if (!spec || !spec.exec || String(spec.exec).trim().length === 0) continue;
            const intervalSec = (typeof spec.intervalSec === "number" && !isNaN(spec.intervalSec))
                ? Math.max(2, spec.intervalSec)
                : 10;
            const last = _lastRunMs[name] || 0;
            if (now - last >= intervalSec * 1000) {
                _enqueue(name);
            }
        }
        _pumpQueue();
    }

    function _pumpQueue() {
        if (_pollProc.running || _pollQueue.length === 0) return;
        const nextQueue = _pollQueue.slice();
        const name = nextQueue.shift();
        _pollQueue = nextQueue;

        const spec = customModules[name];
        if (!spec || !spec.exec || String(spec.exec).trim().length === 0) {
            _pumpQueue();
            return;
        }

        _activeName = name;
        _activeStdout = "";
        _lastRunMs[name] = Date.now();
        _pollProc.command = ["sh", "-c", String(spec.exec)];
        _pollProc.running = true;
    }

    function _finishPoll(code) {
        const name = _activeName;
        const raw = _activeStdout;
        _activeName = "";
        _activeStdout = "";

        if (name.length > 0 && customModules[name]) {
            const spec = customModules[name];
            const fmt = (typeof spec.format === "string" && spec.format.length > 0) ? spec.format : "{text}";
            const formatted = BarLayoutModel.formatCustomOutput(raw, fmt, 40);
            const nextOutputs = Object.assign({}, outputs);
            nextOutputs[name] = {
                text: formatted,
                tooltip: String(raw || "").trim(),
                ok: code === 0,
                icon: spec.icon ? String(spec.icon) : "",
                clickable: !!(spec.onClick && String(spec.onClick).trim().length > 0)
            };
            outputs = nextOutputs;
        }
        _pumpQueue();
    }

    function triggerClick(name) {
        const key = String(name || "");
        const spec = customModules[key];
        if (!spec || !spec.onClick || String(spec.onClick).trim().length === 0) return;
        if (_clickProc.running) return;
        _clickTargetName = key;
        _clickProc.command = ["sh", "-c", String(spec.onClick)];
        _clickProc.running = true;
    }

    property Timer _tickTimer: Timer {
        interval: 1000
        repeat: true
        running: root.moduleNames.length > 0
        onTriggered: root._tick()
    }

    property Process _pollProc: Process {
        stdout: StdioCollector {
            onStreamFinished: root._activeStdout = text
        }
        onExited: function(code, status) {
            root._finishPoll(code);
        }
    }

    property Process _clickProc: Process {
        onExited: function(code, status) {
            const target = root._clickTargetName;
            root._clickTargetName = "";
            if (target.length > 0) {
                root._enqueue(target);
                root._pumpQueue();
            }
        }
    }
}
