pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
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
    readonly property var resolvedTiles: QuickSettingsLayoutModel.resolveTileOrder(
        (Config.quickSettings && Array.isArray(Config.quickSettings.tiles)) ? Config.quickSettings.tiles : [],
        (Config.quickSettings && Config.quickSettings.customTiles) ? Config.quickSettings.customTiles : ({}),
        []
    )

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

                    // 2-column full-pill ToggleTiles (data-driven order + customTiles)
                    Grid {
                        id: qsTileGrid
                        width: parent.width
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10

                        readonly property int tileWidth: Math.floor((width - 10) / 2)

                        Repeater {
                            model: root.resolvedTiles

                            delegate: ToggleTile {
                                id: qsTile
                                required property var modelData
                                readonly property string tileId: String(modelData.id || "")
                                readonly property bool isCustom: !!modelData.isCustom
                                readonly property string customName: String(modelData.customName || "")
                                readonly property var customSpec: isCustom && root.customTileService
                                    ? root.customTileService.tileSpec(customName)
                                    : null
                                readonly property var customState: isCustom && root.customTileService
                                    ? root.customTileService.tileState(customName)
                                    : null

                                width: qsTileGrid.tileWidth
                                visible: {
                                    if (tileId === "refreshRate") {
                                        return !!(root.displayModeService && root.displayModeService.available && root.displayModeService.availableRates.length > 1);
                                    }
                                    if (tileId === "chargeLimit") {
                                        return !!(root.chargeLimitService && root.chargeLimitService.supported);
                                    }
                                    if (tileId === "quickNote") {
                                        return !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false;
                                    }
                                    return true;
                                }
                                iconText: {
                                    if (isCustom) return (customSpec && customSpec.icon) ? String(customSpec.icon) : "󰒓";
                                    switch (tileId) {
                                    case "wifi": return root.networkService ? root.networkService.iconText : "󰤨";
                                    case "bluetooth": return root.bluetoothService ? root.bluetoothService.iconText : "󰂯";
                                    case "tailscale": return "󰖂";
                                    case "nightlight": return "󰖔";
                                    case "rotationLock": return root.rotationLocked ? "󰌾" : "󰑓";
                                    case "navBarMode": return "󰍜";
                                    case "osk": return "󰌌";
                                    case "droidloom": return "󰀲";
                                    case "convergence": return "󰍹";
                                    case "windowed": return "󰖲";
                                    case "gameMode": return "󰊗";
                                    case "autoOsk": return "󰌌";
                                    case "refreshRate": return "󰍹";
                                    case "chargeLimit": return "󰂄";
                                    case "quickNote": return "󰎚";
                                    case "extraDim": return "󰃞";
                                    case "dnd": return (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚";
                                    case "clipboard": return "󰅌";
                                    case "themeMode": return Theme.isDark ? "󰖔" : "󰖙";
                                    default: return "󰒓";
                                    }
                                }
                                title: {
                                    if (isCustom) return (customSpec && customSpec.label) ? String(customSpec.label) : customName;
                                    switch (tileId) {
                                    case "wifi": return "Wi-Fi";
                                    case "bluetooth": return "Bluetooth";
                                    case "tailscale": return "Tailscale";
                                    case "nightlight": return "Nightlight";
                                    case "rotationLock": return "Rotation";
                                    case "navBarMode": return "3-Button Nav";
                                    case "osk": return "futaba OSK";
                                    case "droidloom": return "Droidloom";
                                    case "convergence": return "Convergence";
                                    case "windowed": return "ウィンドウモード";
                                    case "gameMode": return "ゲームモード";
                                    case "autoOsk": return "自動キーボード";
                                    case "refreshRate": return (root.displayModeService && root.displayModeService.currentHz > 0)
                                        ? (root.displayModeService.currentHz + " Hz")
                                        : "Refresh";
                                    case "chargeLimit": return "充電保護";
                                    case "quickNote": return "Quick Note";
                                    case "extraDim": return "Extra Dim";
                                    case "dnd": return "Do Not Disturb";
                                    case "clipboard": return "Clipboard";
                                    case "themeMode": return Theme.isDark ? "Dark" : "Light";
                                    default: return QuickSettingsLayoutModel.tileLabel(tileId);
                                    }
                                }
                                subtitle: {
                                    if (isCustom) return customState ? String(customState.subtitle || "Off") : "Off";
                                    switch (tileId) {
                                    case "wifi": return root.networkService ? root.networkService.subtitle : "Off";
                                    case "bluetooth": return root.bluetoothService ? root.bluetoothService.subtitle : "Off";
                                    case "tailscale": return "Mesh VPN";
                                    case "nightlight": return root.nightlightEnabled ? "Warm" : "Off";
                                    case "rotationLock": return root.rotationLocked ? "Locked" : "Auto";
                                    case "navBarMode": return root.threeButtonNav ? "Buttons" : "Gestures";
                                    case "osk": return "Keyboard";
                                    case "droidloom": return root.droidloomService ? root.droidloomService.statusText : "Android";
                                    case "convergence": return root.convergenceAuto
                                        ? (Profile.hardwareInputAttached ? "Auto · Laptop" : "Auto · Tablet")
                                        : Profile.convergenceOverride;
                                    case "windowed": return Profile.isTabletWindowed ? "Windowed" : "Fullscreen";
                                    case "gameMode": return (root.gameModeService && root.gameModeService.active)
                                        ? (root.gameModeService.manualActive ? "Manual" : "Auto")
                                        : "Off";
                                    case "autoOsk": return (root.oskAutoService ? root.oskAutoService.autoShowEnabled : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false))
                                        ? "Auto"
                                        : "Manual";
                                    case "refreshRate": return "リフレッシュレート";
                                    case "chargeLimit": return root.chargeLimitService ? root.chargeLimitService.tileSubtitle : "未対応";
                                    case "quickNote": return "Scratchpad";
                                    case "extraDim": return (root.extraDimOverlay && root.extraDimOverlay.dimEnabled)
                                        ? (Math.round(root.extraDimOverlay.dimIntensity * 100) + "%")
                                        : "Off";
                                    case "dnd": return (root.notificationService && root.notificationService.dnd) ? "On" : "Off";
                                    case "clipboard": return "History";
                                    case "themeMode": return Theme.preset;
                                    default: return "";
                                    }
                                }
                                checked: {
                                    if (isCustom) return !!(customState && customState.active);
                                    switch (tileId) {
                                    case "wifi": return root.networkService ? root.networkService.wifiEnabled : false;
                                    case "bluetooth": return root.bluetoothService ? root.bluetoothService.enabled : false;
                                    case "nightlight": return root.nightlightEnabled;
                                    case "rotationLock": return root.rotationLocked;
                                    case "navBarMode": return root.threeButtonNav;
                                    case "droidloom": return root.droidloomRunning;
                                    case "convergence": return root.convergenceAuto;
                                    case "windowed": return Profile.isTabletWindowed;
                                    case "gameMode": return !!(root.gameModeService && root.gameModeService.active);
                                    case "autoOsk": return root.oskAutoService
                                        ? root.oskAutoService.autoShowEnabled
                                        : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false);
                                    case "refreshRate": return !!(root.displayModeService && root.displayModeService.currentHz >= 90);
                                    case "chargeLimit": return !!(root.chargeLimitService && root.chargeLimitService.enabled);
                                    case "extraDim": return !!(root.extraDimOverlay && root.extraDimOverlay.dimEnabled);
                                    case "dnd": return !!(root.notificationService && root.notificationService.dnd);
                                    case "themeMode": return Theme.isLight;
                                    default: return false;
                                    }
                                }
                                hasExpand: tileId === "tailscale" || tileId === "droidloom"
                                onToggled: function(next) {
                                    if (isCustom) {
                                        if (root.customTileService) root.customTileService.toggleTile(customName);
                                        return;
                                    }
                                    switch (tileId) {
                                    case "wifi":
                                        if (root.networkService) root.networkService.setWifiEnabled(next);
                                        break;
                                    case "bluetooth":
                                        if (root.bluetoothService) root.bluetoothService.setEnabled(next);
                                        break;
                                    case "tailscale":
                                        root.tailscaleRequested();
                                        break;
                                    case "nightlight":
                                        Config.setStateValue("nightlight.enabled", next);
                                        break;
                                    case "rotationLock":
                                        if (root.sensorService) {
                                            root.sensorService.setRotationLocked(next);
                                        } else {
                                            Config.setStateValue("tablet.rotationLocked", next);
                                            Config.setStateValue("tablet.autoRotate", !next);
                                        }
                                        break;
                                    case "navBarMode":
                                        Profile.setNavBarMode(next ? "buttons" : "gestures");
                                        break;
                                    case "osk":
                                        root.close();
                                        CompositorAdapter.oskCommand("toggle");
                                        break;
                                    case "droidloom":
                                        if (root.droidloomService) root.droidloomService.toggle();
                                        else root.droidloomRequested();
                                        break;
                                    case "convergence":
                                        if (root.convergenceService) root.convergenceService.setAutoSwitch(next);
                                        else Config.setStateValue("convergence.autoSwitch", next);
                                        break;
                                    case "windowed":
                                        Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed");
                                        break;
                                    case "gameMode":
                                        if (root.gameModeService) root.gameModeService.toggle();
                                        else Config.setStateValue("tablet.gameModeManual", !(Config.tablet && Config.tablet.gameModeManual));
                                        break;
                                    case "autoOsk":
                                        if (root.oskAutoService) root.oskAutoService.setAutoShow(next);
                                        else Config.setStateValue("tablet.osk.autoShow", next);
                                        break;
                                    case "refreshRate":
                                        if (root.displayModeService) root.displayModeService.cycleRefreshRate();
                                        break;
                                    case "chargeLimit":
                                        if (root.chargeLimitService) root.chargeLimitService.toggle();
                                        break;
                                    case "quickNote":
                                        root.close();
                                        root.quickNoteRequested();
                                        break;
                                    case "extraDim":
                                        if (root.extraDimOverlay) root.extraDimOverlay.toggle();
                                        break;
                                    case "dnd":
                                        if (root.notificationService) root.notificationService.setDnd(next);
                                        else Config.setStateValue("notifications.dnd", next);
                                        break;
                                    case "clipboard":
                                        root.close();
                                        root.clipboardRequested();
                                        break;
                                    case "themeMode":
                                        Theme.toggleMode();
                                        break;
                                    }
                                }
                                onExpandClicked: {
                                    if (tileId === "tailscale") root.tailscaleRequested();
                                    else if (tileId === "droidloom") root.droidloomRequested();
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
