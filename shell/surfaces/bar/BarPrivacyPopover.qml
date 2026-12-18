pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../components"

// Privacy indicator popover listing active mic/recording sources with quick actions,
// explicitly bound to the owning StatusBar's screen for multi-monitor correctness.
PanelWindow {
    id: privacyPopover

    property bool open: false
    property bool showPrivacyDot: false
    property var privacyState: ({ active: false, micActive: false, screenActive: false, dotColor: "#D97706", entries: [] })
    property var audioService: null
    property int barHeight: 36
    property bool barAtBottom: false

    signal closeRequested()
    signal recorderToggleRequested()

    visible: privacyPopover.open && privacyPopover.showPrivacyDot

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-privacy-popover"
    color: "transparent"

    PopupScrim {
        anchors.fill: parent
        active: privacyPopover.visible
        onDismissed: privacyPopover.closeRequested()
    }

    Item {
        anchors.fill: parent
        focus: privacyPopover.visible
        Keys.onEscapePressed: privacyPopover.closeRequested()

        Surface {
            anchors.top: privacyPopover.barAtBottom ? undefined : parent.top
            anchors.bottom: privacyPopover.barAtBottom ? parent.bottom : undefined
            anchors.right: parent.right
            anchors.topMargin: privacyPopover.barAtBottom ? 0 : (privacyPopover.barHeight + 8)
            anchors.bottomMargin: privacyPopover.barAtBottom ? (privacyPopover.barHeight + 8) : 0
            anchors.rightMargin: 16
            width: 280
            height: privacyCol.implicitHeight + 28
            radius: Theme.radiusLg
            elevation: "panel"

            Column {
                id: privacyCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10

                Row {
                    spacing: 8

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 4
                        color: privacyPopover.privacyState.dotColor || "#D97706"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: privacyPopover.privacyState.screenActive ? "Recording Active" : "Microphone Active"
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Repeater {
                    model: privacyPopover.privacyState.entries || []

                    delegate: Rectangle {
                        id: privEntry
                        required property var modelData
                        width: privacyCol.width
                        height: 32
                        radius: Theme.radiusSm
                        color: Theme.surfaceTonal

                        Row {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: privEntry.modelData.kind === "screen" ? "󰑋" : "󰍬"
                                color: privEntry.modelData.kind === "screen" ? "#DC2626" : "#D97706"
                                font.family: Theme.fontMono
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: String(privEntry.modelData.label || "Active")
                                color: Theme.inkHi
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                width: Math.max(40, parent.width - 24)
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        visible: privacyPopover.privacyState.micActive && privacyPopover.audioService !== null
                        height: 36
                        width: privacyPopover.privacyState.screenActive ? Math.floor((parent.width - 8) / 2) : parent.width
                        radius: Theme.radiusPill
                        color: muteMicArea.pressed ? Theme.surfacePress : Theme.surfaceTonal
                        border.width: 1
                        border.color: Theme.hairline

                        Text {
                            anchors.centerIn: parent
                            text: (privacyPopover.audioService && privacyPopover.audioService.micMuted) ? "Unmute Mic" : "Mute Mic"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: muteMicArea
                            anchors.fill: parent
                            onClicked: {
                                if (privacyPopover.audioService) privacyPopover.audioService.toggleMicMute();
                            }
                        }
                    }

                    Rectangle {
                        visible: privacyPopover.privacyState.screenActive
                        height: 36
                        width: (privacyPopover.privacyState.micActive && privacyPopover.audioService !== null) ? Math.floor((parent.width - 8) / 2) : parent.width
                        radius: Theme.radiusPill
                        color: stopRecArea.pressed ? Theme.surfacePress : "#DC2626"

                        Text {
                            anchors.centerIn: parent
                            text: "Stop Recording"
                            color: "#FFFFFF"
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: stopRecArea
                            anchors.fill: parent
                            onClicked: {
                                privacyPopover.closeRequested();
                                privacyPopover.recorderToggleRequested();
                            }
                        }
                    }
                }
            }
        }
    }
}
