import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    readonly property var monitors: Hyprland.monitors ? Hyprland.monitors.values : []
    readonly property var workspaces: Hyprland.workspaces ? Hyprland.workspaces.values : []
    readonly property var toplevels: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property var activeWorkspace: Hyprland.focusedWorkspace
    readonly property var activeToplevel: Hyprland.activeToplevel

    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)

    property var _knownAddresses: ({})

    onToplevelsChanged: _diffToplevels()

    Component.onCompleted: _diffToplevels()

    function _diffToplevels() {
        const list = Array.isArray(toplevels) ? toplevels : [];
        const nextMap = {};
        const prevMap = _knownAddresses || {};
        for (let i = 0; i < list.length; i++) {
            const win = list[i];
            if (!win) continue;
            const addr = String(win.address || "");
            if (!addr) continue;
            nextMap[addr] = true;
            if (!prevMap[addr]) {
                toplevelOpened({
                    address: addr,
                    appId: String(win.appId || (win.lastIpcObject ? (win.lastIpcObject.class || "") : "")),
                    className: String(win.lastIpcObject ? (win.lastIpcObject.class || "") : (win.appId || "")),
                    title: String(win.title || ""),
                    floating: !!(win.lastIpcObject && win.lastIpcObject.floating),
                    initialFloating: !!(win.lastIpcObject && win.lastIpcObject.floating),
                    fullscreen: !!(win.lastIpcObject && win.lastIpcObject.fullscreen > 0),
                    maximized: !!(win.lastIpcObject && win.lastIpcObject.fullscreen === 1),
                    pinned: !!(win.lastIpcObject && win.lastIpcObject.pinned),
                    workspaceId: win.workspace ? win.workspace.id : -1
                });
            }
        }
        const prevKeys = Object.keys(prevMap);
        for (let j = 0; j < prevKeys.length; j++) {
            if (!nextMap[prevKeys[j]]) {
                toplevelClosed(prevKeys[j]);
            }
        }
        _knownAddresses = nextMap;
    }

    function _findToplevel(address) {
        const list = Array.isArray(toplevels) ? toplevels : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && String(list[i].address || "") === String(address || "")) {
                return list[i];
            }
        }
        return null;
    }

    Process {
        id: helperProc
    }

    function _runCmd(argv) {
        helperProc.command = argv;
        helperProc.running = true;
    }

    function isPortrait(mon) {
        var m = mon || focusedMonitor;
        if (!m) return false;
        var transform = m.transform || 0;
        var rotated = (transform === 1 || transform === 3 || transform === 5 || transform === 7);
        var w = rotated ? m.height : m.width;
        var h = rotated ? m.width : m.height;
        return h > w;
    }

    function focusWorkspace(workspaceId) {
        Hyprland.dispatch("workspace " + workspaceId);
    }

    function stepWorkspace(delta) {
        const step = Number(delta) || 0;
        if (step === 0) return;
        Hyprland.dispatch("workspace " + (step > 0 ? "r+1" : "r-1"));
    }

    function moveToplevelToWorkspace(address, workspaceId) {
        if (address) {
            Hyprland.dispatch("movetoworkspacesilent " + workspaceId + ",address:" + address);
        } else {
            Hyprland.dispatch("movetoworkspacesilent " + workspaceId);
        }
    }

    function focusToplevel(address) {
        if (address) {
            Hyprland.dispatch("focuswindow address:" + address);
        }
    }

    function closeToplevel(address) {
        if (address) {
            Hyprland.dispatch("closewindow address:" + address);
        } else {
            Hyprland.dispatch("killactive");
        }
    }

    function toggleFloat(address) {
        if (address) {
            Hyprland.dispatch("togglefloating address:" + address);
        } else {
            Hyprland.dispatch("togglefloating");
        }
    }

    function setFloating(address, floating) {
        const win = _findToplevel(address);
        const isFloat = !!(win && win.lastIpcObject && win.lastIpcObject.floating);
        if (win && isFloat === !!floating) return;
        toggleFloat(address);
    }

    function toggleFullscreen(address) {
        if (address) {
            Hyprland.dispatch("focuswindow address:" + address);
        }
        Hyprland.dispatch("fullscreen 1");
    }

    function setMaximized(address, maximized) {
        const win = _findToplevel(address);
        const isMax = !!(win && win.lastIpcObject && win.lastIpcObject.fullscreen > 0);
        if (win && isMax === !!maximized) return;
        if (address) {
            Hyprland.dispatch("focuswindow address:" + address);
        }
        Hyprland.dispatch(maximized ? "fullscreenstate 1 0" : "fullscreenstate 0 0");
    }

    function snapToplevel(address, edge) {
        if (address) {
            Hyprland.dispatch("focuswindow address:" + address);
        }
        if (edge === "left" || edge === "right" || edge === "up" || edge === "down") {
            Hyprland.dispatch("movewindow " + edge.charAt(0));
        }
    }

    function layoutCommand(cmd) {
        if (cmd) {
            Hyprland.dispatch(cmd);
        }
    }

    function setMonitorPower(monitorName, on) {
        var state = on ? "on" : "off";
        if (monitorName) {
            Hyprland.dispatch("dpms " + state + " " + monitorName);
        } else {
            Hyprland.dispatch("dpms " + state);
        }
    }

    function setMonitorTransform(monitorName, transform) {
        if (!monitorName) return;
        _runCmd(["hyprctl", "keyword", "monitor", monitorName + ",preferred,auto,auto,transform," + transform]);
    }

    function oskCommand(action) {
        var normalized = (action === "split") ? "toggle_split" : action;
        if (normalized !== "toggle" && normalized !== "show" && normalized !== "hide"
                && normalized !== "toggle_split" && normalized !== "reset") {
            normalized = "toggle";
        }
        _runCmd(["hyprctl", "eval", "hl.plugin.futaba." + normalized + "()"]);
    }

    function execApp(command) {
        if (command) {
            Hyprland.dispatch("exec " + command);
        }
    }
}
