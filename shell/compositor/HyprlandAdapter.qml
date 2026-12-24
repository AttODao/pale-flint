// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/AppLaunchModel.js" as AppLaunchModel
import "ToplevelModel.js" as ToplevelModel
import "HyprlandLua.js" as HyprlandLua
import "HyprlandCompat.js" as HyprlandCompat

Scope {
    id: root

    readonly property var monitors: {
        void root._monitorRev;
        return Hyprland.monitors ? Hyprland.monitors.values : [];
    }
    readonly property var workspaces: {
        void root._workspaceRev;
        return Hyprland.workspaces ? Hyprland.workspaces.values : [];
    }
    readonly property var _rawToplevels: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var toplevels: {
        void root._toplevelRev;
        return ToplevelModel.filterLiveHyprlandToplevels(_rawToplevels, root._closedAddresses);
    }
    readonly property var focusedMonitor: {
        void root._monitorRev;
        return Hyprland.focusedMonitor;
    }
    readonly property var activeWorkspace: {
        void root._workspaceRev;
        return Hyprland.focusedWorkspace;
    }
    readonly property var activeToplevel: {
        void root._toplevelRev;
        if (!root._hasFocusedWindow) return null;
        const norm = ToplevelModel.normalizeToplevel(Hyprland.activeToplevel);
        if (!ToplevelModel.isLiveHyprlandToplevel(norm, root._closedAddresses)) return null;
        if (root.activeWorkspace
                && typeof root.activeWorkspace.id === "number"
                && root.activeWorkspace.id > 0
                && norm
                && norm.workspaceId > 0
                && norm.workspaceId !== root.activeWorkspace.id
                && !norm.pinned) {
            return null;
        }
        return norm;
    }

    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)
    signal configReloaded()
    signal futabaVisibilityChanged(bool visible)
    signal futabaSplitChanged(bool split)

    property int _toplevelRev: 0
    property int _workspaceRev: 0
    property int _monitorRev: 0
    readonly property int _revision: _toplevelRev + _workspaceRev + _monitorRev
    property bool _pendingWorkspaceBump: false
    property bool _pendingMonitorBump: false
    property bool _hyprlandReady: false
    property bool _pendingRefresh: false
    property bool _hasFocusedWindow: true
    property var _knownAddresses: ({})
    property var _closedAddresses: ({})
    property var _floatingMirror: ({})
    property var _pinnedMirror: ({})
    property string _ipcMode: "lua"
    property bool _ipcProbed: false
    property string _hyprlandVersion: ""
    property string _activeLayout: "dwindle"
    property bool _futabaLoaded: false
    property bool _futabaProbed: false
    property var _savedDecoration: null
    property bool _isGaplessApplied: false
    property bool _snapshotInFlight: false
    property var _pendingGapless: null
    property int _snapshotGen: 0

    readonly property bool hyprlandReady: _hyprlandReady
    readonly property string ipcMode: _ipcMode
    readonly property bool ipcProbed: _ipcProbed
    readonly property string hyprlandVersion: _hyprlandVersion
    readonly property string activeLayout: _activeLayout
    readonly property bool futabaLoaded: _futabaLoaded
    readonly property bool futabaProbed: _futabaProbed

    Timer {
        id: _refreshBumpTimer
        interval: 60
        repeat: false
        onTriggered: {
            root._pruneClosedAddresses(Date.now());
            root._toplevelRev++;
            if (root._pendingWorkspaceBump) {
                root._pendingWorkspaceBump = false;
                root._workspaceRev++;
            }
            if (root._pendingMonitorBump) {
                root._pendingMonitorBump = false;
                root._monitorRev++;
                root.stateUpdated();
            }
            root._diffToplevels();
        }
    }

    Timer {
        id: _refreshRequestTimer
        interval: 35
        repeat: false
        onTriggered: root._refreshToplevels()
    }

    Timer {
        id: _startupReadyTimer
        interval: 800
        running: !root._hyprlandReady
        repeat: false
        onTriggered: root._markHyprlandReady()
    }

    onToplevelsChanged: _diffToplevels()

    Component.onCompleted: {
        _probeCompositorCapabilities();
        _diffToplevels();
    }

    Connections {
        target: Hyprland
        ignoreUnknownSignals: true
        function onFocusedWorkspaceChanged() {
            if (Hyprland.focusedWorkspace || Hyprland.focusedMonitor) {
                root._markHyprlandReady();
            }
            root._workspaceRev++;
        }
        function onFocusedMonitorChanged() {
            if (Hyprland.focusedWorkspace || Hyprland.focusedMonitor) {
                root._markHyprlandReady();
            }
            root._monitorRev++;
            root.stateUpdated();
        }
        function onRawEvent(event) {
            const evName = (event && event.name) ? String(event.name) : "";
            if (evName === "activewindowv2") {
                root._hasFocusedWindow = String(event.data !== undefined && event.data !== null ? event.data : "").trim().length > 0;
                root._toplevelRev++;
            } else if (evName === "activewindow") {
                root._hasFocusedWindow = (String(event.data || "").trim() !== "," && String(event.data || "").trim().length > 0);
                root._toplevelRev++;
            }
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
                root._toplevelRev++;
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
                root._hasFocusedWindow = true;
                root._refreshToplevels();
                root._toplevelRev++;
            } else if (evName === "movewindow"
                    || evName === "movewindowv2"
                    || evName === "windowtitle"
                    || evName === "windowtitlev2"
                    || evName === "fullscreen"
                    || evName === "changefloatingmode"
                    || evName === "activewindow"
                    || evName === "activewindowv2"
                    || evName === "workspace"
                    || evName === "workspacev2"
                    || evName === "createworkspace"
                    || evName === "createworkspacev2"
                    || evName === "destroyworkspace"
                    || evName === "destroyworkspacev2"
                    || evName === "moveworkspace"
                    || evName === "moveworkspacev2") {
                if (evName === "workspace"
                        || evName === "workspacev2"
                        || evName === "createworkspace"
                        || evName === "createworkspacev2"
                        || evName === "destroyworkspace"
                        || evName === "destroyworkspacev2"
                        || evName === "moveworkspace"
                        || evName === "moveworkspacev2") {
                    root._workspaceRev++;
                    root._pendingWorkspaceBump = true;
                }
                _refreshRequestTimer.interval = 35;
                _refreshRequestTimer.restart();
            }
            if (evName === "configreloaded") {
                root._resetDecorationSnapshot();
                root._probeCompositorCapabilities();
                root._pendingMonitorBump = true;
                _refreshRequestTimer.interval = 35;
                _refreshRequestTimer.restart();
                root.configReloaded();
            }
            if (evName === "futaba") {
                const evData = (event && event.data !== undefined && event.data !== null) ? String(event.data) : "";
                const parsed = HyprlandCompat.parseFutabaEvent(evName, evData);
                if (parsed) {
                    root._futabaLoaded = true;
                    root._futabaProbed = true;
                    if (parsed.kind === "visible") {
                        root.futabaVisibilityChanged(parsed.value);
                    } else if (parsed.kind === "split") {
                        root.futabaSplitChanged(parsed.value);
                    }
                }
            }
            if (evName === "focusedmon"
                    || evName === "focusedmonv2"
                    || evName === "monitoradded"
                    || evName === "monitoraddedv2"
                    || evName === "monitorremoved"
                    || evName === "monitorremovedv2") {
                root._monitorRev++;
                root._pendingMonitorBump = true;
                _refreshRequestTimer.interval = 35;
                _refreshRequestTimer.restart();
                root.stateUpdated();
            }
        }
    }

    Connections {
        target: Hyprland.focusedMonitor
        ignoreUnknownSignals: true
        function onWidthChanged() {
            root._monitorRev++;
            root.stateUpdated();
        }
        function onHeightChanged() {
            root._monitorRev++;
            root.stateUpdated();
        }
        function onTransformChanged() {
            root._monitorRev++;
            root.stateUpdated();
        }
        function onScaleChanged() {
            root._monitorRev++;
            root.stateUpdated();
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            required property ShellScreen modelData
            Connections {
                target: modelData
                ignoreUnknownSignals: true
                function onWidthChanged() {
                    root.refreshState();
                }
                function onHeightChanged() {
                    root.refreshState();
                }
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

    function _markHyprlandReady() {
        if (root._hyprlandReady) return;
        root._hyprlandReady = true;
        _startupReadyTimer.stop();
        root._toplevelRev++;
        root._workspaceRev++;
        root._monitorRev++;
        root.stateUpdated();
        if (root._pendingRefresh) {
            root._pendingRefresh = false;
            root._refreshToplevels();
        }
    }

    function _hasInitialHyprlandState() {
        return !!(
            Hyprland.focusedWorkspace
            || Hyprland.focusedMonitor
            || (Hyprland.monitors && Hyprland.monitors.values && Hyprland.monitors.values.length > 0)
            || (Hyprland.workspaces && Hyprland.workspaces.values && Hyprland.workspaces.values.length > 0)
        );
    }

    function _refreshToplevels() {
        if (!root._hyprlandReady) {
            if (_hasInitialHyprlandState()) {
                root._hyprlandReady = true;
                _startupReadyTimer.stop();
            } else {
                root._pendingRefresh = true;
                return;
            }
        }
        if (typeof Hyprland.refreshToplevels === "function") {
            Hyprland.refreshToplevels();
        }
        if (typeof Hyprland.refreshMonitors === "function") {
            Hyprland.refreshMonitors();
        }
        if (typeof Hyprland.refreshWorkspaces === "function") {
            Hyprland.refreshWorkspaces();
        }
        _refreshBumpTimer.restart();
    }

    function refreshState() {
        root._pendingWorkspaceBump = true;
        root._pendingMonitorBump = true;
        _refreshToplevels();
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

    CommandRunner {
        id: probeRunner
    }

    CommandRunner {
        id: optionQueryRunner
    }

    function _resetDecorationSnapshot() {
        _snapshotGen++;
        _snapshotInFlight = false;
        _pendingGapless = null;
        _isGaplessApplied = false;
        _savedDecoration = null;
    }

    function _refreshActiveLayout() {
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) return;
        optionQueryRunner.enqueue(["hyprctl", "getoption", "general:layout", "-j"], function(code, out) {
            if (code !== 0 || !out) return;
            const parsed = HyprlandCompat.parseLayoutOptionJson(out);
            if (parsed) {
                root._activeLayout = parsed;
            }
        });
    }

    function _probeCompositorCapabilities() {
        const envOverride = (Quickshell.env("PALE_FLINT_HYPRLAND_IPC") || "").trim().toLowerCase();
        const hasEnvOverride = (envOverride === "lua" || envOverride === "legacy");
        if (hasEnvOverride) {
            _ipcMode = envOverride;
            _ipcProbed = true;
        }
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) return;
        if (!hasEnvOverride) {
            let verOut = "";
            probeRunner.enqueue(["hyprctl", "version", "-j"], function(code, out) {
                if (code === 0 && out) {
                    verOut = String(out);
                    const parsed = HyprlandCompat.parseVersionJson(verOut);
                    if (parsed.valid) {
                        root._hyprlandVersion = parsed.raw;
                    }
                }
            });
            probeRunner.enqueue(["hyprctl", "eval", "return true"], function(code, out) {
                root._ipcMode = HyprlandCompat.detectIpcModeFromProbe(code, out, verOut);
                root._ipcProbed = true;
            });
        }
        probeRunner.enqueue(["hyprctl", "plugins", "list", "-j"], function(code, out) {
            if (code === 0) {
                root._futabaLoaded = HyprlandCompat.parseFutabaLoadedFromPluginsJson(out);
            } else {
                root._futabaLoaded = false;
            }
            root._futabaProbed = true;
        });
        _refreshActiveLayout();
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
        const argv = HyprlandCompat.monitorCommandArgv(spec, _ipcMode);
        if (!argv) {
            if (typeof callback === "function") callback(false);
            return false;
        }
        _runCmd(argv, function(code) {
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
        _dispatch(HyprlandCompat.focusWorkspace(workspaceId, _ipcMode));
    }

    function focusHomeWorkspace(workspaceId) {
        _dispatch(HyprlandCompat.focusWorkspace(workspaceId, _ipcMode));
    }

    function stepWorkspace(delta) {
        _dispatch(HyprlandCompat.stepWorkspace(delta, _ipcMode));
    }

    function moveToplevelToWorkspace(address, workspaceId) {
        _dispatch(HyprlandCompat.moveToplevelToWorkspace(address, workspaceId, _ipcMode));
    }

    function focusToplevel(address) {
        _dispatch(HyprlandCompat.focusToplevel(address, _ipcMode));
    }

    function closeToplevel(address) {
        _dispatch(HyprlandCompat.closeToplevel(address, _ipcMode));
    }

    function toggleFloat(address) {
        const addr = ToplevelModel.normalizeAddress(address);
        if (addr) {
            delete _floatingMirror[addr];
        }
        _dispatch(HyprlandCompat.toggleFloat(addr, _ipcMode));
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
        _dispatch(HyprlandCompat.toggleFloat(addr, _ipcMode));
        if (addr) {
            _floatingMirror[addr] = target;
        }
    }

    function toggleFullscreen(address) {
        _dispatch(HyprlandCompat.focusToplevel(address, _ipcMode));
        _dispatch(HyprlandCompat.fullscreen("maximized", _ipcMode));
    }

    function setMaximized(address, maximized, trueFullscreen) {
        const wantTrueFs = !!(maximized && trueFullscreen === true);
        if ((maximized || _ipcMode === "legacy") && address) {
            _dispatch(HyprlandCompat.focusToplevel(address, _ipcMode));
        }
        _dispatch(HyprlandCompat.maximizeState(maximized, wantTrueFs, address, _ipcMode));
        _refreshToplevels();
    }

    function snapToplevel(address, edge) {
        _dispatch(HyprlandCompat.focusToplevel(address, _ipcMode));
        _dispatch(HyprlandCompat.moveDirection(edge, _ipcMode));
    }

    function stackSplit(primary, secondary, orientation) {
        let isCurrentlyVertical = undefined;
        if (primary && secondary) {
            const pWin = _findToplevel(primary);
            const sWin = _findToplevel(secondary);
            if (pWin && sWin) {
                const dx = Math.abs(Number(pWin.x || 0) - Number(sWin.x || 0));
                const dy = Math.abs(Number(pWin.y || 0) - Number(sWin.y || 0));
                if (dx > 0 || dy > 0) {
                    isCurrentlyVertical = dy > dx;
                }
            }
        }
        const cmds = HyprlandCompat.stackSplitCommands(
            _activeLayout,
            orientation,
            primary,
            secondary,
            _ipcMode,
            isCurrentlyVertical
        );
        for (let i = 0; i < cmds.length; i++) {
            _dispatch(cmds[i]);
        }
    }

    function setSplitRatio(address, ratio, orientation, usableWidth, usableHeight, isSecondary) {
        const cmds = HyprlandCompat.splitRatioCommands(
            _activeLayout,
            ratio,
            orientation,
            address,
            usableWidth,
            usableHeight,
            _ipcMode,
            !!isSecondary
        );
        for (let i = 0; i < cmds.length; i++) {
            _dispatch(cmds[i]);
        }
    }

    function swapSplit(primary, secondary, orientation) {
        const isVert = (String(orientation || "horizontal") === "vertical");
        let dir = isVert ? "down" : "right";
        if (primary && secondary) {
            const pWin = _findToplevel(primary);
            const sWin = _findToplevel(secondary);
            if (pWin && sWin) {
                if (isVert) {
                    dir = (Number(pWin.y || 0) > Number(sWin.y || 0)) ? "up" : "down";
                } else {
                    dir = (Number(pWin.x || 0) > Number(sWin.x || 0)) ? "left" : "right";
                }
            }
        }
        const cmds = HyprlandCompat.swapSplitCommands(_activeLayout, orientation, primary, dir, _ipcMode);
        for (let i = 0; i < cmds.length; i++) {
            _dispatch(cmds[i]);
        }
    }

    function moveResizeFloating(address, x, y, w, h) {
        _dispatch(HyprlandCompat.resizeWindow(address, w, h, _ipcMode));
        _dispatch(HyprlandCompat.moveWindow(address, x, y, _ipcMode));
    }

    function stashFloating(address, stash, workspaceId, rect, skipFocus) {
        if (!address) return;
        moveToSpecialWorkspace(address, "pf-stash", !stash, workspaceId);
        if (!stash) {
            if (!skipFocus) {
                _dispatch(HyprlandCompat.focusToplevel(address, _ipcMode));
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
        _dispatch(HyprlandCompat.pinWindow(addr, _ipcMode));
        _pinnedMirror[addr] = target;
    }

    function moveToSpecialWorkspace(address, specialName, restore, workspaceId) {
        if (!address) return;
        const targetWs = (typeof workspaceId === "number" && workspaceId > 0)
            ? workspaceId
            : (activeWorkspace && typeof activeWorkspace.id === "number" ? activeWorkspace.id : 1);
        _dispatch(HyprlandCompat.moveToSpecialWorkspace(address, specialName, restore, targetWs, _ipcMode));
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
        _dispatch(HyprlandCompat.layoutCommand(cmd, _ipcMode));
    }

    function setMonitorPower(monitorName, on) {
        _dispatch(HyprlandCompat.dpms(on ? "on" : "off", monitorName, _ipcMode));
    }

    function toggleMonitorsPower() {
        _dispatch(HyprlandCompat.dpms("toggle", "", _ipcMode));
    }

    function sendBack() {
        _dispatch(HyprlandCompat.sendShortcut("", "XF86Back", _ipcMode));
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
        const argv = HyprlandCompat.monitorCommandArgv(cfg, _ipcMode);
        if (argv) {
            _runCmd(argv);
        }
    }

    function oskCommand(action) {
        const normalized = HyprlandCompat.normalizeOskAction(action);
        const dispatchExpr = HyprlandCompat.oskDispatchExpr(normalized, _ipcMode);
        let dispatched = false;
        if (dispatchExpr && typeof Hyprland.dispatch === "function") {
            try {
                Hyprland.dispatch(dispatchExpr);
                dispatched = true;
            } catch (e) {
                dispatched = false;
            }
        }
        if (!dispatched) {
            const argv = HyprlandCompat.oskCommandArgv(normalized, _ipcMode);
            _runCmd(argv);
        }
    }

    function setFutabaAutoShow(enabled) {
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) return;
        _runCmd(HyprlandCompat.futabaAutoShowArgv(!!enabled, _ipcMode));
    }

    function _applyGaplessFromSnapshot() {
        const cmd = HyprlandCompat.tabletStyleCommand(true, _savedDecoration, _ipcMode);
        if (!cmd) return;
        _isGaplessApplied = true;
        styleRunner.coalesce(cmd.argv);
    }

    function setTabletGaplessStyle(gapless) {
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (!sig) return;
        const want = !!gapless;
        if (want) {
            if (_isGaplessApplied) return;
            if (_savedDecoration && Object.keys(_savedDecoration).length > 0) {
                _applyGaplessFromSnapshot();
                return;
            }
            if (_snapshotInFlight) {
                _pendingGapless = true;
                return;
            }
            const gen = _snapshotGen;
            const keys = HyprlandCompat.DECORATION_KEYS;
            const snap = {};
            let remaining = keys.length;
            _snapshotInFlight = true;
            _pendingGapless = true;
            for (let i = 0; i < keys.length; i++) {
                (function(optKey) {
                    optionQueryRunner.enqueue(["hyprctl", "getoption", optKey, "-j"], function(code, out) {
                        if (gen !== root._snapshotGen) return;
                        if (code === 0 && out) {
                            const res = HyprlandCompat.extractDecorationOption(optKey, out);
                            if (res.valid && res.shortKey) {
                                snap[res.shortKey] = res.value;
                            }
                        }
                        remaining--;
                        if (remaining > 0) return;
                        root._snapshotInFlight = false;
                        const target = root._pendingGapless;
                        root._pendingGapless = null;
                        if (target === true && Object.keys(snap).length > 0) {
                            root._savedDecoration = snap;
                            root._applyGaplessFromSnapshot();
                        }
                    });
                })(keys[i]);
            }
            return;
        }
        if (_snapshotInFlight) {
            _pendingGapless = false;
            return;
        }
        if (!_isGaplessApplied) {
            return;
        }
        const restoreCmd = HyprlandCompat.tabletStyleCommand(false, _savedDecoration, _ipcMode);
        _isGaplessApplied = false;
        if (restoreCmd) {
            // Retain _savedDecoration until the restore command completes so a rapid
            // false -> true toggle cannot re-snapshot gapless (0/0/0/0) values.
            const gen = _snapshotGen;
            styleRunner.coalesce(restoreCmd.argv, function() {
                if (gen === root._snapshotGen && !root._isGaplessApplied) {
                    root._savedDecoration = null;
                }
            });
        } else {
            _savedDecoration = null;
        }
    }

    function execApp(command) {
        const cleanedCmd = AppLaunchModel.wrapShellCommandWithCleanFontconfig(command, {
            saved: Quickshell.env("PALE_FLINT_FONTCONFIG_SAVED") || "",
            origUnset: Quickshell.env("PALE_FLINT_ORIG_FONTCONFIG_UNSET") || "",
            origFontconfig: Quickshell.env("PALE_FLINT_ORIG_FONTCONFIG_FILE") || "",
            currentFontconfig: Quickshell.env("FONTCONFIG_FILE") || ""
        });
        _dispatch(HyprlandCompat.execCmd(cleanedCmd, _ipcMode));
    }
}
