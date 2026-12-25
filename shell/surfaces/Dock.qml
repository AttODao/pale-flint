pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/MonitorLayoutModel.js" as MonitorLayout
import "../core/DockDragModel.js" as DockDragModel
import "../core/DockReorderModel.js" as DockReorderModel
import "../compositor"
import "../components"
import "../services"

// Adaptive Architectural Mineral Touch-Safe Dock:
// - Chamfered flintBase floating tray with recessed mineral icon wells, colored app icons,
//   diagonal `/` hairline divider, and non-clipping 4x3 sparkAmber running pips.
// - Long-press -> horizontal slide reorders pinned slots (ghost slot + 2px sparkAmber drop bar)
//   and persists via stateData.dock.pinned, coexisting with upward drag-to-split / Slide Over.
// - ZERO hover-leave auto-hide on tablet! Dismisses ONLY on outside PopupScrim tap,
//   launching an app, explicit `dock hide`, or generation-tokenized peekTimeoutSec timer.
Scope {
    id: root

    property var targetScreen: null
    property var appRegistry: null
    property var notificationService: null
    property var tabletWindowService: null
    property var slideOverService: null
    property bool isHomeVisible: false
    property bool gameModeSuppressTouch: false
    property real dragRevealProgress: 0

    onGameModeSuppressTouchChanged: {
        if (gameModeSuppressTouch) {
            ctrl.hide();
        }
    }

    readonly property string outputName: (targetScreen && targetScreen.name) ? String(targetScreen.name) : ""
    readonly property var monitorLayout: MonitorLayout.resolveMonitorConfig(
        outputName,
        Config.monitors,
        { showBar: true, showDock: true, workspaceFilter: "all", compactBar: false }
    )

    signal launcherRequested()
    signal dockDragZoneChanged(string zone)
    signal dockDragEnded()

    readonly property alias controller: ctrl
    readonly property bool overlayPeeking: ctrl.isOverlayPeek
    readonly property var dockItems: ctrl.computeItems(
        CompositorAdapter.toplevels,
        root.appRegistry ? root.appRegistry.apps : [],
        root.appRegistry ? root.appRegistry.recentAppIds : []
    )
    readonly property int pinnedCount: {
        let count = 0;
        const list = ListUtil.toArray(root.dockItems);
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].section === "pinned") count++;
        }
        return count;
    }
    readonly property bool canReorderPinned: root.pinnedCount > 1 && root.pinnedCount === ListUtil.toArray(ctrl.pinnedApps).length

    readonly property var screenRect: {
        const mons = CompositorAdapter.monitors;
        if (ListUtil.isListLike(mons) && root.outputName.length > 0) {
            for (let i = 0; i < mons.length; i++) {
                const m = mons[i];
                if (m && String(m.name || "") === root.outputName) {
                    const rect = CompositorAdapter.logicalMonitorRect(m);
                    return {
                        name: root.outputName,
                        x: rect.x,
                        y: rect.y,
                        width: rect.width,
                        height: rect.height
                    };
                }
            }
        }
        return {
            name: root.outputName,
            x: 0,
            y: 0,
            width: (root.targetScreen && root.targetScreen.width) ? root.targetScreen.width : 0,
            height: (root.targetScreen && root.targetScreen.height) ? root.targetScreen.height : 0
        };
    }

    readonly property int activeWorkspaceId: {
        const activeWs = CompositorAdapter.activeWorkspace;
        const focusedMon = CompositorAdapter.focusedMonitor;
        const mons = CompositorAdapter.monitors;
        const monCount = ListUtil.isListLike(mons) ? mons.length : 0;
        if (activeWs && typeof activeWs.id === "number"
                && (root.outputName.length === 0
                    || !focusedMon
                    || String(focusedMon.name || "") === root.outputName
                    || monCount <= 1)) {
            return activeWs.id;
        }
        if (ListUtil.isListLike(mons) && root.outputName.length > 0) {
            for (let i = 0; i < mons.length; i++) {
                const m = mons[i];
                if (m && String(m.name || "") === root.outputName && m.activeWorkspace && typeof m.activeWorkspace.id === "number") {
                    return m.activeWorkspace.id;
                }
            }
        }
        return (activeWs && typeof activeWs.id === "number")
            ? activeWs.id
            : -1;
    }

    DockController {
        id: ctrl
        isHomeVisible: root.isHomeVisible
        gameModeSuppressTouch: root.gameModeSuppressTouch
        hasCoveringWindow: ctrl.computeHasCoveringWindow(
            CompositorAdapter.toplevels,
            root.activeWorkspaceId,
            root.screenRect,
            ctrl.dockHeight + ctrl.bottomMargin
        )

        onPeekTimerRestartRequested: function(generation, timeoutMs) {
            peekTimer.expectedGeneration = generation;
            peekTimer.interval = timeoutMs;
            peekTimer.restart();
        }
        onPeekTimerStopRequested: {
            peekTimer.stop();
        }
    }

    Timer {
        id: peekTimer
        property int expectedGeneration: 0
        repeat: false
        onTriggered: ctrl.onPeekTimeout(expectedGeneration)
    }

    property var _hoveredItem: null
    property real _hoveredCenterX: 0
    property bool _contextMenuVisible: false
    property var _contextMenuItem: null
    property int _contextSelectedIndex: 0

    function _pinnedIndexForAppId(appId) {
        const target = String(appId || "");
        if (!target) return -1;
        const pins = ListUtil.toArray(ctrl.pinnedApps);
        for (let i = 0; i < pins.length; i++) {
            if (String(pins[i] || "") === target) return i;
        }
        return -1;
    }

    function _movePinnedBy(appId, delta) {
        const idx = root._pinnedIndexForAppId(appId);
        const count = ListUtil.toArray(ctrl.pinnedApps).length;
        const nextIdx = idx + delta;
        if (idx < 0 || nextIdx < 0 || nextIdx >= count) return false;
        return ctrl.reorderPinned(idx, nextIdx);
    }

    readonly property var _visibleContextActions: {
        const item = root._contextMenuItem;
        if (!item) return [];
        const out = [];
        const pinnedIdx = root._pinnedIndexForAppId(item.appId);
        const pinnedTotal = ListUtil.toArray(ctrl.pinnedApps).length;
        if (item.appId) {
            out.push({ id: "newWindow", icon: "󰐕", label: "新しいウィンドウ" });
            out.push({
                id: "togglePin",
                icon: ctrl.isPinned(item.appId) ? "󰐃" : "󰐄",
                label: ctrl.isPinned(item.appId) ? "ピン留め解除" : "ピン留め"
            });
        }
        if (item.section === "pinned" && root.canReorderPinned && pinnedIdx > 0) {
            out.push({ id: "moveLeft", icon: "󰁍", label: "左へ移動" });
        }
        if (item.section === "pinned" && root.canReorderPinned && pinnedIdx >= 0 && pinnedIdx < pinnedTotal - 1) {
            out.push({ id: "moveRight", icon: "󰁔", label: "右へ移動" });
        }
        if (item.running && item.address) {
            out.push({ id: "float", icon: "󰖲", label: "フローティング切替" });
            out.push({ id: "close", icon: "󰅖", label: "閉じる" });
        }
        return out;
    }

    on_ContextMenuVisibleChanged: {
        if (_contextMenuVisible) {
            _contextSelectedIndex = 0;
        }
    }

    on_VisibleContextActionsChanged: {
        if (_visibleContextActions.length <= 0) {
            _contextSelectedIndex = 0;
        } else if (_contextSelectedIndex >= _visibleContextActions.length) {
            _contextSelectedIndex = _visibleContextActions.length - 1;
        }
    }

    function _executeContextAction(actionId) {
        const item = root._contextMenuItem;
        if (!item) return;
        if (actionId === "newWindow") root._launchNewWindow(item);
        else if (actionId === "togglePin") root._togglePinItem(item);
        else if (actionId === "moveLeft") {
            root._movePinnedBy(item.appId, -1);
            root._closeContextMenu();
        } else if (actionId === "moveRight") {
            root._movePinnedBy(item.appId, 1);
            root._closeContextMenu();
        } else if (actionId === "float") root._toggleFloatItem(item);
        else if (actionId === "close") root._closeAppWindow(item);
    }
    property bool _dragActive: false
    property bool _dragCanceled: false
    property var _dragItem: null
    property string _dragZone: ""
    property real _dragGlobalX: 0
    property real _dragGlobalY: 0

    // Pinned slot horizontal slide reorder state.
    property bool _reorderArmed: false
    property bool _reorderActive: false
    property bool _reorderJustFinished: false
    property int _reorderSourceIndex: -1
    property int _reorderTargetIndex: -1
    property var _reorderItem: null
    property var _reorderCenters: []
    property real _reorderDragX: 0
    property real _reorderDropBarX: 0
    property real _reorderPressStartX: 0
    property real _reorderPressStartY: 0
    property double _reorderPressMs: 0
    property var _reorderSourceItem: null

    Timer {
        id: reorderHoldTimer
        interval: DockReorderModel.REORDER_HOLD_MS
        repeat: false
        onTriggered: {
            if (!root._dragActive && root._reorderSourceIndex >= 0 && root.canReorderPinned) {
                root._reorderArmed = true;
            }
        }
    }

    function _capturePinnedSlotCenters() {
        const centers = [];
        const spacing = Profile.isTablet ? 14 : 8;
        const step = dockWindow.itemSize + spacing;
        let firstCenter = dockRow.mapToItem(dockSurface, 0, 0).x + dockWindow.itemSize / 2;
        if (Profile.isTabletWindowed) {
            // Skip launcher button + hairline divider.
            firstCenter += 48 + spacing + 1 + spacing;
        }
        for (let i = 0; i < root.pinnedCount; i++) {
            centers.push(firstCenter + i * step);
        }
        return centers;
    }

    function _dropBarXForTarget(centers, sourceIdx, targetIdx) {
        const list = ListUtil.toArray(centers);
        if (list.length === 0 || targetIdx < 0 || targetIdx >= list.length) {
            return 0;
        }
        const halfSlot = dockWindow.itemSize / 2;
        const halfGap = (Profile.isTablet ? 14 : 8) / 2;
        if (targetIdx < sourceIdx) {
            return Math.round(list[targetIdx] - halfSlot - halfGap);
        }
        if (targetIdx > sourceIdx) {
            return Math.round(list[targetIdx] + halfSlot + halfGap);
        }
        return Math.round(list[sourceIdx] - halfSlot - halfGap);
    }

    function _armReorderPress(sourceItem, modelItem, idx, surfaceX, surfaceY) {
        root._reorderJustFinished = false;
        if (!modelItem || modelItem.section !== "pinned" || !root.canReorderPinned) {
            root._resetReorderState();
            return;
        }
        root._reorderSourceItem = sourceItem;
        root._reorderItem = root._snapshotDockItem(modelItem);
        root._reorderSourceIndex = idx;
        root._reorderTargetIndex = idx;
        root._reorderArmed = false;
        root._reorderActive = false;
        root._reorderPressStartX = surfaceX;
        root._reorderPressStartY = surfaceY;
        root._reorderDragX = surfaceX;
        root._reorderPressMs = Date.now();
        reorderHoldTimer.restart();
    }

    function _updateReorderGesture(dx, dy, surfaceX) {
        if (root._reorderSourceIndex < 0 || root._dragActive || !root.canReorderPinned) {
            return false;
        }
        const elapsed = Date.now() - root._reorderPressMs;
        const gesture = DockReorderModel.classifyDockGesture(
            dx,
            dy,
            elapsed,
            root._reorderActive
        );
        if (gesture === "split-drag") {
            const wasReordering = root._reorderActive;
            if (Profile.isTablet) {
                if (wasReordering) {
                    root._resetReorderState();
                } else {
                    reorderHoldTimer.stop();
                    root._reorderArmed = false;
                }
                return false;
            }
            if (wasReordering) {
                root._cancelReorder();
            } else {
                reorderHoldTimer.stop();
                root._reorderArmed = false;
            }
            return true;
        }
        if (gesture === "cancel" || (root._reorderActive && Math.abs(dy) > 72)) {
            root._cancelReorder();
            return true;
        }
        if (gesture === "reorder") {
            if (!root._reorderActive) {
                if (!root._reorderArmed && elapsed < DockReorderModel.REORDER_HOLD_MS) {
                    return false;
                }
                if (Math.abs(dx) < DockReorderModel.REORDER_MIN_DX_PX) {
                    return false;
                }
                root._reorderActive = true;
                root._reorderArmed = true;
                root._hoveredItem = null;
                ctrl.closeLongPressMenu();
                peekTimer.stop();
                root._reorderCenters = root._capturePinnedSlotCenters();
            }
            const centers = ListUtil.toArray(root._reorderCenters);
            const minX = centers.length > 0 ? centers[0] : dockWindow.itemSize / 2;
            const maxX = centers.length > 0 ? centers[centers.length - 1] : Math.max(minX, dockSurface.width - dockWindow.itemSize / 2);
            const clampedX = Math.max(minX - 10, Math.min(maxX + 10, surfaceX));
            root._reorderDragX = clampedX;
            const nextIdx = DockReorderModel.computeInsertIndex(clampedX, centers, root._reorderSourceIndex);
            root._reorderTargetIndex = nextIdx;
            root._reorderDropBarX = root._dropBarXForTarget(centers, root._reorderSourceIndex, nextIdx);
            return true;
        }
        return false;
    }

    function _resetReorderState() {
        reorderHoldTimer.stop();
        root._reorderArmed = false;
        root._reorderActive = false;
        root._reorderSourceIndex = -1;
        root._reorderTargetIndex = -1;
        root._reorderItem = null;
        root._reorderCenters = [];
        root._reorderSourceItem = null;
        root._reorderPressMs = 0;
    }

    function _cancelReorder() {
        const wasActive = root._reorderActive;
        root._resetReorderState();
        if (wasActive) {
            root._reorderJustFinished = true;
            if (ctrl.isOverlayPeek) {
                ctrl.peek();
            }
        }
    }

    function _commitReorder() {
        const wasActive = root._reorderActive;
        const fromIdx = root._reorderSourceIndex;
        const toIdx = root._reorderTargetIndex;
        root._resetReorderState();
        if (!wasActive) return;
        root._reorderJustFinished = true;
        if (fromIdx >= 0 && toIdx >= 0 && fromIdx !== toIdx) {
            ctrl.reorderPinned(fromIdx, toIdx);
        }
        if (ctrl.isOverlayPeek) {
            ctrl.peek();
        }
    }

    function _openContextMenu(item) {
        if (Profile.isTablet || !item) return;
        _hoveredItem = null;
        _contextMenuItem = item;
        _contextMenuVisible = true;
    }

    function _closeContextMenu() {
        _contextMenuVisible = false;
        _contextMenuItem = null;
        if (ctrl.pointerAutoHideActive && !dockHoverHandler.hovered) {
            ctrl.onPointerLeave();
        }
    }

    function _launchNewWindow(item) {
        if (!item || !item.appId) return;
        if (root.appRegistry) {
            root.appRegistry.launchApp(item.appId, { forceNewWindow: true });
        } else {
            CompositorAdapter.execApp(item.appId);
        }
        _closeContextMenu();
        ctrl.onAppLaunched();
    }

    function _toggleFloatItem(item) {
        if (!item || !item.address) return;
        CompositorAdapter.focusToplevel(item.address);
        CompositorAdapter.toggleFloat(item.address);
        _closeContextMenu();
    }

    function _togglePinItem(item) {
        if (!item || !item.appId) return;
        ctrl.togglePinApp(item.appId);
        _closeContextMenu();
    }

    function _closeAppWindow(item) {
        if (!item || !item.address) return;
        CompositorAdapter.closeToplevel(item.address);
        _closeContextMenu();
    }

    function _launchWithIntent(appId, action) {
        if (root.appRegistry && typeof root.appRegistry.launchWithIntent === "function") {
            root.appRegistry.launchWithIntent(appId, action);
        } else {
            CompositorAdapter.execApp(appId);
        }
    }

    function handleAction(action) {
        ctrl.handleAction(action);
    }

    function _launchOrFocus(item) {
        if (!item) return;
        if (root.tabletWindowService && root.tabletWindowService.isAwaitingSplitPartner) {
            const priAddr = (root.tabletWindowService.splitPair && root.tabletWindowService.splitPair.primary)
                ? String(root.tabletWindowService.splitPair.primary)
                : "";
            if (item.running && item.address && item.address.length > 0) {
                if (String(item.address) !== priAddr) {
                    root.tabletWindowService.pairSplitSecondary(item.address);
                    if (root.appRegistry && typeof root.appRegistry.recordRecent === "function" && item.appId) {
                        root.appRegistry.recordRecent(item.appId);
                    }
                }
                ctrl.onAppLaunched();
                return;
            }
            if (item.appId && item.appId.length > 0) {
                _launchWithIntent(item.appId, { action: "split-secondary", activeBefore: priAddr });
                ctrl.onAppLaunched();
                return;
            }
        }
        if (item.running && item.address && item.address.length > 0) {
            let wasStashed = false;
            if (root.tabletWindowService && typeof root.tabletWindowService.stashedAddressMap === "function") {
                const stashedMap = root.tabletWindowService.stashedAddressMap();
                if (stashedMap && stashedMap[item.address]) {
                    wasStashed = true;
                    root.tabletWindowService.unstashWindow(item.address);
                }
            }
            if (!wasStashed) {
                let wsId = (typeof item.workspaceId === "number") ? item.workspaceId : -1;
                let wsName = item.workspaceName ? String(item.workspaceName) : "";
                if (typeof item.workspaceId !== "number") {
                    const wins = CompositorAdapter.toplevels;
                    if (ListUtil.isListLike(wins)) {
                        for (let i = 0; i < wins.length; i++) {
                            const w = wins[i];
                            if (w && String(w.address || "") === String(item.address)) {
                                wsId = (typeof w.workspaceId === "number") ? w.workspaceId : -1;
                                wsName = w.workspaceName ? String(w.workspaceName) : "";
                                break;
                            }
                        }
                    }
                }
                const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
                    ? CompositorAdapter.activeWorkspace.id
                    : -1;
                const isSpecial = wsName.indexOf("special:") === 0 || wsId < 0;
                if (!isSpecial && wsId > 0 && wsId !== activeWsId) {
                    CompositorAdapter.focusWorkspace(wsId, true);
                }
            }
            CompositorAdapter.focusToplevel(item.address);
            if (root.appRegistry && typeof root.appRegistry.recordRecent === "function" && item.appId) {
                root.appRegistry.recordRecent(item.appId);
            }
        } else if (item.appId && item.appId.length > 0) {
            if (root.appRegistry) {
                root.appRegistry.launchApp(item.appId);
            } else {
                CompositorAdapter.execApp(item.appId);
            }
        }
        ctrl.onAppLaunched();
    }

    function _resolveItemIconSource(item) {
        if (!item) return "";
        const src = String(item.iconSource || "");
        if (src.length > 0) return src;
        if (root.appRegistry && item.appId) {
            const looked = root.appRegistry.byId(item.appId);
            if (looked && looked.iconSource) return String(looked.iconSource);
        }
        return "";
    }

    function _snapshotDockItem(item) {
        if (!item) return null;
        return {
            appId: String(item.appId || ""),
            label: String(item.label || ""),
            iconSource: root._resolveItemIconSource(item),
            address: String(item.address || ""),
            isAndroid: !!item.isAndroid
        };
    }

    function _splitApp(appId, address) {
        if (address && address.length > 0) {
            if (tabletWindowService) {
                const activeAddr = (CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address !== address)
                    ? String(CompositorAdapter.activeToplevel.address)
                    : "";
                tabletWindowService.enterSplit(address, activeAddr);
            } else {
                CompositorAdapter.focusToplevel(address);
                CompositorAdapter.snapToplevel(address, "left");
            }
        } else if (appId && appId.length > 0) {
            _launchWithIntent(appId, "split");
        }
        ctrl.onAppLaunched();
    }

    function _splitAppSecondary(appId, address) {
        const portrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
        if (address && address.length > 0) {
            if (tabletWindowService) {
                const activeAddr = (CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address !== address)
                    ? String(CompositorAdapter.activeToplevel.address)
                    : "";
                if (activeAddr) {
                    tabletWindowService.enterSplit(activeAddr, address);
                } else {
                    tabletWindowService.enterSplit(address, "");
                }
            } else {
                CompositorAdapter.focusToplevel(address);
                CompositorAdapter.snapToplevel(address, portrait ? "down" : "right");
            }
        } else if (appId && appId.length > 0) {
            _launchWithIntent(appId, "split-secondary");
        }
        ctrl.onAppLaunched();
    }

    function _handleDockDrop(item, zone) {
        if (!item || !zone || zone === "cancel") return;
        const appId = String(item.appId || "");
        const address = String(item.address || "");
        if (zone === "split-left" || zone === "split-top") {
            _splitApp(appId, address);
        } else if (zone === "split-right" || zone === "split-bottom") {
            _splitAppSecondary(appId, address);
        } else if (zone === "maximize") {
            _maximizeApp(appId, address);
        } else if (zone === "slideover-left" || zone === "slideover-right") {
            const targetEdge = (zone === "slideover-left") ? "left" : "right";
            if (root.slideOverService) {
                root.slideOverService.setEdge(targetEdge);
            }
            if (address.length > 0 && root.slideOverService) {
                root.slideOverService.attach(address);
            } else if (appId.length > 0) {
                _launchWithIntent(appId, zone);
            }
            ctrl.onAppLaunched();
        }
    }

    function _updateDockDrag(sourceItem, modelItem, localX, localY, dx, dy) {
        if (!Profile.isTablet || !sourceItem) return;
        const winPt = sourceItem.mapToItem(dockSurface, localX, localY);

        // First check if long-press horizontal slide reorder should handle this drag.
        if (root._updateReorderGesture(dx, dy, winPt.x)) {
            return;
        }
        if (root._reorderActive) {
            return;
        }

        if (!root._dragActive) {
            if (!DockDragModel.shouldActivateDrag(dx, dy)) return;
            root._resetReorderState();
            root._dragActive = true;
            root._dragItem = root._snapshotDockItem(modelItem);
            ctrl.closeLongPressMenu();
            peekTimer.stop();
        }
        const vpW = root.screenRect.width > 0 ? root.screenRect.width : 1600;
        const vpH = root.screenRect.height > 0 ? root.screenRect.height : 1068;
        const dockWinX = Math.round((vpW - dockWindow.width) / 2);
        const dockWinY = vpH - ctrl.bottomMargin - dockWindow.height;
        const gx = dockWinX + winPt.x;
        const gy = dockWinY + winPt.y;
        root._dragGlobalX = gx;
        root._dragGlobalY = gy;
        const isPortrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
        const dockBandH = ctrl.dockHeight + ctrl.bottomMargin;
        const nextZone = DockDragModel.classifyDropZone(gx, gy, vpW, vpH, dockBandH, isPortrait);
        if (nextZone !== root._dragZone) {
            root._dragZone = nextZone;
            root.dockDragZoneChanged(nextZone);
        }
    }

    function _clearDockDrag() {
        const wasActive = root._dragActive;
        root._dragActive = false;
        root._dragItem = null;
        root._dragZone = "";
        if (wasActive) {
            root.dockDragEnded();
        }
    }

    function _finishDockDrag() {
        if (root._reorderActive) {
            root._commitReorder();
            return;
        }
        root._resetReorderState();
        const canceled = root._dragCanceled;
        const wasActive = root._dragActive;
        const item = root._dragItem;
        const zone = root._dragZone;
        root._dragCanceled = false;
        root._clearDockDrag();
        if (!wasActive) return;
        if (!canceled && zone && zone !== "cancel") {
            root._handleDockDrop(item, zone);
        } else if (ctrl.isOverlayPeek) {
            ctrl.peek();
        }
    }

    function _freeformApp(appId, address) {
        if (address && address.length > 0) {
            if (tabletWindowService) {
                tabletWindowService.toggleFreeform(address);
            } else {
                CompositorAdapter.focusToplevel(address);
                CompositorAdapter.toggleFloat(address);
            }
        } else if (appId && appId.length > 0) {
            _launchWithIntent(appId, "freeform");
        }
        ctrl.onAppLaunched();
    }

    function _slideOverApp(appId, address) {
        if (address && address.length > 0 && slideOverService) {
            slideOverService.attach(address);
        } else if (appId && appId.length > 0) {
            _launchWithIntent(appId, "slideover");
        }
        ctrl.onAppLaunched();
    }

    function _maximizeApp(appId, address) {
        if (address && address.length > 0) {
            if (tabletWindowService) {
                tabletWindowService.maximize(address);
            } else {
                CompositorAdapter.focusToplevel(address);
                CompositorAdapter.setMaximized(address, true);
            }
        } else if (appId && appId.length > 0) {
            _launchWithIntent(appId, "maximize");
        }
        ctrl.onAppLaunched();
    }

    // Fullscreen touch-safe outside-tap scrim for Tablet Overlay Peek, long-press menu, PC context menu, and reorder Escape.
    PanelWindow {
        id: scrimWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && (ctrl.isOverlayPeek || ctrl.longPressVisible || root._contextMenuVisible || root._reorderActive)
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: (root._contextMenuVisible || root._reorderActive) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-scrim"
        exclusiveZone: -1
        color: "transparent"

        Item {
            anchors.fill: parent
            focus: root._contextMenuVisible || root._reorderActive
            Keys.onEscapePressed: {
                if (root._reorderActive) {
                    root._cancelReorder();
                } else {
                    root._closeContextMenu();
                }
            }
        }

        PopupScrim {
            anchors.fill: parent
            active: scrimWindow.visible && !root._reorderActive
            onDismissed: {
                root._closeContextMenu();
                ctrl.dismissOutside();
            }
        }
    }

    // Desktop/Laptop pointer hover-reveal trigger strip (NEVER active on tablet / touch).
    PanelWindow {
        id: pointerRevealTrigger
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && ctrl.pointerAutoHideActive && !ctrl.isVisible
        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "pale-flint-dock-trigger"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onEntered: ctrl.onPointerEnter()
        }
    }

    // Floating chamfered Split / Freeform / Slide Over / Maximize bar opened by long-pressing a dock app icon.
    PanelWindow {
        id: longPressWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && ctrl.longPressVisible
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.longPressBottomMargin
        implicitWidth: pillRow.implicitWidth + 20
        implicitHeight: 58
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-dock-actions"
        color: "transparent"

        ChamferSurface {
            anchors.fill: parent
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 8

                IconButton {
                    visible: root.canReorderPinned && root._pinnedIndexForAppId(ctrl.longPressAppId) > 0
                    iconText: "󰁍"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Move Left"
                    onClicked: {
                        root._movePinnedBy(ctrl.longPressAppId, -1);
                        ctrl.closeLongPressMenu();
                    }
                }

                IconButton {
                    visible: root.canReorderPinned && root._pinnedIndexForAppId(ctrl.longPressAppId) >= 0 && root._pinnedIndexForAppId(ctrl.longPressAppId) < ListUtil.toArray(ctrl.pinnedApps).length - 1
                    iconText: "󰁔"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Move Right"
                    onClicked: {
                        root._movePinnedBy(ctrl.longPressAppId, 1);
                        ctrl.closeLongPressMenu();
                    }
                }

                IconButton {
                    iconText: "󰤼"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Split"
                    onClicked: root._splitApp(ctrl.longPressAppId, ctrl.longPressAddress)
                }

                IconButton {
                    iconText: "󰖲"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Freeform"
                    onClicked: root._freeformApp(ctrl.longPressAppId, ctrl.longPressAddress)
                }

                IconButton {
                    visible: root.slideOverService !== null && root.slideOverService.enabled
                    iconText: "󰯌"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Slide Over"
                    onClicked: root._slideOverApp(ctrl.longPressAppId, ctrl.longPressAddress)
                }

                IconButton {
                    iconText: "󰊓"
                    variant: "accent"
                    buttonSize: 44
                    accessibleLabel: "Maximize"
                    onClicked: root._maximizeApp(ctrl.longPressAppId, ctrl.longPressAddress)
                }
            }
        }
    }

    // PC-only chamfered hover tooltip centered above hovered dock icon (NEVER shown on tablet).
    PanelWindow {
        id: tooltipWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: !Profile.isTablet
            && ctrl.enabled
            && root.monitorLayout.showDock
            && ctrl.isVisible
            && root._hoveredItem !== null
            && !root._contextMenuVisible
            && !root._reorderActive
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.bottomMargin + ctrl.dockHeight + 8
        implicitWidth: Math.max(240, dockWindow.implicitWidth + 160)
        implicitHeight: 32
        exclusiveZone: 0
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-tooltip"
        color: "transparent"

        ChamferSurface {
            id: tooltipPill
            readonly property string labelText: {
                if (!root._hoveredItem) return "";
                const base = String(root._hoveredItem.label || root._hoveredItem.appId || "");
                const count = Number(root._hoveredItem.windowCount || 0);
                return count > 1 ? (base + " · " + count) : base;
            }
            readonly property real targetX: (tooltipWindow.width - dockWindow.implicitWidth) / 2
                + root._hoveredCenterX - width / 2

            x: Math.max(0, Math.min(tooltipWindow.width - width, targetX))
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(260, tooltipText.implicitWidth + 20)
            height: 26
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            opacity: (!Profile.isTablet && root._hoveredItem !== null && !root._contextMenuVisible && !root._reorderActive) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }

            Text {
                id: tooltipText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 16)
                text: tooltipPill.labelText
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // PC-only chamfered right-click context menu including runtime Pin/Unpin toggle.
    PanelWindow {
        id: contextMenuWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: !Profile.isTablet
            && ctrl.enabled
            && root.monitorLayout.showDock
            && root._contextMenuVisible
            && root._contextMenuItem !== null
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.longPressBottomMargin
        implicitWidth: contextRow.implicitWidth + 20
        implicitHeight: 50
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-context"
        color: "transparent"

        Item {
            anchors.fill: parent
            focus: contextMenuWindow.visible
            Keys.onEscapePressed: root._closeContextMenu()
            Keys.onLeftPressed: function(event) {
                if (root._visibleContextActions.length > 0) {
                    root._contextSelectedIndex = (root._contextSelectedIndex - 1 + root._visibleContextActions.length) % root._visibleContextActions.length;
                }
                event.accepted = true;
            }
            Keys.onUpPressed: function(event) {
                if (root._visibleContextActions.length > 0) {
                    root._contextSelectedIndex = (root._contextSelectedIndex - 1 + root._visibleContextActions.length) % root._visibleContextActions.length;
                }
                event.accepted = true;
            }
            Keys.onRightPressed: function(event) {
                if (root._visibleContextActions.length > 0) {
                    root._contextSelectedIndex = (root._contextSelectedIndex + 1) % root._visibleContextActions.length;
                }
                event.accepted = true;
            }
            Keys.onDownPressed: function(event) {
                if (root._visibleContextActions.length > 0) {
                    root._contextSelectedIndex = (root._contextSelectedIndex + 1) % root._visibleContextActions.length;
                }
                event.accepted = true;
            }
            Keys.onTabPressed: function(event) {
                if (root._visibleContextActions.length > 0) {
                    root._contextSelectedIndex = (root._contextSelectedIndex + 1) % root._visibleContextActions.length;
                }
                event.accepted = true;
            }
            Keys.onBacktabPressed: function(event) {
                if (root._visibleContextActions.length > 0) {
                    root._contextSelectedIndex = (root._contextSelectedIndex - 1 + root._visibleContextActions.length) % root._visibleContextActions.length;
                }
                event.accepted = true;
            }
            Keys.onReturnPressed: function(event) {
                if (root._contextSelectedIndex >= 0 && root._contextSelectedIndex < root._visibleContextActions.length) {
                    root._executeContextAction(root._visibleContextActions[root._contextSelectedIndex].id);
                }
                event.accepted = true;
            }
            Keys.onEnterPressed: function(event) {
                if (root._contextSelectedIndex >= 0 && root._contextSelectedIndex < root._visibleContextActions.length) {
                    root._executeContextAction(root._visibleContextActions[root._contextSelectedIndex].id);
                }
                event.accepted = true;
            }
            Keys.onSpacePressed: function(event) {
                if (root._contextSelectedIndex >= 0 && root._contextSelectedIndex < root._visibleContextActions.length) {
                    root._executeContextAction(root._visibleContextActions[root._contextSelectedIndex].id);
                }
                event.accepted = true;
            }
        }

        ChamferSurface {
            anchors.fill: parent
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true

            Row {
                id: contextRow
                anchors.centerIn: parent
                spacing: 8

                Repeater {
                    model: root._visibleContextActions

                    delegate: ChamferSurface {
                        id: ctxBtn
                        required property var modelData
                        required property int index
                        readonly property bool isKeyboardSelected: ctxBtn.index === root._contextSelectedIndex
                        height: 32
                        width: ctxBtnRow.implicitWidth + 18
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: ctxTap.pressed
                            ? Theme.surfacePress
                            : (ctxHover.hovered ? Theme.surfaceHigh : Theme.flintPlate)
                        borderColor: ctxBtn.isKeyboardSelected
                            ? Theme.focusRing
                            : (ctxBtn.modelData.id === "close" && ctxHover.hovered
                                ? Theme.dangerOxide
                                : Theme.hairlineOuter)
                        borderWidth: ctxBtn.isKeyboardSelected ? 2 : Theme.borderWidth
                        Accessible.role: Accessible.Button
                        Accessible.name: String(ctxBtn.modelData.label)

                        Row {
                            id: ctxBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(ctxBtn.modelData.icon)
                                color: ctxBtn.modelData.id === "close" ? Theme.dangerOxide : Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: 13
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(ctxBtn.modelData.label)
                                color: ctxBtn.modelData.id === "close" ? Theme.dangerOxide : Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                                font.letterSpacing: 0.8
                                font.weight: Font.Medium
                            }
                        }

                        HoverHandler {
                            id: ctxHover
                            enabled: !Profile.isTablet
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            id: ctxTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                root._contextSelectedIndex = ctxBtn.index;
                                root._executeContextAction(ctxBtn.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }

    // Main floating Architectural Mineral Dock surface.
    PanelWindow {
        id: dockWindow
        screen: root.targetScreen ? root.targetScreen : null
        readonly property bool dockShown: (ctrl.isVisible || root._contextMenuVisible || root._reorderActive) && (Profile.isTabletWindowed || root.dockItems.length > 0)
        readonly property bool dragRevealing: Profile.isTabletFullscreen && !root.isHomeVisible && !ctrl.isVisible && root.dragRevealProgress > 0
        readonly property real clampedDragReveal: Math.max(0, Math.min(1, root.dragRevealProgress))
        readonly property int hiddenOffsetY: ctrl.dockHeight + ctrl.bottomMargin
        property bool _hideAnimating: false

        onDockShownChanged: {
            if (dockShown) {
                _hideAnimating = false;
                hideAnimTimer.stop();
            } else if (!Theme.reducedMotion && !dragRevealing && ctrl.enabled && root.monitorLayout.showDock) {
                _hideAnimating = true;
                hideAnimTimer.restart();
            } else {
                _hideAnimating = false;
                hideAnimTimer.stop();
            }
        }

        onDragRevealingChanged: {
            if (dragRevealing) {
                _hideAnimating = false;
                hideAnimTimer.stop();
            }
        }

        Timer {
            id: hideAnimTimer
            interval: 280
            repeat: false
            onTriggered: dockWindow._hideAnimating = false
        }

        visible: ctrl.enabled && root.monitorLayout.showDock && (dockWindow.dockShown || dockWindow.dragRevealing || dockWindow._hideAnimating || root._dragActive)
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.bottomMargin
        exclusiveZone: dockWindow.dockShown ? ctrl.exclusiveZone : 0
        mask: dockWindow.dragRevealing ? emptyDragRevealMask : null
        WlrLayershell.layer: (ctrl.isOverlayPeek || dockWindow.dragRevealing || ctrl.longPressVisible || root._contextMenuVisible || root._reorderActive) ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.namespace: "pale-flint-dock"
        color: "transparent"

        Region {
            id: emptyDragRevealMask
        }

        // Sized so bottom padding stays >= 12px desktop / >= 14px tablet with zero pip clipping.
        readonly property int itemSize: Profile.isTablet ? 58 : 36
        readonly property int pipAreaHeight: Profile.isTablet ? 8 : 6
        readonly property int maxDockWidth: root.screenRect.width > 0 ? Math.max(240, root.screenRect.width - 20) : 1560
        implicitWidth: Math.min(maxDockWidth, dockRow.implicitWidth + (Profile.isTablet ? 32 : 24))
        implicitHeight: ctrl.dockHeight

        ChamferSurface {
            id: dockSurface
            anchors.fill: parent
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            insetColor: Theme.hairlineInner
            clip: false
            opacity: dockWindow.dockShown
                ? 1.0
                : (dockWindow.dragRevealing ? Math.min(1.0, dockWindow.clampedDragReveal * 1.15) : 0.0)

            Behavior on opacity {
                enabled: !dockWindow.dragRevealing
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }

            transform: Translate {
                y: dockWindow.dragRevealing
                    ? Math.round((1.0 - dockWindow.clampedDragReveal) * dockWindow.hiddenOffsetY)
                    : (dockWindow.dockShown ? 0 : dockWindow.hiddenOffsetY)

                Behavior on y {
                    enabled: !dockWindow.dragRevealing
                    NumberAnimation {
                        duration: Theme.reducedMotion ? 0 : 280
                        easing.type: Easing.OutQuint
                    }
                }
            }

            // Desktop/laptop pointer hover watcher ONLY. Disabled on tablet/touch.
            HoverHandler {
                id: dockHoverHandler
                enabled: ctrl.pointerAutoHideActive
                onHoveredChanged: {
                    if (!ctrl.pointerAutoHideActive) return;
                    if (hovered) {
                        ctrl.onPointerEnter();
                    } else if (!root._contextMenuVisible && !root._reorderActive) {
                        ctrl.onPointerLeave();
                    }
                }
            }

            Flickable {
                id: dockFlick
                anchors.fill: parent
                anchors.leftMargin: Profile.isTablet ? 16 : 12
                anchors.rightMargin: Profile.isTablet ? 16 : 12
                contentWidth: dockRow.implicitWidth
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                interactive: contentWidth > width && !root._reorderActive && !root._dragActive
                boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                clip: contentWidth > width && !root._reorderActive

                Row {
                    id: dockRow
                    x: dockRow.implicitWidth < dockFlick.width ? Math.round((dockFlick.width - dockRow.implicitWidth) / 2) : 0
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Profile.isTablet ? 14 : 12
                    spacing: Profile.isTablet ? 14 : 8

                // Launcher button on Tablet Windowed persistent taskbar.
                IconButton {
                    visible: Profile.isTabletWindowed
                    iconText: "󰀻"
                    variant: "tonal"
                    buttonSize: 48
                    accessibleLabel: "Launcher"
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round((dockWindow.itemSize - 48) / 2) + dockWindow.pipAreaHeight
                    onClicked: {
                        ctrl.onAppLaunched();
                        root.launcherRequested();
                    }
                }

                // Diagonal `/` hairline divider after launcher button on Tablet Windowed.
                Rectangle {
                    visible: Profile.isTabletWindowed && root.dockItems.length > 0
                    width: Theme.borderWidth
                    height: 30
                    radius: 0
                    rotation: 20
                    color: Theme.hairlineOuter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round((dockWindow.itemSize - 30) / 2) + dockWindow.pipAreaHeight
                }

                Repeater {
                    model: root.dockItems
                    delegate: Row {
                        id: dockSlot
                        required property var modelData
                        required property int index
                        readonly property bool isPinnedSlot: dockSlot.modelData.section === "pinned"
                        readonly property bool isReorderGhost: root._reorderActive && dockSlot.isPinnedSlot && dockSlot.index === root._reorderSourceIndex
                        readonly property bool showDiv: ctrl.showRecentsDivider && !!dockSlot.modelData.showDividerBefore
                        spacing: Profile.isTablet ? 14 : 8
                        anchors.bottom: parent.bottom

                        // Crisp diagonal `/` hairline dividing pinned vs recent apps.
                        Rectangle {
                            visible: dockSlot.showDiv
                            width: Theme.borderWidth
                            height: Profile.isTablet ? 40 : 28
                            radius: 0
                            rotation: 20
                            color: Theme.hairlineOuter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Math.round((dockWindow.itemSize - height) / 2) + dockWindow.pipAreaHeight
                        }

                        Item {
                            id: dockItem
                            width: dockWindow.itemSize
                            height: dockWindow.itemSize + dockWindow.pipAreaHeight

                            // RecessedWell icon slot (ghosted when lifted during reorder).
                            RecessedWell {
                                id: iconWell
                                anchors.top: parent.top
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: dockWindow.itemSize
                                height: dockWindow.itemSize
                                chamferTL: true
                                chamferTR: true
                                chamferBL: true
                                chamferBR: true
                                chamferSize: Theme.chamferMd
                                fillColor: Theme.flintWell
                                topBorderColor: dockSlot.isReorderGhost ? Theme.sparkDim : Theme.wellBorder
                                bottomBorderColor: dockSlot.isReorderGhost ? Theme.sparkDim : Theme.wellCatchlight
                                opacity: dockSlot.isReorderGhost ? 0.55 : 1.0

                                // Colored app icon preserved inside chamfered mineral frame.
                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: !dockSlot.isReorderGhost
                                    showFrame: false
                                    appId: dockSlot.modelData.appId
                                    label: dockSlot.modelData.label
                                    iconSource: root._resolveItemIconSource(dockSlot.modelData)
                                    iconSize: dockWindow.itemSize - 4
                                    isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false) && !!dockSlot.modelData.isAndroid
                                    badgeCount: root.notificationService
                                        ? root.notificationService.badgeCountFor(dockSlot.modelData.appId)
                                        : 0
                                    scale: (iconMouse.pressed && !root._dragActive && !root._reorderActive) ? 0.92 : 1.0

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: Theme.snapFastMs
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }

                            // Non-clipping 4x3 sparkAmber running pip cleanly inside inner bevel.
                            Rectangle {
                                objectName: "dockRunningPip"
                                visible: !!dockSlot.modelData.running && !dockSlot.isReorderGhost
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: dockSlot.modelData.windowCount > 1 ? 10 : 4
                                height: 3
                                radius: 0
                                color: Theme.sparkAmber
                            }

                            MouseArea {
                                id: iconMouse
                                anchors.fill: parent
                                acceptedButtons: Profile.isTablet ? Qt.LeftButton : (Qt.LeftButton | Qt.RightButton)
                                hoverEnabled: !Profile.isTablet
                                pressAndHoldInterval: 350
                                onEntered: {
                                    if (!Profile.isTablet && !root._reorderActive) {
                                        root._hoveredItem = dockSlot.modelData;
                                        root._hoveredCenterX = dockItem.mapToItem(dockSurface, dockItem.width / 2, 0).x;
                                    }
                                }
                                onExited: {
                                    if (!Profile.isTablet && !root._reorderActive && root._hoveredItem === dockSlot.modelData) {
                                        root._hoveredItem = null;
                                    }
                                }
                                onPressed: function(mouse) {
                                    if (Profile.isTablet || mouse.button === Qt.LeftButton) {
                                        const pt = dockItem.mapToItem(dockSurface, mouse.x, mouse.y);
                                        root._armReorderPress(dockItem, dockSlot.modelData, dockSlot.index, pt.x, pt.y);
                                    }
                                }
                                onPositionChanged: function(mouse) {
                                    if (!Profile.isTablet && pressed && root._reorderSourceIndex === dockSlot.index) {
                                        const pt = dockItem.mapToItem(dockSurface, mouse.x, mouse.y);
                                        root._updateReorderGesture(
                                            pt.x - root._reorderPressStartX,
                                            pt.y - root._reorderPressStartY,
                                            pt.x
                                        );
                                    }
                                }
                                onReleased: function(mouse) {
                                    void mouse;
                                    if (root._reorderActive) {
                                        root._commitReorder();
                                    } else if (!dockDrag.active) {
                                        root._resetReorderState();
                                    }
                                }
                                onCanceled: {
                                    // On tablet, DragHandler steals the grab from MouseArea; let dockDrag own cancel/commit.
                                    if (!Profile.isTablet) {
                                        if (root._reorderActive) {
                                            root._cancelReorder();
                                        } else {
                                            root._resetReorderState();
                                        }
                                    }
                                }
                                onClicked: function(mouse) {
                                    if (root._dragActive || root._reorderActive || root._reorderJustFinished) {
                                        root._reorderJustFinished = false;
                                        return;
                                    }
                                    if (!Profile.isTablet && mouse.button === Qt.RightButton) {
                                        root._openContextMenu(dockSlot.modelData);
                                    } else {
                                        root._closeContextMenu();
                                        root._launchOrFocus(dockSlot.modelData);
                                    }
                                }
                                onPressAndHold: function(mouse) {
                                    if (root._dragActive || root._reorderActive || dockDrag.active) return;
                                    if (Profile.isTablet || mouse.button === Qt.LeftButton) {
                                        ctrl.openLongPressMenu(dockSlot.modelData.appId, dockSlot.modelData.address);
                                    }
                                }
                            }

                            DragHandler {
                                id: dockDrag
                                enabled: Profile.isTablet
                                target: null
                                dragThreshold: 12
                                acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
                                grabPermissions: PointerHandler.CanTakeOverFromAnything

                                onActiveChanged: {
                                    if (active) {
                                        root._dragCanceled = false;
                                        root._dragZone = "";
                                        const localX = centroid.pressPosition.x + activeTranslation.x;
                                        const localY = centroid.pressPosition.y + activeTranslation.y;
                                        root._updateDockDrag(dockItem, dockSlot.modelData, localX, localY, activeTranslation.x, activeTranslation.y);
                                    } else {
                                        root._finishDockDrag();
                                    }
                                }

                                onActiveTranslationChanged: {
                                    if (!active) return;
                                    const localX = centroid.pressPosition.x + activeTranslation.x;
                                    const localY = centroid.pressPosition.y + activeTranslation.y;
                                    root._updateDockDrag(dockItem, dockSlot.modelData, localX, localY, activeTranslation.x, activeTranslation.y);
                                }

                                onCanceled: {
                                    if (root._reorderActive) {
                                        root._cancelReorder();
                                    }
                                    root._dragCanceled = true;
                                    root._clearDockDrag();
                                }
                            }
                        }
                    }
                }

                // Diagonal `/` hairline dividing dock apps from App Library button on tablet fullscreen.
                Rectangle {
                    visible: Profile.isTablet && !Profile.isTabletWindowed && ctrl.showAppLibraryButton && root.dockItems.length > 0
                    width: Theme.borderWidth
                    height: 36
                    radius: 0
                    rotation: 20
                    color: Theme.hairlineOuter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round((dockWindow.itemSize - 36) / 2) + dockWindow.pipAreaHeight
                }

                IconButton {
                    id: appLibraryButton
                    objectName: "dockAppLibraryButton"
                    visible: Profile.isTablet && !Profile.isTabletWindowed && ctrl.showAppLibraryButton
                    iconText: "󰀻"
                    variant: "tonal"
                    radius: Theme.chamferMd
                    buttonSize: 48
                    accessibleLabel: "App Library"
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round((dockWindow.itemSize - 48) / 2) + dockWindow.pipAreaHeight
                    onClicked: {
                        ctrl.onAppLaunched();
                        root.launcherRequested();
                    }
                }
            }
            }

            // 2px sparkAmber vertical drop bar indicating target slot during reorder.
            Rectangle {
                id: reorderDropBar
                objectName: "dockReorderDropBar"
                visible: root._reorderActive
                z: 8
                x: Math.round(root._reorderDropBarX - width / 2)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Profile.isTablet ? 14 : 12
                width: Theme.sparkLineWidth
                height: dockWindow.itemSize + dockWindow.pipAreaHeight
                radius: 0
                color: Theme.sparkAmber
            }

            // Lifted pinned tile with sparkAmber frame following horizontal slide during reorder.
            ChamferSurface {
                id: reorderLiftedTile
                objectName: "dockReorderLiftedTile"
                visible: root._reorderActive && root._reorderItem !== null
                z: 10
                x: Math.round(root._reorderDragX - width / 2)
                y: (dockSurface.height - (Profile.isTablet ? 14 : 12) - dockWindow.pipAreaHeight - dockWindow.itemSize) - 6
                width: dockWindow.itemSize
                height: dockWindow.itemSize
                chamferSize: Theme.chamferMd
                fillColor: Theme.flintPlate
                borderColor: Theme.sparkAmber
                borderWidth: Theme.borderWidth
                cornerNotch: true
                sparkColor: Theme.sparkAmber

                AppIcon {
                    anchors.centerIn: parent
                    showFrame: false
                    appId: root._reorderItem ? String(root._reorderItem.appId || "") : ""
                    label: root._reorderItem ? String(root._reorderItem.label || "") : ""
                    iconSource: root._reorderItem ? String(root._reorderItem.iconSource || "") : ""
                    iconSize: dockWindow.itemSize - 4
                    isAndroid: !!(root._reorderItem && root._reorderItem.isAndroid)
                    badgeCount: 0
                }
            }
        }
    }

    // Full-screen click-through ghost icon overlay during tablet Dock drag-to-split / Slide Over.
    PanelWindow {
        id: dragGhostWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: Profile.isTablet && root._dragActive && root._dragItem !== null
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: -1
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-drag-ghost"
        color: "transparent"

        Item {
            anchors.fill: parent

            AppIcon {
                x: Math.round(root._dragGlobalX - width / 2)
                y: Math.round(root._dragGlobalY - height / 2)
                appId: root._dragItem ? String(root._dragItem.appId || "") : ""
                label: root._dragItem ? String(root._dragItem.label || "") : ""
                iconSource: root._dragItem ? String(root._dragItem.iconSource || "") : ""
                iconSize: dockWindow.itemSize + 8
                isAndroid: !!(root._dragItem && root._dragItem.isAndroid)
                badgeCount: 0
                opacity: 0.92
                scale: 1.06
            }
        }
    }
}
