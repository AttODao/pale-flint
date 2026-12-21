import QtQuick
import "../../../core"
import "../../../components"

// Elevated flintPlate cluster with Wi-Fi bars, Bluetooth glyph, audio glyph,
// SegmentedMeter 5-block battery gauge, tabular %, and sparkAmber charging bolt.
Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property var networkService: bar ? bar.networkService : null
    readonly property var bluetoothService: bar ? bar.bluetoothService : null
    readonly property var audioService: bar ? bar.audioService : null
    readonly property var powerService: bar ? bar.powerService : null
    readonly property bool tailscaleConnected: !!(bar && bar.tailscaleConnected)
    readonly property bool hasBattery: !!(powerService && powerService.hasBattery)
    readonly property int batteryPct: powerService ? Math.max(0, Math.min(100, Math.round(powerService.percentage))) : 100
    readonly property bool isCharging: !!(powerService && powerService.isCharging)
    readonly property bool batteryLow: hasBattery && !isCharging && batteryPct <= 20
    readonly property bool moduleVisible: true
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, clusterRow.implicitWidth + (isTab ? 16 : 18))
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible
    Accessible.role: Accessible.Button
    Accessible.name: root.hasBattery ? ("システム状態 バッテリー " + root.batteryPct + "%") : "システム状態"

    Keys.onReturnPressed: function(event) {
        if (root.bar) {
            if (root.isTab) root.bar.quickSettingsRequested();
            else root.bar.controlCenterRequested();
        }
        event.accepted = true;
    }
    Keys.onEnterPressed: function(event) {
        if (root.bar) {
            if (root.isTab) root.bar.quickSettingsRequested();
            else root.bar.controlCenterRequested();
        }
        event.accepted = true;
    }
    Keys.onSpacePressed: function(event) {
        if (root.bar) {
            if (root.isTab) root.bar.quickSettingsRequested();
            else root.bar.controlCenterRequested();
        }
        event.accepted = true;
    }

    ChamferSurface {
        anchors.centerIn: parent
        width: clusterRow.implicitWidth + (root.isTab ? 16 : 18)
        height: Math.max(root.isTab ? 28 : 24, clusterRow.implicitHeight + 8)
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: clusterTap.pressed
            ? Theme.surfacePress
            : (clusterHover.hovered ? Theme.surfaceHigh : Theme.flintPlate)
        borderColor: root.activeFocus ? Theme.focusRing : (clusterHover.hovered ? Theme.chalkSurface : Theme.controlBorder)
        borderWidth: root.activeFocus ? 2 : Theme.borderWidth

        Row {
            id: clusterRow
            anchors.centerIn: parent
            spacing: 7

            // Distinct Tailscale VPN glyph indicator on tablet slots (PF-12).
            Text {
                visible: root.isTab && root.tailscaleConnected
                anchors.verticalCenter: parent.verticalCenter
                text: "󰖂"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
            }

            Text {
                text: root.networkService ? root.networkService.iconText : "󰤨"
                color: (root.networkService && !root.networkService.connected && !root.networkService.wiredConnected)
                    ? Theme.flintTextMuted
                    : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.isTab ? 13 : 12)
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                color: (!root.bluetoothService || !root.bluetoothService.enabled)
                    ? Theme.flintTextMuted
                    : ((root.bluetoothService.connectedDevices && root.bluetoothService.connectedDevices.length > 0)
                        ? Theme.chalkText
                        : Theme.flintTextMuted)
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.isTab ? 13 : 12)
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                color: (root.audioService && root.audioService.muted) ? Theme.flintTextMuted : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.isTab ? 13 : 12)
                anchors.verticalCenter: parent.verticalCenter
            }

            Row {
                visible: root.isTab || root.hasBattery
                spacing: 5
                anchors.verticalCenter: parent.verticalCenter

                SegmentedMeter {
                    anchors.verticalCenter: parent.verticalCenter
                    segments: 5
                    value: root.batteryPct / 100.0
                    gap: 2
                    implicitWidth: root.isTab ? 32 : 28
                    implicitHeight: 6
                    width: implicitWidth
                    height: implicitHeight
                    fillColor: Theme.chalkSurface
                    emptyColor: Theme.hairlineInner
                    low: root.batteryLow
                    lowColor: Theme.dangerOxide
                }

                Text {
                    visible: root.isCharging
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󱐋"
                    color: Theme.sparkAmber
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.batteryPct + "%"
                    color: root.batteryLow ? Theme.dangerOxide : Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.isTab ? 11 : 10)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }

    HoverHandler {
        id: clusterHover
        enabled: !root.isTab
        cursorShape: Qt.PointingHandCursor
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
