pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"

// Touch-friendly (>=44px targets) header bar for floating/freeform or split
// tablet windows. Provides focus/title handle, Snap Left/Right (or Top/Bottom
// in portrait), Maximize, Freeform toggle, futaba OSK toggle, and Close.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property bool isHomeVisible: false

    readonly property var activeWin: CompositorAdapter.activeToplevel
    readonly property string winAddress: activeWin ? String(activeWin.address || "") : ""
    readonly property string winTitle: activeWin ? String(activeWin.title || activeWin.appId || "Window") : ""
    readonly property bool winFloating: !!(activeWin && (
        activeWin.floating === true
        || (activeWin.lastIpcObject && activeWin.lastIpcObject.floating === true)
    ))
    readonly property bool inSplit: !!(tabletWindowService && tabletWindowService.isSplitActive)
    readonly property bool isPortrait: Profile.isPortrait || CompositorAdapter.isPortrait(null)

    visible: Profile.isTablet
        && !isHomeVisible
        && winAddress.length > 0
        && !!(Config.tablet && Config.tablet.legacyFreeformHeader === true)
        && (Profile.isTabletWindowed || winFloating || inSplit)

    anchors {
        top: true
    }
    margins {
        top: Profile.isTabletFullscreen ? 8 : 44
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-freeform-header"
    color: "transparent"

    implicitWidth: Math.min(720, headerRow.implicitWidth + 24)
    implicitHeight: 54

    Surface {
        anchors.fill: parent
        radius: 27
        elevation: "panel"

        Row {
            id: headerRow
            anchors.centerIn: parent
            spacing: 6

            // Touch drag / focus handle with active window title
            Item {
                width: Math.min(200, Math.max(96, titleText.implicitWidth + 24))
                height: 44

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 4
                        radius: 2
                        color: Theme.inkMuted
                    }

                    Text {
                        id: titleText
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(40, parent.width - 26)
                        text: root.winTitle
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: CompositorAdapter.focusToplevel(root.winAddress)
                }
            }

            // Snap Left (landscape) / Top (portrait)
            IconButton {
                iconText: root.isPortrait ? "󰘀" : "󰤼"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: root.isPortrait ? "Snap top" : "Snap left"
                onClicked: {
                    if (root.tabletWindowService) {
                        root.tabletWindowService.enterSplit(root.winAddress, "");
                    } else {
                        CompositorAdapter.snapToplevel(root.winAddress, root.isPortrait ? "up" : "left");
                    }
                }
            }

            // Snap Right (landscape) / Bottom (portrait)
            IconButton {
                iconText: root.isPortrait ? "󰘁" : "󰤻"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: root.isPortrait ? "Snap bottom" : "Snap right"
                onClicked: {
                    CompositorAdapter.snapToplevel(root.winAddress, root.isPortrait ? "down" : "right");
                }
            }

            // 2-Split Ratio Preset Chip (50:50 / 65:35 / 35:65) while inSplit
            Rectangle {
                visible: root.inSplit
                width: 64
                height: 44
                radius: 22
                color: Theme.surfaceTonal
                border.width: 1
                border.color: Theme.hairline

                Text {
                    anchors.centerIn: parent
                    text: root.tabletWindowService ? root.tabletWindowService.splitRatioLabel : "50:50"
                    color: Theme.inkHi
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: {
                        if (root.tabletWindowService) {
                            root.tabletWindowService.cycleSplitRatio();
                        }
                    }
                }
            }

            // 2-Split Swap Left/Right (Top/Bottom) while inSplit
            IconButton {
                visible: root.inSplit
                iconText: "󰓡"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: "Swap split panes"
                onClicked: {
                    if (root.tabletWindowService) {
                        root.tabletWindowService.swapSplit();
                    }
                }
            }

            // 4-Corner Snap (cycles corners) while floating
            IconButton {
                visible: root.winFloating
                iconText: "󰹑"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: "Snap to corner"
                onClicked: {
                    if (root.tabletWindowService) {
                        root.tabletWindowService.snapCorner(root.winAddress, "next");
                    }
                }
            }

            // Side-Edge Stash while floating
            IconButton {
                visible: root.winFloating
                iconText: "󰁍"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: "Stash to edge"
                onClicked: {
                    if (root.tabletWindowService) {
                        root.tabletWindowService.stashWindow(root.winAddress);
                    }
                }
            }

            // Float / Freeform toggle
            IconButton {
                iconText: "󰖲"
                variant: root.winFloating ? "accent" : "tonal"
                buttonSize: 44
                accessibleLabel: "Toggle freeform"
                onClicked: {
                    if (root.tabletWindowService) {
                        root.tabletWindowService.toggleFreeform(root.winAddress);
                    } else {
                        CompositorAdapter.toggleFloat(root.winAddress);
                    }
                }
            }

            // Maximize (return to Android-like default maximized)
            IconButton {
                iconText: "󰊓"
                variant: "accent"
                buttonSize: 44
                accessibleLabel: "Maximize window"
                onClicked: {
                    if (root.tabletWindowService) {
                        root.tabletWindowService.maximize(root.winAddress);
                    } else {
                        CompositorAdapter.setMaximized(root.winAddress, true);
                    }
                }
            }

            // futaba OSK quick toggle
            IconButton {
                iconText: "󰌌"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: "Toggle keyboard"
                onClicked: CompositorAdapter.oskCommand("toggle")
            }

            // Visual separation before destructive Close button
            Rectangle {
                width: 1
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.hairline
            }

            // Close window (danger press/hover tint)
            IconButton {
                iconText: "󰅖"
                variant: "danger"
                buttonSize: 44
                accessibleLabel: "Close window"
                onClicked: CompositorAdapter.closeToplevel(root.winAddress)
            }
        }
    }
}
