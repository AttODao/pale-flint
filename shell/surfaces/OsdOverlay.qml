// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Top-center compact Architectural Mineral chamfered OSD triggered by audio/brightness/media IPC calls.
// Uses ChannelSlider-style flat progress (chalkSurface fill + 2px sparkAmber cap, tabular mono readout).
PanelWindow {
    id: root

    property string iconText: ""
    property string labelText: ""
    property real value: 0.0
    property real rawValue: 0.0
    property bool muted: false
    property bool showBar: true
    property int _generation: 0
    property bool active: false

    visible: active

    anchors {
        top: true
    }
    margins.top: (Profile.isTablet ? 52 : 48)
    implicitWidth: 256
    implicitHeight: 44
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-osd"
    mask: Region {}
    color: "transparent"

    function show(icon, label, val, isMuted, withBar) {
        iconText = icon || "";
        labelText = label || "";
        rawValue = Math.max(0, Number(val || 0));
        value = Math.max(0, Math.min(1, rawValue));
        muted = !!isMuted;
        showBar = (withBar !== false);
        active = true;
        _generation = _generation + 1;
        hideTimer.expectedGeneration = _generation;
        hideTimer.restart();
    }

    function hide() {
        active = false;
        hideTimer.stop();
    }

    Timer {
        id: hideTimer
        property int expectedGeneration: 0
        interval: 1800
        repeat: false
        onTriggered: {
            if (expectedGeneration === root._generation) {
                root.active = false;
            }
        }
    }

    ChamferSurface {
        anchors.fill: parent
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: root.muted ? Theme.dangerOxide : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: 16
                width: 20
                horizontalAlignment: Text.AlignHCenter
            }

            // ChannelSlider-style flat recessed progress track when showBar is true.
            RecessedWell {
                id: osdTrack
                visible: root.showBar
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 80
                height: 10
                fillColor: Theme.flintWell

                Rectangle {
                    id: osdFill
                    anchors.left: parent.left
                    anchors.leftMargin: 1
                    anchors.top: parent.top
                    anchors.topMargin: 1
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    width: root.muted ? 0 : Math.max(0, Math.round((parent.width - 2) * root.value))
                    radius: 0
                    color: root.rawValue > 1.0 ? Theme.sparkAmber : Theme.chalkSurface

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.motionFast
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Rectangle {
                    visible: !root.muted && osdFill.width > 0
                    x: Math.max(1, Math.min(osdTrack.width - 3, osdFill.x + osdFill.width - Theme.sparkLineWidth))
                    y: 1
                    width: Theme.sparkLineWidth
                    height: Math.max(0, osdTrack.height - 2)
                    radius: 0
                    color: Theme.sparkAmber
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.labelText
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                width: root.showBar ? 40 : (parent.width - 34)
                horizontalAlignment: root.showBar ? Text.AlignRight : Text.AlignLeft
            }
        }
    }
}
