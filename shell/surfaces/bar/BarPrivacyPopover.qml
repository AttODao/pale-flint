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
    property var privacyState: ({ active: false, micActive: false, screenActive: false, dotColor: "", entries: [] })
    property var audioService: null
    property int barHeight: 34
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

        ChamferSurface {
            anchors.top: privacyPopover.barAtBottom ? undefined : parent.top
            anchors.bottom: privacyPopover.barAtBottom ? parent.bottom : undefined
            anchors.right: parent.right
            anchors.topMargin: privacyPopover.barAtBottom ? 0 : (privacyPopover.barHeight + 8)
            anchors.bottomMargin: privacyPopover.barAtBottom ? (privacyPopover.barHeight + 8) : 0
            anchors.rightMargin: 16
            width: 280
            height: privacyCol.implicitHeight + 28
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            topSparkActive: true
            sparkColor: privacyPopover.privacyState.screenActive ? Theme.dangerOxide : Theme.sparkAmber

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
                        radius: 0
                        color: privacyPopover.privacyState.screenActive ? Theme.dangerOxide : Theme.sparkAmber
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: privacyPopover.privacyState.screenActive ? "RECORDING ACTIVE" : "MICROPHONE ACTIVE"
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        font.letterSpacing: 0.8
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Repeater {
                    model: privacyPopover.privacyState.entries || []

                    delegate: RecessedWell {
                        id: privEntry
                        required property var modelData
                        width: privacyCol.width
                        height: 32

                        Row {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: privEntry.modelData.kind === "screen" ? "󰑋" : "󰍬"
                                color: privEntry.modelData.kind === "screen" ? Theme.dangerOxide : Theme.sparkAmber
                                font.family: Theme.fontMono
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: String(privEntry.modelData.label || "Active")
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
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

                    ChamferSurface {
                        visible: privacyPopover.privacyState.micActive && privacyPopover.audioService !== null
                        height: 36
                        width: privacyPopover.privacyState.screenActive ? Math.floor((parent.width - 8) / 2) : parent.width
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: muteMicTap.pressed ? Theme.surfacePress : Theme.flintPlate
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Text {
                            anchors.centerIn: parent
                            text: (privacyPopover.audioService && privacyPopover.audioService.micMuted) ? "UNMUTE MIC" : "MUTE MIC"
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.letterSpacing: 0.6
                            font.weight: Font.Medium
                        }

                        TapHandler {
                            id: muteMicTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                if (privacyPopover.audioService) privacyPopover.audioService.toggleMicMute();
                            }
                        }
                    }

                    ChamferSurface {
                        visible: privacyPopover.privacyState.screenActive
                        height: 36
                        width: (privacyPopover.privacyState.micActive && privacyPopover.audioService !== null) ? Math.floor((parent.width - 8) / 2) : parent.width
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: stopRecTap.pressed ? Theme.surfacePress : Theme.dangerOxide
                        borderColor: Theme.dangerOxide
                        borderWidth: Theme.borderWidth

                        Text {
                            anchors.centerIn: parent
                            text: "STOP REC"
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.letterSpacing: 0.6
                            font.weight: Font.DemiBold
                        }

                        TapHandler {
                            id: stopRecTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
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
