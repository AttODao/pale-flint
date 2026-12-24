pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "ToplevelModel.js" as ToplevelModel

QtObject {
    id: root

    // "hyprland" (default in live session) or "mock" (tests & fixture previews).
    property string backend: "mock"
    property var impl: null

    readonly property var monitors: impl ? impl.monitors : []
    readonly property var workspaces: impl ? impl.workspaces : []
    readonly property var toplevels: impl ? impl.toplevels : []
    readonly property var focusedMonitor: impl ? impl.focusedMonitor : null
    readonly property var activeWorkspace: impl ? impl.activeWorkspace : null
    readonly property var activeToplevel: impl ? impl.activeToplevel : null
    readonly property bool hyprlandReady: !!(impl && impl.hyprlandReady)
    readonly property bool futabaLoaded: !!(impl && impl.futabaLoaded)
    readonly property bool futabaProbed: !!(impl && impl.futabaProbed)

    signal adapterReady(string backendName)
    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)
    signal configReloaded()
    signal futabaVisibilityChanged(bool visible)
    signal futabaSplitChanged(bool split)

    property Connections _implConn: Connections {
        target: root.impl
        ignoreUnknownSignals: true
        function onStateUpdated() {
            root.stateUpdated();
        }
        function onToplevelOpened(toplevel) {
            root.toplevelOpened(toplevel);
        }
        function onToplevelClosed(address) {
            root.toplevelClosed(address);
        }
        function onConfigReloaded() {
            root.configReloaded();
        }
        function onFutabaVisibilityChanged(visible) {
            root.futabaVisibilityChanged(!!visible);
        }
        function onFutabaSplitChanged(split) {
            root.futabaSplitChanged(!!split);
        }
    }

    Component.onCompleted: {
        selectBackend(backend);
    }

    function selectBackend(name) {
        var target = (name === "hyprland") ? "hyprland" : "mock";
        if (impl && backend === target) {
            return impl;
        }
        if (impl) {
            impl.destroy();
            impl = null;
        }
        backend = target;
        var file = (target === "hyprland") ? "HyprlandAdapter.qml" : "MockAdapter.qml";
        var comp = Qt.createComponent(file);
        if (comp.status === Component.Ready) {
            impl = comp.createObject(root);
            adapterReady(target);
        } else if (target === "hyprland") {
            // Fall back cleanly to MockAdapter if Quickshell.Hyprland is unavailable (e.g. offscreen tests).
            const mockComp = Qt.createComponent("MockAdapter.qml");
            if (mockComp.status === Component.Ready) {
                backend = "mock";
                impl = mockComp.createObject(root);
                adapterReady("mock");
            }
        }
        return impl;
    }

    function isPortrait(mon) { return impl ? impl.isPortrait(mon) : false; }
    function logicalMonitorRect(mon) {
        const m = mon || focusedMonitor;
        if (!m) {
            return { name: "", x: 0, y: 0, width: 0, height: 0, transform: 0, rotated: false };
        }
        const transform = Number(m.transform || 0);
        const roundedTransform = isFinite(transform) ? Math.round(transform) : 0;
        const rotated = (((roundedTransform % 2) + 2) % 2) === 1;
        const rawW = Number(m.width || 0);
        const rawH = Number(m.height || 0);
        return {
            name: m.name ? String(m.name) : "",
            x: Number(m.x || 0),
            y: Number(m.y || 0),
            width: rotated ? rawH : rawW,
            height: rotated ? rawW : rawH,
            transform: roundedTransform,
            rotated: rotated
        };
    }
    function queryMonitorsJson(callback) {
        if (impl && impl.queryMonitorsJson) {
            impl.queryMonitorsJson(callback);
        } else if (typeof callback === "function") {
            callback(false, "");
        }
    }
    function applyMonitorConfig(spec, callback) {
        if (impl && impl.applyMonitorConfig) {
            return impl.applyMonitorConfig(spec, callback);
        }
        if (typeof callback === "function") callback(false);
        return false;
    }
    function queryDevicesJson(callback) {
        if (impl && impl.queryDevicesJson) {
            impl.queryDevicesJson(callback);
        } else if (typeof callback === "function") {
            callback(false, "");
        }
    }
    function normalizeToplevel(raw) { return ToplevelModel.normalizeToplevel(raw); }
    function focusWorkspace(id, bypassGuard) {
        if (!bypassGuard && !Profile.workspaceSwitchingEnabled) return;
        if (impl) impl.focusWorkspace(id);
    }
    function focusHomeWorkspace(id) {
        if (!impl) return;
        if (impl.focusHomeWorkspace) {
            impl.focusHomeWorkspace(id);
        } else if (impl.focusWorkspace) {
            impl.focusWorkspace(id);
        }
    }
    function moveToplevelToWorkspace(address, workspaceId, bypassGuard) {
        if (!bypassGuard && !Profile.workspaceSwitchingEnabled) return;
        if (impl) impl.moveToplevelToWorkspace(address, workspaceId);
    }
    function stepWorkspace(delta) {
        if (!Profile.workspaceSwitchingEnabled) return;
        const step = Number(delta) || 0;
        if (step === 0) return;
        if (impl && impl.stepWorkspace) {
            impl.stepWorkspace(step);
            return;
        }
        const curId = (activeWorkspace && typeof activeWorkspace.id === "number") ? activeWorkspace.id : 1;
        const nextId = Math.max(1, curId + (step > 0 ? 1 : -1));
        focusWorkspace(nextId);
    }
    function focusToplevel(address) { if (impl) impl.focusToplevel(address); }
    function closeToplevel(address) { if (impl) impl.closeToplevel(address); }
    function toggleFloat(address) { if (impl) impl.toggleFloat(address); }
    function setFloating(address, floating, force) { if (impl && impl.setFloating) impl.setFloating(address, floating, force); }
    function toggleFullscreen(address) { if (impl) impl.toggleFullscreen(address); }
    function setMaximized(address, maximized, trueFullscreen) { if (impl && impl.setMaximized) impl.setMaximized(address, maximized, !!trueFullscreen); }
    function snapToplevel(address, edge) { if (impl) impl.snapToplevel(address, edge); }
    function stackSplit(primary, secondary, orientation) { if (impl && impl.stackSplit) impl.stackSplit(primary, secondary, orientation); }
    function setSplitRatio(address, ratio, orientation, usableWidth, usableHeight, isSecondary) { if (impl && impl.setSplitRatio) impl.setSplitRatio(address, ratio, orientation, usableWidth, usableHeight, !!isSecondary); }
    function swapSplit(primary, secondary, orientation) { if (impl && impl.swapSplit) impl.swapSplit(primary, secondary, orientation); }
    function moveResizeFloating(address, x, y, w, h) { if (impl && impl.moveResizeFloating) impl.moveResizeFloating(address, x, y, w, h); }
    function stashFloating(address, stash, workspaceId, rect, skipFocus) { if (impl && impl.stashFloating) impl.stashFloating(address, stash, workspaceId, rect, skipFocus); }
    function setPinned(address, pinned, force) { if (impl && impl.setPinned) impl.setPinned(address, pinned, force); }
    function moveToSpecialWorkspace(address, specialName, restore, workspaceId) { if (impl && impl.moveToSpecialWorkspace) impl.moveToSpecialWorkspace(address, specialName, restore, workspaceId); }
    function setSlideOverHidden(address, hidden, workspaceId) { if (impl && impl.setSlideOverHidden) impl.setSlideOverHidden(address, hidden, workspaceId); }
    function layoutCommand(cmd) { if (impl) impl.layoutCommand(cmd); }
    function setMonitorPower(monitorName, on) { if (impl) impl.setMonitorPower(monitorName, on); }
    function toggleMonitorsPower() { if (impl && impl.toggleMonitorsPower) impl.toggleMonitorsPower(); }
    function sendBack() { if (impl && impl.sendBack) impl.sendBack(); }
    function setMonitorTransform(monitorName, transform) { if (impl) impl.setMonitorTransform(monitorName, transform); }
    function oskCommand(action) { if (impl) impl.oskCommand(action); }
    function setFutabaAutoShow(enabled) { if (impl && impl.setFutabaAutoShow) impl.setFutabaAutoShow(!!enabled); }
    function setTabletGaplessStyle(gapless) { if (impl && impl.setTabletGaplessStyle) impl.setTabletGaplessStyle(!!gapless); }
    function refreshState() { if (impl && impl.refreshState) impl.refreshState(); }
    function execApp(command) { if (impl) impl.execApp(command); }
}
