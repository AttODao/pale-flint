pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/MonitorLayoutModel.js" as MonitorLayout
import "../core/DockDragModel.js" as DockDragModel
import "../compositor"
import "../components"
import "../services"

// Adaptive Touch-Safe Dock:
// - Desktop/Laptop: floating bottom dock (40px squircle icons, running indicator dots,
//   pinned + unpinned running windows, optional pointer hover-reveal when autoHide is true).
// - Tablet: home-docked above Profile.navBarHeight on HomeScreen, hidden (exclusiveZone: 0)
//   over apps, revealed on WlrLayer.Overlay via `dock peek|toggle`.
// - ZERO hover-leave auto-hide on tablet! Dismisses ONLY on outside PopupScrim tap,
//   launching an app, explicit `dock hide`, or generation-tokenized peekTimeoutSec timer.
// - Long-press on a dock icon opens floating 2-icon Split/Maximize pill at bottom: 96 + navBarHeight.
Scope {
    id: root

    property var targetScreen: null
    property var appRegistry: null
    property var notificationService: null
    property var tabletWindowService: null
    property var slideOverService: null
    property bool isHomeVisible: false
    property real dragRevealProgress: 0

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
    readonly property var dockItems: ctrl.computeItems(
        CompositorAdapter.toplevels,
        root.appRegistry ? root.appRegistry.apps : [],
        root.appRegistry ? root.appRegistry.recentAppIds : []
    )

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
        const mons = CompositorAdapter.monitors;
        if (ListUtil.isListLike(mons) && root.outputName.length > 0) {
            for (let i = 0; i < mons.length; i++) {
                const m = mons[i];
                if (m && String(m.name || "") === root.outputName && m.activeWorkspace && typeof m.activeWorkspace.id === "number") {
                    return m.activeWorkspace.id;
                }
            }
        }
        return (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1;
    }

    DockController {
        id: ctrl
        isHomeVisible: root.isHomeVisible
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
    property bool _dragActive: false
    property bool _dragCanceled: false
    property var _dragItem: null
    property string _dragZone: ""
    property real _dragGlobalX: 0
    property real _dragGlobalY: 0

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
        if (!root._dragActive) {
            if (!DockDragModel.shouldActivateDrag(dx, dy)) return;
            root._dragActive = true;
            root._dragItem = root._snapshotDockItem(modelItem);
            ctrl.closeLongPressMenu();
            peekTimer.stop();
        }
        const vpW = root.screenRect.width > 0 ? root.screenRect.width : 1600;
        const vpH = root.screenRect.height > 0 ? root.screenRect.height : 1068;
        const dockWinX = Math.round((vpW - dockWindow.width) / 2);
        const dockWinY = vpH - ctrl.bottomMargin - dockWindow.height;
        const winPt = sourceItem.mapToItem(dockSurface, localX, localY);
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

    // Fullscreen touch-safe outside-tap scrim for Tablet Overlay Peek, long-press pill, and PC context menu.
    PanelWindow {
        id: scrimWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && (ctrl.isOverlayPeek || ctrl.longPressVisible || root._contextMenuVisible)
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root._contextMenuVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-scrim"
        exclusiveZone: 0
        color: "transparent"

        Item {
            anchors.fill: parent
            focus: root._contextMenuVisible
            Keys.onEscapePressed: root._closeContextMenu()
        }

        PopupScrim {
            anchors.fill: parent
            active: scrimWindow.visible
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

    // Floating 3-icon Split / Freeform / Maximize pill opened by long-pressing a dock app icon.
    PanelWindow {
        id: longPressWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && ctrl.longPressVisible
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.longPressBottomMargin
        implicitWidth: pillRow.implicitWidth + 20
        implicitHeight: 56
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-dock-actions"
        color: "transparent"

        Surface {
            anchors.fill: parent
            radius: Theme.radiusPill
            elevation: "high"

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 10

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

    // PC-only hover tooltip pill centered above hovered dock icon (NEVER shown on tablet).
    PanelWindow {
        id: tooltipWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: !Profile.isTablet
            && ctrl.enabled
            && root.monitorLayout.showDock
            && ctrl.isVisible
            && root._hoveredItem !== null
            && !root._contextMenuVisible
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.bottomMargin + ctrl.dockHeight + 8
        implicitWidth: Math.max(240, dockWindow.implicitWidth + 160)
        implicitHeight: 34
        exclusiveZone: 0
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-dock-tooltip"
        color: "transparent"

        Surface {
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
            width: Math.min(260, tooltipText.implicitWidth + 22)
            height: 28
            radius: Theme.radiusPill
            elevation: "high"
            opacity: (!Profile.isTablet && root._hoveredItem !== null && !root._contextMenuVisible) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }

            Text {
                id: tooltipText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 20)
                text: tooltipPill.labelText
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // PC-only right-click context menu pill (reuses longPressWindow styling cleanly).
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
        implicitHeight: 52
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-context"
        color: "transparent"

        Item {
            anchors.fill: parent
            focus: contextMenuWindow.visible
            Keys.onEscapePressed: root._closeContextMenu()
        }

        Surface {
            anchors.fill: parent
            radius: Theme.radiusPill
            elevation: "high"

            Row {
                id: contextRow
                anchors.centerIn: parent
                spacing: 8

                Repeater {
                    model: [
                        {
                            id: "newWindow",
                            icon: "󰐕",
                            label: "New Window",
                            shown: !!(root._contextMenuItem && root._contextMenuItem.appId)
                        },
                        {
                            id: "float",
                            icon: "󰖲",
                            label: "Float / Tile",
                            shown: !!(root._contextMenuItem && root._contextMenuItem.running && root._contextMenuItem.address)
                        },
                        {
                            id: "close",
                            icon: "󰅖",
                            label: "Close",
                            shown: !!(root._contextMenuItem && root._contextMenuItem.running && root._contextMenuItem.address)
                        }
                    ]

                    delegate: Rectangle {
                        id: ctxBtn
                        required property var modelData
                        visible: !!modelData.shown
                        height: 36
                        width: ctxBtnRow.implicitWidth + 20
                        radius: Theme.radiusPill
                        color: ctxTap.pressed ? Theme.surfacePress : (ctxHover.hovered ? Theme.surfaceHigh : Theme.surfaceTonal)
                        border.width: 1
                        border.color: Theme.hairline

                        Row {
                            id: ctxBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(ctxBtn.modelData.icon)
                                color: Theme.inkHi
                                font.family: Theme.fontMono
                                font.pixelSize: 14
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(ctxBtn.modelData.label)
                                color: Theme.inkHi
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                        }

                        HoverHandler {
                            id: ctxHover
                            enabled: !Profile.isTablet
                        }

                        TapHandler {
                            id: ctxTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                if (ctxBtn.modelData.id === "newWindow") root._launchNewWindow(root._contextMenuItem);
                                else if (ctxBtn.modelData.id === "float") root._toggleFloatItem(root._contextMenuItem);
                                else if (ctxBtn.modelData.id === "close") root._closeAppWindow(root._contextMenuItem);
                            }
                        }
                    }
                }
            }
        }
    }

    // Main floating Dock surface.
    PanelWindow {
        id: dockWindow
        screen: root.targetScreen ? root.targetScreen : null
        readonly property bool dockShown: (ctrl.isVisible || root._contextMenuVisible) && (Profile.isTabletWindowed || root.dockItems.length > 0)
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
        WlrLayershell.layer: (ctrl.isOverlayPeek || dockWindow.dragRevealing || ctrl.longPressVisible || root._contextMenuVisible) ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.namespace: "pale-flint-dock"
        color: "transparent"

        readonly property int itemSize: Profile.isTablet ? 60 : 40
        implicitWidth: dockRow.implicitWidth + (Profile.isTablet ? 32 : 20)
        implicitHeight: ctrl.dockHeight

        Surface {
            id: dockSurface
            anchors.fill: parent
            radius: Profile.isTablet ? 26 : 18
            elevation: "panel"
            opacity: dockWindow.dockShown
                ? 1.0
                : (dockWindow.dragRevealing ? Math.min(1.0, dockWindow.clampedDragReveal * 1.15) : 0.0)

            Behavior on opacity {
                enabled: !dockWindow.dragRevealing
                NumberAnimation {
                    duration: Theme.motionFast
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
            // Uses HoverHandler so hovering child dock icon MouseAreas never triggers false leave.
            HoverHandler {
                id: dockHoverHandler
                enabled: ctrl.pointerAutoHideActive
                onHoveredChanged: {
                    if (!ctrl.pointerAutoHideActive) return;
                    if (hovered) {
                        ctrl.onPointerEnter();
                    } else if (!root._contextMenuVisible) {
                        ctrl.onPointerLeave();
                    }
                }
            }

            Row {
                id: dockRow
                anchors.centerIn: parent
                spacing: Profile.isTablet ? 14 : 8

                // Launcher button on Tablet Windowed persistent taskbar.
                IconButton {
                    visible: Profile.isTabletWindowed
                    iconText: "󰀻"
                    variant: "tonal"
                    buttonSize: 48
                    accessibleLabel: "Launcher"
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: root.launcherRequested()
                }

                Rectangle {
                    visible: Profile.isTabletWindowed && root.dockItems.length > 0
                    width: 1
                    height: 32
                    color: Theme.hairline
                    anchors.verticalCenter: parent.verticalCenter
                }

                Repeater {
                    model: root.dockItems
                    delegate: Row {
                        id: dockSlot
                        required property var modelData
                        readonly property bool showDiv: Profile.isTablet && ctrl.showRecentsDivider && !!dockSlot.modelData.showDividerBefore
                        spacing: Profile.isTablet ? 14 : 8
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            visible: dockSlot.showDiv
                            width: 1
                            height: 38
                            color: Theme.hairline
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Item {
                            id: dockItem
                            width: dockWindow.itemSize
                            height: dockWindow.itemSize + 8

                            AppIcon {
                                anchors.top: parent.top
                                anchors.horizontalCenter: parent.horizontalCenter
                                appId: dockSlot.modelData.appId
                                label: dockSlot.modelData.label
                                iconSource: root._resolveItemIconSource(dockSlot.modelData)
                                iconSize: dockWindow.itemSize
                                isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false) && !!dockSlot.modelData.isAndroid
                                badgeCount: root.notificationService
                                    ? root.notificationService.badgeCountFor(dockSlot.modelData.appId)
                                    : 0
                                scale: (iconMouse.pressed && !root._dragActive) ? 0.92 : 1.0

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }

                            // Running indicator dot below squircle.
                            Rectangle {
                                visible: !!dockSlot.modelData.running
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: dockSlot.modelData.windowCount > 1 ? 10 : 5
                                height: 4
                                radius: 2
                                color: Theme.inkHi
                            }

                            MouseArea {
                                id: iconMouse
                                anchors.fill: parent
                                acceptedButtons: Profile.isTablet ? Qt.LeftButton : (Qt.LeftButton | Qt.RightButton)
                                hoverEnabled: !Profile.isTablet
                                pressAndHoldInterval: 420
                                onEntered: {
                                    if (!Profile.isTablet) {
                                        root._hoveredItem = dockSlot.modelData;
                                        root._hoveredCenterX = dockItem.mapToItem(dockSurface, dockItem.width / 2, 0).x;
                                    }
                                }
                                onExited: {
                                    if (!Profile.isTablet && root._hoveredItem === dockSlot.modelData) {
                                        root._hoveredItem = null;
                                    }
                                }
                                onClicked: function(mouse) {
                                    if (root._dragActive) return;
                                    if (!Profile.isTablet && mouse.button === Qt.RightButton) {
                                        root._openContextMenu(dockSlot.modelData);
                                    } else {
                                        root._closeContextMenu();
                                        root._launchOrFocus(dockSlot.modelData);
                                    }
                                }
                                onPressAndHold: function(mouse) {
                                    if (root._dragActive || dockDrag.active) return;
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
                                    root._dragCanceled = true;
                                    root._clearDockDrag();
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: Profile.isTablet && !Profile.isTabletWindowed && ctrl.showAppLibraryButton && root.dockItems.length > 0
                    width: 1
                    height: 38
                    color: Theme.hairline
                    anchors.verticalCenter: parent.verticalCenter
                }

                IconButton {
                    id: appLibraryButton
                    objectName: "dockAppLibraryButton"
                    visible: Profile.isTablet && !Profile.isTabletWindowed && ctrl.showAppLibraryButton
                    iconText: "󰀻"
                    variant: "tonal"
                    circular: false
                    radius: 12
                    buttonSize: 48
                    accessibleLabel: "App Library"
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: root.launcherRequested()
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
        exclusiveZone: 0
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-dock-drag-ghost"
        color: "transparent"

        readonly property int topReservePx: (!Profile.isTabletFullscreen || (Config.bar && Config.bar.tabletAlwaysVisible === true && (!Config.bar || Config.bar.tabletReserveSpace !== false)))
            ? Profile.barHeight
            : 0

        Item {
            anchors.fill: parent

            AppIcon {
                x: Math.round(root._dragGlobalX - width / 2)
                y: Math.round(root._dragGlobalY - dragGhostWindow.topReservePx - height / 2)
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
