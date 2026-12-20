import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property var networkService: bar ? bar.networkService : null
    readonly property var bluetoothService: bar ? bar.bluetoothService : null
    readonly property var audioService: bar ? bar.audioService : null
    readonly property var powerService: bar ? bar.powerService : null
    readonly property bool tailscaleConnected: !!(bar && bar.tailscaleConnected)
    readonly property bool moduleVisible: true

    implicitWidth: clusterRow.implicitWidth + (isTab ? 16 : 20)
    implicitHeight: isTab ? 32 : 26
    width: implicitWidth
    height: implicitHeight
    radius: isTab ? Theme.radiusPill : 13
    color: isTab
        ? (clusterTap.pressed ? Theme.surfacePress : "transparent")
        : (clusterTap.pressed
            ? Theme.surfacePress
            : (clusterHover.hovered ? Theme.surfaceHigh : Theme.surfaceTonal))
    border.width: isTab ? 0 : 1
    border.color: clusterHover.hovered ? Theme.hairlineTop : Theme.hairline

    Behavior on color {
        ColorAnimation { duration: Theme.motionFast }
    }

    Row {
        id: clusterRow
        anchors.centerIn: parent
        spacing: 8

        Text {
            visible: root.isTab && root.tailscaleConnected
            text: "󰖂"
            color: Theme.ok
            font.family: Theme.fontMono
            font.pixelSize: 14
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.networkService ? root.networkService.iconText : "󰤨"
            color: (root.networkService && !root.networkService.connected && !root.networkService.wiredConnected)
                ? Theme.inkFaint
                : (root.isTab ? Theme.inkHi : Theme.ink)
            font.family: Theme.fontMono
            font.pixelSize: root.isTab ? 14 : Theme.px(13)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
            color: (!root.bluetoothService || !root.bluetoothService.enabled)
                ? Theme.inkFaint
                : ((root.bluetoothService.connectedDevices && root.bluetoothService.connectedDevices.length > 0)
                    ? Theme.inkHi
                    : Theme.inkMuted)
            font.family: Theme.fontMono
            font.pixelSize: root.isTab ? 14 : Theme.px(13)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
            color: root.isTab ? Theme.inkHi : Theme.ink
            font.family: Theme.fontMono
            font.pixelSize: root.isTab ? 14 : Theme.px(13)
            anchors.verticalCenter: parent.verticalCenter
        }

        Row {
            visible: root.isTab || !!(root.powerService && root.powerService.hasBattery)
            spacing: root.isTab ? 4 : 3
            anchors.verticalCenter: parent.verticalCenter

            Text {
                text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                color: root.isTab ? Theme.inkHi : Theme.ink
                font.family: Theme.fontMono
                font.pixelSize: root.isTab ? 14 : Theme.px(13)
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: root.powerService ? (root.powerService.percentage + "%") : (root.isTab ? "100%" : "")
                color: root.isTab ? Theme.inkHi : Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: root.isTab ? 12 : Theme.px(11)
                font.weight: root.isTab ? Font.Medium : Font.Normal
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    HoverHandler {
        id: clusterHover
        enabled: !root.isTab
    }

    TapHandler {
        id: clusterTap
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: {
            if (!root.bar) return;
            if (root.isTab) root.bar.quickSettingsRequested();
            else root.bar.controlCenterRequested();
        }
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        enabled: !root.isTab
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.audioService) root.audioService.toggleMute()
    }

    WheelHandler {
        enabled: !root.isTab
        onWheel: function(event) {
            if (root.audioService && event.angleDelta.y !== 0) {
                root.audioService.stepVolume(event.angleDelta.y > 0 ? 0.05 : -0.05);
            }
        }
    }
}
