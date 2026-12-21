pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../components"

// Tablet Right Split Shade: Architectural Mineral ChamferSurface over solid Theme.scrim (zero blur).
// Swipe left or tap header toggle to switch smoothly to NotificationShade.
OverlayPanelWindow {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var networkService: null
    property var bluetoothService: null
    property var powerService: null
    property var notificationService: null
    property var mprisService: null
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

    panelNamespace: "pale-flint-quick-settings"
    fadeOutDuration: Theme.motionEmphasized
    onDismissRequested: root.close()

    readonly property string resolvedLayout: QuickSettingsLayoutModel.resolveLayoutMode(
        (Config.quickSettings && Config.quickSettings.layout) ? String(Config.quickSettings.layout) : "auto",
        Profile.isTablet
    )

    readonly property var resolvedTiles: QuickSettingsLayoutModel.resolveTileOrder(
        (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles)) ? ListUtil.toArray(Config.quickSettings.tiles) : [],
        (Config.quickSettings && Config.quickSettings.customTiles) ? Config.quickSettings.customTiles : ({}),
        []
    )

    function _toggleDrawer(drawer) {
        const prev = expandedDrawer;
        const next = (prev === drawer) ? "" : drawer;
        if (prev === "bluetooth" && next !== "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        expandedDrawer = next;
        if (next === "wifi" && networkService) {
            networkService.scan();
        } else if (next === "bluetooth" && bluetoothService) {
            bluetoothService.startDiscovery();
        }
    }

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

    ChamferSurface {
        id: shade
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 48
        anchors.rightMargin: 16
        width: Math.min(parent.width - 32, 432)
        height: Math.min(parent.height - 64 - Profile.navBarHeight, contentCol.implicitHeight + 40)
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber
        transformOrigin: Item.TopRight
        scale: root.active ? 1.0 : 0.94
        opacity: root.active ? 1.0 : 0.0

        transform: Translate {
            y: root.active ? 0 : -18

            Behavior on y {
                NumberAnimation {
                    duration: Theme.motionEmphasized
                    easing.type: Easing.OutQuint
                }
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.motionEmphasized
                easing.type: Easing.OutQuint
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionEmphasized
                easing.type: Easing.OutQuint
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
            boundsBehavior: Flickable.DragAndOvershootBounds
            boundsMovement: Flickable.FollowBoundsBehavior
            flickDeceleration: Theme.flickDeceleration
            maximumFlickVelocity: Theme.flickMaxVelocity
            rebound: Transition {
                NumberAnimation {
                    properties: "x,y"
                    duration: Theme.elasticReboundMs
                    easing.type: Easing.OutQuint
                }
            }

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
                        text: "QUICK SETTINGS"
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                    }

                    IconButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        iconText: "󰂚"
                        variant: "tonal"
                        radius: Theme.chamferSm
                        buttonSize: 40
                        accessibleLabel: "Switch to Notifications"
                        onClicked: {
                            root.close();
                            root.switchToNotifications();
                        }
                    }
                }

                IpadosControlCenterGrid {
                    id: ipadosCcGrid
                    objectName: "ipadosControlCenterGrid"
                    visible: root.resolvedLayout === "ipados"
                    width: parent.width
                    audioService: root.audioService
                    brightnessService: root.brightnessService
                    networkService: root.networkService
                    bluetoothService: root.bluetoothService
                    notificationService: root.notificationService
                    mprisService: root.mprisService
                    sensorService: root.sensorService
                    droidloomService: root.droidloomService
                    gameModeService: root.gameModeService
                    displayModeService: root.displayModeService
                    chargeLimitService: root.chargeLimitService
                    extraDimOverlay: root.extraDimOverlay
                    tailscaleConnected: root.tailscaleConnected
                    mixerExpanded: root.mixerExpanded
                    onCloseRequested: root.close()
                    onTailscaleRequested: root.tailscaleRequested()
                    onDroidloomRequested: root.droidloomRequested()
                    onClipboardRequested: root.clipboardRequested()
                    onQuickNoteRequested: root.quickNoteRequested()
                    onMixerToggleRequested: root.mixerExpanded = !root.mixerExpanded
                    onExpandDrawerRequested: function(drawer) { root._toggleDrawer(drawer); }
                }

                QuickSlidersAndMixer {
                    visible: root.resolvedLayout === "material" || root.mixerExpanded
                    showSliders: root.resolvedLayout === "material"
                    width: parent.width
                    audioService: root.audioService
                    brightnessService: root.brightnessService
                    mixerExpanded: root.mixerExpanded
                    mixerButtonWidth: 44
                    sliderSpacing: 14
                    onMixerToggleRequested: root.mixerExpanded = !root.mixerExpanded
                }

                QuickSettingsTileGrid {
                    id: qsTileGrid
                    visible: root.resolvedLayout === "material"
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
                    onExpandDrawerRequested: function(drawer) { root._toggleDrawer(drawer); }
                }

                ConnectivityDrawers {
                    width: parent.width
                    expandedDrawer: root.expandedDrawer
                    networkService: root.networkService
                    bluetoothService: root.bluetoothService
                    oskAutoService: root.oskAutoService
                }

                PeripheralBatteryStrip {
                    width: parent.width
                    powerService: root.powerService
                }

                ShadeFooterBar {
                    width: parent.width
                    buttonSize: 44
                    barHeight: 44
                    onClipboardRequested: {
                        root.close();
                        root.clipboardRequested();
                    }
                    onSettingsRequested: {
                        root.close();
                        root.settingsRequested();
                    }
                    onSessionLockRequested: {
                        root.close();
                        root.sessionLockRequested();
                    }
                    onSessionMenuRequested: {
                        root.close();
                        root.sessionMenuRequested();
                    }
                }
            }
        }
    }
}
