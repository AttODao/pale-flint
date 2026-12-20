pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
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
    property var notificationService: null
    property var customTileService: null
    property var sensorService: null
    property var convergenceService: null
    property var droidloomService: null
    property var gameModeService: null
    property var oskAutoService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null
    property bool tailscaleConnected: false
    property bool recordingActive: false

    property bool active: false
    property bool mixerExpanded: false
    property string expandedDrawer: "" // "" | "wifi" | "bluetooth"
    property real _swipeStartX: 0

    signal switchToNotifications()
    signal tailscaleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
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
    readonly property var resolvedTiles: QuickSettingsLayoutModel.resolveTileOrder(
        (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles)) ? ListUtil.toArray(Config.quickSettings.tiles) : [],
        (Config.quickSettings && Config.quickSettings.customTiles) ? Config.quickSettings.customTiles : ({}),
        []
    )

    function open() { active = true; }
    function close() {
        if (expandedDrawer === "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        active = false;
        expandedDrawer = "";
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

                    // 2-column full-pill ToggleTiles (unified QuickSettingsTileGrid)
                    QuickSettingsTileGrid {
                        id: qsTileGrid
                        width: parent.width
                        tiles: root.resolvedTiles
                        networkService: root.networkService
                        bluetoothService: root.bluetoothService
                        notificationService: root.notificationService
                        customTileService: root.customTileService
                        sensorService: root.sensorService
                        convergenceService: root.convergenceService
                        droidloomService: root.droidloomService
                        gameModeService: root.gameModeService
                        oskAutoService: root.oskAutoService
                        displayModeService: root.displayModeService
                        chargeLimitService: root.chargeLimitService
                        extraDimOverlay: root.extraDimOverlay
                        tailscaleConnected: root.tailscaleConnected
                        recordingActive: root.recordingActive
                        showWifiBluetoothExpand: true
                        onCloseRequested: root.close()
                        onTailscaleRequested: root.tailscaleRequested()
                        onDroidloomRequested: root.droidloomRequested()
                        onClipboardRequested: root.clipboardRequested()
                        onQuickNoteRequested: root.quickNoteRequested()
                        onRecorderToggleRequested: root.recorderToggleRequested()
                        onExpandDrawerRequested: function(drawer) {
                            const prev = root.expandedDrawer;
                            const next = (prev === drawer) ? "" : drawer;
                            if (prev === "bluetooth" && next !== "bluetooth" && root.bluetoothService) {
                                root.bluetoothService.stopDiscovery();
                            }
                            root.expandedDrawer = next;
                            if (next === "wifi" && root.networkService) {
                                root.networkService.scan();
                            } else if (next === "bluetooth" && root.bluetoothService) {
                                root.bluetoothService.startDiscovery();
                            }
                        }
                    }

                    WifiDrawer {
                        visible: root.expandedDrawer === "wifi" && root.networkService !== null
                        width: parent.width
                        networkService: root.networkService
                        oskAutoService: root.oskAutoService
                    }

                    BluetoothDrawer {
                        visible: root.expandedDrawer === "bluetooth" && root.bluetoothService !== null
                        width: parent.width
                        bluetoothService: root.bluetoothService
                    }

                    // Peripheral battery chips (only rendered when UPower reports peripheral batteries)
                    Surface {
                        visible: !!(root.powerService && root.powerService.hasPeripheralBatteries)
                        width: parent.width
                        implicitHeight: qsPeriphFlow.implicitHeight + 20
                        elevation: "tonal"
                        radius: Theme.radiusMd

                        Flow {
                            id: qsPeriphFlow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 8

                            Repeater {
                                model: (root.powerService && root.powerService.peripheralBatteries)
                                    ? root.powerService.peripheralBatteries
                                    : []

                                delegate: Rectangle {
                                    id: qsPeriphChip
                                    required property var modelData
                                    width: Math.min(qsPeriphFlow.width, qsPeriphRow.implicitWidth + 18)
                                    height: 30
                                    radius: 15
                                    color: qsPeriphChip.modelData.low
                                        ? Theme.dangerBg
                                        : Theme.surfaceHigh
                                    border.width: 1
                                    border.color: qsPeriphChip.modelData.low ? Theme.danger : Theme.hairline

                                    Row {
                                        id: qsPeriphRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: String(qsPeriphChip.modelData.iconText || "󰂯")
                                            color: qsPeriphChip.modelData.low ? Theme.danger : Theme.inkHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 13
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: String(qsPeriphChip.modelData.name || "Peripheral")
                                            color: Theme.ink
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            width: Math.min(implicitWidth, 120)
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: String(qsPeriphChip.modelData.percentage) + "%" + (qsPeriphChip.modelData.charging ? "󱐋" : "")
                                            color: qsPeriphChip.modelData.low ? Theme.danger : Theme.inkHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }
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
