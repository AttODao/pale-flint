import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"
import "../core/QuickSwitchModel.js" as QuickSwitch
import "../core/BottomGestureModel.js" as BottomGesture
import "../core/GestureBindingsModel.js" as GestureBindings

// Tablet Navigation Bar (active only when Profile.isTablet):
// - Gesture mode (navBarMode != "buttons"): full-width bottom gesture zone
//   (WlrLayer.Overlay, exclusiveZone: 0, 28px height) using Qt6 DragHandler +
//   TapHandler: quick swipe up -> Home, swipe up & hold -> Recents, horizontal
//   swipe -> MRU quick switch, small swipe / center tap -> dock peek, plus
//   configurable bottom-corner TapHandler bindings.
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
        implicitHeight: 28
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-navbar-gesture"
        color: "transparent"

        Item {
            id: gestureContainer
            anchors.fill: parent

            Rectangle {
                id: gesturePill
                property real dragOffsetX: 0
                property real dragOffsetY: 0
                property real pillWidth: BottomGesture.PILL_BASE_WIDTH
                property bool holdHighlighted: false
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: dragOffsetX
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8 - dragOffsetY
                width: pillWidth
                height: 4
                radius: 2
                color: holdHighlighted ? Theme.accent : Theme.inkMuted
                opacity: holdHighlighted ? 0.96 : 0.72

                Behavior on dragOffsetX {
                    enabled: !bottomDrag.active
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                Behavior on dragOffsetY {
                    enabled: !bottomDrag.active
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                Behavior on pillWidth {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                Behavior on color {
                    ColorAnimation { duration: 120 }
                }
            }

            // Full-width Android-style bottom gesture zone (sole owner of bottom edge in gesture mode).
            Item {
                id: gestureZone
                anchors.left: parent.left
                anchors.leftMargin: root.bottomLeftCornerEnabled ? 48 : 0
                anchors.right: parent.right
                anchors.rightMargin: root.bottomRightCornerEnabled ? 48 : 0
                anchors.bottom: parent.bottom
                height: 28

                property bool _holdTriggered: false
                property bool _dragCanceled: false
                property bool _dragActiveSincePress: false
                property real _holdAnchorX: 0
                property real _holdAnchorY: 0
                property real _lastDx: 0
                property real _lastDy: 0

                function _applyPillVisual(dx, dy, holdArmed, holdTriggered) {
                    const vis = BottomGesture.computePillVisual(dx, dy, holdArmed, holdTriggered);
                    gesturePill.dragOffsetX = vis.offsetX;
                    gesturePill.dragOffsetY = vis.offsetY;
                    gesturePill.pillWidth = vis.width;
                    gesturePill.holdHighlighted = vis.highlighted;
                }

                function _resetPillVisual() {
                    gesturePill.dragOffsetX = 0;
                    gesturePill.dragOffsetY = 0;
                    gesturePill.pillWidth = BottomGesture.PILL_BASE_WIDTH;
                    gesturePill.holdHighlighted = false;
                }

                function _updateDrag(dx, dy) {
                    if (BottomGesture.isInRecentsHoldZone(dx, dy)) {
                        if (!recentsHoldTimer.running) {
                            gestureZone._holdAnchorX = dx;
                            gestureZone._holdAnchorY = dy;
                            recentsHoldTimer.start();
                        } else if (BottomGesture.movedBeyondHoldRadius(gestureZone._holdAnchorX, gestureZone._holdAnchorY, dx, dy)) {
                            gestureZone._holdAnchorX = dx;
                            gestureZone._holdAnchorY = dy;
                            recentsHoldTimer.restart();
                        }
                    } else {
                        recentsHoldTimer.stop();
                    }
                    gestureZone._applyPillVisual(dx, dy, recentsHoldTimer.running, gestureZone._holdTriggered);
                }

                Timer {
                    id: recentsHoldTimer
                    interval: BottomGesture.HOLD_DURATION_MS
                    repeat: false
                    onTriggered: {
                        if (!bottomDrag.active || gestureZone._holdTriggered) {
                            return;
                        }
                        if (!BottomGesture.isInRecentsHoldZone(gestureZone._lastDx, gestureZone._lastDy)) {
                            return;
                        }
                        gestureZone._holdTriggered = true;
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("nav-recents")) {
                            return;
                        }
                        gestureZone._applyPillVisual(gestureZone._lastDx, gestureZone._lastDy, true, true);
                        root.recentsRequested();
                    }
                }

                DragHandler {
                    id: bottomDrag
                    target: null
                    dragThreshold: 4
                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
                    grabPermissions: PointerHandler.CanTakeOverFromAnything

                    onActiveChanged: {
                        if (active) {
                            gestureZone._dragCanceled = false;
                            gestureZone._holdTriggered = false;
                            gestureZone._dragActiveSincePress = true;
                            gestureZone._holdAnchorX = 0;
                            gestureZone._holdAnchorY = 0;
                            gestureZone._lastDx = activeTranslation.x;
                            gestureZone._lastDy = -activeTranslation.y;
                            gestureZone._updateDrag(gestureZone._lastDx, gestureZone._lastDy);
                        } else {
                            recentsHoldTimer.stop();
                            gestureZone._resetPillVisual();
                            const wasCanceled = gestureZone._dragCanceled;
                            const holdTriggered = gestureZone._holdTriggered;
                            gestureZone._dragCanceled = false;
                            gestureZone._holdTriggered = false;
                            if (wasCanceled) {
                                return;
                            }
                            const action = BottomGesture.classifyRelease(
                                gestureZone._lastDx,
                                gestureZone._lastDy,
                                root.quickSwitchEnabled,
                                root.quickSwitchThresholdPx,
                                holdTriggered
                            );
                            if (action === "none") {
                                return;
                            }
                            if (root.gameModeService && !root.gameModeService.checkEdgeGesture("nav-" + action)) {
                                return;
                            }
                            if (action === "mru-next") {
                                root.quickSwitchNextRequested();
                            } else if (action === "mru-prev") {
                                root.quickSwitchPrevRequested();
                            } else if (action === "home") {
                                root.homeRequested();
                            } else if (action === "dock-peek") {
                                root.dockPeekRequested();
                            }
                        }
                    }

                    onActiveTranslationChanged: {
                        if (active && !gestureZone._holdTriggered) {
                            gestureZone._lastDx = activeTranslation.x;
                            gestureZone._lastDy = -activeTranslation.y;
                            gestureZone._updateDrag(gestureZone._lastDx, gestureZone._lastDy);
                        }
                    }

                    onCanceled: {
                        gestureZone._dragCanceled = true;
                        recentsHoldTimer.stop();
                        gestureZone._resetPillVisual();
                    }
                }

                // Centered single-tap zone on the pill for dock peek; yields cleanly to bottomDrag on movement.
                Item {
                    id: pillTapZone
                    anchors.bottom: parent.bottom
                    width: Math.min(240, gestureZone.width)
                    height: 28
                    x: Math.max(0, Math.min(gestureZone.width - width, (gestureContainer.width - width) / 2 - gestureZone.x))

                    TapHandler {
                        id: pillTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                        onPressedChanged: {
                            if (pressed) {
                                gestureZone._dragActiveSincePress = false;
                            }
                        }

                        onTapped: {
                            if (gestureZone._dragActiveSincePress || bottomDrag.active) {
                                gestureZone._dragActiveSincePress = false;
                                return;
                            }
                            if (root.gameModeService && !root.gameModeService.checkEdgeGesture("nav-dock")) {
                                return;
                            }
                            root.dockPeekRequested();
                        }
                    }
                }
            }

            // Bottom-left touch corner binding zone (C6).
            Item {
                visible: root.bottomLeftCornerEnabled
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                width: 48
                height: 28

                TapHandler {
                    enabled: root.bottomLeftCornerEnabled
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
                    onTapped: {
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("corner-bl")) return;
                        root.gestureBindingTriggered(root.resolvedGestures.bottomLeftCorner);
                    }
                }
            }

            // Bottom-right touch corner binding zone (C6).
            Item {
                visible: root.bottomRightCornerEnabled
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 48
                height: 28

                TapHandler {
                    enabled: root.bottomRightCornerEnabled
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
                    onTapped: {
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("corner-br")) return;
                        root.gestureBindingTriggered(root.resolvedGestures.bottomRightCorner);
                    }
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
