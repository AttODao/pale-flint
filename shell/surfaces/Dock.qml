pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/MonitorLayoutModel.js" as MonitorLayout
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

    readonly property string outputName: (targetScreen && targetScreen.name) ? String(targetScreen.name) : ""
    readonly property var monitorLayout: MonitorLayout.resolveMonitorConfig(
        outputName,
        Config.monitors,
        { showBar: true, showDock: true, workspaceFilter: "all", compactBar: false }
    )

    signal launcherRequested()

    readonly property alias controller: ctrl
    readonly property var dockItems: ctrl.computeItems(
        CompositorAdapter.toplevels,
        root.appRegistry ? root.appRegistry.apps : []
    )

    function _isListLike(val) {
        return !!(val && typeof val !== "string" && typeof val.length === "number");
    }

    readonly property var screenRect: {
        const mons = CompositorAdapter.monitors;
        if (_isListLike(mons) && root.outputName.length > 0) {
            for (let i = 0; i < mons.length; i++) {
                const m = mons[i];
                if (m && String(m.name || "") === root.outputName) {
                    const portrait = CompositorAdapter.isPortrait(m);
                    return {
                        name: root.outputName,
                        x: Number(m.x) || 0,
                        y: Number(m.y) || 0,
                        width: portrait ? (Number(m.height) || 0) : (Number(m.width) || 0),
                        height: portrait ? (Number(m.width) || 0) : (Number(m.height) || 0)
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
        if (_isListLike(mons) && root.outputName.length > 0) {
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

    property var _pendingLaunchIntent: null
    property var _hoveredItem: null
    property real _hoveredCenterX: 0
    property bool _contextMenuVisible: false
    property var _contextMenuItem: null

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

    Timer {
        id: launchIntentTimer
        interval: 5000
        repeat: false
        onTriggered: root._pendingLaunchIntent = null
    }

    Connections {
        target: CompositorAdapter
        function onToplevelOpened(toplevel) {
            if (!root._pendingLaunchIntent || !toplevel || !toplevel.address) return;
            const intent = root._pendingLaunchIntent;
            root._pendingLaunchIntent = null;
            launchIntentTimer.stop();
            const addr = String(toplevel.address);
            if (intent.action === "split") {
                if (root.tabletWindowService) {
                    root.tabletWindowService.enterSplit(addr, intent.activeBefore || "");
                } else {
                    CompositorAdapter.focusToplevel(addr);
                    CompositorAdapter.snapToplevel(addr, "left");
                }
            } else if (intent.action === "maximize") {
                if (root.tabletWindowService) {
                    root.tabletWindowService.maximize(addr);
                } else {
                    CompositorAdapter.setMaximized(addr, true);
                }
            } else if (intent.action === "freeform") {
                if (root.tabletWindowService) {
                    root.tabletWindowService.toggleFreeform(addr);
                } else {
                    CompositorAdapter.setFloating(addr, true);
                }
            } else if (intent.action === "slideover") {
                if (root.slideOverService) {
                    root.slideOverService.attach(addr);
                }
            }
        }
    }

    function _launchWithIntent(appId, action) {
        const activeBefore = (CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address)
            ? String(CompositorAdapter.activeToplevel.address)
            : "";
        _pendingLaunchIntent = {
            action: action,
            appId: String(appId || ""),
            activeBefore: activeBefore
        };
        launchIntentTimer.restart();
        if (root.appRegistry) {
            root.appRegistry.launchApp(appId);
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
                    if (_isListLike(wins)) {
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
        } else if (item.appId && item.appId.length > 0) {
            if (root.appRegistry) {
                root.appRegistry.launchApp(item.appId);
            } else {
                CompositorAdapter.execApp(item.appId);
            }
        }
        ctrl.onAppLaunched();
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
                    iconText: "󰯌"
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

                Rectangle {
                    id: newWinBtn
                    visible: !!(root._contextMenuItem && root._contextMenuItem.appId)
                    height: 36
                    width: newWinRow.implicitWidth + 20
                    radius: Theme.radiusPill
                    color: newWinMouse.pressed ? Theme.surfacePress : (newWinMouse.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
                    border.width: 1
                    border.color: Theme.hairline

                    Row {
                        id: newWinRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰐕"
                            color: Theme.inkHi
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "New Window"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: newWinMouse
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        onClicked: root._launchNewWindow(root._contextMenuItem)
                    }
                }

                Rectangle {
                    id: floatBtn
                    visible: !!(root._contextMenuItem && root._contextMenuItem.running && root._contextMenuItem.address)
                    height: 36
                    width: floatRow.implicitWidth + 20
                    radius: Theme.radiusPill
                    color: floatMouse.pressed ? Theme.surfacePress : (floatMouse.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
                    border.width: 1
                    border.color: Theme.hairline

                    Row {
                        id: floatRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰖲"
                            color: Theme.inkHi
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Float / Tile"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: floatMouse
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        onClicked: root._toggleFloatItem(root._contextMenuItem)
                    }
                }

                Rectangle {
                    id: closeBtn
                    visible: !!(root._contextMenuItem && root._contextMenuItem.running && root._contextMenuItem.address)
                    height: 36
                    width: closeRow.implicitWidth + 20
                    radius: Theme.radiusPill
                    color: closeMouse.pressed ? Theme.surfacePress : (closeMouse.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
                    border.width: 1
                    border.color: Theme.hairline

                    Row {
                        id: closeRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰅖"
                            color: Theme.inkHi
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Close"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        onClicked: root._closeAppWindow(root._contextMenuItem)
                    }
                }
            }
        }
    }

    // Main floating Dock surface.
    PanelWindow {
        id: dockWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && (ctrl.isVisible || root._contextMenuVisible) && (Profile.isTabletWindowed || root.dockItems.length > 0)
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.bottomMargin
        exclusiveZone: visible ? ctrl.exclusiveZone : 0
        WlrLayershell.layer: (ctrl.isOverlayPeek || ctrl.longPressVisible || root._contextMenuVisible) ? WlrLayer.Overlay : WlrLayer.Top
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
            opacity: ((ctrl.isVisible || root._contextMenuVisible) && (Profile.isTabletWindowed || root.dockItems.length > 0)) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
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
                    delegate: Item {
                        id: dockItem
                        required property var modelData

                        width: dockWindow.itemSize
                        height: dockWindow.itemSize + 8

                        AppIcon {
                            anchors.top: parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            appId: dockItem.modelData.appId
                            label: dockItem.modelData.label
                            iconSource: {
                                const src = String(dockItem.modelData.iconSource || "");
                                if (src.length > 0) return src;
                                if (root.appRegistry && dockItem.modelData.appId) {
                                    const looked = root.appRegistry.byId(dockItem.modelData.appId);
                                    if (looked && looked.iconSource) return String(looked.iconSource);
                                }
                                return "";
                            }
                            iconSize: dockWindow.itemSize
                            isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false) && !!dockItem.modelData.isAndroid
                            badgeCount: root.notificationService
                                ? root.notificationService.badgeCountFor(dockItem.modelData.appId)
                                : 0
                            scale: iconMouse.pressed ? 0.92 : 1.0

                            Behavior on scale {
                                NumberAnimation {
                                    duration: Theme.motionFast
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        // Running indicator dot below squircle.
                        Rectangle {
                            visible: !!dockItem.modelData.running
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: dockItem.modelData.windowCount > 1 ? 10 : 5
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
                                    root._hoveredItem = dockItem.modelData;
                                    root._hoveredCenterX = dockItem.mapToItem(dockSurface, dockItem.width / 2, 0).x;
                                }
                            }
                            onExited: {
                                if (!Profile.isTablet && root._hoveredItem === dockItem.modelData) {
                                    root._hoveredItem = null;
                                }
                            }
                            onClicked: function(mouse) {
                                if (!Profile.isTablet && mouse.button === Qt.RightButton) {
                                    root._openContextMenu(dockItem.modelData);
                                } else {
                                    root._closeContextMenu();
                                    root._launchOrFocus(dockItem.modelData);
                                }
                            }
                            onPressAndHold: function(mouse) {
                                if (Profile.isTablet || mouse.button === Qt.LeftButton) {
                                    ctrl.openLongPressMenu(dockItem.modelData.appId, dockItem.modelData.address);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
