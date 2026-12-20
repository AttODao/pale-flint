pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/MultitaskMenuModel.js" as MultitaskModel
import "../compositor"
import "../components"

// Subtle iPadOS-style top-center `•••` multitasking pill and dismissible mode popover.
// Keeps input pass-through closed by pairing a tiny Overlay-layer pill PanelWindow with an
// OverlayPanelWindow popover (outside-tap scrim + Escape dismissal).
Scope {
    id: root

    property var tabletWindowService: null
    property var slideOverService: null
    property bool isHomeVisible: false
    property bool gameModeActive: false
    property bool anyShadeOpen: false
    property bool trueFullscreenActive: false
    property bool dockPeeking: false
    property bool anyOverlayOpen: false

    readonly property bool active: popoverWindow.active
    readonly property var activeWin: CompositorAdapter.activeToplevel
    readonly property string winAddress: activeWin ? String(activeWin.address || "") : ""
    readonly property string winTitle: activeWin ? String(activeWin.title || activeWin.appId || "Window") : ""
    readonly property bool isSplitActive: !!(tabletWindowService && tabletWindowService.isSplitActive)
    readonly property bool isSlideOverActive: !!(
        slideOverService
        && slideOverService.visible
        && winAddress.length > 0
        && String(slideOverService.activeAddress || "") === winAddress
    )
    readonly property bool slideOverEnabled: !!(slideOverService && slideOverService.enabled)
    readonly property bool isPortrait: Profile.isPortrait || CompositorAdapter.isPortrait(null)

    readonly property bool barAlwaysVisible: !!(Config.bar && Config.bar.tabletAlwaysVisible === true)
    readonly property bool barReserveSpace: !Config.bar || Config.bar.tabletReserveSpace !== false
    readonly property bool embedInSlimBar: Profile.isTabletFullscreen && barAlwaysVisible && barReserveSpace && !trueFullscreenActive && !gameModeActive
    readonly property int pillTopMargin: MultitaskModel.computePillTopMargin(
        Profile.isTabletFullscreen,
        barAlwaysVisible && !trueFullscreenActive,
        Profile.barHeight,
        barReserveSpace
    )
    readonly property int popoverTopMargin: MultitaskModel.computePopoverTopMargin(
        Profile.isTabletFullscreen,
        barAlwaysVisible && !trueFullscreenActive,
        Profile.barHeight,
        barReserveSpace
    )

    readonly property bool menuAvailable: Profile.isTablet
        && !isHomeVisible
        && winAddress.length > 0
        && !gameModeActive
        && !anyShadeOpen
        && !anyOverlayOpen
        && !dockPeeking

    readonly property bool pillVisible: menuAvailable
        && !embedInSlimBar
        && !(barAlwaysVisible && trueFullscreenActive)

    readonly property string windowMode: MultitaskModel.resolveWindowMode(activeWin, isSplitActive, isSlideOverActive)
    readonly property var actions: MultitaskModel.buildActions(windowMode, slideOverEnabled)

    function open() {
        if (!menuAvailable) return;
        popoverWindow.open();
    }

    function close() {
        popoverWindow.close();
    }

    function toggle() {
        if (active) close();
        else open();
    }

    function executeAction(actionId) {
        const id = String(actionId || "");
        const addr = root.winAddress;
        if (!addr) {
            root.close();
            return;
        }

        if (id === "fullscreen") {
            if (root.isSlideOverActive && root.slideOverService) {
                root.slideOverService.detach(addr);
            } else if (root.tabletWindowService) {
                root.tabletWindowService.maximize(addr);
            } else {
                CompositorAdapter.setMaximized(addr, true);
            }
            root.close();
        } else if (id === "split") {
            if (root.isSlideOverActive && root.slideOverService) {
                root.slideOverService.detach(addr);
            }
            if (root.tabletWindowService) {
                root.tabletWindowService.enterSplit(addr, "");
            } else {
                CompositorAdapter.snapToplevel(addr, root.isPortrait ? "up" : "left");
            }
            root.close();
        } else if (id === "slideover") {
            if (root.slideOverService) {
                if (root.isSlideOverActive) {
                    root.slideOverService.hide();
                } else {
                    root.slideOverService.attach(addr);
                }
            }
            root.close();
        } else if (id === "freeform") {
            if (root.isSlideOverActive && root.slideOverService) {
                root.slideOverService.detach(addr);
            }
            if (root.tabletWindowService) {
                root.tabletWindowService.toggleFreeform(addr);
            } else {
                CompositorAdapter.toggleFloat(addr);
            }
            root.close();
        } else if (id === "swap") {
            if (root.tabletWindowService) {
                root.tabletWindowService.swapSplit();
            }
            root.close();
        } else if (id === "ratio") {
            if (root.tabletWindowService) {
                root.tabletWindowService.cycleSplitRatio();
            }
        } else if (id === "corner") {
            if (root.tabletWindowService) {
                root.tabletWindowService.snapCorner(addr, "next");
            }
        } else if (id === "stash") {
            if (root.tabletWindowService) {
                root.tabletWindowService.stashWindow(addr);
            }
            root.close();
        } else if (id === "close") {
            CompositorAdapter.closeToplevel(addr);
            root.close();
        }
    }

    onMenuAvailableChanged: {
        if (!menuAvailable && active) {
            close();
        }
    }

    // Subtle top-center 64x30 touch target hosting the 44x16 frosted `•••` pill.
    PanelWindow {
        id: pillWindow

        visible: root.pillVisible

        anchors {
            top: true
        }
        margins {
            top: root.pillTopMargin
        }
        exclusiveZone: Profile.isTabletFullscreen ? 0 : -1
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-multitask-pill"
        color: "transparent"

        implicitWidth: 64
        implicitHeight: 30

        Item {
            anchors.fill: parent

            Surface {
                anchors.centerIn: parent
                width: 44
                height: 16
                radius: 8
                elevation: "panel"
                opacity: pillTap.pressed ? 0.96 : 0.78
                scale: pillTap.pressed ? 0.94 : 1.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            width: 4
                            height: 4
                            radius: 2
                            color: root.active ? Theme.accent : Theme.inkHi
                        }
                    }
                }
            }

            TapHandler {
                id: pillTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.toggle()
            }
        }
    }

    // Dismissible OverlayPanelWindow popover listing 48px multitasking controls.
    OverlayPanelWindow {
        id: popoverWindow

        panelNamespace: "pale-flint-multitask-menu"
        showScrim: true
        handleEscape: true
        fadeOutDuration: Theme.motionFast
        onDismissRequested: root.close()

        Surface {
            id: menuCard
            anchors.top: parent.top
            anchors.topMargin: root.popoverTopMargin
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(264, Math.max(216, parent.width - 32))
            height: cardCol.implicitHeight + 20
            radius: Theme.radiusLg
            elevation: "high"
            opacity: popoverWindow.active ? 1.0 : 0.0
            scale: popoverWindow.active ? 1.0 : 0.96
            transformOrigin: Item.Top

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }

            Column {
                id: cardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                // Active window title header
                Item {
                    width: parent.width
                    height: 28

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.winTitle
                        color: Theme.inkMuted
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.hairline
                }

                Repeater {
                    model: root.actions

                    delegate: Item {
                        id: actionSlot
                        required property var modelData
                        readonly property bool isDanger: modelData.variant === "danger"
                        readonly property bool isActive: !!modelData.active
                        readonly property string ratioSuffix: (modelData.id === "ratio" && root.tabletWindowService)
                            ? String(root.tabletWindowService.splitRatioLabel || "")
                            : ""

                        width: cardCol.width
                        height: actionBtn.height + (isDanger ? 7 : 0)

                        Rectangle {
                            visible: actionSlot.isDanger
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.hairline
                        }

                        Rectangle {
                            id: actionBtn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Math.max(48, Profile.minTouchTarget)
                            radius: Theme.radiusMd
                            color: {
                                if (actionSlot.isActive) {
                                    return btnTap.pressed ? Theme.accentHover : Theme.accent;
                                }
                                if (actionSlot.isDanger) {
                                    return btnTap.pressed
                                        ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.24)
                                        : Theme.surfaceTonal;
                                }
                                return btnTap.pressed ? Theme.surfacePress : Theme.surfaceTonal;
                            }
                            border.width: 1
                            border.color: {
                                if (actionSlot.isActive) return Theme.accent;
                                if (actionSlot.isDanger && btnTap.pressed) {
                                    return Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.48);
                                }
                                return Theme.hairline;
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.right: ratioPill.visible ? ratioPill.left : parent.right
                                anchors.rightMargin: ratioPill.visible ? 8 : 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    text: String(actionSlot.modelData.icon || "")
                                    color: actionSlot.isActive
                                        ? Theme.accentFg
                                        : (actionSlot.isDanger ? Theme.danger : Theme.ink)
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(actionSlot.modelData.label || "")
                                    color: actionSlot.isActive
                                        ? Theme.accentFg
                                        : (actionSlot.isDanger ? Theme.danger : Theme.inkHi)
                                    font.family: Theme.fontSans
                                    font.pixelSize: 14
                                    font.weight: actionSlot.isActive ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                id: ratioPill
                                visible: actionSlot.ratioSuffix.length > 0
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: ratioText.implicitWidth + 12
                                height: 22
                                radius: 11
                                color: Theme.surfaceHigh
                                border.width: 1
                                border.color: Theme.hairline

                                Text {
                                    id: ratioText
                                    anchors.centerIn: parent
                                    text: actionSlot.ratioSuffix
                                    color: Theme.inkHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                            }

                            TapHandler {
                                id: btnTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.executeAction(actionSlot.modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
