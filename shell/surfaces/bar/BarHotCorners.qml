pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../core/GestureBindingsModel.js" as GestureBindings

// 4-corner pointer hot-corner zones (C6), explicitly bound to targetScreen and gated on showBar.
Item {
    id: root

    property var targetScreen: null
    property bool showBar: true
    property bool barAtBottom: false

    signal hotCornerTriggered(string action)

    readonly property var resolvedHotCorners: GestureBindings.resolveHotCorners(Config.bar ? Config.bar.hotCorners : null)
    readonly property int hotCornerDelayMs: (Config.bar && Config.bar.hotCorners && typeof Config.bar.hotCorners.delayMs === "number")
        ? Math.max(0, Math.round(Config.bar.hotCorners.delayMs))
        : 150
    readonly property bool cornersActive: root.showBar && !Profile.isTablet

    readonly property string topLeftAction: cornersActive ? resolvedHotCorners.topLeft : "none"
    readonly property string topRightAction: cornersActive ? resolvedHotCorners.topRight : "none"
    readonly property string bottomLeftAction: cornersActive ? resolvedHotCorners.bottomLeft : "none"
    readonly property string bottomRightAction: cornersActive ? resolvedHotCorners.bottomRight : "none"

    readonly property bool topLeftEnabled: cornersActive && GestureBindings.resolveAction(topLeftAction).kind !== "none"
    readonly property bool topRightEnabled: cornersActive && GestureBindings.resolveAction(topRightAction).kind !== "none"
    readonly property bool bottomLeftEnabled: cornersActive && GestureBindings.resolveAction(bottomLeftAction).kind !== "none"
    readonly property bool bottomRightEnabled: cornersActive && GestureBindings.resolveAction(bottomRightAction).kind !== "none"

    component HotCornerTrap: Item {
        id: trap

        required property string cornerNamespace
        required property bool anchorTop
        required property bool anchorLeft
        required property bool cornerEnabled
        required property bool inBar
        required property string action

        width: 4
        height: 4

        HoverHandler {
            enabled: trap.cornerEnabled && trap.inBar
            onHoveredChanged: {
                if (hovered) trapTimer.restart();
                else trapTimer.stop();
            }
        }

        PanelWindow {
            screen: root.targetScreen
            visible: trap.cornerEnabled && !trap.inBar
            anchors {
                top: trap.anchorTop
                bottom: !trap.anchorTop
                left: trap.anchorLeft
                right: !trap.anchorLeft
            }
            implicitWidth: 4
            implicitHeight: 4
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: trap.cornerNamespace
            color: "transparent"

            HoverHandler {
                enabled: trap.cornerEnabled && !trap.inBar
                onHoveredChanged: {
                    if (hovered) trapTimer.restart();
                    else trapTimer.stop();
                }
            }
        }

        Timer {
            id: trapTimer
            interval: root.hotCornerDelayMs
            repeat: false
            onTriggered: {
                if (trap.cornerEnabled) {
                    root.hotCornerTriggered(trap.action);
                }
            }
        }
    }

    HotCornerTrap {
        anchors.left: parent.left
        anchors.top: parent.top
        cornerNamespace: "pale-flint-hotcorner-tl"
        anchorTop: true
        anchorLeft: true
        cornerEnabled: root.topLeftEnabled
        inBar: !root.barAtBottom
        action: root.topLeftAction
    }

    HotCornerTrap {
        anchors.right: parent.right
        anchors.top: parent.top
        cornerNamespace: "pale-flint-hotcorner-tr"
        anchorTop: true
        anchorLeft: false
        cornerEnabled: root.topRightEnabled
        inBar: !root.barAtBottom
        action: root.topRightAction
    }

    HotCornerTrap {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        cornerNamespace: "pale-flint-hotcorner-bl"
        anchorTop: false
        anchorLeft: true
        cornerEnabled: root.bottomLeftEnabled
        inBar: root.barAtBottom
        action: root.bottomLeftAction
    }

    HotCornerTrap {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        cornerNamespace: "pale-flint-hotcorner-br"
        anchorTop: false
        anchorLeft: false
        cornerEnabled: root.bottomRightEnabled
        inBar: root.barAtBottom
        action: root.bottomRightAction
    }
}
