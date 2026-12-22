pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../compositor/ToplevelModel.js" as ToplevelModel
import "../components"

// Architectural Mineral chamfered Slide Over control bar and slim edge pull-tab
// with sparkAmber active indicator bars.
Scope {
    id: root

    property var slideOverService: null
    property var tabletWindowService: null
    property var gameModeService: null

    readonly property bool isVisible: !!(slideOverService && slideOverService.visible && slideOverService.activeAddress)
    readonly property int stackCount: slideOverService ? slideOverService.stackCount : 0
    readonly property string edge: slideOverService ? slideOverService.edge : "right"
    readonly property bool onLeftEdge: edge === "left"
    readonly property var rect: slideOverService ? slideOverService.drawerRect : null
    readonly property int drawerMargin: slideOverService ? slideOverService.drawerMargin : 16
    readonly property int barHeightPx: 48
    readonly property int effectiveTopInset: slideOverService ? slideOverService.effectiveTopInset : 0
    readonly property bool stashOnSameEdge: !!(tabletWindowService
        && tabletWindowService.stashedCount > 0
        && tabletWindowService.stashEdge === edge)

    // Detaches the active Slide Over window and pairs it into Split View
    // alongside the underlying window on the current workspace.
    function promoteToSplit() {
        if (!root.slideOverService || !root.slideOverService.activeAddress) return false;
        const slideAddr = String(root.slideOverService.activeAddress);
        let partnerAddr = "";
        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1;
        const activeWin = CompositorAdapter.activeToplevel;
        const stashedMap = (root.tabletWindowService && typeof root.tabletWindowService.stashedAddressMap === "function")
            ? root.tabletWindowService.stashedAddressMap()
            : ({});
        if (activeWin && activeWin.address) {
            const cand = String(activeWin.address);
            if (cand !== slideAddr
                && !root.slideOverService.hasAddress(cand)
                && !stashedMap[cand]
                && !ToplevelModel.isSpecialWorkspace(activeWin)) {
                partnerAddr = cand;
            }
        }
        if (!partnerAddr) {
            const list = ListUtil.toArray(CompositorAdapter.toplevels);
            for (let i = 0; i < list.length; i++) {
                const w = list[i];
                if (!w || !w.address) continue;
                const cand = String(w.address);
                if (cand === slideAddr) continue;
                if (ToplevelModel.isSpecialWorkspace(w)) continue;
                if (root.slideOverService.hasAddress(cand)) continue;
                if (stashedMap[cand]) continue;
                if (activeWsId > 0 && w.workspaceId === activeWsId) {
                    partnerAddr = cand;
                    break;
                }
            }
        }
        if (typeof root.slideOverService.detachForTransition === "function") {
            root.slideOverService.detachForTransition(slideAddr);
        }
        if (root.tabletWindowService) {
            if (partnerAddr) {
                if (root.onLeftEdge) {
                    root.tabletWindowService.enterSplit(slideAddr, partnerAddr);
                } else {
                    root.tabletWindowService.enterSplit(partnerAddr, slideAddr);
                }
            } else {
                root.tabletWindowService.enterSplit(slideAddr, "");
            }
        } else {
            CompositorAdapter.snapToplevel(slideAddr, root.onLeftEdge ? "left" : "right");
        }
        return true;
    }

    // Compact chamfered control bar aligned to the top of the Slide Over drawer.
    PanelWindow {
        id: barWindow

        visible: root.isVisible

        anchors {
            top: true
            left: root.onLeftEdge
            right: !root.onLeftEdge
        }
        margins.top: root.drawerMargin
        margins.left: root.onLeftEdge ? root.drawerMargin : 0
        margins.right: !root.onLeftEdge ? root.drawerMargin : 0
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-slideover-bar"
        color: "transparent"

        implicitWidth: Math.max(pillRow.implicitWidth + 16, root.rect ? root.rect.width : 340)
        implicitHeight: root.barHeightPx

        ChamferSurface {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(parent.width, pillRow.implicitWidth + 16)
            height: root.barHeightPx
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            topSparkActive: root.isVisible
            sparkColor: Theme.sparkAmber
            opacity: root.isVisible ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 4

                IconButton {
                    iconText: root.onLeftEdge ? "󰁔" : "󰁍"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Flip Slide Over edge"
                    onClicked: {
                        if (root.slideOverService) root.slideOverService.toggleEdge();
                    }
                }

                IconButton {
                    visible: root.stackCount > 1
                    iconText: "󰅁"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Previous Slide Over app"
                    onClicked: {
                        if (root.slideOverService) root.slideOverService.cycle(-1);
                    }
                }

                RecessedWell {
                    visible: root.stackCount > 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: countLabel.implicitWidth + 12
                    height: 22

                    Text {
                        id: countLabel
                        anchors.centerIn: parent
                        text: root.slideOverService
                            ? ((root.slideOverService.activeIndex + 1) + "/" + root.stackCount)
                            : ""
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                    }
                }

                IconButton {
                    visible: root.stackCount > 1
                    iconText: "󰅂"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Next Slide Over app"
                    onClicked: {
                        if (root.slideOverService) root.slideOverService.cycle(1);
                    }
                }

                IconButton {
                    objectName: "slideOverSplitPromoteBtn"
                    iconText: "󰤼"
                    variant: "tonal"
                    buttonSize: 48
                    accessibleLabel: "Promote to Split View"
                    onClicked: root.promoteToSplit()
                }

                IconButton {
                    iconText: "󰊓"
                    variant: "tonal"
                    buttonSize: 48
                    accessibleLabel: "Detach from Slide Over"
                    onClicked: {
                        if (root.slideOverService) root.slideOverService.detach("");
                    }
                }

                IconButton {
                    objectName: "slideOverHideBtn"
                    iconText: root.onLeftEdge ? "󰞓" : "󰞔"
                    variant: "ghost"
                    buttonSize: 48
                    accessibleLabel: "Slide Over を隠す"
                    onClicked: {
                        if (root.slideOverService) root.slideOverService.hide();
                    }
                }
            }
        }
    }

    // Slim vertical chamfered edge pull-tab when Slide Over stack has windows but is hidden.
    PanelWindow {
        id: pullTabWindow

        property real _pressX: 0
        property bool _swipedInward: false

        visible: !root.isVisible && root.stackCount > 0 && !(root.gameModeService && root.gameModeService.suppressTouchGestures)

        anchors {
            left: root.onLeftEdge
            right: !root.onLeftEdge
            bottom: root.stashOnSameEdge
        }
        margins.bottom: root.stashOnSameEdge ? 80 : 0
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-slideover-tab"
        color: "transparent"

        implicitWidth: 44
        implicitHeight: 96

        ChamferSurface {
            anchors.fill: parent
            chamferTL: !root.onLeftEdge
            chamferBL: !root.onLeftEdge
            chamferTR: root.onLeftEdge
            chamferBR: root.onLeftEdge
            chamferSize: Theme.chamferSm
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Column {
                anchors.centerIn: parent
                spacing: 6

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Theme.sparkLineWidth
                    height: 28
                    radius: 0
                    color: Theme.sparkAmber
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 18
                    height: 18
                    radius: 0
                    color: Theme.chalkSurface

                    Text {
                        anchors.centerIn: parent
                        text: String(root.stackCount)
                        color: Theme.inkOnChalk
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: false
                onPressed: function(mouse) {
                    pullTabWindow._swipedInward = false;
                    pullTabWindow._pressX = mouse.x;
                }
                onReleased: function(mouse) {
                    const dx = mouse.x - pullTabWindow._pressX;
                    const swipedInward = root.onLeftEdge ? (dx > 12) : (dx < -12);
                    if (swipedInward && root.slideOverService) {
                        pullTabWindow._swipedInward = true;
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("slideover:show")) {
                            return;
                        }
                        root.slideOverService.show();
                    }
                }
                onClicked: {
                    if (pullTabWindow._swipedInward) {
                        pullTabWindow._swipedInward = false;
                        return;
                    }
                    if (root.slideOverService) {
                        if (root.gameModeService && !root.gameModeService.checkEdgeGesture("slideover:show")) {
                            return;
                        }
                        root.slideOverService.show();
                    }
                }
            }
        }
    }
}
