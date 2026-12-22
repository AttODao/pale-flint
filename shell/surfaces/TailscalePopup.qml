pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../components"

// Tailscale peer & exit node modal popup (Architectural Mineral).
// Uses sparkAmber connected diamond, RecessedWell peer list, tabular mono IPs.
OverlayPanelWindow {
    id: root

    property var tailscaleService: null
    readonly property bool refreshing: !!(tailscaleService && (tailscaleService.refreshing || tailscaleService.busy))
    readonly property string errorText: (tailscaleService && tailscaleService.lastError)
        ? String(tailscaleService.lastError)
        : ""

    panelNamespace: "pale-flint-tailscale"
    onDismissRequested: root.close()

    function open() {
        if (tailscaleService) tailscaleService.refresh();
        active = true;
    }

    ChamferSurface {
        anchors.centerIn: parent
        width: Math.min(parent.width - 32, 440)
        height: Math.min(parent.height - 80 - Profile.navBarHeight, contentCol.implicitHeight + 40)
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: !!(root.tailscaleService && root.tailscaleService.connected)
        sparkColor: Theme.sparkAmber

        Column {
            id: contentCol
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            // Header
            Item {
                width: parent.width
                height: Profile.isTablet ? 44 : 34

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 0
                        rotation: 45
                        anchors.verticalCenter: parent.verticalCenter
                        color: (root.tailscaleService && root.tailscaleService.connected)
                            ? Theme.sparkAmber
                            : Theme.flintTextMuted
                    }

                    Text {
                        text: "TAILSCALE"
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    ChamferSurface {
                        id: toggleBtn
                        readonly property bool isUp: !!(root.tailscaleService && root.tailscaleService.connected)
                        height: Profile.isTablet ? 44 : 32
                        width: toggleLbl.implicitWidth + 22
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isUp
                            ? Theme.chalkSurface
                            : ((!Profile.isTablet && toggleArea.containsMouse) ? Theme.surfaceHigh : Theme.flintPlate)
                        borderColor: toggleBtn.activeFocus
                            ? Theme.focusRing
                            : (isUp ? Theme.chalkSurface : Theme.controlBorder)
                        borderWidth: toggleBtn.activeFocus ? 2 : Theme.borderWidth
                        cornerNotch: isUp
                        sparkColor: Theme.sparkAmber
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: toggleBtn.isUp ? "切断 (Tailscale)" : "接続 (Tailscale)"

                        Keys.onReturnPressed: function(event) {
                            if (root.tailscaleService) root.tailscaleService.toggleUp();
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: function(event) {
                            if (root.tailscaleService) root.tailscaleService.toggleUp();
                            event.accepted = true;
                        }
                        Keys.onSpacePressed: function(event) {
                            if (root.tailscaleService) root.tailscaleService.toggleUp();
                            event.accepted = true;
                        }

                        Text {
                            id: toggleLbl
                            anchors.centerIn: parent
                            text: toggleBtn.isUp ? "切断" : "接続"
                            color: toggleBtn.isUp ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.6
                        }

                        MouseArea {
                            id: toggleArea
                            anchors.fill: parent
                            hoverEnabled: !Profile.isTablet
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.tailscaleService) root.tailscaleService.toggleUp();
                            }
                        }
                    }

                    IconButton {
                        iconText: "✕"
                        radius: Theme.chamferSm
                        buttonSize: Profile.isTablet ? 44 : 32
                        accessibleLabel: "閉じる"
                        onClicked: root.close()
                    }
                }
            }

            // Clear active exit node banner if one is selected
            ChamferSurface {
                visible: !!(root.tailscaleService && root.tailscaleService.activeExitNodeName.length > 0)
                width: parent.width
                height: Profile.isTablet ? 52 : 38
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.flintPlate
                borderColor: Theme.sparkAmber
                borderWidth: Theme.borderWidth

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: clearHitWrap.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: "出口ノード: " + (root.tailscaleService ? root.tailscaleService.activeExitNodeName : "")
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.DemiBold
                }

                Item {
                    id: clearHitWrap
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Profile.isTablet ? 44 : 0, clearBadge.implicitWidth)
                    height: Profile.isTablet ? 44 : clearBadge.implicitHeight
                    activeFocusOnTab: !!(root.tailscaleService && root.tailscaleService.activeExitNodeName.length > 0)
                    Accessible.role: Accessible.Button
                    Accessible.name: "出口ノードを解除"

                    Keys.onReturnPressed: function(event) {
                        if (root.tailscaleService) root.tailscaleService.clearExitNode();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        if (root.tailscaleService) root.tailscaleService.clearExitNode();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        if (root.tailscaleService) root.tailscaleService.clearExitNode();
                        event.accepted = true;
                    }

                    InlayBadge {
                        id: clearBadge
                        anchors.centerIn: parent
                        text: "解除"
                        active: false
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(10)
                        horizontalPadding: 8
                        verticalPadding: Profile.isTablet ? 8 : 3
                        inactiveFillColor: Theme.flintWell
                        inactiveTextColor: Theme.chalkText
                        borderColor: clearHitWrap.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                        clickable: false
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: clearHitWrap.activeFocus
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.sparkAmber
                    }

                    HoverHandler {
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            if (root.tailscaleService) root.tailscaleService.clearExitNode();
                        }
                    }
                }
            }

            // Error status line
            Text {
                objectName: "tailscaleErrorText"
                visible: root.errorText.length > 0
                width: parent.width
                text: root.errorText
                color: Theme.dangerOxide
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(11)
                wrapMode: Text.Wrap
            }

            // Peers list inside RecessedWell
            RecessedWell {
                width: parent.width
                height: Math.min(336, Math.max(64, peersCol.implicitHeight + 16))
                fillColor: Theme.flintWell

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 8
                    contentHeight: peersCol.implicitHeight
                    clip: true
                    boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                    boundsMovement: Flickable.FollowBoundsBehavior
                    flickDeceleration: Theme.flickDeceleration
                    maximumFlickVelocity: Theme.flickMaxVelocity
                    rebound: Transition {
                        NumberAnimation {
                            properties: "x,y"
                            duration: Theme.elasticReboundMs
                            easing.type: Easing.OutQuint
                        }
                    }

                    Column {
                        id: peersCol
                        width: parent.width
                        spacing: 6

                        Text {
                            visible: !root.tailscaleService || root.tailscaleService.peers.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: 14
                            text: root.refreshing
                                ? "ピアを取得中..."
                                : ((root.tailscaleService && root.tailscaleService.available)
                                    ? "ピアが見つかりません"
                                    : "Tailscale は利用できません")
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.letterSpacing: 0.6
                        }

                        Repeater {
                            model: root.tailscaleService ? root.tailscaleService.peers : []

                            ChamferSurface {
                                id: peerRow
                                required property var modelData
                                readonly property bool isExitActive: !!modelData.exitNodeActive
                                readonly property bool canBeExit: !!modelData.exitNodeOption

                                width: peersCol.width
                                height: 44
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: isExitActive
                                    ? Theme.chalkSurface
                                    : (peerArea.pressed ? Theme.surfacePress : (peerArea.containsMouse ? Theme.surfaceHigh : Theme.flintPlate))
                                borderColor: peerRow.activeFocus
                                    ? Theme.sparkAmber
                                    : (isExitActive ? Theme.chalkSurface : Theme.hairlineOuter)
                                borderWidth: peerRow.activeFocus ? 2 : Theme.borderWidth
                                cornerNotch: isExitActive
                                sparkColor: Theme.sparkAmber
                                activeFocusOnTab: peerRow.canBeExit || peerRow.isExitActive
                                Accessible.role: Accessible.Button
                                Accessible.name: String(peerRow.modelData.name || "")

                                Keys.onReturnPressed: function(event) {
                                    if (!root.tailscaleService) return;
                                    if (peerRow.isExitActive) root.tailscaleService.clearExitNode();
                                    else if (peerRow.canBeExit) root.tailscaleService.setExitNode(peerRow.modelData.ip || peerRow.modelData.name);
                                    event.accepted = true;
                                }
                                Keys.onEnterPressed: function(event) {
                                    if (!root.tailscaleService) return;
                                    if (peerRow.isExitActive) root.tailscaleService.clearExitNode();
                                    else if (peerRow.canBeExit) root.tailscaleService.setExitNode(peerRow.modelData.ip || peerRow.modelData.name);
                                    event.accepted = true;
                                }
                                Keys.onSpacePressed: function(event) {
                                    if (!root.tailscaleService) return;
                                    if (peerRow.isExitActive) root.tailscaleService.clearExitNode();
                                    else if (peerRow.canBeExit) root.tailscaleService.setExitNode(peerRow.modelData.ip || peerRow.modelData.name);
                                    event.accepted = true;
                                }

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: peerIp.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    clip: true
                                    spacing: 10

                                    Rectangle {
                                        width: 7
                                        height: 7
                                        radius: 0
                                        rotation: 45
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: peerRow.isExitActive
                                            ? Theme.inkOnChalk
                                            : (peerRow.modelData.online ? Theme.sparkAmber : Theme.flintTextMuted)
                                    }

                                    Text {
                                        width: Math.max(0, parent.width - 17)
                                        elide: Text.ElideRight
                                        text: peerRow.modelData.name
                                            + (peerRow.isExitActive ? " (出口ノード)" : (peerRow.canBeExit ? " · 出口候補" : ""))
                                        color: peerRow.isExitActive ? Theme.inkOnChalk : Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(13)
                                        font.weight: peerRow.isExitActive ? Font.DemiBold : Font.Normal
                                    }
                                }

                                Text {
                                    id: peerIp
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: peerRow.modelData.ip
                                    color: peerRow.isExitActive ? Theme.inkOnChalk : Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(11)
                                    font.features: ({ "tnum": 1 })
                                }

                                MouseArea {
                                    id: peerArea
                                    anchors.fill: parent
                                    hoverEnabled: !Profile.isTablet
                                    cursorShape: (peerRow.canBeExit || peerRow.isExitActive) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: peerRow.canBeExit || peerRow.isExitActive
                                    onClicked: {
                                        if (!root.tailscaleService) return;
                                        if (peerRow.isExitActive) {
                                            root.tailscaleService.clearExitNode();
                                        } else if (peerRow.canBeExit) {
                                            root.tailscaleService.setExitNode(peerRow.modelData.ip || peerRow.modelData.name);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
