pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Shared brightness + audio ChannelSliders, per-app mixer toggle, SegmentedMeter level readout,
// and expandable PipeWire mixer. Used by ControlCenter (desktop/laptop) and QuickSettingsShade (tablet).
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

    readonly property real _brightnessVal: root.brightnessService ? Math.max(0, Math.min(1, Number(root.brightnessService.brightness))) : 0.7
    readonly property real _volumeVal: root.audioService ? Math.max(0, Math.min(1, Number(root.audioService.volume))) : 0.5
    readonly property bool _audioMuted: !!(root.audioService && root.audioService.muted)
    readonly property int _streamCount: (root.audioService && root.audioService.appStreams) ? root.audioService.appStreams.length : 0

    // Brightness channel
    Row {
        visible: root.showSliders && root.brightnessService !== null
        width: parent.width
        spacing: 8

        ChannelSlider {
            width: Math.max(80, parent.width - 56)
            height: 44
            orientation: Qt.Horizontal
            iconText: "󰃠"
            label: "BRT"
            value: root._brightnessVal
            onMoved: function(v) {
                if (root.brightnessService) root.brightnessService.setBrightness(v);
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            spacing: 4

            Text {
                anchors.right: parent.right
                text: Math.round(root._brightnessVal * 100) + "%"
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }

            SegmentedMeter {
                width: parent.width
                height: 5
                segments: 5
                gap: 2
                value: root._brightnessVal
                fillColor: Theme.sparkAmber
                emptyColor: Theme.hairlineInner
            }
        }
    }

    // Master volume channel + mixer toggle
    Row {
        visible: root.showSliders && root.audioService !== null
        width: parent.width
        spacing: 8

        ChannelSlider {
            width: Math.max(80, parent.width - root.mixerButtonWidth - 64)
            height: 44
            orientation: Qt.Horizontal
            iconText: root._audioMuted ? "󰝟" : "󰕾"
            label: root._audioMuted ? "MUTE" : "VOL"
            value: root._volumeVal
            onMoved: function(v) {
                if (root.audioService) root.audioService.setVolume(v);
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            spacing: 4

            Text {
                anchors.right: parent.right
                text: root._audioMuted ? "MUTE" : (Math.round(root._volumeVal * 100) + "%")
                color: root._audioMuted ? Theme.dangerOxide : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }

            SegmentedMeter {
                width: parent.width
                height: 5
                segments: 5
                gap: 2
                value: root._audioMuted ? 0 : root._volumeVal
                low: root._audioMuted
                fillColor: Theme.chalkSurface
                emptyColor: Theme.hairlineInner
                lowColor: Theme.dangerOxide
            }
        }

        ChamferSurface {
            objectName: "mixerToggleBtn"
            width: root.mixerButtonWidth
            height: 44
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: mixerTap.pressed
                ? Theme.surfacePress
                : (root.mixerExpanded ? Theme.chalkSurface : Theme.flintPlate)
            borderColor: root.mixerExpanded ? Theme.chalkSurface : Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            cornerNotch: root.mixerExpanded
            sparkColor: Theme.sparkAmber

            Text {
                anchors.centerIn: parent
                text: root.mixerExpanded ? "󰅃" : "󰅀"
                color: root.mixerExpanded ? Theme.inkOnChalk : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: 16
            }

            InlayBadge {
                visible: root._streamCount > 0
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: -3
                anchors.rightMargin: -3
                text: String(root._streamCount)
                active: !root.mixerExpanded
                showCornerNotch: false
                chamferSize: Theme.chamferSm
                horizontalPadding: 4
                verticalPadding: 1
                fontPixelSize: Theme.px(9)
                inactiveFillColor: Theme.flintWell
                inactiveTextColor: Theme.sparkAmber
                borderColor: Theme.sparkAmber
            }

            TapHandler {
                id: mixerTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.mixerToggleRequested()
            }
        }
    }

    // Expandable PipeWire per-app mixer
    ChamferSurface {
        visible: root.mixerExpanded && root.audioService !== null
        width: parent.width
        implicitHeight: mixerCol.implicitHeight + 20
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: mixerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            Text {
                text: "APP MIXER"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
            }

            Text {
                visible: root._streamCount === 0
                text: "No active app audio streams"
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
            }

            Repeater {
                model: (root.audioService && root.audioService.appStreams) ? root.audioService.appStreams : []

                delegate: Column {
                    id: streamRow
                    required property var modelData
                    readonly property real streamVol: Math.max(0, Math.min(1, Number(modelData.volume || 0)))
                    readonly property bool streamMuted: !!modelData.muted

                    width: mixerCol.width
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 16

                        Text {
                            anchors.left: parent.left
                            anchors.right: streamPct.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(streamRow.modelData.title || "Application")
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            id: streamPct
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: streamRow.streamMuted ? "MUTE" : (Math.round(streamRow.streamVol * 100) + "%")
                            color: streamRow.streamMuted ? Theme.dangerOxide : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        ChannelSlider {
                            width: Math.max(60, parent.width - 52)
                            height: 40
                            orientation: Qt.Horizontal
                            iconText: streamRow.streamMuted ? "󰝟" : "󰕾"
                            value: streamRow.streamVol
                            showTicks: false
                            onMoved: function(v) {
                                if (root.audioService) root.audioService.setStreamVolume(streamRow.modelData.node, v);
                            }
                        }

                        IconButton {
                            iconText: streamRow.streamMuted ? "󰝟" : "󰕾"
                            variant: streamRow.streamMuted ? "accent" : "tonal"
                            buttonSize: 40
                            radius: Theme.chamferSm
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
