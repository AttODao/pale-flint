import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"

// Tablet Navigation Bar (active only when Profile.isTablet):
// - Gesture mode (navBarMode != "buttons"): unobtrusive bottom gesture pill
//   (WlrLayer.Overlay, exclusiveZone: 0); tap/drag triggers dock peek or home.
// - 3-Button mode (navBarMode == "buttons"): solid 52px bottom PanelWindow
//   (exclusiveZone: 52) with Back, Home, Recents + right-aligned Dock Peek & futaba OSK buttons.
Scope {
    id: root

    signal homeRequested()
    signal recentsRequested()
    signal dockPeekRequested()

    readonly property bool isButtonsMode: Profile.isTablet && Profile.navBarMode === "buttons"
    readonly property bool isGestureMode: Profile.isTablet && Profile.navBarMode !== "buttons"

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
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                width: 120
                height: 4
                radius: 2
                color: Theme.inkMuted
                opacity: 0.72
            }

            MouseArea {
                id: gestureArea
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: 220
                height: 20
                hoverEnabled: false

                property real pressY: 0

                onPressed: function(mouse) {
                    pressY = mouse.y;
                }
                onReleased: function(mouse) {
                    const dy = pressY - mouse.y;
                    if (dy > 14) {
                        root.homeRequested();
                    } else {
                        root.dockPeekRequested();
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
                    onClicked: CompositorAdapter.layoutCommand("back")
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
