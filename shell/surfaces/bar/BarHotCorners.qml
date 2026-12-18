pragma ComponentBehavior: Bound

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

    // Top-left hot corner (in-bar when bar is at top; Overlay PanelWindow when bar is at bottom).
    MouseArea {
        anchors.left: parent.left
        anchors.top: parent.top
        width: 4
        height: 4
        hoverEnabled: true
        enabled: root.topLeftEnabled && !root.barAtBottom
        onEntered: topLeftTimer.restart()
        onExited: topLeftTimer.stop()
    }

    PanelWindow {
        screen: root.targetScreen
        visible: root.topLeftEnabled && root.barAtBottom
        anchors {
            top: true
            left: true
        }
        implicitWidth: 4
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-hotcorner-tl"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.topLeftEnabled && root.barAtBottom
            onEntered: topLeftTimer.restart()
            onExited: topLeftTimer.stop()
        }
    }

    Timer {
        id: topLeftTimer
        interval: root.hotCornerDelayMs
        repeat: false
        onTriggered: {
            if (root.topLeftEnabled) {
                root.hotCornerTriggered(root.topLeftAction);
            }
        }
    }

    // Top-right hot corner (in-bar when bar is at top; Overlay PanelWindow when bar is at bottom).
    MouseArea {
        anchors.right: parent.right
        anchors.top: parent.top
        width: 4
        height: 4
        hoverEnabled: true
        enabled: root.topRightEnabled && !root.barAtBottom
        onEntered: topRightTimer.restart()
        onExited: topRightTimer.stop()
    }

    PanelWindow {
        screen: root.targetScreen
        visible: root.topRightEnabled && root.barAtBottom
        anchors {
            top: true
            right: true
        }
        implicitWidth: 4
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-hotcorner-tr"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.topRightEnabled && root.barAtBottom
            onEntered: topRightTimer.restart()
            onExited: topRightTimer.stop()
        }
    }

    Timer {
        id: topRightTimer
        interval: root.hotCornerDelayMs
        repeat: false
        onTriggered: {
            if (root.topRightEnabled) {
                root.hotCornerTriggered(root.topRightAction);
            }
        }
    }

    // Bottom-left hot corner (Overlay PanelWindow when bar is at top; in-bar when bar is at bottom).
    MouseArea {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: 4
        height: 4
        hoverEnabled: true
        enabled: root.bottomLeftEnabled && root.barAtBottom
        onEntered: bottomLeftTimer.restart()
        onExited: bottomLeftTimer.stop()
    }

    PanelWindow {
        screen: root.targetScreen
        visible: root.bottomLeftEnabled && !root.barAtBottom
        anchors {
            bottom: true
            left: true
        }
        implicitWidth: 4
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-hotcorner-bl"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.bottomLeftEnabled && !root.barAtBottom
            onEntered: bottomLeftTimer.restart()
            onExited: bottomLeftTimer.stop()
        }
    }

    Timer {
        id: bottomLeftTimer
        interval: root.hotCornerDelayMs
        repeat: false
        onTriggered: {
            if (root.bottomLeftEnabled) {
                root.hotCornerTriggered(root.bottomLeftAction);
            }
        }
    }

    // Bottom-right hot corner (Overlay PanelWindow when bar is at top; in-bar when bar is at bottom).
    MouseArea {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 4
        height: 4
        hoverEnabled: true
        enabled: root.bottomRightEnabled && root.barAtBottom
        onEntered: bottomRightTimer.restart()
        onExited: bottomRightTimer.stop()
    }

    PanelWindow {
        screen: root.targetScreen
        visible: root.bottomRightEnabled && !root.barAtBottom
        anchors {
            bottom: true
            right: true
        }
        implicitWidth: 4
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-hotcorner-br"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.bottomRightEnabled && !root.barAtBottom
            onEntered: bottomRightTimer.restart()
            onExited: bottomRightTimer.stop()
        }
    }

    Timer {
        id: bottomRightTimer
        interval: root.hotCornerDelayMs
        repeat: false
        onTriggered: {
            if (root.bottomRightEnabled) {
                root.hotCornerTriggered(root.bottomRightAction);
            }
        }
    }
}
