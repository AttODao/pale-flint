// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/BarLayoutModel.js" as BarLayoutModel
import "../core/FileIO.js" as FileIO
import "../core/ListUtil.js" as ListUtil
import "ToplevelModel.js" as ToplevelModel
import "HyprlandLua.js" as HyprlandLua

QtObject {
    id: root

    property string fixturePath: ""
    property var monitors: []
    property var workspaces: []
    property var toplevels: []
    property var focusedMonitor: null
    property var activeWorkspace: null
    property var activeToplevel: null
    property var commandLog: []
    property bool tabletGaplessStyle: false
    property bool mockMonitorsQueryOk: true
    property string mockMonitorsJson: ""
    property bool mockDevicesQueryOk: true
    property var mockDevicesObj: null
    property bool futabaLoaded: false
    property bool futabaProbed: false
    property var futabaAutoShow: null

    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)
    signal configReloaded()
    signal futabaVisibilityChanged(bool visible)
    signal futabaSplitChanged(bool split)

    function openToplevel(toplevel) {
        const norm = ToplevelModel.normalizeToplevel(toplevel);
        if (!norm || !norm.address) return;
        norm.raw = null;
        const next = toplevels.slice();
        next.push(norm);
        toplevels = next;
        _recomputeFocused();
        toplevelOpened(norm);
        stateUpdated();
    }

    function loadFixture(path) {
        fixturePath = path || "";
        if (!fixturePath) return false;
        const parsed = FileIO.readJson(fixturePath);
        if (parsed && typeof parsed === "object") {
            loadFixtureObject(parsed);
            return true;
        }
        return false;
    }

    function loadFixtureObject(data) {
        if (!data || typeof data !== "object") return;
        monitors = data.monitors ? data.monitors.slice() : [];
        workspaces = data.workspaces ? data.workspaces.slice() : [];
        const normList = ToplevelModel.normalizeToplevelList(data.toplevels || []);
        for (let i = 0; i < normList.length; i++) {
            normList[i].raw = null;
        }
        toplevels = normList;
        commandLog = [];
        _recomputeFocused();
        stateUpdated();
    }

    function _recomputeFocused() {
        let fm = null;
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].focused) {
                fm = monitors[i];
                break;
            }
        }
        focusedMonitor = fm || (monitors.length > 0 ? monitors[0] : null);

        let aw = null;
        if (focusedMonitor && focusedMonitor.activeWorkspaceId !== undefined) {
            for (let j = 0; j < workspaces.length; j++) {
                if (workspaces[j].id === focusedMonitor.activeWorkspaceId) {
                    aw = workspaces[j];
                    break;
                }
            }
        }
        activeWorkspace = aw || (workspaces.length > 0 ? workspaces[0] : null);

        let at = null;
        for (let k = 0; k < toplevels.length; k++) {
            if (toplevels[k].focused) {
                at = toplevels[k];
                break;
            }
        }
        activeToplevel = at;
    }

    function _record(cmd, args) {
        const next = commandLog.slice();
        next.push({ command: cmd, args: args });
        commandLog = next;
    }

    function isPortrait(mon) {
        const m = mon || focusedMonitor;
        if (!m) return false;
        const transform = m.transform || 0;
        const rotated = (transform === 1 || transform === 3 || transform === 5 || transform === 7);
        const w = rotated ? m.height : m.width;
        const h = rotated ? m.width : m.height;
        return h > w;
    }

    function focusWorkspace(workspaceId) {
        _record("focusWorkspace", { workspaceId: workspaceId });
        if (focusedMonitor) {
            focusedMonitor.activeWorkspaceId = workspaceId;
        }
        for (let i = 0; i < workspaces.length; i++) {
            workspaces[i].active = (workspaces[i].id === workspaceId);
        }
        _recomputeFocused();
        stateUpdated();
    }

    function focusHomeWorkspace(workspaceId) {
        _record("focusHomeWorkspace", { workspaceId: workspaceId });
        if (focusedMonitor) {
            focusedMonitor.activeWorkspaceId = workspaceId;
        }
        for (let i = 0; i < workspaces.length; i++) {
            workspaces[i].active = (workspaces[i].id === workspaceId);
        }
        _recomputeFocused();
        stateUpdated();
    }

    function queryMonitorsJson(callback) {
        _record("queryMonitorsJson", {});
        if (typeof callback !== "function") return;
        if (!mockMonitorsQueryOk) {
            callback(false, "");
            return;
        }
        const json = (mockMonitorsJson && mockMonitorsJson.length > 0)
            ? mockMonitorsJson
            : JSON.stringify(monitors || []);
        callback(true, json);
    }

    function applyMonitorConfig(spec, callback) {
        const luaExpr = (typeof spec === "string")
            ? spec
            : HyprlandLua.monitor(spec, spec ? spec.refreshRate : undefined);
        if (!luaExpr) {
            if (typeof callback === "function") callback(false);
            return false;
        }
        _record("applyMonitorConfig", { spec: spec, luaExpr: luaExpr });
        if (typeof callback === "function") callback(true);
        return true;
    }

    function queryDevicesJson(callback) {
        _record("queryDevicesJson", {});
        if (typeof callback !== "function") return;
        if (!mockDevicesQueryOk) {
            callback(false, "");
            return;
        }
        const payload = mockDevicesObj || { keyboards: [], mice: [] };
        callback(true, JSON.stringify(payload));
    }

    function stepWorkspace(delta) {
        const step = Number(delta) || 0;
        if (step === 0) return;
        const curId = (activeWorkspace && typeof activeWorkspace.id === "number") ? activeWorkspace.id : 1;
        let targetId = Math.max(1, curId + (step > 0 ? 1 : -1));
        if (ListUtil.isListLike(workspaces) && workspaces.length > 0) {
            let idx = -1;
            for (let i = 0; i < workspaces.length; i++) {
                if (workspaces[i].id === curId) {
                    idx = i;
                    break;
                }
            }
            if (idx >= 0) {
                const nextIdx = Math.max(0, Math.min(workspaces.length - 1, idx + (step > 0 ? 1 : -1)));
                targetId = workspaces[nextIdx].id;
            }
        }
        focusWorkspace(targetId);
    }

    function moveToplevelToWorkspace(address, workspaceId) {
        _record("moveToplevelToWorkspace", { address: address, workspaceId: workspaceId });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].workspaceId = workspaceId;
                break;
            }
        }
        toplevels = toplevels.slice();
        stateUpdated();
    }

    function focusToplevel(address) {
        _record("focusToplevel", { address: address });
        for (let i = 0; i < toplevels.length; i++) {
            toplevels[i].focused = (toplevels[i].address === address);
        }
        _recomputeFocused();
        stateUpdated();
    }

    function closeToplevel(address) {
        _record("closeToplevel", { address: address });
        const next = [];
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address !== address) {
                next.push(toplevels[i]);
            }
        }
        toplevels = next;
        _recomputeFocused();
        toplevelClosed(String(address || ""));
        stateUpdated();
    }

    function toggleFloat(address) {
        _record("toggleFloat", { address: address });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].floating = !toplevels[i].floating;
                break;
            }
        }
        stateUpdated();
    }

    function setFloating(address, floating) {
        _record("setFloating", { address: address, floating: !!floating });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].floating = !!floating;
                break;
            }
        }
        stateUpdated();
    }

    function toggleFullscreen(address) {
        _record("toggleFullscreen", { address: address });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].fullscreen = !toplevels[i].fullscreen;
                toplevels[i].maximized = toplevels[i].fullscreen;
                break;
            }
        }
        stateUpdated();
    }

    function setMaximized(address, maximized, trueFullscreen) {
        const trueFs = !!(maximized && (trueFullscreen === true || BarLayoutModel.shouldUseTrueFullscreen(
            Profile.isTabletFullscreen,
            !!(Config.bar && Config.bar.tabletAlwaysVisible === true),
            !Config.bar || Config.bar.tabletReserveSpace !== false
        )));
        const internalMode = maximized ? (trueFs ? 2 : 1) : 0;
        const clientMode = (maximized && trueFs) ? 2 : 0;
        _record("setMaximized", {
            address: address,
            maximized: !!maximized,
            trueFullscreen: trueFs,
            internalMode: internalMode,
            clientMode: clientMode
        });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].maximized = !!(maximized && !trueFs);
                toplevels[i].fullscreen = !!maximized;
                toplevels[i].trueFullscreen = trueFs;
                toplevels[i].fullscreenClient = clientMode;
                break;
            }
        }
        stateUpdated();
    }

    function snapToplevel(address, edge) {
        _record("snapToplevel", { address: address, edge: edge });
        stateUpdated();
    }

    function stackSplit(primary, secondary, orientation) {
        _record("stackSplit", {
            primary: primary,
            secondary: secondary,
            orientation: String(orientation || "horizontal")
        });
        stateUpdated();
    }

    function setSplitRatio(address, ratio, orientation, usableWidth, usableHeight, isSecondary) {
        void isSecondary;
        _record("setSplitRatio", {
            address: address,
            ratio: Number(ratio || 0.5),
            orientation: String(orientation || "horizontal"),
            usableWidth: (typeof usableWidth === "number" && usableWidth > 0) ? Math.round(usableWidth) : 0,
            usableHeight: (typeof usableHeight === "number" && usableHeight > 0) ? Math.round(usableHeight) : 0
        });
        stateUpdated();
    }

    function swapSplit(primary, secondary, orientation) {
        const isVert = String(orientation || "horizontal") === "vertical";
        _record("swapSplit", {
            primary: primary,
            secondary: secondary,
            orientation: isVert ? "vertical" : "horizontal",
            direction: isVert ? "down" : "right"
        });
        stateUpdated();
    }

    function moveResizeFloating(address, x, y, w, h) {
        _record("moveResizeFloating", {
            address: address,
            x: Math.round(Number(x || 0)),
            y: Math.round(Number(y || 0)),
            width: Math.round(Number(w || 0)),
            height: Math.round(Number(h || 0))
        });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].x = Math.round(Number(x || 0));
                toplevels[i].y = Math.round(Number(y || 0));
                toplevels[i].width = Math.round(Number(w || 0));
                toplevels[i].height = Math.round(Number(h || 0));
                break;
            }
        }
        stateUpdated();
    }

    function stashFloating(address, stash, workspaceId, rect, skipFocus) {
        const targetWs = stash
            ? -99
            : ((typeof workspaceId === "number" && workspaceId > 0)
                ? workspaceId
                : (activeWorkspace && typeof activeWorkspace.id === "number" ? activeWorkspace.id : 1));
        _record("stashFloating", {
            address: address,
            stash: !!stash,
            workspaceId: targetWs,
            rect: rect || null,
            skipFocus: !!skipFocus
        });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].workspaceId = targetWs;
                toplevels[i].workspaceName = stash ? "special:pf-stash" : "";
                if (!stash && rect) {
                    toplevels[i].x = rect.x;
                    toplevels[i].y = rect.y;
                    toplevels[i].width = rect.width;
                    toplevels[i].height = rect.height;
                }
                break;
            }
        }
        if (!stash && !skipFocus && address) {
            focusToplevel(address);
        } else {
            _recomputeFocused();
            stateUpdated();
        }
    }

    function setPinned(address, pinned) {
        _record("setPinned", { address: address, pinned: !!pinned });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].pinned = !!pinned;
                break;
            }
        }
        stateUpdated();
    }

    function moveToSpecialWorkspace(address, specialName, restore, workspaceId) {
        const name = String(specialName || "pf-stash");
        const targetWs = !restore
            ? -99
            : ((typeof workspaceId === "number" && workspaceId > 0)
                ? workspaceId
                : (activeWorkspace && typeof activeWorkspace.id === "number" ? activeWorkspace.id : 1));
        _record("moveToSpecialWorkspace", {
            address: address,
            specialName: name,
            restore: !!restore,
            workspaceId: targetWs
        });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].workspaceId = targetWs;
                toplevels[i].workspaceName = !restore ? ("special:" + name) : "";
                break;
            }
        }
        _recomputeFocused();
        stateUpdated();
    }

    function setSlideOverHidden(address, hidden, workspaceId) {
        _record("setSlideOverHidden", { address: address, hidden: !!hidden, workspaceId: workspaceId || 0 });
        if (hidden) {
            setPinned(address, false);
            moveToSpecialWorkspace(address, "pf-slideover", false, workspaceId);
        } else {
            moveToSpecialWorkspace(address, "pf-slideover", true, workspaceId);
        }
    }

    function layoutCommand(cmd) {
        _record("layoutCommand", { cmd: cmd });
    }

    function setMonitorPower(monitorName, on) {
        _record("setMonitorPower", { monitorName: monitorName, on: !!on });
        for (let i = 0; i < monitors.length; i++) {
            if (!monitorName || monitors[i].name === monitorName) {
                monitors[i].dpmsStatus = !!on;
            }
        }
        stateUpdated();
    }

    function toggleMonitorsPower() {
        _record("toggleMonitorsPower", {});
        for (let i = 0; i < monitors.length; i++) {
            monitors[i].dpmsStatus = !(monitors[i].dpmsStatus !== false);
        }
        stateUpdated();
    }

    function sendBack() {
        _record("sendBack", {});
    }

    function setMonitorTransform(monitorName, transform) {
        _record("setMonitorTransform", { monitorName: monitorName, transform: transform });
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].name === monitorName) {
                monitors[i].transform = transform;
                break;
            }
        }
        _recomputeFocused();
        stateUpdated();
    }

    function oskCommand(action) {
        var valid = (action === "toggle" || action === "show" || action === "hide" || action === "toggle_split" || action === "reset");
        var normalized = (action === "split") ? "toggle_split" : (valid ? action : "toggle");
        _record("oskCommand", { action: normalized });
    }

    function setFutabaAutoShow(enabled) {
        futabaAutoShow = !!enabled;
        _record("setFutabaAutoShow", { enabled: !!enabled });
    }

    function setTabletGaplessStyle(gapless) {
        tabletGaplessStyle = !!gapless;
        _record("setTabletGaplessStyle", { gapless: !!gapless });
        stateUpdated();
    }

    function execApp(command) {
        _record("execApp", { command: command });
    }
}
