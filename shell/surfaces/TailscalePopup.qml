pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../components"

// Tailscale peer & exit node modal popup (Architectural Mineral).
// Uses sparkAmber connected diamond, RecessedWell peer list, tabular mono IPs.
OverlayPanelWindow {
    id: root

    property var tailscaleService: null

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
                height: 34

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
                        height: 32
                        width: toggleLbl.implicitWidth + 22
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isUp ? Theme.chalkSurface : Theme.flintPlate
                        borderColor: isUp ? Theme.chalkSurface : Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        cornerNotch: isUp
                        sparkColor: Theme.sparkAmber

                        Text {
                            id: toggleLbl
                            anchors.centerIn: parent
                            text: toggleBtn.isUp ? "CONNECTED" : "DISCONNECTED"
                            color: toggleBtn.isUp ? Theme.inkOnChalk : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.6
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (root.tailscaleService) root.tailscaleService.toggleUp();
                            }
                        }
                    }

                    IconButton {
                        iconText: "✕"
                        radius: Theme.chamferSm
                        buttonSize: 32
                        onClicked: root.close()
                    }
                }
            }

            // Clear active exit node banner if one is selected
            ChamferSurface {
                visible: !!(root.tailscaleService && root.tailscaleService.activeExitNodeName.length > 0)
                width: parent.width
                height: 38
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
                    anchors.verticalCenter: parent.verticalCenter
                    text: "EXIT NODE: " + (root.tailscaleService ? root.tailscaleService.activeExitNodeName : "")
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.DemiBold
                }

                InlayBadge {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CLEAR"
                    active: false
                    showCornerNotch: false
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(10)
                    horizontalPadding: 8
                    verticalPadding: 3
                    inactiveFillColor: Theme.flintWell
                    inactiveTextColor: Theme.chalkText
                    borderColor: Theme.hairlineOuter
                    clickable: true
                    onClicked: {
                        if (root.tailscaleService) root.tailscaleService.clearExitNode();
                    }
                }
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
                    boundsBehavior: Flickable.DragAndOvershootBounds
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
                            text: (root.tailscaleService && root.tailscaleService.available)
                                ? "NO PEERS FOUND"
                                : "TAILSCALE UNAVAILABLE"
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
                                borderColor: isExitActive ? Theme.chalkSurface : Theme.hairlineOuter
                                borderWidth: Theme.borderWidth
                                cornerNotch: isExitActive
                                sparkColor: Theme.sparkAmber

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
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
                                        text: peerRow.modelData.name
                                            + (peerRow.isExitActive ? " (EXIT NODE)" : (peerRow.canBeExit ? " · EXIT" : ""))
                                        color: peerRow.isExitActive ? Theme.inkOnChalk : Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(13)
                                        font.weight: peerRow.isExitActive ? Font.DemiBold : Font.Normal
                                    }
                                }

                                Text {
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
