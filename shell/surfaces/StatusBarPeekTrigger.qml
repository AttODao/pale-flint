pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/BarLayoutModel.js" as BarLayoutModel

// Sibling top-edge touch pull-down trigger for Tablet Fullscreen auto-hidden StatusBar.
// Lives outside StatusBar so it stays active when StatusBar.visible === false.
// Uses X-split pull-down classification: short pull -> bar peek, deep pull left/center ->
// notifications, deep pull right 28% -> quick-settings.
PanelWindow {
    id: root

    property bool isHomeVisible: false
    property bool anyShadeOpen: false
    property bool tabletPeekActive: false
    property bool gameModeActive: false
    property bool gameModeSuppressTouch: false
    property bool trueFullscreenActive: false
    property var gameModeService: null

    signal peekRequested()
    signal notificationsPullRequested()
    signal quickSettingsPullRequested()

    readonly property bool tabletAlwaysVisible: !!(Config.bar && Config.bar.tabletAlwaysVisible === true)
    readonly property bool tabletReserveSpace: !Config.bar || Config.bar.tabletReserveSpace !== false

    visible: BarLayoutModel.computeStatusBarState({
        showBar: true,
        isTabletFullscreen: Profile.isTabletFullscreen,
        isHomeVisible: root.isHomeVisible,
        tabletPeekActive: root.tabletPeekActive,
        anyShadeOpen: root.anyShadeOpen,
        tabletAlwaysVisible: root.tabletAlwaysVisible,
        tabletReserveSpace: root.tabletReserveSpace,
        gameModeActive: root.gameModeActive,
        gameModeSuppressTouch: root.gameModeSuppressTouch,
        trueFullscreenActive: root.trueFullscreenActive,
        barHeight: Profile.barHeight
    }).triggerVisible

    onVisibleChanged: triggerArea._resetState()

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: 20
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-statusbar-trigger"
    color: "transparent"

    Item {
        id: triggerArea
        anchors.fill: parent

        property bool shadeTriggered: false
        property bool peekTriggered: false
        property bool dragCanceled: false
        property real pressX: 0
        property real lastDy: 0

        function _resetState() {
            triggerArea.shadeTriggered = false;
            triggerArea.peekTriggered = false;
            triggerArea.dragCanceled = false;
            triggerArea.pressX = 0;
            triggerArea.lastDy = 0;
        }

        function _maybeTriggerShade() {
            if (!peekDrag.active || triggerArea.shadeTriggered) {
                return;
            }
            const action = BarLayoutModel.classifyTopEdgePull(
                triggerArea.pressX,
                triggerArea.width,
                triggerArea.lastDy
            );
            if (action === "notifications" || action === "quick-settings") {
                triggerArea.shadeTriggered = true;
                triggerArea.peekTriggered = true;
                if (root.gameModeActive && root.gameModeService && !root.gameModeService.checkEdgeGesture("panel:" + action)) {
                    return;
                }
                if (action === "quick-settings") {
                    root.quickSettingsPullRequested();
                } else {
                    root.notificationsPullRequested();
                }
            }
        }

        DragHandler {
            id: peekDrag
            target: null
            xAxis.enabled: false
            yAxis.enabled: true
            dragThreshold: 4

            onActiveChanged: {
                if (active) {
                    triggerArea.shadeTriggered = false;
                    triggerArea.peekTriggered = false;
                    triggerArea.dragCanceled = false;
                    triggerArea.pressX = centroid.pressPosition.x;
                    triggerArea.lastDy = Math.max(0, activeTranslation.y);
                    triggerArea._maybeTriggerShade();
                } else {
                    const wasCanceled = triggerArea.dragCanceled;
                    const shadeDone = triggerArea.shadeTriggered;
                    const peekDone = triggerArea.peekTriggered;
                    const pressX = triggerArea.pressX;
                    const dy = triggerArea.lastDy;
                    triggerArea._resetState();
                    if (!wasCanceled && !shadeDone && !peekDone) {
                        const action = BarLayoutModel.classifyTopEdgePull(pressX, triggerArea.width, dy);
                        if (action === "bar-peek") {
                            if (root.gameModeActive && root.gameModeService && !root.gameModeService.checkEdgeGesture("bar:peek")) {
                                return;
                            }
                            root.peekRequested();
                        }
                    }
                }
            }

            onActiveTranslationChanged: {
                if (active) {
                    triggerArea.lastDy = Math.max(0, activeTranslation.y);
                    triggerArea._maybeTriggerShade();
                }
            }

            onCanceled: {
                triggerArea.dragCanceled = true;
                triggerArea._resetState();
            }
        }
    }
}
