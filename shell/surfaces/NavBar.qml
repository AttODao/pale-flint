// SPDX-License-Identifier: GPL-3.0-or-later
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
//   (WlrLayer.Overlay, exclusiveZone: 0, 28px center / 56x36px corner mask) using Qt6 DragHandler +
//   TapHandler: fast flick or long swipe up -> Home, swipe up & hold -> Recents,
//   short swipe up -> live Dock reveal / peek, horizontal swipe -> MRU quick switch,
//   plus configurable bottom-corner inward-diagonal DragHandler bindings.
// - 3-Button mode (navBarMode == "buttons"): solid 52px bottom PanelWindow
//   (exclusiveZone: 52) with Back, Home, Recents + right-aligned Dock Peek & futaba OSK buttons.
Scope {
    id: root

    property var gameModeService: null
    property real dockRevealProgress: 0

    signal backRequested()
    signal homeRequested()
    signal recentsRequested()
    signal dockPeekRequested()
    signal quickSwitchNextRequested()
    signal quickSwitchPrevRequested()
    signal gestureBindingTriggered(string bindingStr)
    signal oskToggleRequested()

    readonly property bool isButtonsMode: Profile.isTablet && Profile.navBarMode === "buttons"
    readonly property bool isGestureMode: (Profile.isTablet || Profile.keepTabletGestures) && Profile.navBarMode !== "buttons"
    readonly property bool gameModeSuppressTouch: !!(gameModeService && gameModeService.suppressTouchGestures)
    readonly property var resolvedGestures: GestureBindings.resolveTabletGestures(Config.tablet ? Config.tablet.gestures : null)
    readonly property bool bottomLeftCornerEnabled: GestureBindings.resolveAction(resolvedGestures.bottomLeftCorner).kind !== "none"
    readonly property bool bottomRightCornerEnabled: GestureBindings.resolveAction(resolvedGestures.bottomRightCorner).kind !== "none"
    readonly property bool quickSwitchEnabled: !Config.tablet || !Config.tablet.quickSwitch || Config.tablet.quickSwitch.enable !== false
    readonly property int quickSwitchThresholdPx: (Config.tablet && Config.tablet.quickSwitch && typeof Config.tablet.quickSwitch.swipeThresholdPx === "number" && Config.tablet.quickSwitch.swipeThresholdPx > 0)
        ? Config.tablet.quickSwitch.swipeThresholdPx
        : QuickSwitch.DEFAULT_SWIPE_THRESHOLD_PX

    onIsGestureModeChanged: {
        gestureZone._resetGestureState();
    }

    onGameModeSuppressTouchChanged: {
        gestureZone._resetGestureState();
    }

    // ==================== GESTURE PILL MODE ====================
    PanelWindow {
        id: gesturePillWindow
        visible: root.isGestureMode && !root.gameModeSuppressTouch
        onVisibleChanged: {
            gestureZone._resetGestureState();
        }
        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: 36
        exclusiveZone: 0
        mask: Region {
            item: gestureZone
            Region { item: bottomLeftCornerZone }
            Region { item: bottomRightCornerZone }
        }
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
                height: 2
                radius: 0
                color: holdHighlighted ? Theme.sparkAmber : Theme.chalkSurface
                opacity: holdHighlighted ? 1.0 : 0.88

                Behavior on dragOffsetX {
                    enabled: !bottomDrag.active
                    NumberAnimation { duration: Theme.panelTransitionMs; easing.type: Easing.OutCubic }
                }

                Behavior on dragOffsetY {
                    enabled: !bottomDrag.active
                    NumberAnimation { duration: Theme.panelTransitionMs; easing.type: Easing.OutCubic }
                }

                Behavior on pillWidth {
                    NumberAnimation { duration: Theme.panelTransitionMs; easing.type: Easing.OutCubic }
                }

                Behavior on color {
                    ColorAnimation { duration: Theme.snapFastMs }
                }
            }

            // Full-width Android-style bottom gesture zone (sole owner of bottom edge in gesture mode).
            Item {
                id: gestureZone
                anchors.left: parent.left
                anchors.leftMargin: root.bottomLeftCornerEnabled ? 56 : 0
                anchors.right: parent.right
                anchors.rightMargin: root.bottomRightCornerEnabled ? 56 : 0
                anchors.bottom: parent.bottom
                height: 28

                property bool _holdTriggered: false
                property bool _dragCanceled: false
                property bool _dragActiveSincePress: false
                property real _holdAnchorX: 0
                property real _holdAnchorY: 0
                property real _lastDx: 0
                property real _lastDy: 0
                property double _dragStartMs: 0
                property double _lastSampleMs: 0
                property real _lastSampleDy: 0
                property real _velocityPxPerMs: 0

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

                function _resetDragMetrics() {
                    gestureZone._dragStartMs = 0;
                    gestureZone._lastSampleMs = 0;
                    gestureZone._lastSampleDy = 0;
                    gestureZone._velocityPxPerMs = 0;
                }

                function _resetGestureState() {
                    recentsHoldTimer.stop();
                    gestureZone._holdTriggered = false;
                    gestureZone._dragCanceled = false;
                    gestureZone._dragActiveSincePress = false;
                    gestureZone._holdAnchorX = 0;
                    gestureZone._holdAnchorY = 0;
                    gestureZone._lastDx = 0;
                    gestureZone._lastDy = 0;
                    root.dockRevealProgress = 0;
                    gestureZone._resetDragMetrics();
                    gestureZone._resetPillVisual();
                    bottomLeftCornerZone._triggered = false;
                    bottomRightCornerZone._triggered = false;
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
                    root.dockRevealProgress = gestureZone._holdTriggered
                        ? 0
                        : BottomGesture.computeDockRevealProgress(dx, dy);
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
                        root.dockRevealProgress = 0;
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("recents:toggle")) {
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
                            const now = Date.now();
                            gestureZone._dragCanceled = false;
                            gestureZone._holdTriggered = false;
                            gestureZone._dragActiveSincePress = true;
                            gestureZone._holdAnchorX = 0;
                            gestureZone._holdAnchorY = 0;
                            gestureZone._lastDx = activeTranslation.x;
                            gestureZone._lastDy = -activeTranslation.y;
                            gestureZone._dragStartMs = now;
                            gestureZone._lastSampleMs = now;
                            gestureZone._lastSampleDy = gestureZone._lastDy;
                            gestureZone._velocityPxPerMs = 0;
                            gestureZone._updateDrag(gestureZone._lastDx, gestureZone._lastDy);
                        } else {
                            recentsHoldTimer.stop();
                            gestureZone._resetPillVisual();
                            root.dockRevealProgress = 0;
                            const now = Date.now();
                            let releaseVel = gestureZone._velocityPxPerMs;
                            if (gestureZone._lastSampleMs === gestureZone._dragStartMs && now > gestureZone._dragStartMs && gestureZone._lastDy > 0) {
                                releaseVel = gestureZone._lastDy / (now - gestureZone._dragStartMs);
                            } else if (now - gestureZone._lastSampleMs > 120) {
                                releaseVel = 0;
                            }
                            const wasCanceled = gestureZone._dragCanceled;
                            const holdTriggered = gestureZone._holdTriggered;
                            gestureZone._dragCanceled = false;
                            gestureZone._holdTriggered = false;
                            gestureZone._resetDragMetrics();
                            if (wasCanceled) {
                                return;
                            }
                            const action = BottomGesture.classifyRelease(
                                gestureZone._lastDx,
                                gestureZone._lastDy,
                                root.quickSwitchEnabled,
                                root.quickSwitchThresholdPx,
                                holdTriggered,
                                releaseVel
                            );
                            if (action === "none") {
                                return;
                            }
                            const guardKey = (action === "home") ? "home:show"
                                : (action === "dock-peek") ? "dock:peek"
                                : (action === "mru-next" || action === "mru-prev") ? "mru:switch"
                                : action;
                            if (root.gameModeService && !root.gameModeService.checkEdgeGesture(guardKey)) {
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
                            const now = Date.now();
                            const dx = activeTranslation.x;
                            const dy = -activeTranslation.y;
                            const dt = now - gestureZone._lastSampleMs;
                            if (dt >= 8) {
                                const instVel = (dy - gestureZone._lastSampleDy) / dt;
                                gestureZone._velocityPxPerMs = instVel > 0 ? instVel : 0;
                                gestureZone._lastSampleMs = now;
                                gestureZone._lastSampleDy = dy;
                            } else if (gestureZone._lastSampleMs === gestureZone._dragStartMs && now > gestureZone._dragStartMs) {
                                const avgVel = dy / (now - gestureZone._dragStartMs);
                                gestureZone._velocityPxPerMs = avgVel > 0 ? avgVel : 0;
                            }
                            gestureZone._lastDx = dx;
                            gestureZone._lastDy = dy;
                            gestureZone._updateDrag(dx, dy);
                        }
                    }

                    onCanceled: {
                        const wasActive = bottomDrag.active;
                        gestureZone._resetGestureState();
                        if (wasActive) {
                            gestureZone._dragCanceled = true;
                        }
                    }
                }

                // Centered single-tap zone on the pill for dock peek; yields cleanly to bottomDrag on movement.
                Item {
                    id: pillTapZone
                    anchors.bottom: parent.bottom
                    width: Math.min(240, gestureZone.width)
                    height: 28
                    x: Math.max(0, Math.min(gestureZone.width - width, (gestureContainer.width - width) / 2 - gestureZone.x))

                    ForgivingTapHandler {
                        id: pillTap
                        yieldToDrag: true
                        customDragThreshold: 6
                        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                        onPressedChanged: {
                            if (pressed) {
                                gestureZone._dragActiveSincePress = false;
                            }
                        }

                        onActivated: {
                            if (gestureZone._dragActiveSincePress || bottomDrag.active) {
                                gestureZone._dragActiveSincePress = false;
                                return;
                            }
                            if (root.gameModeService && !root.gameModeService.checkEdgeGesture("dock:peek")) {
                                return;
                            }
                            root.dockPeekRequested();
                        }
                    }
                }
            }

            // Bottom-left touch corner inward-diagonal swipe zone (iPadOS corner gesture).
            Item {
                id: bottomLeftCornerZone
                visible: root.bottomLeftCornerEnabled
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                width: root.bottomLeftCornerEnabled ? 56 : 0
                height: 36

                property bool _triggered: false

                function _maybeTrigger() {
                    if (!blCornerDrag.active || bottomLeftCornerZone._triggered) {
                        return;
                    }
                    const dx = blCornerDrag.activeTranslation.x;
                    const dy = -blCornerDrag.activeTranslation.y;
                    if (BottomGesture.classifyCornerSwipe("bl", dx, dy)) {
                        bottomLeftCornerZone._triggered = true;
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("corner-bl")) {
                            return;
                        }
                        root.gestureBindingTriggered(root.resolvedGestures.bottomLeftCorner);
                    }
                }

                DragHandler {
                    id: blCornerDrag
                    enabled: root.bottomLeftCornerEnabled
                    target: null
                    dragThreshold: 4
                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
                    grabPermissions: PointerHandler.CanTakeOverFromAnything

                    onActiveChanged: {
                        if (active) {
                            bottomLeftCornerZone._triggered = false;
                            bottomLeftCornerZone._maybeTrigger();
                        } else {
                            bottomLeftCornerZone._triggered = false;
                        }
                    }

                    onActiveTranslationChanged: bottomLeftCornerZone._maybeTrigger()

                    onCanceled: {
                        bottomLeftCornerZone._triggered = false;
                    }
                }
            }

            // Bottom-right touch corner inward-diagonal swipe zone (iPadOS corner gesture).
            Item {
                id: bottomRightCornerZone
                visible: root.bottomRightCornerEnabled
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: root.bottomRightCornerEnabled ? 56 : 0
                height: 36

                property bool _triggered: false

                function _maybeTrigger() {
                    if (!brCornerDrag.active || bottomRightCornerZone._triggered) {
                        return;
                    }
                    const dx = brCornerDrag.activeTranslation.x;
                    const dy = -brCornerDrag.activeTranslation.y;
                    if (BottomGesture.classifyCornerSwipe("br", dx, dy)) {
                        bottomRightCornerZone._triggered = true;
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("corner-br")) {
                            return;
                        }
                        root.gestureBindingTriggered(root.resolvedGestures.bottomRightCorner);
                    }
                }

                DragHandler {
                    id: brCornerDrag
                    enabled: root.bottomRightCornerEnabled
                    target: null
                    dragThreshold: 4
                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
                    grabPermissions: PointerHandler.CanTakeOverFromAnything

                    onActiveChanged: {
                        if (active) {
                            bottomRightCornerZone._triggered = false;
                            bottomRightCornerZone._maybeTrigger();
                        } else {
                            bottomRightCornerZone._triggered = false;
                        }
                    }

                    onActiveTranslationChanged: bottomRightCornerZone._maybeTrigger()

                    onCanceled: {
                        bottomRightCornerZone._triggered = false;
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
            color: Theme.flintBase

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Theme.borderWidth
                color: Theme.hairlineOuter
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
                    onClicked: {
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("home:show")) {
                            return;
                        }
                        root.homeRequested();
                    }
                }

                IconButton {
                    iconText: "󰓩"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Recents"
                    onClicked: {
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("recents:toggle")) {
                            return;
                        }
                        root.recentsRequested();
                    }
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
                    onClicked: {
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("dock:peek")) {
                            return;
                        }
                        root.dockPeekRequested();
                    }
                }

                IconButton {
                    iconText: "󰌌"
                    variant: "ghost"
                    buttonSize: 44
                    accessibleLabel: "Keyboard"
                    onClicked: root.oskToggleRequested()
                }
            }
        }
    }
}
