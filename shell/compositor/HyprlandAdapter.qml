import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "ToplevelModel.js" as ToplevelModel

Scope {
    id: root

    readonly property var monitors: Hyprland.monitors ? Hyprland.monitors.values : []
    readonly property var workspaces: Hyprland.workspaces ? Hyprland.workspaces.values : []
    readonly property var _rawToplevels: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var toplevels: ToplevelModel.normalizeToplevelList(_rawToplevels)
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property var activeWorkspace: Hyprland.focusedWorkspace
    readonly property var activeToplevel: ToplevelModel.normalizeToplevel(Hyprland.activeToplevel)

    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)

    property var _knownAddresses: ({})
    property var _floatingMirror: ({})
    property var _pinnedMirror: ({})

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
                toplevelOpened(win);
            }
        }
        const prevKeys = Object.keys(prevMap);
        for (let j = 0; j < prevKeys.length; j++) {
            if (!nextMap[prevKeys[j]]) {
                delete _floatingMirror[prevKeys[j]];
                delete _pinnedMirror[prevKeys[j]];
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

    function focusHomeWorkspace(workspaceId) {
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
            delete _floatingMirror[String(address)];
            Hyprland.dispatch("togglefloating address:" + address);
        } else {
            Hyprland.dispatch("togglefloating");
        }
    }

    function setFloating(address, floating, force) {
        const addr = String(address || "");
        const target = !!floating;
        if (!force && addr) {
            if (Object.prototype.hasOwnProperty.call(_floatingMirror, addr)) {
                if (_floatingMirror[addr] === target) return;
            } else {
                const win = _findToplevel(addr);
                if (win && win.raw && win.raw.lastIpcObject
                        && win.raw.lastIpcObject.floating !== undefined
                        && !!win.raw.lastIpcObject.floating === target) {
                    _floatingMirror[addr] = target;
                    return;
                }
            }
        }
        if (addr) {
            Hyprland.dispatch("togglefloating address:" + addr);
            _floatingMirror[addr] = target;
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

    function setMaximized(address, maximized) {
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

    function setSplitRatio(address, ratio) {
        var r = Number(ratio);
        if (!isFinite(r) || r <= 0) r = 0.5;
        r = Math.max(0.2, Math.min(0.8, Math.round(r * 100) / 100));
        if (address) {
            Hyprland.dispatch("focuswindow address:" + address);
        }
        Hyprland.dispatch("splitratio exact " + r);
        Hyprland.dispatch("layoutmsg colresize " + r);
    }

    function swapSplit(primary, secondary, orientation) {
        if (primary) {
            Hyprland.dispatch("focuswindow address:" + primary);
        }
        var dir = (String(orientation || "horizontal") === "vertical") ? "d" : "r";
        Hyprland.dispatch("swapwindow " + dir);
        if (dir === "r") {
            Hyprland.dispatch("layoutmsg swapcol r");
        }
    }

    function moveResizeFloating(address, x, y, w, h) {
        var rx = Math.round(Number(x || 0));
        var ry = Math.round(Number(y || 0));
        var rw = Math.max(100, Math.round(Number(w || 400)));
        var rh = Math.max(100, Math.round(Number(h || 300)));
        var suffix = address ? (",address:" + address) : "";
        Hyprland.dispatch("resizewindowpixel exact " + rw + " " + rh + suffix);
        Hyprland.dispatch("movewindowpixel exact " + rx + " " + ry + suffix);
    }

    function stashFloating(address, stash, workspaceId, rect) {
        if (!address) return;
        moveToSpecialWorkspace(address, "pf-stash", !stash, workspaceId);
        if (!stash) {
            Hyprland.dispatch("focuswindow address:" + address);
            if (rect && typeof rect.width === "number" && typeof rect.height === "number") {
                moveResizeFloating(address, rect.x, rect.y, rect.width, rect.height);
            }
        }
    }

    function setPinned(address, pinned, force) {
        const addr = String(address || "");
        if (!addr) return;
        const target = !!pinned;
        if (!force) {
            if (Object.prototype.hasOwnProperty.call(_pinnedMirror, addr)) {
                if (_pinnedMirror[addr] === target) return;
            } else {
                const win = _findToplevel(addr);
                if (win && win.raw && win.raw.lastIpcObject
                        && win.raw.lastIpcObject.pinned !== undefined
                        && !!win.raw.lastIpcObject.pinned === target) {
                    _pinnedMirror[addr] = target;
                    return;
                }
            }
        }
        Hyprland.dispatch("pin address:" + addr);
        _pinnedMirror[addr] = target;
    }

    function moveToSpecialWorkspace(address, specialName, restore, workspaceId) {
        if (!address) return;
        const name = String(specialName || "pf-stash");
        if (!restore) {
            Hyprland.dispatch("movetoworkspacesilent special:" + name + ",address:" + address);
            return;
        }
        const targetWs = (typeof workspaceId === "number" && workspaceId > 0)
            ? workspaceId
            : (activeWorkspace && typeof activeWorkspace.id === "number" ? activeWorkspace.id : 1);
        Hyprland.dispatch("movetoworkspacesilent " + targetWs + ",address:" + address);
    }

    function setSlideOverHidden(address, hidden, workspaceId) {
        if (!address) return;
        if (hidden) {
            setPinned(address, false);
            moveToSpecialWorkspace(address, "pf-slideover", false, workspaceId);
        } else {
            moveToSpecialWorkspace(address, "pf-slideover", true, workspaceId);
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

    function toggleMonitorsPower() {
        Hyprland.dispatch("dpms toggle");
    }

    function sendBack() {
        Hyprland.dispatch("sendshortcut ,XF86Back,");
    }

    function setMonitorTransform(monitorName, transform) {
        if (!monitorName) return;
        var mon = null;
        for (var i = 0; i < monitors.length; i++) {
            if (monitors[i] && String(monitors[i].name || "") === String(monitorName)) {
                mon = monitors[i];
                break;
            }
        }
        if (mon && Number(mon.width || 0) > 0 && Number(mon.height || 0) > 0) {
            var hz = Math.round(Number(mon.refreshRate || 60));
            var sc = (Number(mon.scale) > 0) ? Number(mon.scale) : 1;
            var spec = monitorName + "," + Math.round(mon.width) + "x" + Math.round(mon.height)
                + "@" + (hz > 0 ? hz : 60) + "," + Math.round(mon.x || 0) + "x" + Math.round(mon.y || 0)
                + "," + sc + ",transform," + transform;
            _runCmd(["hyprctl", "keyword", "monitor", spec]);
            return;
        }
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
