import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Top-center 248x46px thick Material 3 pill OSD triggered by audio/brightness/media IPC calls.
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
    implicitWidth: 248
    implicitHeight: 46
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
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

    Surface {
        anchors.fill: parent
        radius: Theme.radiusPill
        elevation: "high"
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
                color: root.muted ? Theme.inkMuted : Theme.inkHi
                font.family: Theme.fontMono
                font.pixelSize: 16
                width: 20
                horizontalAlignment: Text.AlignHCenter
            }

            // Thick Material 3 progress pill when showBar is true.
            Rectangle {
                visible: root.showBar
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 78
                height: 10
                radius: 5
                color: Theme.trackBg
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: root.muted ? 0 : Math.round(parent.width * root.value)
                    radius: 5
                    color: root.rawValue > 1.0 ? Theme.accent : Theme.trackFill

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.motionFast
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.labelText
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
                width: root.showBar ? 38 : (parent.width - 34)
                horizontalAlignment: root.showBar ? Text.AlignRight : Text.AlignLeft
            }
        }
    }
}
