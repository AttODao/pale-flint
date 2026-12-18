pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Tailscale peer & exit node modal popup matching pale-flint-v2.html.
PanelWindow {
    id: root

    property var tailscaleService: null
    property bool active: false

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-tailscale"
    color: "transparent"

    function open() {
        if (tailscaleService) tailscaleService.refresh();
        active = true;
    }

    function close() {
        active = false;
    }

    function toggle() {
        if (active) close();
        else open();
    }

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.close()

        Surface {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 440)
            height: Math.min(parent.height - 80 - Profile.navBarHeight, contentCol.implicitHeight + 40)
            radius: 24
            elevation: "panel"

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
                        spacing: 8

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: (root.tailscaleService && root.tailscaleService.connected) ? Theme.ok : Theme.inkMuted
                        }

                        Text {
                            text: "Tailscale"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            id: toggleBtn
                            readonly property bool isUp: !!(root.tailscaleService && root.tailscaleService.connected)
                            height: 32
                            width: toggleLbl.implicitWidth + 22
                            radius: 16
                            color: isUp ? Theme.accent : Theme.surfaceTonal

                            Text {
                                id: toggleLbl
                                anchors.centerIn: parent
                                text: toggleBtn.isUp ? "Connected" : "Disconnected"
                                color: toggleBtn.isUp ? Theme.accentFg : Theme.inkMuted
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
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
                            buttonSize: 32
                            onClicked: root.close()
                        }
                    }
                }

                // Clear active exit node banner if one is selected
                Rectangle {
                    visible: !!(root.tailscaleService && root.tailscaleService.activeExitNodeName.length > 0)
                    width: parent.width
                    height: 38
                    radius: 12
                    color: Theme.surfaceTonal

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Exit Node: " + (root.tailscaleService ? root.tailscaleService.activeExitNodeName : "")
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 12.5
                        font.weight: Font.Medium
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        height: 26
                        width: clearLbl.implicitWidth + 18
                        radius: 13
                        color: Theme.surfaceHigh

                        Text {
                            id: clearLbl
                            anchors.centerIn: parent
                            text: "Clear"
                            color: Theme.ink
                            font.family: Theme.fontSans
                            font.pixelSize: 11.5
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (root.tailscaleService) root.tailscaleService.clearExitNode();
                            }
                        }
                    }
                }

                // Peers list
                Flickable {
                    width: parent.width
                    height: Math.min(320, Math.max(48, peersCol.implicitHeight))
                    contentHeight: peersCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: peersCol
                        width: parent.width
                        spacing: 8

                        Text {
                            visible: !root.tailscaleService || root.tailscaleService.peers.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: 10
                            text: (root.tailscaleService && root.tailscaleService.available)
                                ? "No peers found"
                                : "Tailscale unavailable"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                        }

                        Repeater {
                            model: root.tailscaleService ? root.tailscaleService.peers : []

                            Rectangle {
                                id: peerRow
                                required property var modelData
                                readonly property bool isExitActive: !!modelData.exitNodeActive
                                readonly property bool canBeExit: !!modelData.exitNodeOption

                                width: peersCol.width
                                height: 46
                                radius: 14
                                color: isExitActive
                                    ? Theme.accent
                                    : (peerArea.pressed ? Theme.surfacePress : (peerArea.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal))

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        radius: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: peerRow.modelData.online ? Theme.ok : Theme.inkMuted
                                    }

                                    Text {
                                        text: peerRow.modelData.name
                                            + (peerRow.isExitActive ? " (Exit Node)" : (peerRow.canBeExit ? " · Exit" : ""))
                                        color: peerRow.isExitActive ? Theme.accentFg : Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13.5
                                        font.weight: peerRow.isExitActive ? Font.DemiBold : Font.Normal
                                    }
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: peerRow.modelData.ip
                                    color: peerRow.isExitActive ? Theme.accentFg : Theme.inkMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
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
