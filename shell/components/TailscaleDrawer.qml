pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil

// Inline Tailscale drill-down view shared by ControlCenter and QuickSettingsShade.
// Renders connection toggle, active exit node banner, and single elastic peer Flickable.
Surface {
    id: root

    property var tailscaleService: null
    property bool fillHeight: false
    property int listMaxHeight: Profile.isTablet ? 280 : 240

    readonly property bool connected: !!(tailscaleService && tailscaleService.connected)
    readonly property bool available: !!(tailscaleService && tailscaleService.available)
    readonly property bool refreshing: !!(tailscaleService && (tailscaleService.refreshing || tailscaleService.busy))
    readonly property string errorText: (tailscaleService && tailscaleService.lastError)
        ? String(tailscaleService.lastError)
        : ""
    readonly property string activeExitNodeName: (tailscaleService && tailscaleService.activeExitNodeName)
        ? String(tailscaleService.activeExitNodeName)
        : ""
    readonly property var peers: (tailscaleService && ListUtil.isListLike(tailscaleService.peers))
        ? ListUtil.toArray(tailscaleService.peers)
        : []
    readonly property int rowHeight: Profile.isTablet ? 48 : 40

    elevation: "tonal"
    radius: Theme.chamferMd
    clip: true
    implicitHeight: topFixedCol.implicitHeight
        + 8
        + Math.min(root.listMaxHeight, peersCol.implicitHeight)
        + (root.peers.length === 0 ? (emptyText.implicitHeight + 8) : 0)
        + 20

    Item {
        anchors.fill: parent
        anchors.margins: 10

        Column {
            id: topFixedCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 8

            // Connection toggle row
            ChamferSurface {
                id: statusRow
                objectName: "tailscaleToggleBtn"
                width: parent.width
                height: root.rowHeight
                clip: true
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: root.connected
                    ? Theme.chalkSurface
                    : (toggleTap.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && statusHover.hovered) ? Theme.surfaceHigh : Theme.flintWell))
                borderColor: statusRow.activeFocus
                    ? Theme.sparkAmber
                    : (root.connected ? Theme.chalkSurface : Theme.hairlineOuter)
                borderWidth: statusRow.activeFocus ? 2 : Theme.borderWidth
                cornerNotch: root.connected
                sparkColor: Theme.sparkAmber
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: root.connected ? "Tailscale を切断" : "Tailscale を接続"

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

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: statusActionText.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    spacing: 10

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 0
                        rotation: 45
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.connected ? Theme.inkOnChalk : Theme.flintTextMuted
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - 18)
                        elide: Text.ElideRight
                        text: root.connected ? "接続済み" : "未接続"
                        color: root.connected ? Theme.inkOnChalk : Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(13)
                        font.weight: Font.DemiBold
                    }
                }

                Text {
                    id: statusActionText
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.connected ? "切断" : "接続"
                    color: root.connected ? Theme.inkOnChalk : Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                }

                HoverHandler {
                    id: statusHover
                    enabled: !Profile.isTablet
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: toggleTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: if (root.tailscaleService) root.tailscaleService.toggleUp()
                }
            }

            // Active Exit Node banner
            ChamferSurface {
                visible: root.activeExitNodeName.length > 0
                width: parent.width
                height: Profile.isTablet ? 52 : 38
                clip: true
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.flintBase
                borderColor: Theme.sparkAmber
                borderWidth: Theme.borderWidth

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: clearExitBtn.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: "出口ノード: " + root.activeExitNodeName
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                ChamferSurface {
                    id: clearExitBtn
                    objectName: "tailscaleClearExitBtn"
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    height: Profile.isTablet ? 44 : 28
                    width: Math.max(Profile.isTablet ? 44 : 40, Math.min(Math.floor(parent.width * 0.4), clearExitLbl.implicitWidth + 18))
                    clip: true
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: clearTap.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && clearHover.hovered) ? Theme.surfaceHigh : Theme.flintWell)
                    borderColor: clearExitBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                    borderWidth: clearExitBtn.activeFocus ? 2 : Theme.borderWidth
                    activeFocusOnTab: root.activeExitNodeName.length > 0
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

                    Text {
                        id: clearExitLbl
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, Math.max(0, parent.width - 10))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: "解除"
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                    }

                    HoverHandler {
                        id: clearHover
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: clearTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: if (root.tailscaleService) root.tailscaleService.clearExitNode()
                    }
                }
            }

            // Error status banner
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
        }

        // Scrollable peers list (single Flickable in sub-view mode)
        Flickable {
            id: peersFlick
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: topFixedCol.bottom
            anchors.topMargin: 8
            height: root.peers.length === 0
                ? 0
                : (root.fillHeight
                    ? Math.max(48, parent.height - (topFixedCol.height + 8))
                    : Math.min(root.listMaxHeight, peersCol.implicitHeight))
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

                Repeater {
                    model: root.peers

                    delegate: ChamferSurface {
                        id: peerRow
                        objectName: "tailscalePeerRow_" + index
                        required property var modelData
                        required property int index
                        readonly property bool isExitActive: !!modelData.exitNodeActive
                        readonly property bool canBeExit: !!modelData.exitNodeOption

                        width: peersCol.width
                        height: root.rowHeight
                        clip: true
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isExitActive
                            ? Theme.chalkSurface
                            : (peerTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && peerHover.hovered && (peerRow.canBeExit || peerRow.isExitActive))
                                    ? Theme.surfaceHigh
                                    : Theme.flintWell))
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
                            spacing: 8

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
                                width: Math.max(0, parent.width - 15)
                                text: String(peerRow.modelData.name || "")
                                    + (peerRow.isExitActive ? " (出口)" : (peerRow.canBeExit ? " · 出口可" : ""))
                                color: peerRow.isExitActive ? Theme.inkOnChalk : Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: peerRow.isExitActive ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            id: peerIp
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, Math.max(0, Math.floor(peerRow.width * 0.42)))
                            elide: Text.ElideRight
                            text: String(peerRow.modelData.ip || "")
                            color: peerRow.isExitActive ? Theme.inkOnChalk : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.features: ({ "tnum": 1 })
                        }

                        HoverHandler {
                            id: peerHover
                            enabled: !Profile.isTablet && (peerRow.canBeExit || peerRow.isExitActive)
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            id: peerTap
                            enabled: peerRow.canBeExit || peerRow.isExitActive
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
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

        Text {
            id: emptyText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: peersFlick.bottom
            anchors.topMargin: 8
            visible: root.peers.length === 0
            text: root.refreshing
                ? "ピアを取得中..."
                : (root.available ? "ピアが見つかりません" : "Tailscale は利用できません")
            color: Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.Wrap
        }
    }
}
