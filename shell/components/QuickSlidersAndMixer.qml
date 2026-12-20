pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Shared brightness + audio PillSliders, per-app mixer toggle badge, and expandable PipeWire mixer.
// Used by both ControlCenter (desktop/laptop) and QuickSettingsShade (tablet).
Column {
    id: root

    property var audioService: null
    property var brightnessService: null
    property bool mixerExpanded: false
    property bool showSliders: true
    property int mixerButtonWidth: Profile.isTablet ? 44 : 40
    property int sliderSpacing: 12

    signal mixerToggleRequested()

    spacing: sliderSpacing

    PillSlider {
        visible: root.showSliders && root.brightnessService !== null
        width: parent.width
        iconText: "󰃠"
        value: root.brightnessService ? root.brightnessService.brightness : 0.7
        onMoved: function(v) {
            if (root.brightnessService) root.brightnessService.setBrightness(v);
        }
    }

    Row {
        visible: root.showSliders && root.audioService !== null
        width: parent.width
        spacing: 8

        PillSlider {
            width: parent.width - root.mixerButtonWidth - 8
            iconText: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
            value: root.audioService ? root.audioService.volume : 0.5
            onMoved: function(v) {
                if (root.audioService) root.audioService.setVolume(v);
            }
        }

        Rectangle {
            objectName: "mixerToggleBtn"
            width: root.mixerButtonWidth
            height: 44
            radius: 22
            color: mixerTap.pressed ? Theme.surfacePress : (root.mixerExpanded ? Theme.accent : Theme.surfaceTonal)
            border.width: 1
            border.color: Theme.hairline

            Text {
                anchors.centerIn: parent
                text: root.mixerExpanded ? "󰅃" : "󰅀"
                color: root.mixerExpanded ? Theme.accentFg : Theme.inkHi
                font.family: Theme.fontMono
                font.pixelSize: 16
            }

            Rectangle {
                visible: !!(root.audioService && root.audioService.appStreams && root.audioService.appStreams.length > 0)
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: -2
                anchors.rightMargin: -2
                width: 16
                height: 16
                radius: 8
                color: Theme.accent

                Text {
                    anchors.centerIn: parent
                    text: (root.audioService && root.audioService.appStreams) ? String(root.audioService.appStreams.length) : ""
                    color: Theme.accentFg
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }

            TapHandler {
                id: mixerTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.mixerToggleRequested()
            }
        }
    }

    Surface {
        visible: root.mixerExpanded && root.audioService !== null
        width: parent.width
        implicitHeight: mixerCol.implicitHeight + 20
        elevation: "tonal"
        radius: Theme.radiusMd

        Column {
            id: mixerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            Text {
                visible: !(root.audioService && root.audioService.appStreams && root.audioService.appStreams.length > 0)
                text: "No active app audio streams"
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 12
            }

            Repeater {
                model: (root.audioService && root.audioService.appStreams) ? root.audioService.appStreams : []

                delegate: Column {
                    id: streamRow
                    required property var modelData
                    width: mixerCol.width
                    spacing: 4

                    Text {
                        text: String(streamRow.modelData.title || "Application")
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        width: parent.width
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        PillSlider {
                            width: parent.width - 52
                            iconText: streamRow.modelData.muted ? "󰝟" : "󰕾"
                            value: streamRow.modelData.volume
                            onMoved: function(v) {
                                if (root.audioService) root.audioService.setStreamVolume(streamRow.modelData.node, v);
                            }
                        }

                        IconButton {
                            iconText: streamRow.modelData.muted ? "󰝟" : "󰕾"
                            variant: streamRow.modelData.muted ? "accent" : "tonal"
                            buttonSize: 44
                            accessibleLabel: "Toggle stream mute"
                            onClicked: {
                                if (root.audioService) root.audioService.toggleStreamMute(streamRow.modelData.node);
                            }
                        }
                    }
                }
            }
        }
    }
}
