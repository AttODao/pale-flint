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

    readonly property var screenRect: {
        const mons = CompositorAdapter.monitors;
        if (Array.isArray(mons) && root.outputName.length > 0) {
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
        if (Array.isArray(mons) && root.outputName.length > 0) {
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

    // Fullscreen touch-safe outside-tap scrim for Tablet Overlay Peek (and long-press pill).
    PanelWindow {
        id: scrimWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && (ctrl.isOverlayPeek || ctrl.longPressVisible)
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-dock-scrim"
        exclusiveZone: 0
        color: "transparent"

        PopupScrim {
            anchors.fill: parent
            active: scrimWindow.visible
            onDismissed: ctrl.dismissOutside()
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

    // Main floating Dock surface.
    PanelWindow {
        id: dockWindow
        screen: root.targetScreen ? root.targetScreen : null
        visible: ctrl.enabled && root.monitorLayout.showDock && ctrl.isVisible && (Profile.isTabletWindowed || root.dockItems.length > 0)
        anchors {
            bottom: true
        }
        margins.bottom: ctrl.bottomMargin
        exclusiveZone: visible ? ctrl.exclusiveZone : 0
        WlrLayershell.layer: (ctrl.isOverlayPeek || ctrl.longPressVisible) ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.namespace: "pale-flint-dock"
        color: "transparent"

        readonly property int itemSize: Profile.isTablet ? 52 : 40
        implicitWidth: dockRow.implicitWidth + (Profile.isTablet ? 28 : 20)
        implicitHeight: ctrl.dockHeight

        Surface {
            anchors.fill: parent
            radius: Profile.isTablet ? 22 : 18
            elevation: "panel"
            opacity: (ctrl.isVisible && (Profile.isTabletWindowed || root.dockItems.length > 0)) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }

            // Desktop/laptop pointer hover watcher ONLY. Disabled on tablet/touch.
            MouseArea {
                anchors.fill: parent
                enabled: ctrl.pointerAutoHideActive
                hoverEnabled: ctrl.pointerAutoHideActive
                acceptedButtons: Qt.NoButton
                onEntered: ctrl.onPointerEnter()
                onExited: ctrl.onPointerLeave()
            }

            Row {
                id: dockRow
                anchors.centerIn: parent
                spacing: Profile.isTablet ? 12 : 8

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
                            iconSource: String(dockItem.modelData.iconSource || "")
                            iconSize: dockWindow.itemSize
                            isAndroid: !!dockItem.modelData.isAndroid
                            badgeCount: root.notificationService
                                ? root.notificationService.badgeCountFor(dockItem.modelData.appId)
                                : 0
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
                            anchors.fill: parent
                            hoverEnabled: false
                            pressAndHoldInterval: 420
                            onClicked: root._launchOrFocus(dockItem.modelData)
                            onPressAndHold: ctrl.openLongPressMenu(dockItem.modelData.appId, dockItem.modelData.address)
                        }
                    }
                }
            }
        }
    }
}
