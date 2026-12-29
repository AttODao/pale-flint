pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../core/NightlightModel.js" as NightlightModel
import "../compositor"

// Unified 2-column Quick Settings / Control Center ToggleTile grid.
// Uses a single declarative tile descriptor lookup backed by QuickSettingsLayoutModel labels.
Grid {
    id: grid

    property var tiles: []
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var idleService: null
    property var powerService: null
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
    property bool keyboardFocusable: false

    signal closeRequested()
    signal tailscaleToggleRequested()
    signal tailscaleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal expandDrawerRequested(string drawer)
    signal openSettingsPageRequested(string pageId)

    columns: 2
    columnSpacing: 10
    rowSpacing: 10

    readonly property int tileWidth: Math.max(80, Math.floor((width - columnSpacing) / 2))
    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool rotationLocked: sensorService ? sensorService.rotationLocked : Profile.rotationLocked
    readonly property bool threeButtonNav: Profile.navBarMode === "buttons"
    readonly property bool convergenceAuto: convergenceService ? convergenceService.autoSwitchEnabled : Profile.autoSwitchEnabled
    readonly property bool droidloomRunning: !!(droidloomService && droidloomService.running)
    readonly property bool recorderEnabled: !!(Config.integrations && Config.integrations.recorder && Config.integrations.recorder.enabled === true)

    readonly property var _tileDescriptors: ({
        wifi: function() {
            const rawStatus = (grid.networkService && grid.networkService.statusText) ? String(grid.networkService.statusText) : "";
            return {
                icon: grid.networkService ? grid.networkService.iconText : "󰤨",
                subtitle: QuickSettingsLayoutModel.networkSubtitleJa(rawStatus),
                checked: grid.networkService ? grid.networkService.wifiEnabled : false,
                hasExpand: grid.showWifiBluetoothExpand,
                onToggle: function(next) { if (grid.networkService) grid.networkService.setWifiEnabled(next); },
                onExpand: function() { grid.expandDrawerRequested("wifi"); }
            };
        },
        bluetooth: function() {
            const rawStatus = (grid.bluetoothService && grid.bluetoothService.statusText) ? String(grid.bluetoothService.statusText) : "";
            return {
                icon: grid.bluetoothService ? grid.bluetoothService.iconText : "󰂯",
                subtitle: QuickSettingsLayoutModel.bluetoothSubtitleJa(rawStatus),
                checked: grid.bluetoothService ? grid.bluetoothService.enabled : false,
                hasExpand: grid.showWifiBluetoothExpand,
                onToggle: function(next) { if (grid.bluetoothService) grid.bluetoothService.setEnabled(next); },
                onExpand: function() { grid.expandDrawerRequested("bluetooth"); }
            };
        },
        tailscale: function() {
            return {
                icon: "󰖂",
                subtitle: grid.tailscaleConnected ? "接続済み" : "未接続",
                checked: grid.tailscaleConnected,
                hasExpand: true,
                onToggle: function() { grid.tailscaleToggleRequested(); },
                onExpand: function() { grid.tailscaleRequested(); }
            };
        },
        nightlight: function() {
            const nlForce = !!(Config.nightlight && Config.nightlight.force);
            const nlTemp = NightlightModel.clampTemp(
                Config.nightlight ? Config.nightlight.nightTemp : undefined,
                NightlightModel.DEFAULT_NIGHT_TEMP
            );
            return {
                icon: "󰖔",
                subtitle: grid.nightlightEnabled
                    ? (nlForce ? ("常時 " + nlTemp + "K") : (nlTemp + "K"))
                    : "オフ",
                checked: grid.nightlightEnabled,
                onToggle: function(next) { Config.setStateValue("nightlight.enabled", next); }
            };
        },
        rotationLock: function() {
            return {
                icon: grid.rotationLocked ? "󰌾" : "󰑓",
                subtitle: grid.rotationLocked ? "ロック中" : "自動回転",
                checked: grid.rotationLocked,
                onToggle: function(next) {
                    if (grid.sensorService) grid.sensorService.setRotationLocked(next);
                    else Config.setStateValue("tablet.autoRotate", !next);
                }
            };
        },
        navBarMode: function() {
            return {
                icon: "󰍜",
                subtitle: grid.threeButtonNav ? "ボタン" : "ジェスチャー",
                checked: grid.threeButtonNav,
                onToggle: function(next) { Profile.setNavBarMode(next ? "buttons" : "gestures"); }
            };
        },
        osk: function() {
            return {
                icon: "󰌌",
                subtitle: "キーボード",
                checked: false,
                onToggle: function() {
                    grid.closeRequested();
                    if (grid.oskAutoService && typeof grid.oskAutoService.requestOskCommand === "function") {
                        grid.oskAutoService.requestOskCommand("toggle");
                    } else {
                        CompositorAdapter.oskCommand("toggle");
                    }
                }
            };
        },
        android: function() {
            return {
                icon: "󰀲",
                subtitle: grid.droidloomRunning ? "実行中" : "停止",
                checked: grid.droidloomRunning,
                hasExpand: true,
                onToggle: function() {
                    if (grid.droidloomService) grid.droidloomService.toggle();
                    else grid.droidloomRequested();
                },
                onExpand: function() { grid.droidloomRequested(); }
            };
        },
        droidloom: function() {
            return {
                icon: "󰀲",
                subtitle: grid.droidloomRunning ? "実行中" : "停止",
                checked: grid.droidloomRunning,
                hasExpand: true,
                onToggle: function() {
                    if (grid.droidloomService) grid.droidloomService.toggle();
                    else grid.droidloomRequested();
                },
                onExpand: function() { grid.droidloomRequested(); }
            };
        },
        convergence: function() {
            return {
                icon: "󰍹",
                subtitle: grid.convergenceAuto ? "自動" : "手動",
                checked: grid.convergenceAuto,
                onToggle: function(next) {
                    if (grid.convergenceService) grid.convergenceService.setAutoSwitch(next);
                    else Config.setStateValue("convergence.autoSwitch", next);
                }
            };
        },
        windowed: function() {
            return {
                icon: "󰕮",
                subtitle: Profile.isTabletWindowed ? "オン" : "オフ",
                checked: Profile.isTabletWindowed,
                onToggle: function() {
                    Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed");
                }
            };
        },
        gameMode: function() {
            return {
                icon: "󰊗",
                subtitle: (grid.gameModeService && grid.gameModeService.active)
                    ? (grid.gameModeService.manualActive ? "オン" : "自動")
                    : "オフ",
                checked: !!(grid.gameModeService && grid.gameModeService.active),
                onToggle: function() {
                    if (grid.gameModeService) grid.gameModeService.toggle();
                    else Config.setStateValue("tablet.gameModeManual", !(Config.tablet && Config.tablet.gameModeManual));
                }
            };
        },
        autoOsk: function() {
            const enabled = grid.oskAutoService
                ? grid.oskAutoService.autoShowEnabled
                : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false);
            return {
                icon: "󰌌",
                subtitle: enabled ? "オン" : "オフ",
                checked: enabled,
                onToggle: function(next) {
                    if (grid.oskAutoService) grid.oskAutoService.setAutoShow(next);
                    else Config.setStateValue("tablet.osk.autoShow", next);
                }
            };
        },
        refreshRate: function() {
            const svc = grid.displayModeService;
            return {
                visible: !!(svc && svc.available && svc.availableRates.length > 1),
                icon: "󰍹",
                title: (svc && svc.currentHz > 0)
                    ? (svc.currentHz + " Hz")
                    : QuickSettingsLayoutModel.tileLabel("refreshRate"),
                subtitle: (svc && svc.availableRates.length > 1) ? "タップで切替" : "固定",
                checked: !!(svc && svc.currentHz >= 90),
                onToggle: function() { if (grid.displayModeService) grid.displayModeService.cycleRefreshRate(); }
            };
        },
        chargeLimit: function() {
            const svc = grid.chargeLimitService;
            return {
                visible: !!(svc && svc.supported),
                icon: "󰂄",
                subtitle: svc ? svc.tileSubtitle : "未対応",
                checked: !!(svc && svc.enabled),
                onToggle: function() { if (grid.chargeLimitService) grid.chargeLimitService.toggle(); }
            };
        },
        quickNote: function() {
            return {
                visible: !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false,
                icon: "󰎚",
                subtitle: "メモ",
                checked: false,
                onToggle: function() {
                    grid.closeRequested();
                    grid.quickNoteRequested();
                }
            };
        },
        extraDim: function() {
            const ov = grid.extraDimOverlay;
            return {
                icon: "󰃞",
                subtitle: (ov && ov.dimEnabled) ? (Math.round(ov.dimIntensity * 100) + "%") : "オフ",
                checked: !!(ov && ov.dimEnabled),
                onToggle: function() { if (grid.extraDimOverlay) grid.extraDimOverlay.toggle(); }
            };
        },
        dnd: function() {
            const isDnd = !!(grid.notificationService && grid.notificationService.dnd);
            return {
                icon: isDnd ? "󰂛" : "󰂚",
                subtitle: isDnd ? "オン" : "オフ",
                checked: isDnd,
                onToggle: function(next) {
                    if (grid.notificationService) grid.notificationService.setDnd(next);
                    else Config.setStateValue("notifications.dnd", next);
                }
            };
        },
        caffeine: function() {
            const active = !!(grid.idleService && grid.idleService.inhibited);
            return {
                icon: active ? "󰅶" : "󰛊",
                subtitle: active ? "スリープ抑止中" : "オフ",
                checked: active,
                onToggle: function(next) {
                    if (grid.idleService) grid.idleService.setInhibited(next);
                }
            };
        },
        powerProfile: function() {
            const svc = grid.powerService;
            const rawKey = svc
                ? (svc.powerProfileKey !== undefined ? svc.powerProfileKey : svc.powerProfile)
                : 1;
            const idx = QuickSettingsLayoutModel.powerProfileIndex(rawKey);
            const label = QuickSettingsLayoutModel.powerProfileLabelJa(rawKey);
            const steps = (svc && svc.hasPerformanceProfile === false) ? 2 : 3;
            const icon = idx === 0 ? "󰌪" : (idx === 2 ? "󰓅" : "󰾅");
            const accent = idx === 0 ? Theme.ok : (idx === 2 ? Theme.sparkAmber : Theme.chalkText);
            return {
                visible: svc !== null,
                icon: icon,
                subtitle: label + " (" + (idx + 1) + "/" + steps + ")",
                checked: idx === 2,
                stateSteps: steps,
                stateIndex: Math.min(steps - 1, idx),
                stateAccentColor: accent,
                onToggle: function() {
                    if (grid.powerService) grid.powerService.cyclePowerProfile();
                }
            };
        },
        clipboard: function() {
            return {
                icon: "󰅌",
                subtitle: "履歴",
                checked: false,
                onToggle: function() {
                    grid.closeRequested();
                    grid.clipboardRequested();
                }
            };
        },
        recorder: function() {
            return {
                visible: grid.recorderEnabled,
                icon: "󰑋",
                subtitle: grid.recordingActive ? "録画中" : "待機",
                checked: grid.recordingActive,
                onToggle: function() {
                    grid.closeRequested();
                    grid.recorderToggleRequested();
                }
            };
        }
    })

    function _tileMeta(tileId) {
        const id = String(tileId || "");
        const base = {
            visible: true,
            icon: "󰒓",
            title: QuickSettingsLayoutModel.tileLabel(id),
            subtitle: "",
            checked: false,
            hasExpand: false,
            stateSteps: 0,
            stateIndex: -1,
            stateAccentColor: Theme.sparkAmber,
            onToggle: null,
            onExpand: null
        };
        if (Object.prototype.hasOwnProperty.call(_tileDescriptors, id)) {
            const spec = _tileDescriptors[id]();
            return Object.assign(base, spec);
        }
        return base;
    }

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
            readonly property var meta: isCustom ? null : grid._tileMeta(tileId)

            width: grid.tileWidth
            autoToggle: false
            activeFocusOnTab: grid.keyboardFocusable && visible
            visible: isCustom ? true : !!meta.visible
            iconText: isCustom
                ? ((customSpec && customSpec.icon) ? String(customSpec.icon) : "󰒓")
                : String(meta.icon)
            title: isCustom
                ? ((customSpec && customSpec.label) ? String(customSpec.label) : customName)
                : String(meta.title)
            subtitle: isCustom
                ? (customState ? String(customState.subtitle || "オフ") : "オフ")
                : String(meta.subtitle)
            checked: isCustom
                ? !!(customState && customState.active)
                : !!meta.checked
            hasExpand: isCustom ? false : !!meta.hasExpand
            stateSteps: isCustom ? 0 : Number(meta.stateSteps || 0)
            stateIndex: isCustom ? -1 : Number(meta.stateIndex !== undefined ? meta.stateIndex : -1)
            stateAccentColor: isCustom ? Theme.sparkAmber : (meta.stateAccentColor || Theme.sparkAmber)

            onToggled: function(next) {
                if (isCustom) {
                    if (grid.customTileService) grid.customTileService.toggleTile(customName);
                    return;
                }
                if (meta && typeof meta.onToggle === "function") {
                    meta.onToggle(next);
                }
            }
            onExpandClicked: {
                if (!isCustom && meta && typeof meta.onExpand === "function") {
                    meta.onExpand();
                }
            }
            onLongPressed: {
                if (!isCustom) {
                    const page = QuickSettingsLayoutModel.settingsPageForTile(tileId);
                    if (page) {
                        grid.openSettingsPageRequested(page);
                    }
                }
            }
        }
    }
}
