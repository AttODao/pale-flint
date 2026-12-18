pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"

// Tablet Right Split Shade: thick 44px PillSliders + 2-column M3 full-pill ToggleTiles.
// Swipe left or tap header toggle to switch smoothly to NotificationShade.
PanelWindow {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var networkService: null
    property var bluetoothService: null
    property var powerService: null
    property var sensorService: null
    property var convergenceService: null
    property var droidloomService: null
    property var gameModeService: null
    property var oskAutoService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null

    property bool active: false
    property bool mixerExpanded: false
    property real _swipeStartX: 0

    signal switchToNotifications()
    signal tailscaleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal settingsRequested()
    signal sessionLockRequested()
    signal sessionMenuRequested()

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
    WlrLayershell.namespace: "pale-flint-quick-settings"
    color: "transparent"

    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool rotationLocked: sensorService ? sensorService.rotationLocked : Profile.rotationLocked
    readonly property bool threeButtonNav: Profile.navBarMode === "buttons"
    readonly property bool convergenceAuto: convergenceService ? convergenceService.autoSwitchEnabled : Profile.autoSwitchEnabled
    readonly property bool droidloomRunning: !!(droidloomService && droidloomService.running)

    function open() { active = true; }
    function close() {
        active = false;
        mixerExpanded = false;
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
            id: shade
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 48
            anchors.rightMargin: 16
            width: Math.min(parent.width - 32, 432)
            height: Math.min(parent.height - 64 - Profile.navBarHeight, contentCol.implicitHeight + 40)
            radius: 26
            elevation: "panel"
            opacity: root.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionStandard
                    easing.type: Easing.OutCubic
                }
            }

            // Horizontal swipe left switches smoothly to NotificationShade
            MouseArea {
                anchors.fill: parent
                z: -1
                onPressed: function(mouse) { root._swipeStartX = mouse.x; }
                onReleased: function(mouse) {
                    if (root._swipeStartX - mouse.x > 72) {
                        root.close();
                        root.switchToNotifications();
                    }
                }
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: 20
                contentHeight: contentCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: contentCol
                    width: parent.width
                    spacing: 14

                    // Header
                    Item {
                        width: parent.width
                        height: 44

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Quick Settings"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            IconButton {
                                iconText: "󰂚"
                                variant: "tonal"
                                buttonSize: 40
                                accessibleLabel: "Switch to Notifications"
                                onClicked: {
                                    root.close();
                                    root.switchToNotifications();
                                }
                            }
                        }
                    }

                    // Thick 44px Material 3 PillSliders
                    PillSlider {
                        visible: root.brightnessService !== null
                        width: parent.width
                        iconText: "󰃠"
                        value: root.brightnessService ? root.brightnessService.brightness : 0.7
                        onMoved: function(v) {
                            if (root.brightnessService) root.brightnessService.setBrightness(v);
                        }
                    }

                    Row {
                        visible: root.audioService !== null
                        width: parent.width
                        spacing: 8

                        PillSlider {
                            width: parent.width - 52
                            iconText: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                            value: root.audioService ? root.audioService.volume : 0.5
                            onMoved: function(v) {
                                if (root.audioService) root.audioService.setVolume(v);
                            }
                        }

                        Rectangle {
                            width: 44
                            height: 44
                            radius: 22
                            color: qsMixerBtnArea.pressed ? Theme.surfacePress : (root.mixerExpanded ? Theme.accent : Theme.surfaceTonal)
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

                            MouseArea {
                                id: qsMixerBtnArea
                                anchors.fill: parent
                                onClicked: root.mixerExpanded = !root.mixerExpanded
                            }
                        }
                    }

                    // Inline expandable per-app PipeWire volume mixer (Feature S)
                    Surface {
                        visible: root.mixerExpanded && root.audioService !== null
                        width: parent.width
                        implicitHeight: qsMixerCol.implicitHeight + 20
                        elevation: "tonal"
                        radius: Theme.radiusMd

                        Column {
                            id: qsMixerCol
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
                                    id: qsStreamRow
                                    required property var modelData
                                    width: qsMixerCol.width
                                    spacing: 4

                                    Text {
                                        text: String(qsStreamRow.modelData.title || "Application")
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
                                            iconText: qsStreamRow.modelData.muted ? "󰝟" : "󰕾"
                                            value: qsStreamRow.modelData.volume
                                            onMoved: function(v) {
                                                if (root.audioService) root.audioService.setStreamVolume(qsStreamRow.modelData.node, v);
                                            }
                                        }

                                        IconButton {
                                            iconText: qsStreamRow.modelData.muted ? "󰝟" : "󰕾"
                                            variant: qsStreamRow.modelData.muted ? "accent" : "tonal"
                                            buttonSize: 44
                                            accessibleLabel: "Toggle stream mute"
                                            onClicked: {
                                                if (root.audioService) root.audioService.toggleStreamMute(qsStreamRow.modelData.node);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2-column full-pill ToggleTiles
                    Grid {
                        width: parent.width
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10

                        readonly property int tileWidth: Math.floor((width - 10) / 2)

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: root.networkService ? root.networkService.iconText : "󰤨"
                            title: "Wi-Fi"
                            subtitle: root.networkService ? root.networkService.subtitle : "Off"
                            checked: root.networkService ? root.networkService.wifiEnabled : false
                            onToggled: function(next) {
                                if (root.networkService) root.networkService.setWifiEnabled(next);
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                            title: "Bluetooth"
                            subtitle: root.bluetoothService ? root.bluetoothService.subtitle : "Off"
                            checked: root.bluetoothService ? root.bluetoothService.enabled : false
                            onToggled: function(next) {
                                if (root.bluetoothService) root.bluetoothService.setEnabled(next);
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰖂"
                            title: "Tailscale"
                            subtitle: "Mesh VPN"
                            checked: false
                            hasExpand: true
                            onToggled: root.tailscaleRequested()
                            onExpandClicked: root.tailscaleRequested()
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰖔"
                            title: "Nightlight"
                            subtitle: root.nightlightEnabled ? "Warm" : "Off"
                            checked: root.nightlightEnabled
                            onToggled: function(next) {
                                Config.setStateValue("nightlight.enabled", next);
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: root.rotationLocked ? "󰌾" : "󰑓"
                            title: "Rotation"
                            subtitle: root.rotationLocked ? "Locked" : "Auto"
                            checked: root.rotationLocked
                            onToggled: function(next) {
                                if (root.sensorService) {
                                    root.sensorService.setRotationLocked(next);
                                } else {
                                    Config.setStateValue("tablet.rotationLocked", next);
                                    Config.setStateValue("tablet.autoRotate", !next);
                                }
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰍜"
                            title: "3-Button Nav"
                            subtitle: root.threeButtonNav ? "Buttons" : "Gestures"
                            checked: root.threeButtonNav
                            onToggled: function(next) {
                                Profile.setNavBarMode(next ? "buttons" : "gestures");
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰌌"
                            title: "futaba OSK"
                            subtitle: "Keyboard"
                            checked: false
                            onToggled: {
                                root.close();
                                CompositorAdapter.oskCommand("toggle");
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰀲"
                            title: "Droidloom"
                            subtitle: root.droidloomService ? root.droidloomService.statusText : "Android"
                            checked: root.droidloomRunning
                            hasExpand: true
                            onToggled: {
                                if (root.droidloomService) {
                                    root.droidloomService.toggle();
                                } else {
                                    root.droidloomRequested();
                                }
                            }
                            onExpandClicked: root.droidloomRequested()
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰍹"
                            title: "Convergence"
                            subtitle: root.convergenceAuto
                                ? (Profile.hardwareInputAttached ? "Auto · Laptop" : "Auto · Tablet")
                                : Profile.convergenceOverride
                            checked: root.convergenceAuto
                            onToggled: function(next) {
                                if (root.convergenceService) {
                                    root.convergenceService.setAutoSwitch(next);
                                } else {
                                    Config.setStateValue("convergence.autoSwitch", next);
                                }
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰖲"
                            title: "ウィンドウモード"
                            subtitle: Profile.isTabletWindowed ? "Windowed" : "Fullscreen"
                            checked: Profile.isTabletWindowed
                            onToggled: Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed")
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰊗"
                            title: "ゲームモード"
                            subtitle: (root.gameModeService && root.gameModeService.active)
                                ? (root.gameModeService.manualActive ? "Manual" : "Auto")
                                : "Off"
                            checked: !!(root.gameModeService && root.gameModeService.active)
                            onToggled: {
                                if (root.gameModeService) {
                                    root.gameModeService.toggle();
                                } else {
                                    Config.setStateValue("tablet.gameModeManual", !(Config.tablet && Config.tablet.gameModeManual));
                                }
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰌌"
                            title: "自動キーボード"
                            subtitle: (root.oskAutoService ? root.oskAutoService.autoShowEnabled : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false))
                                ? "Auto"
                                : "Manual"
                            checked: root.oskAutoService
                                ? root.oskAutoService.autoShowEnabled
                                : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false)
                            onToggled: function(next) {
                                if (root.oskAutoService) {
                                    root.oskAutoService.setAutoShow(next);
                                } else {
                                    Config.setStateValue("tablet.osk.autoShow", next);
                                }
                            }
                        }

                        ToggleTile {
                            visible: !!(root.displayModeService && root.displayModeService.available && root.displayModeService.availableRates.length > 1)
                            width: parent.tileWidth
                            iconText: "󰍹"
                            title: (root.displayModeService && root.displayModeService.currentHz > 0)
                                ? (root.displayModeService.currentHz + " Hz")
                                : "Refresh"
                            subtitle: "リフレッシュレート"
                            checked: !!(root.displayModeService && root.displayModeService.currentHz >= 90)
                            onToggled: {
                                if (root.displayModeService) {
                                    root.displayModeService.cycleRefreshRate();
                                }
                            }
                        }

                        ToggleTile {
                            visible: !!(root.chargeLimitService && root.chargeLimitService.supported)
                            width: parent.tileWidth
                            iconText: "󰂄"
                            title: "充電保護"
                            subtitle: root.chargeLimitService ? root.chargeLimitService.tileSubtitle : "未対応"
                            checked: !!(root.chargeLimitService && root.chargeLimitService.enabled)
                            onToggled: {
                                if (root.chargeLimitService) {
                                    root.chargeLimitService.toggle();
                                }
                            }
                        }

                        ToggleTile {
                            visible: !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false
                            width: parent.tileWidth
                            iconText: "󰎚"
                            title: "Quick Note"
                            subtitle: "Scratchpad"
                            checked: false
                            onToggled: {
                                root.close();
                                root.quickNoteRequested();
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: "󰃞"
                            title: "Extra Dim"
                            subtitle: (root.extraDimOverlay && root.extraDimOverlay.dimEnabled)
                                ? (Math.round(root.extraDimOverlay.dimIntensity * 100) + "%")
                                : "Off"
                            checked: !!(root.extraDimOverlay && root.extraDimOverlay.dimEnabled)
                            onToggled: {
                                if (root.extraDimOverlay) root.extraDimOverlay.toggle();
                            }
                        }

                        ToggleTile {
                            width: parent.tileWidth
                            iconText: Theme.isDark ? "󰖔" : "󰖙"
                            title: Theme.isDark ? "Dark" : "Light"
                            subtitle: Theme.preset
                            checked: Theme.isLight
                            onToggled: Theme.toggleMode()
                        }
                    }

                    // Footer
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.hairline
                    }

                    Item {
                        width: parent.width
                        height: 44

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            IconButton {
                                iconText: "󰅌"
                                variant: "tonal"
                                buttonSize: 44
                                accessibleLabel: "Clipboard"
                                onClicked: {
                                    root.close();
                                    root.clipboardRequested();
                                }
                            }

                            IconButton {
                                iconText: "󰒓"
                                variant: "tonal"
                                buttonSize: 44
                                accessibleLabel: "Settings"
                                onClicked: {
                                    root.close();
                                    root.settingsRequested();
                                }
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            IconButton {
                                iconText: "󰌾"
                                variant: "tonal"
                                buttonSize: 44
                                accessibleLabel: "Lock"
                                onClicked: {
                                    root.close();
                                    root.sessionLockRequested();
                                }
                            }

                            IconButton {
                                iconText: "󰐥"
                                variant: "tonal"
                                buttonSize: 44
                                accessibleLabel: "Power"
                                onClicked: {
                                    root.close();
                                    root.sessionMenuRequested();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
