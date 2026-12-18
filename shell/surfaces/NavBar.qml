import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"
import "../core/QuickSwitchModel.js" as QuickSwitch
import "../core/GestureBindingsModel.js" as GestureBindings

// Tablet Navigation Bar (active only when Profile.isTablet):
// - Gesture mode (navBarMode != "buttons"): unobtrusive bottom gesture pill
//   (WlrLayer.Overlay, exclusiveZone: 0); tap/swipe triggers dock peek, home,
//   or left/right MRU quick app switch, plus configurable bottom-corner bindings.
// - 3-Button mode (navBarMode == "buttons"): solid 52px bottom PanelWindow
//   (exclusiveZone: 52) with Back, Home, Recents + right-aligned Dock Peek & futaba OSK buttons.
Scope {
    id: root

    property var gameModeService: null

    signal backRequested()
    signal homeRequested()
    signal recentsRequested()
    signal dockPeekRequested()
    signal quickSwitchNextRequested()
    signal quickSwitchPrevRequested()
    signal gestureBindingTriggered(string bindingStr)

    readonly property bool isButtonsMode: Profile.isTablet && Profile.navBarMode === "buttons"
    readonly property bool isGestureMode: (Profile.isTablet || Profile.keepTabletGestures) && Profile.navBarMode !== "buttons"
    readonly property var resolvedGestures: GestureBindings.resolveTabletGestures(Config.tablet ? Config.tablet.gestures : null)
    readonly property bool bottomLeftCornerEnabled: GestureBindings.resolveAction(resolvedGestures.bottomLeftCorner).kind !== "none"
    readonly property bool bottomRightCornerEnabled: GestureBindings.resolveAction(resolvedGestures.bottomRightCorner).kind !== "none"
    readonly property bool quickSwitchEnabled: !Config.tablet || !Config.tablet.quickSwitch || Config.tablet.quickSwitch.enable !== false
    readonly property int quickSwitchThresholdPx: (Config.tablet && Config.tablet.quickSwitch && typeof Config.tablet.quickSwitch.swipeThresholdPx === "number" && Config.tablet.quickSwitch.swipeThresholdPx > 0)
        ? Config.tablet.quickSwitch.swipeThresholdPx
        : QuickSwitch.DEFAULT_SWIPE_THRESHOLD_PX

    // ==================== GESTURE PILL MODE ====================
    PanelWindow {
        id: gesturePillWindow
        visible: root.isGestureMode
        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: 20
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-navbar-gesture"
        color: "transparent"

        Item {
            anchors.fill: parent

            Rectangle {
                id: gesturePill
                property real dragOffsetX: 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: dragOffsetX
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                width: 120
                height: 4
                radius: 2
                color: Theme.inkMuted
                opacity: 0.72

                Behavior on dragOffsetX {
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }
            }

            MouseArea {
                id: gestureArea
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: 260
                height: 20
                hoverEnabled: false

                property real pressX: 0
                property real pressY: 0

                onPressed: function(mouse) {
                    pressX = mouse.x;
                    pressY = mouse.y;
                    gesturePill.dragOffsetX = 0;
                }
                onPositionChanged: function(mouse) {
                    if (pressed && root.quickSwitchEnabled) {
                        const dx = mouse.x - pressX;
                        gesturePill.dragOffsetX = Math.max(-28, Math.min(28, dx * 0.35));
                    }
                }
                onReleased: function(mouse) {
                    gesturePill.dragOffsetX = 0;
                    const dx = mouse.x - pressX;
                    const dy = pressY - mouse.y;
                    if (root.quickSwitchEnabled) {
                        const action = QuickSwitch.classifyPillSwipe(dx, dy, root.quickSwitchThresholdPx);
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("nav-" + action)) {
                            return;
                        }
                        if (action === "mru-next") {
                            root.quickSwitchNextRequested();
                            return;
                        }
                        if (action === "mru-prev") {
                            root.quickSwitchPrevRequested();
                            return;
                        }
                        if (action === "home") {
                            root.homeRequested();
                            return;
                        }
                        root.dockPeekRequested();
                        return;
                    }
                    const fallbackAct = dy > 14 ? "home" : "dock";
                    if (root.gameModeService && !root.gameModeService.checkEdgeGesture("nav-" + fallbackAct)) {
                        return;
                    }
                    if (dy > 14) {
                        root.homeRequested();
                    } else {
                        root.dockPeekRequested();
                    }
                }
                onCanceled: {
                    gesturePill.dragOffsetX = 0;
                }
            }

            // Bottom-left touch corner binding zone (C6).
            MouseArea {
                visible: root.bottomLeftCornerEnabled
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                width: 48
                height: 20
                hoverEnabled: false
                onClicked: {
                    if (root.gameModeService && !root.gameModeService.checkEdgeGesture("corner-bl")) return;
                    root.gestureBindingTriggered(root.resolvedGestures.bottomLeftCorner);
                }
            }

            // Bottom-right touch corner binding zone (C6).
            MouseArea {
                visible: root.bottomRightCornerEnabled
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 48
                height: 20
                hoverEnabled: false
                onClicked: {
                    if (root.gameModeService && !root.gameModeService.checkEdgeGesture("corner-br")) return;
                    root.gestureBindingTriggered(root.resolvedGestures.bottomRightCorner);
                }
            }
        }
    }

    // ==================== 3-BUTTON NAV BAR MODE (52px EXCLUSIVE) ====================
    PanelWindow {
        id: buttonsBarWindow
        visible: root.isButtonsMode
        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: 52
        exclusiveZone: 52
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "pale-flint-navbar-buttons"
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            color: Theme.surfaceSolid

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: Theme.hairline
            }

            // Centered Android 15 3-button cluster: Back / Home / Recents.
            Row {
                anchors.centerIn: parent
                spacing: 44

                IconButton {
                    iconText: "󰁍"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Back"
                    onClicked: root.backRequested()
                }

                IconButton {
                    iconText: "󰝥"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Home"
                    onClicked: root.homeRequested()
                }

                IconButton {
                    iconText: "󰓩"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Recents"
                    onClicked: root.recentsRequested()
                }
            }

            // Right-aligned quick buttons: Dock Peek & futaba OSK.
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                IconButton {
                    iconText: "󰘔"
                    variant: "ghost"
                    buttonSize: 44
                    accessibleLabel: "Dock Peek"
                    onClicked: root.dockPeekRequested()
                }

                IconButton {
                    iconText: "󰌌"
                    variant: "ghost"
                    buttonSize: 44
                    accessibleLabel: "Keyboard"
                    onClicked: CompositorAdapter.oskCommand("toggle")
                }
            }
        }
    }
}
