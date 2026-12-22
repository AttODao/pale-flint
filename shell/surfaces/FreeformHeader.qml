pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"

// Chamfered Architectural Mineral header bar for floating/freeform or split
// tablet windows. Shows 2px sparkAmber top edge when focused and monospace [•••] grip.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property bool isHomeVisible: false

    signal oskToggleRequested()

    readonly property var activeWin: CompositorAdapter.activeToplevel
    readonly property string winAddress: activeWin ? String(activeWin.address || "") : ""
    readonly property string winTitle: activeWin ? String(activeWin.title || activeWin.appId || "Window") : ""
    readonly property bool winFocused: !!(activeWin && activeWin.focused !== false)
    readonly property bool winFloating: !!(activeWin && (
        activeWin.floating === true
        || (activeWin.lastIpcObject && activeWin.lastIpcObject.floating === true)
    ))
    readonly property bool inSplit: !!(tabletWindowService && tabletWindowService.isSplitActive)
    readonly property bool isPortrait: Profile.isPortrait || CompositorAdapter.isPortrait(null)
    readonly property bool barOccupyingTop: !Profile.isTabletFullscreen
        || !!(Config.bar && Config.bar.tabletAlwaysVisible === true && Config.bar.tabletReserveSpace === false)

    visible: Profile.isTablet
        && !isHomeVisible
        && winAddress.length > 0
        && !!(Config.tablet && Config.tablet.legacyFreeformHeader === true)
        && (Profile.isTabletWindowed || winFloating || inSplit)

    anchors {
        top: true
    }
    margins {
        top: root.barOccupyingTop ? (Profile.barHeight + 6) : 8
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-freeform-header"
    color: "transparent"

    readonly property int maxHeaderWidth: Math.min(720, (screen && screen.width > 0 ? screen.width - 16 : 720))
    implicitWidth: Math.min(maxHeaderWidth, headerRow.implicitWidth + 24)
    implicitHeight: 54

    ChamferSurface {
        anchors.fill: parent
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: root.winFocused
        sparkColor: Theme.sparkAmber

        Row {
            id: headerRow
            anchors.centerIn: parent
            spacing: 6

            // Monospace [•••] focus handle and active window title.
            Item {
                readonly property int nonTitleWidth: (root.inSplit ? 176 : 0) + (root.winFloating ? 54 : 0) + 280
                width: Math.max(80, Math.min(220, Math.min(titleRow.implicitWidth + 16, root.maxHeaderWidth - nonTitleWidth)))
                height: 44

                Row {
                    id: titleRow
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "[•••]"
                        color: root.winFocused ? Theme.sparkAmber : Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                    }

                    Text {
                        id: titleText
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(40, parent.width - 52)
                        text: root.winTitle
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.Medium
                        font.letterSpacing: 0
                        elide: Text.ElideRight
                    }
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: CompositorAdapter.focusToplevel(root.winAddress)
                }
            }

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

            IconButton {
                iconText: root.isPortrait ? "󰘁" : "󰤻"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: root.isPortrait ? "Snap bottom" : "Snap right"
                onClicked: {
                    CompositorAdapter.snapToplevel(root.winAddress, root.isPortrait ? "down" : "right");
                }
            }

            ChamferSurface {
                visible: root.inSplit
                width: 64
                height: 44
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: ratioTap.pressed ? Theme.surfacePress : Theme.flintPlate
                borderColor: Theme.hairlineOuter
                borderWidth: Theme.borderWidth

                Text {
                    anchors.centerIn: parent
                    text: root.tabletWindowService ? root.tabletWindowService.splitRatioLabel : "50:50"
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }

                TapHandler {
                    id: ratioTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        if (root.tabletWindowService) {
                            root.tabletWindowService.cycleSplitRatio();
                        }
                    }
                }
            }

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

            IconButton {
                iconText: "󰌌"
                variant: "tonal"
                buttonSize: 44
                accessibleLabel: "Toggle keyboard"
                onClicked: root.oskToggleRequested()
            }

            Rectangle {
                width: Theme.borderWidth
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.hairlineOuter
            }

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
