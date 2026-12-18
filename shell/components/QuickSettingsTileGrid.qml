pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../compositor"

// Unified 2-column Quick Settings / Control Center ToggleTile grid.
// Used by both QuickSettingsShade (tablet) and ControlCenter (desktop/laptop).
Grid {
    id: grid

    property var tiles: []
    property var networkService: null
    property var bluetoothService: null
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
    property bool showWifiBluetoothExpand: false

    signal closeRequested()
    signal tailscaleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal expandDrawerRequested(string drawer)

    columns: 2
    columnSpacing: 10
    rowSpacing: 10

    readonly property int tileWidth: Math.max(80, Math.floor((width - columnSpacing) / 2))
    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool rotationLocked: sensorService ? sensorService.rotationLocked : Profile.rotationLocked
    readonly property bool threeButtonNav: Profile.navBarMode === "buttons"
    readonly property bool convergenceAuto: convergenceService ? convergenceService.autoSwitchEnabled : Profile.autoSwitchEnabled
    readonly property bool droidloomRunning: !!(droidloomService && droidloomService.running)
    readonly property bool recorderEnabled: !Config.integrations || !Config.integrations.recorder || Config.integrations.recorder.enabled !== false

    Repeater {
        model: grid.tiles

        delegate: ToggleTile {
            id: tile
            required property var modelData
            readonly property string tileId: String(modelData.id || "")
            readonly property bool isCustom: !!modelData.isCustom
            readonly property string customName: String(modelData.customName || "")
            readonly property var customSpec: isCustom && grid.customTileService
                ? grid.customTileService.tileSpec(customName)
                : null
            readonly property var customState: isCustom && grid.customTileService
                ? grid.customTileService.tileState(customName)
                : null

            width: grid.tileWidth
            visible: {
                if (tileId === "refreshRate") {
                    return !!(grid.displayModeService && grid.displayModeService.available && grid.displayModeService.availableRates.length > 1);
                }
                if (tileId === "chargeLimit") {
                    return !!(grid.chargeLimitService && grid.chargeLimitService.supported);
                }
                if (tileId === "quickNote") {
                    return !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false;
                }
                if (tileId === "recorder") {
                    return grid.recorderEnabled;
                }
                return true;
            }
            iconText: {
                if (isCustom) return (customSpec && customSpec.icon) ? String(customSpec.icon) : "󰒓";
                switch (tileId) {
                case "wifi": return grid.networkService ? grid.networkService.iconText : "󰤨";
                case "bluetooth": return grid.bluetoothService ? grid.bluetoothService.iconText : "󰂯";
                case "tailscale": return "󰖂";
                case "nightlight": return "󰖔";
                case "rotationLock": return grid.rotationLocked ? "󰌾" : "󰑓";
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
                case "dnd": return (grid.notificationService && grid.notificationService.dnd) ? "󰂛" : "󰂚";
                case "clipboard": return "󰅌";
                case "recorder": return "󰑋";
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
                case "refreshRate": return (grid.displayModeService && grid.displayModeService.currentHz > 0)
                    ? (grid.displayModeService.currentHz + " Hz")
                    : "リフレッシュレート";
                case "chargeLimit": return "充電保護";
                case "quickNote": return "Quick Note";
                case "extraDim": return "Extra Dim";
                case "dnd": return "Do Not Disturb";
                case "clipboard": return "Clipboard";
                case "recorder": return "Screen Record";
                case "themeMode": return Theme.isDark ? "Dark" : "Light";
                default: return QuickSettingsLayoutModel.tileLabel(tileId);
                }
            }
            subtitle: {
                if (isCustom) return customState ? String(customState.subtitle || "Off") : "Off";
                switch (tileId) {
                case "wifi": return (grid.networkService && grid.networkService.statusText) ? String(grid.networkService.statusText) : "Off";
                case "bluetooth": return (grid.bluetoothService && grid.bluetoothService.statusText) ? String(grid.bluetoothService.statusText) : "Off";
                case "tailscale": return grid.tailscaleConnected ? "Connected" : "VPN";
                case "nightlight": return grid.nightlightEnabled
                    ? (((Config.nightlight && Config.nightlight.nightTemp) ? Config.nightlight.nightTemp : 4500) + "K")
                    : "Off";
                case "rotationLock": return grid.rotationLocked ? "Locked" : "Auto";
                case "navBarMode": return grid.threeButtonNav ? "Buttons" : "Gestures";
                case "osk": return "Keyboard";
                case "droidloom": return grid.droidloomRunning ? "Running" : "Stopped";
                case "convergence": return grid.convergenceAuto ? "Auto" : "Manual";
                case "windowed": return Profile.isTabletWindowed ? "ON" : "OFF";
                case "gameMode": return (grid.gameModeService && grid.gameModeService.active)
                    ? (grid.gameModeService.manualActive ? "ON" : "Auto")
                    : "OFF";
                case "autoOsk": return (grid.oskAutoService && grid.oskAutoService.autoShowEnabled) ? "ON" : "OFF";
                case "refreshRate": return (grid.displayModeService && grid.displayModeService.availableRates.length > 1)
                    ? "タップで切替"
                    : "固定";
                case "chargeLimit": return (grid.chargeLimitService && grid.chargeLimitService.supported)
                    ? (grid.chargeLimitService.enabled ? (grid.chargeLimitService.threshold + "% 上限") : "100%")
                    : "非対応";
                case "quickNote": return "Scratchpad";
                case "extraDim": return (grid.extraDimOverlay && grid.extraDimOverlay.dimEnabled)
                    ? (Math.round(grid.extraDimOverlay.dimIntensity * 100) + "%")
                    : "Off";
                case "dnd": return (grid.notificationService && grid.notificationService.dnd) ? "On" : "Off";
                case "clipboard": return "History";
                case "recorder": return grid.recordingActive ? "Recording" : "Ready";
                case "themeMode": return String(Theme.preset || "monochrome");
                default: return "";
                }
            }
            checked: {
                if (isCustom) return !!(customState && customState.active);
                switch (tileId) {
                case "wifi": return grid.networkService ? grid.networkService.wifiEnabled : false;
                case "bluetooth": return grid.bluetoothService ? grid.bluetoothService.enabled : false;
                case "tailscale": return grid.tailscaleConnected;
                case "nightlight": return grid.nightlightEnabled;
                case "rotationLock": return grid.rotationLocked;
                case "navBarMode": return grid.threeButtonNav;
                case "droidloom": return grid.droidloomRunning;
                case "convergence": return grid.convergenceAuto;
                case "windowed": return Profile.isTabletWindowed;
                case "gameMode": return !!(grid.gameModeService && grid.gameModeService.active);
                case "autoOsk": return grid.oskAutoService
                    ? grid.oskAutoService.autoShowEnabled
                    : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false);
                case "refreshRate": return !!(grid.displayModeService && grid.displayModeService.currentHz >= 90);
                case "chargeLimit": return !!(grid.chargeLimitService && grid.chargeLimitService.enabled);
                case "extraDim": return !!(grid.extraDimOverlay && grid.extraDimOverlay.dimEnabled);
                case "dnd": return !!(grid.notificationService && grid.notificationService.dnd);
                case "recorder": return grid.recordingActive;
                case "themeMode": return Theme.isLight;
                default: return false;
                }
            }
            hasExpand: (grid.showWifiBluetoothExpand && (tileId === "wifi" || tileId === "bluetooth"))
                || tileId === "tailscale"
                || tileId === "droidloom"
            onToggled: function(next) {
                if (isCustom) {
                    if (grid.customTileService) grid.customTileService.toggleTile(customName);
                    return;
                }
                switch (tileId) {
                case "wifi":
                    if (grid.networkService) grid.networkService.setWifiEnabled(next);
                    break;
                case "bluetooth":
                    if (grid.bluetoothService) grid.bluetoothService.setEnabled(next);
                    break;
                case "tailscale":
                    grid.tailscaleRequested();
                    break;
                case "nightlight":
                    Config.setStateValue("nightlight.enabled", next);
                    break;
                case "rotationLock":
                    if (grid.sensorService) {
                        grid.sensorService.setRotationLocked(next);
                    } else {
                        Config.setStateValue("tablet.rotationLocked", next);
                        Config.setStateValue("tablet.autoRotate", !next);
                    }
                    break;
                case "navBarMode":
                    Profile.setNavBarMode(next ? "buttons" : "gestures");
                    break;
                case "osk":
                    grid.closeRequested();
                    CompositorAdapter.oskCommand("toggle");
                    break;
                case "droidloom":
                    if (grid.droidloomService) grid.droidloomService.toggle();
                    else grid.droidloomRequested();
                    break;
                case "convergence":
                    if (grid.convergenceService) grid.convergenceService.setAutoSwitch(next);
                    else Config.setStateValue("convergence.autoSwitch", next);
                    break;
                case "windowed":
                    Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed");
                    break;
                case "gameMode":
                    if (grid.gameModeService) grid.gameModeService.toggle();
                    else Config.setStateValue("tablet.gameModeManual", !(Config.tablet && Config.tablet.gameModeManual));
                    break;
                case "autoOsk":
                    if (grid.oskAutoService) grid.oskAutoService.setAutoShow(next);
                    else Config.setStateValue("tablet.osk.autoShow", next);
                    break;
                case "refreshRate":
                    if (grid.displayModeService) grid.displayModeService.cycleRefreshRate();
                    break;
                case "chargeLimit":
                    if (grid.chargeLimitService) grid.chargeLimitService.toggle();
                    break;
                case "quickNote":
                    grid.closeRequested();
                    grid.quickNoteRequested();
                    break;
                case "extraDim":
                    if (grid.extraDimOverlay) grid.extraDimOverlay.toggle();
                    break;
                case "dnd":
                    if (grid.notificationService) grid.notificationService.setDnd(next);
                    else Config.setStateValue("notifications.dnd", next);
                    break;
                case "clipboard":
                    grid.closeRequested();
                    grid.clipboardRequested();
                    break;
                case "recorder":
                    grid.closeRequested();
                    grid.recorderToggleRequested();
                    break;
                case "themeMode":
                    Theme.toggleMode();
                    break;
                }
            }
            onExpandClicked: {
                if (tileId === "wifi" || tileId === "bluetooth") {
                    grid.expandDrawerRequested(tileId);
                } else if (tileId === "tailscale") {
                    grid.tailscaleRequested();
                } else if (tileId === "droidloom") {
                    grid.droidloomRequested();
                }
            }
        }
    }
}
