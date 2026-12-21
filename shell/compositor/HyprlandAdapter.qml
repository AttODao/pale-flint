import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "ToplevelModel.js" as ToplevelModel
import "HyprlandLua.js" as HyprlandLua

Scope {
    id: root

    readonly property var monitors: Hyprland.monitors ? Hyprland.monitors.values : []
    readonly property var workspaces: Hyprland.workspaces ? Hyprland.workspaces.values : []
    readonly property var _rawToplevels: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var toplevels: {
        void root._revision;
        return ToplevelModel.filterLiveHyprlandToplevels(_rawToplevels, root._closedAddresses);
    }
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property var activeWorkspace: Hyprland.focusedWorkspace
    readonly property var activeToplevel: {
        void root._revision;
        const norm = ToplevelModel.normalizeToplevel(Hyprland.activeToplevel);
        return ToplevelModel.isLiveHyprlandToplevel(norm, root._closedAddresses) ? norm : null;
    }

    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)
    signal configReloaded()

    property int _revision: 0
    property var _knownAddresses: ({})
    property var _closedAddresses: ({})
    property var _floatingMirror: ({})
    property var _pinnedMirror: ({})

    Timer {
        id: _refreshBumpTimer
        interval: 60
        repeat: false
        onTriggered: {
            root._pruneClosedAddresses(Date.now());
            root._revision++;
            root._diffToplevels();
        }
    }

    Timer {
        id: _refreshRequestTimer
        interval: 35
        repeat: false
        onTriggered: root._refreshToplevels()
    }

    onToplevelsChanged: _diffToplevels()

    Component.onCompleted: {
        _refreshToplevels();
        _diffToplevels();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const evName = (event && event.name) ? String(event.name) : "";
            if (evName === "changefloatingmode") {
                const evData = (event && event.data !== undefined && event.data !== null) ? String(event.data) : "";
                const parts = evData.split(",");
                const addr = parts.length > 0 ? ToplevelModel.normalizeAddress(parts[0]) : "";
                if (addr) {
                    delete root._floatingMirror[addr];
                    delete root._pinnedMirror[addr];
                } else {
                    root._floatingMirror = ({});
                    root._pinnedMirror = ({});
                }
            }
            if (evName === "closewindow") {
                const evData = (event && event.data !== undefined && event.data !== null) ? String(event.data) : "";
                const addr = ToplevelModel.extractEventAddress(evData);
                const key = ToplevelModel.addressKey(addr);
                if (key) {
                    const now = Date.now();
                    const pruned = root._pruneClosedMap(root._closedAddresses, now);
                    pruned.map[key] = now;
                    root._closedAddresses = pruned.map;
                    delete root._floatingMirror[addr];
                    delete root._pinnedMirror[addr];
                }
                root._revision++;
                root._diffToplevels();
                _refreshRequestTimer.interval = 80;
                _refreshRequestTimer.restart();
            } else if (evName === "openwindow") {
                const evData = (event && event.data !== undefined && event.data !== null) ? String(event.data) : "";
                const addr = ToplevelModel.extractEventAddress(evData);
                const key = ToplevelModel.addressKey(addr);
                if (key && root._closedAddresses
                        && Object.prototype.hasOwnProperty.call(root._closedAddresses, key)
                        && root._closedAddresses[key]) {
                    const prev = root._closedAddresses;
                    const nextClosed = {};
                    const prevKeys = Object.keys(prev);
                    for (let i = 0; i < prevKeys.length; i++) {
                        if (prevKeys[i] !== key) {
                            nextClosed[prevKeys[i]] = prev[prevKeys[i]];
                        }
                    }
                    root._closedAddresses = nextClosed;
                }
                root._refreshToplevels();
                root._revision++;
            } else if (evName === "movewindow"
                    || evName === "movewindowv2"
                    || evName === "windowtitle"
                    || evName === "windowtitlev2"
                    || evName === "fullscreen"
                    || evName === "changefloatingmode"
                    || evName === "activewindow"
                    || evName === "activewindowv2"
                    || evName === "workspace"
                    || evName === "workspacev2") {
                _refreshRequestTimer.interval = 35;
                _refreshRequestTimer.restart();
            }
            if (evName === "configreloaded") {
                root.configReloaded();
            }
            if (evName === "focusedmon"
                    || evName === "focusedmonv2"
                    || evName === "monitoradded"
                    || evName === "monitoraddedv2") {
                root.stateUpdated();
            }
        }
    }

    function _rawAddressKeySet() {
        const present = {};
        const rawList = ListUtil.isListLike(_rawToplevels) ? _rawToplevels : [];
        for (let i = 0; i < rawList.length; i++) {
            const rawWin = rawList[i];
            if (!rawWin) continue;
            const norm = ToplevelModel.normalizeToplevel(rawWin);
            const key = norm ? ToplevelModel.addressKey(norm.address) : "";
            if (key) {
                present[key] = true;
            }
        }
        return present;
    }

    function _pruneClosedMap(map, nowMs) {
        const ts = (typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : Date.now();
        const src = map || ({});
        const keys = Object.keys(src);
        const next = {};
        let changed = false;
        const present = keys.length > 0 ? root._rawAddressKeySet() : ({});
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const closedAt = Number(src[k]);
            const ageMs = isFinite(closedAt) ? (ts - closedAt) : 0;
            if (ageMs > 5000 && !present[k]) {
                changed = true;
                continue;
            }
            next[k] = src[k];
        }
        return { map: next, changed: changed };
    }

    function _pruneClosedAddresses(nowMs) {
        const res = root._pruneClosedMap(root._closedAddresses, nowMs);
        if (res.changed) {
            root._closedAddresses = res.map;
        }
    }

    function _refreshToplevels() {
        if (typeof Hyprland.refreshToplevels === "function") {
            Hyprland.refreshToplevels();
        }
        _refreshBumpTimer.restart();
    }

    function _diffToplevels() {
        const list = ListUtil.isListLike(toplevels) ? toplevels : [];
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
        const target = ToplevelModel.normalizeAddress(address);
        const list = ListUtil.isListLike(toplevels) ? toplevels : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && String(list[i].address || "") === target) {
                return list[i];
            }
        }
        return null;
    }

    CommandRunner {
        id: helperRunner
    }

    CommandRunner {
        id: styleRunner
    }

    CommandRunner {
        id: monitorsQueryRunner
    }

    CommandRunner {
        id: devicesQueryRunner
    }

    function _dispatch(expr) {
        if (expr) {
            Hyprland.dispatch(expr);
        }
    }

    function _runCmd(argv, onDone) {
        helperRunner.enqueue(argv, onDone);
    }

    function queryMonitorsJson(callback) {
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) {
            if (typeof callback === "function") callback(false, "");
            return;
        }
        monitorsQueryRunner.enqueue(["hyprctl", "monitors", "-j"], function(code, out) {
            const text = String(out || "");
            if (typeof callback === "function") {
                callback(code === 0 && text.trim().length > 0, text);
            }
        });
    }

    function applyMonitorConfig(spec, callback) {
        const expr = (typeof spec === "string")
            ? spec
            : HyprlandLua.monitor(spec, spec ? spec.refreshRate : undefined);
        if (!expr) {
            if (typeof callback === "function") callback(false);
            return false;
        }
        _runCmd(["hyprctl", "eval", expr], function(code) {
            if (typeof callback === "function") callback(code === 0);
        });
        return true;
    }

    function queryDevicesJson(callback) {
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) {
            if (typeof callback === "function") callback(false, "");
            return;
        }
        devicesQueryRunner.coalesce(["hyprctl", "devices", "-j"], function(code, out) {
            const text = String(out || "");
            if (typeof callback === "function") {
                callback(code === 0 && text.trim().length > 0, text);
            }
        });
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
        _dispatch(HyprlandLua.focusWorkspace(workspaceId));
    }

    function focusHomeWorkspace(workspaceId) {
        _dispatch(HyprlandLua.focusWorkspace(workspaceId));
    }

    function stepWorkspace(delta) {
        _dispatch(HyprlandLua.stepWorkspace(delta));
    }

    function moveToplevelToWorkspace(address, workspaceId) {
        _dispatch(HyprlandLua.moveToplevelToWorkspace(address, workspaceId));
    }

    function focusToplevel(address) {
        _dispatch(HyprlandLua.focusToplevel(address));
    }

    function closeToplevel(address) {
        _dispatch(HyprlandLua.closeToplevel(address));
    }

    function toggleFloat(address) {
        const addr = ToplevelModel.normalizeAddress(address);
        if (addr) {
            delete _floatingMirror[addr];
        }
        _dispatch(HyprlandLua.toggleFloat(addr));
    }

    function setFloating(address, floating, force) {
        const addr = ToplevelModel.normalizeAddress(address);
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
        _dispatch(HyprlandLua.toggleFloat(addr));
        if (addr) {
            _floatingMirror[addr] = target;
        }
    }

    function toggleFullscreen(address) {
        _dispatch(HyprlandLua.focusToplevel(address));
        _dispatch(HyprlandLua.fullscreen("maximized"));
    }

    function setMaximized(address, maximized) {
        if (maximized && address) {
            _dispatch(HyprlandLua.focusToplevel(address));
        }
        _dispatch(HyprlandLua.maximizeState(maximized, false, address));
        _refreshToplevels();
    }

    function snapToplevel(address, edge) {
        _dispatch(HyprlandLua.focusToplevel(address));
        _dispatch(HyprlandLua.moveDirection(edge));
    }

    function stackSplit(primary, secondary, orientation) {
        var cmds = (String(orientation || "horizontal") === "vertical")
            ? HyprlandLua.portraitSplitStack(primary, secondary)
            : HyprlandLua.landscapeSplitUnstack(primary, secondary);
        for (var i = 0; i < cmds.length; i++) {
            _dispatch(cmds[i]);
        }
    }

    function setSplitRatio(address, ratio, orientation, usableWidth, usableHeight) {
        if (String(orientation || "horizontal") === "vertical") {
            var uw = Math.max(100, Math.round(Number(usableWidth) || 1068));
            var uh = Math.max(200, Math.round(Number(usableHeight) || 1600));
            var paneH = Math.max(100, Math.round(uh * HyprlandLua.clampSplitRatio(ratio)));
            _dispatch(HyprlandLua.focusToplevel(address));
            _dispatch(HyprlandLua.layoutCommand("colresize 1.0"));
            _dispatch(HyprlandLua.resizeWindow(address, uw, paneH));
            return;
        }
        _dispatch(HyprlandLua.focusToplevel(address));
        _dispatch(HyprlandLua.splitRatio(ratio));
    }

    function swapSplit(primary, secondary, orientation) {
        _dispatch(HyprlandLua.focusToplevel(primary));
        var isVert = (String(orientation || "horizontal") === "vertical");
        var dir = isVert ? "down" : "right";
        if (primary && secondary) {
            var pWin = _findToplevel(primary);
            var sWin = _findToplevel(secondary);
            if (pWin && sWin) {
                if (isVert) {
                    dir = (Number(pWin.y || 0) > Number(sWin.y || 0)) ? "up" : "down";
                } else {
                    dir = (Number(pWin.x || 0) > Number(sWin.x || 0)) ? "left" : "right";
                }
            }
        }
        _dispatch(HyprlandLua.swapDirection(dir));
        if (!isVert) {
            _dispatch(HyprlandLua.layoutCommand(dir === "left" ? "swapcol l" : "swapcol r"));
        }
    }

    function moveResizeFloating(address, x, y, w, h) {
        _dispatch(HyprlandLua.resizeWindow(address, w, h));
        _dispatch(HyprlandLua.moveWindow(address, x, y));
    }

    function stashFloating(address, stash, workspaceId, rect, skipFocus) {
        if (!address) return;
        moveToSpecialWorkspace(address, "pf-stash", !stash, workspaceId);
        if (!stash) {
            if (!skipFocus) {
                _dispatch(HyprlandLua.focusToplevel(address));
            }
            if (rect && typeof rect.width === "number" && typeof rect.height === "number") {
                moveResizeFloating(address, rect.x, rect.y, rect.width, rect.height);
            }
        }
    }

    function setPinned(address, pinned, force) {
        const addr = ToplevelModel.normalizeAddress(address);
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
        _dispatch(HyprlandLua.pinWindow(addr));
        _pinnedMirror[addr] = target;
    }

    function moveToSpecialWorkspace(address, specialName, restore, workspaceId) {
        if (!address) return;
        const targetWs = (typeof workspaceId === "number" && workspaceId > 0)
            ? workspaceId
            : (activeWorkspace && typeof activeWorkspace.id === "number" ? activeWorkspace.id : 1);
        _dispatch(HyprlandLua.moveToSpecialWorkspace(address, specialName, restore, targetWs));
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
        _dispatch(HyprlandLua.layoutCommand(cmd));
    }

    function setMonitorPower(monitorName, on) {
        _dispatch(HyprlandLua.dpms(on ? "on" : "off", monitorName));
    }

    function toggleMonitorsPower() {
        _dispatch(HyprlandLua.dpms("toggle"));
    }

    function sendBack() {
        _dispatch(HyprlandLua.sendShortcut("", "XF86Back"));
    }

    function setMonitorTransform(monitorName, transform) {
        if (!monitorName) return;
        var mon = null;
        var list = ListUtil.isListLike(monitors) ? monitors : [];
        for (var i = 0; i < list.length; i++) {
            if (list[i] && String(list[i].name || "") === String(monitorName)) {
                mon = list[i];
                break;
            }
        }
        var cfg = {
            name: String(monitorName),
            transform: transform
        };
        if (mon && Number(mon.width || 0) > 0 && Number(mon.height || 0) > 0) {
            var hz = Math.round(Number(mon.refreshRate || 60));
            cfg.width = Math.round(Number(mon.width));
            cfg.height = Math.round(Number(mon.height));
            cfg.refreshRate = hz > 0 ? hz : 60;
            if (mon.x !== undefined && mon.x !== null && mon.x !== "" && isFinite(Number(mon.x))) {
                cfg.x = Number(mon.x);
            }
            if (mon.y !== undefined && mon.y !== null && mon.y !== "" && isFinite(Number(mon.y))) {
                cfg.y = Number(mon.y);
            }
            var sc = Number(mon.scale);
            if (isFinite(sc) && sc > 0) {
                cfg.scale = sc;
            }
        }
        var expr = HyprlandLua.monitor(cfg);
        if (expr) {
            _runCmd(["hyprctl", "eval", expr]);
        }
    }

    function oskCommand(action) {
        var normalized = (action === "split") ? "toggle_split" : action;
        if (normalized !== "toggle" && normalized !== "show" && normalized !== "hide"
                && normalized !== "toggle_split" && normalized !== "reset") {
            normalized = "toggle";
        }
        _runCmd(["hyprctl", "eval", "hl.plugin.futaba." + normalized + "()"]);
    }

    function setTabletGaplessStyle(gapless) {
        var expr = HyprlandLua.tabletLayoutStyle(!!gapless);
        if (!expr) return;
        styleRunner.coalesce(["hyprctl", "eval", expr]);
    }

    function execApp(command) {
        _dispatch(HyprlandLua.execCmd(command));
    }
}
