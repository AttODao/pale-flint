pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../components"

// Desktop / Laptop anchored top-right Control Center (Architectural Mineral).
// Segmented tabs: main | calendar | system.
OverlayPanelWindow {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var powerService: null
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var sensorService: null
    property var convergenceService: null
    property var droidloomService: null
    property var gameModeService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null
    property var customTileService: null
    property var oskAutoService: null
    property var calendarEvents: []
    property bool tailscaleConnected: false
    property bool recordingActive: false

    property string activeTab: "main" // "main" | "calendar" | "system"
    property string expandedDrawer: "" // "" | "wifi" | "bluetooth"
    property bool mixerExpanded: false

    signal sessionLockRequested()
    signal sessionMenuRequested()
    signal settingsRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal tailscaleRequested()
    signal droidloomRequested()

    panelNamespace: "pale-flint-control-center"
    fadeOutDuration: Theme.motionStandard
    keysForwardTo: root.activeTab === "calendar" ? [calendarPopover] : []
    onDismissRequested: root.close()

    readonly property var defaultDesktopTiles: QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
    readonly property var resolvedTiles: {
        const rawTiles = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles))
            ? ListUtil.toArray(Config.quickSettings.tiles)
            : [];
        const cfgTiles = rawTiles.length > 0 ? rawTiles : defaultDesktopTiles;
        const customMap = (Config.quickSettings && Config.quickSettings.customTiles)
            ? Config.quickSettings.customTiles
            : ({});
        const base = QuickSettingsLayoutModel.resolveTileOrder(cfgTiles, customMap, []);
        if (rawTiles.length > 0) {
            return base;
        }
        const keys = Object.keys(customMap);
        if (keys.length === 0) return base;
        const out = base.slice();
        for (let i = 0; i < keys.length; i++) {
            out.push({ id: "custom:" + keys[i], isCustom: true, customName: keys[i] });
        }
        return out;
    }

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

    function open(tab) {
        if (tab === "main" || tab === "calendar" || tab === "system") {
            if (expandedDrawer === "bluetooth" && bluetoothService) {
                bluetoothService.stopDiscovery();
            }
            activeTab = tab;
            expandedDrawer = "";
        } else if (tab === "network") {
            if (expandedDrawer === "bluetooth" && bluetoothService) {
                bluetoothService.stopDiscovery();
            }
            activeTab = "main";
            expandedDrawer = "wifi";
            if (networkService) networkService.scan();
        } else if (tab === "bluetooth") {
            activeTab = "main";
            expandedDrawer = "bluetooth";
            if (bluetoothService) bluetoothService.startDiscovery();
        } else {
            if (expandedDrawer === "bluetooth" && bluetoothService) {
                bluetoothService.stopDiscovery();
            }
            if (tab === "audio") activeTab = "main";
            expandedDrawer = "";
        }
        active = true;
    }

    function close() {
        if (expandedDrawer === "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        active = false;
        expandedDrawer = "";
        mixerExpanded = false;
    }

    function toggle(tab) {
        if (active && (!tab || tab === activeTab)) close();
        else open(tab || "main");
    }

    ChamferSurface {
        id: panel
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Profile.barHeight + 8
        anchors.rightMargin: 12
        width: 396
        height: Math.min(parent.height - 64, mainCol.implicitHeight + 36)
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
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionStandard
                easing.type: Easing.OutCubic
            }
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: 18
            contentHeight: mainCol.implicitHeight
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
                id: mainCol
                width: parent.width
                spacing: 14

                // Header + segmented icon tabs
                Item {
                    width: parent.width
                    height: 36

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.activeTab === "calendar" ? "CALENDAR"
                            : (root.activeTab === "system" ? "SYSTEM" : "CONTROL CENTER")
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                    }

                    RecessedWell {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 36
                        width: segRow.implicitWidth + 6
                        fillColor: Theme.flintWell

                        Row {
                            id: segRow
                            anchors.centerIn: parent
                            spacing: 3

                            Repeater {
                                model: [
                                    { id: "main", icon: "󰒓" },
                                    { id: "calendar", icon: "󰃭" },
                                    { id: "system", icon: "󰍛" }
                                ]

                                delegate: ChamferSurface {
                                    id: tabBtn
                                    required property var modelData
                                    readonly property bool isOn: root.activeTab === tabBtn.modelData.id

                                    width: 36
                                    height: 30
                                    chamferTL: false
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: isOn ? Theme.chalkSurface : Theme.flintPlate
                                    borderColor: isOn ? Theme.chalkSurface : Theme.hairlineOuter
                                    borderWidth: Theme.borderWidth
                                    cornerNotch: isOn
                                    sparkColor: Theme.sparkAmber

                                    Text {
                                        anchors.centerIn: parent
                                        text: tabBtn.modelData.icon
                                        color: tabBtn.isOn ? Theme.inkOnChalk : Theme.flintTextMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: 14
                                    }

                                    TapHandler {
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: root.activeTab = tabBtn.modelData.id
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== MAIN TAB ====================
                Column {
                    visible: root.activeTab === "main"
                    width: parent.width
                    spacing: 12

                    QuickSlidersAndMixer {
                        width: parent.width
                        audioService: root.audioService
                        brightnessService: root.brightnessService
                        mixerExpanded: root.mixerExpanded
                        mixerButtonWidth: 40
                        sliderSpacing: 12
                        onMixerToggleRequested: root.mixerExpanded = !root.mixerExpanded
                    }

                    QuickSettingsTileGrid {
                        id: ccTileGrid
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

                    // Audio output sink picker
                    ChamferSurface {
                        visible: root.audioService !== null && root.audioService.sinks.length > 0
                        width: parent.width
                        implicitHeight: sinkCol.implicitHeight + 20
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferMd
                        fillColor: Theme.flintPlate
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Column {
                            id: sinkCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 6

                            Text {
                                text: "AUDIO OUTPUT"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.8
                                leftPadding: 4
                            }

                            Repeater {
                                model: root.audioService ? root.audioService.sinks : []

                                delegate: ChamferSurface {
                                    id: sinkRow
                                    required property var modelData
                                    readonly property bool isDefault: root.audioService
                                        && root.audioService.defaultSink === sinkRow.modelData

                                    width: sinkCol.width
                                    height: 34
                                    chamferTL: false
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: isDefault ? Theme.chalkSurface : Theme.flintWell
                                    borderColor: isDefault ? Theme.chalkSurface : Theme.hairlineOuter
                                    borderWidth: Theme.borderWidth
                                    cornerNotch: isDefault
                                    sparkColor: Theme.sparkAmber

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        text: String(sinkRow.modelData.description || sinkRow.modelData.nickname || sinkRow.modelData.name || "Output")
                                        color: sinkRow.isDefault ? Theme.inkOnChalk : Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: sinkRow.isDefault ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideRight
                                    }

                                    TapHandler {
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: if (root.audioService) root.audioService.setDefaultSink(sinkRow.modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== CALENDAR TAB ====================
                CalendarPopover {
                    id: calendarPopover
                    visible: root.activeTab === "calendar"
                    width: parent.width
                    events: root.calendarEvents
                }

                // ==================== SYSTEM TAB ====================
                Column {
                    visible: root.activeTab === "system"
                    width: parent.width
                    spacing: 10

                    ToggleTile {
                        width: parent.width
                        autoToggle: false
                        iconText: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                        title: "Do Not Disturb"
                        subtitle: (root.notificationService && root.notificationService.dnd) ? "Silenced" : "Allow alerts"
                        checked: root.notificationService ? root.notificationService.dnd : false
                        onToggled: function(next) {
                            if (root.notificationService) root.notificationService.setDnd(next);
                        }
                    }

                    ToggleTile {
                        visible: root.powerService !== null
                        width: parent.width
                        autoToggle: false
                        iconText: "󰓅"
                        title: "Power Profile"
                        subtitle: root.powerService ? root.powerService.powerProfileLabel : "Balanced"
                        checked: !!(root.powerService && root.powerService.isPerformanceProfile)
                        onToggled: {
                            if (root.powerService) root.powerService.cyclePowerProfile();
                        }
                    }

                    ChamferSurface {
                        visible: root.powerService && root.powerService.hasBattery
                        width: parent.width
                        implicitHeight: 50
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferMd
                        fillColor: Theme.flintPlate
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                                color: (root.powerService && root.powerService.isCharging) ? Theme.sparkAmber : Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: 18
                            }

                            SegmentedMeter {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 60
                                height: 6
                                segments: 5
                                gap: 2
                                value: root.powerService ? Math.max(0, Math.min(1, Number(root.powerService.percentage || 0) / 100.0)) : 0
                                low: !!(root.powerService && Number(root.powerService.percentage || 0) <= 15 && !root.powerService.isCharging)
                                fillColor: (root.powerService && root.powerService.isCharging) ? Theme.sparkAmber : Theme.chalkSurface
                                emptyColor: Theme.hairlineInner
                                lowColor: Theme.dangerOxide
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.powerService
                                    ? (Math.round(root.powerService.percentage) + "%" + (root.powerService.isCharging ? " · CHARGING" : ""))
                                    : ""
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(12)
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }

                PeripheralBatteryStrip {
                    width: parent.width
                    powerService: root.powerService
                    active: root.activeTab === "main" || root.activeTab === "system"
                }

                ShadeFooterBar {
                    width: parent.width
                    buttonSize: 38
                    barHeight: 40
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
