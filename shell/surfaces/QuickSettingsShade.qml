pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../components"

// Tablet Right Split Shade: Architectural Mineral ChamferSurface over solid Theme.scrim (zero blur).
// Swipe left on header DragHandler or tap header toggle to switch smoothly to NotificationShade.
// Supports in-card drill-down sub-views (wifi | bluetooth | audio | tailscale).
OverlayPanelWindow {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var networkService: null
    property var bluetoothService: null
    property var powerService: null
    property var notificationService: null
    property var mprisService: null
    property var idleService: null
    property var tailscaleService: null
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
    property string activeSubView: "" // "" | "wifi" | "bluetooth" | "audio" | "tailscale"
    property real _swipeStartX: 0
    readonly property bool wifiDrawerScanning: root.active && root.activeSubView === "wifi"
    property var _trackedNetworkService: null

    function _syncWifiScanning() {
        if (root._trackedNetworkService && root._trackedNetworkService !== root.networkService
                && typeof root._trackedNetworkService.stopScan === "function") {
            root._trackedNetworkService.stopScan();
        }
        root._trackedNetworkService = root.networkService;
        if (root.networkService && typeof root.networkService.setScanning === "function") {
            root.networkService.setScanning(root.wifiDrawerScanning);
        }
    }

    onWifiDrawerScanningChanged: _syncWifiScanning()
    onNetworkServiceChanged: _syncWifiScanning()
    Component.onCompleted: _syncWifiScanning()
    Component.onDestruction: {
        if (root._trackedNetworkService && typeof root._trackedNetworkService.stopScan === "function") {
            root._trackedNetworkService.stopScan();
        }
        if (root.networkService && root.networkService !== root._trackedNetworkService
                && typeof root.networkService.stopScan === "function") {
            root.networkService.stopScan();
        }
    }

    signal switchToNotifications()
    signal tailscaleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal settingsRequested()
    signal openSettingsPageRequested(string pageId)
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
        (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.hiddenTiles)) ? ListUtil.toArray(Config.quickSettings.hiddenTiles) : [],
        QuickSettingsLayoutModel.DEFAULT_TABLET_TILES
    )

    function _openSubView(view) {
        const prev = activeSubView;
        const next = String(view || "");
        if (prev === "bluetooth" && next !== "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        activeSubView = next;
        if (next === "wifi" && root.active && networkService) {
            networkService.scan();
        } else if (next === "bluetooth" && bluetoothService) {
            bluetoothService.startDiscovery();
        } else if (next === "tailscale" && tailscaleService) {
            tailscaleService.refresh(false);
        }
    }

    function _closeSubView() {
        if (activeSubView === "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        activeSubView = "";
    }

    function open() { active = true; }
    function close() {
        _closeSubView();
        active = false;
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
        height: root.activeSubView.length > 0
            ? Math.min(parent.height - 64 - Profile.navBarHeight, Math.max(380, subView.implicitHeight + 40))
            : Math.min(parent.height - 64 - Profile.navBarHeight, contentCol.implicitHeight + 40)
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

        Flickable {
            id: mainFlick
            anchors.fill: parent
            anchors.margins: 20
            enabled: root.activeSubView.length === 0
            visible: root.activeSubView.length === 0 || opacity > 0.01
            opacity: root.activeSubView.length === 0 ? 1.0 : 0.0
            contentHeight: contentCol.implicitHeight
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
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

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.panelTransitionMs
                    easing.type: Easing.OutCubic
                }
            }

            Column {
                id: contentCol
                width: parent.width
                spacing: 14

                // Header with horizontal DragHandler to swipe left to NotificationShade (non-slider zone)
                Item {
                    id: shadeHeader
                    objectName: "quickSettingsHeader"
                    width: parent.width
                    height: Profile.isTablet ? 48 : 44

                    DragHandler {
                        id: shadeSwipeDrag
                        objectName: "quickSettingsShadeSwipeDrag"
                        target: null
                        enabled: root.active && root.activeSubView.length === 0
                        xAxis.enabled: true
                        yAxis.enabled: false
                        dragThreshold: 28
                        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                        onActiveChanged: {
                            if (active) {
                                root._swipeStartX = centroid.pressPosition.x;
                            } else {
                                if (root._swipeStartX - centroid.position.x > 72) {
                                    root.close();
                                    root.switchToNotifications();
                                }
                                root._swipeStartX = 0;
                            }
                        }
                    }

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
                        buttonSize: Profile.isTablet ? 48 : 40
                        accessibleLabel: "通知に切り替え"
                        onClicked: {
                            root.close();
                            root.switchToNotifications();
                        }
                    }
                }

                Loader {
                    id: ipadosGridLoader
                    objectName: "ipadosGridLoader"
                    active: root.resolvedLayout === "ipados"
                    visible: active
                    width: parent.width
                    sourceComponent: ipadosGridComponent
                }

                QuickSlidersAndMixer {
                    visible: root.resolvedLayout === "material" || root.mixerExpanded
                    showSliders: root.resolvedLayout === "material"
                    showAudioDetailsLink: true
                    width: parent.width
                    audioService: root.audioService
                    brightnessService: root.brightnessService
                    mixerExpanded: root.mixerExpanded
                    mixerButtonWidth: Profile.isTablet ? 48 : 44
                    sliderSpacing: 14
                    onMixerToggleRequested: root.mixerExpanded = !root.mixerExpanded
                    onAudioSubViewRequested: root._openSubView("audio")
                }

                Loader {
                    id: materialGridLoader
                    objectName: "materialGridLoader"
                    active: root.resolvedLayout === "material"
                    visible: active
                    width: parent.width
                    sourceComponent: materialGridComponent
                }

                PeripheralBatteryStrip {
                    width: parent.width
                    powerService: root.powerService
                }

                ShadeFooterBar {
                    width: parent.width
                    buttonSize: Profile.isTablet ? 48 : 38
                    barHeight: Profile.isTablet ? 48 : 40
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

        // In-card drill-down sub-view (wifi | bluetooth | audio | tailscale)
        ConnectivitySubView {
            id: subView
            objectName: "qsSubView"
            anchors.fill: parent
            anchors.margins: 20
            enabled: root.activeSubView.length > 0
            visible: root.activeSubView.length > 0 || opacity > 0.01
            opacity: root.activeSubView.length > 0 ? 1.0 : 0.0
            activeSubView: root.activeSubView
            networkService: root.networkService
            bluetoothService: root.bluetoothService
            audioService: root.audioService
            brightnessService: root.brightnessService
            tailscaleService: root.tailscaleService
            oskAutoService: root.oskAutoService
            onBackRequested: root._closeSubView()
            onOpenSettingsPageRequested: function(pageId) {
                root.close();
                root.openSettingsPageRequested(pageId);
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.panelTransitionMs
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    Component {
        id: ipadosGridComponent

        IpadosControlCenterGrid {
            objectName: "ipadosControlCenterGrid"
            tiles: root.resolvedTiles
            audioService: root.audioService
            brightnessService: root.brightnessService
            networkService: root.networkService
            bluetoothService: root.bluetoothService
            notificationService: root.notificationService
            mprisService: root.mprisService
            customTileService: root.customTileService
            idleService: root.idleService
            powerService: root.powerService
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
            mixerExpanded: root.mixerExpanded
            onCloseRequested: root.close()
            onTailscaleToggleRequested: if (root.tailscaleService) root.tailscaleService.toggleUp()
            onTailscaleRequested: root._openSubView("tailscale")
            onDroidloomRequested: root.droidloomRequested()
            onClipboardRequested: root.clipboardRequested()
            onQuickNoteRequested: root.quickNoteRequested()
            onRecorderToggleRequested: root.recorderToggleRequested()
            onMixerToggleRequested: root.mixerExpanded = !root.mixerExpanded
            onExpandDrawerRequested: function(drawer) { root._openSubView(drawer); }
            onOpenSettingsPageRequested: function(pageId) {
                root.close();
                root.openSettingsPageRequested(pageId);
            }
        }
    }

    Component {
        id: materialGridComponent

        QuickSettingsTileGrid {
            objectName: "quickSettingsTileGrid"
            tiles: root.resolvedTiles
            networkService: root.networkService
            bluetoothService: root.bluetoothService
            notificationService: root.notificationService
            idleService: root.idleService
            powerService: root.powerService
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
            onTailscaleToggleRequested: if (root.tailscaleService) root.tailscaleService.toggleUp()
            onTailscaleRequested: root._openSubView("tailscale")
            onDroidloomRequested: root.droidloomRequested()
            onClipboardRequested: root.clipboardRequested()
            onQuickNoteRequested: root.quickNoteRequested()
            onRecorderToggleRequested: root.recorderToggleRequested()
            onExpandDrawerRequested: function(drawer) { root._openSubView(drawer); }
            onOpenSettingsPageRequested: function(pageId) {
                root.close();
                root.openSettingsPageRequested(pageId);
            }
        }
    }
}
