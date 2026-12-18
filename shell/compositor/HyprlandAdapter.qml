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

    function toggleFullscreen(address) {
        if (address) {
            Hyprland.dispatch("focuswindow address:" + address);
        }
        Hyprland.dispatch("fullscreen 1");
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
