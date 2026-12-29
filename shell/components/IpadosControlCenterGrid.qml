pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/AudioMixerModel.js" as MixerModel
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../core/NightlightModel.js" as NightlightModel
import "../compositor"

// Architectural Mineral 1-screen modular Control Center grid sized cleanly for
// both 1600x1068 landscape and 1068x1600 portrait inside QuickSettingsShade.
// - Row 1: 2x2 Connectivity module + MPRIS Media card
// - Row 2: 2x2 square quick tiles (data-driven slot 2) + Brightness/Volume ChannelSliders & mute/mixer controls
// - Row 3: Data-driven overflow-safe horizontal elastic tile strip (Config.quickSettings.tiles + hiddenTiles + customTileService)
Item {
    id: root

    property var tiles: []
    property var audioService: null
    property var brightnessService: null
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var mprisService: null
    property var customTileService: null
    property var idleService: null
    property var powerService: null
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

    signal closeRequested()
    signal tailscaleRequested()
    signal tailscaleToggleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal mixerToggleRequested()
    signal expandDrawerRequested(string drawer)
    signal openSettingsPageRequested(string pageId)

    readonly property int moduleGap: 12
    readonly property int colWidth: Math.max(150, Math.floor((width - moduleGap) / 2))
    readonly property int rightColWidth: Math.max(150, width - colWidth - moduleGap)
    readonly property int mixerBtnWidth: Profile.isTablet ? 48 : 40
    readonly property int sliderGap: 8
    readonly property int sliderWidth: Math.max(52, Math.min(68, Math.floor((rightColWidth - mixerBtnWidth - sliderGap * 2) / 2)))

    readonly property bool wifiEnabled: !!(networkService && networkService.wifiEnabled)
    readonly property bool btEnabled: !!(bluetoothService && bluetoothService.enabled)
    readonly property bool dndEnabled: !!(notificationService && notificationService.dnd)
    readonly property bool rotationLocked: sensorService ? sensorService.rotationLocked : Profile.rotationLocked
    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool nightlightForce: !!(Config.nightlight && Config.nightlight.force)
    readonly property int nightTempValue: NightlightModel.clampTemp(
        Config.nightlight ? Config.nightlight.nightTemp : undefined,
        NightlightModel.DEFAULT_NIGHT_TEMP
    )
    readonly property bool threeButtonNav: Profile.navBarMode === "buttons"
    readonly property bool convergenceAuto: convergenceService ? convergenceService.autoSwitchEnabled : Profile.autoSwitchEnabled
    readonly property bool gameModeActive: !!(gameModeService && gameModeService.active)
    readonly property bool extraDimEnabled: !!(extraDimOverlay && extraDimOverlay.dimEnabled)
    readonly property bool droidloomRunning: !!(droidloomService && droidloomService.running)
    readonly property bool recorderEnabled: !!(Config.integrations && Config.integrations.recorder && Config.integrations.recorder.enabled === true)
    readonly property bool quickNoteEnabled: !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false
    readonly property bool refreshRateVisible: !!(displayModeService && displayModeService.available && displayModeService.availableRates && displayModeService.availableRates.length > 1)
    readonly property bool chargeLimitVisible: !!(chargeLimitService && chargeLimitService.supported)
    readonly property bool hasMediaPlayer: !!(mprisService && mprisService.hasPlayer)
    readonly property int streamCount: (audioService && ListUtil.isListLike(audioService.appStreams)) ? audioService.appStreams.length : 0

    readonly property real _brightnessVal: root.brightnessService ? Math.max(0, Math.min(1, Number(root.brightnessService.brightness))) : 0.7
    readonly property real _maxVolume: (root.audioService && typeof root.audioService.maxVolume === "number" && root.audioService.maxVolume > 0)
        ? MixerModel.clampVolume(root.audioService.maxVolume, 1.5)
        : 1.0
    readonly property bool _overdriveActive: root._maxVolume > 1.01
    readonly property real _volumeVal: root.audioService ? MixerModel.clampVolume(root.audioService.volume, root._maxVolume) : 0.5
    readonly property bool _volumeOver100: !root._audioMuted && root._volumeVal > 1.005
    readonly property bool _audioMuted: !!(root.audioService && root.audioService.muted)

    readonly property bool _hasConfiguredTiles: {
        const cfg = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles))
            ? ListUtil.toArray(Config.quickSettings.tiles)
            : [];
        return cfg.length > 0;
    }

    readonly property var _effectiveTiles: {
        const passed = ListUtil.isListLike(root.tiles) ? ListUtil.toArray(root.tiles) : [];
        let base = passed;
        if (base.length === 0) {
            const cfgTiles = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles))
                ? ListUtil.toArray(Config.quickSettings.tiles)
                : [];
            const customMap = (Config.quickSettings && Config.quickSettings.customTiles)
                ? Config.quickSettings.customTiles
                : ({});
            const hidden = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.hiddenTiles))
                ? ListUtil.toArray(Config.quickSettings.hiddenTiles)
                : [];
            base = QuickSettingsLayoutModel.resolveTileOrder(
                cfgTiles,
                customMap,
                hidden,
                QuickSettingsLayoutModel.DEFAULT_TABLET_TILES
            );
        }
        const out = [];
        for (let i = 0; i < base.length; i++) {
            const entry = base[i];
            if (!entry) continue;
            if (!entry.isCustom) {
                const tid = String(entry.id || "");
                if (tid === "recorder" && !root.recorderEnabled) continue;
                if (tid === "quickNote" && !root.quickNoteEnabled) continue;
                if (tid === "refreshRate" && !root.refreshRateVisible) continue;
                if (tid === "chargeLimit" && !root.chargeLimitVisible) continue;
                if (tid === "powerProfile" && root.powerService === null) continue;
            }
            out.push(entry);
        }
        return out;
    }

    readonly property var _slotInfo: QuickSettingsLayoutModel.resolveIpadosSlots(
        root._effectiveTiles,
        !root._hasConfiguredTiles
    )
    readonly property var slot2Tile: root._slotInfo.slot2
    readonly property var stripTiles: root._slotInfo.stripTiles

    function _tileMeta(entry) {
        if (!entry) {
            return {
                visible: false,
                icon: "󰒓",
                title: "",
                shortLabel: "",
                checked: false,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: null,
                pageId: ""
            };
        }
        if (entry.isCustom) {
            const cName = String(entry.customName || "");
            const spec = root.customTileService ? root.customTileService.tileSpec(cName) : null;
            const st = root.customTileService ? root.customTileService.tileState(cName) : null;
            return {
                visible: true,
                icon: (spec && spec.icon) ? String(spec.icon) : "󰒓",
                title: (spec && spec.label) ? String(spec.label) : cName,
                shortLabel: (spec && spec.label) ? String(spec.label) : cName,
                checked: !!(st && st.active),
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { if (root.customTileService) root.customTileService.toggleTile(cName); },
                pageId: ""
            };
        }

        const id = String(entry.id || "");
        const label = QuickSettingsLayoutModel.tileLabel(id);
        const pageId = QuickSettingsLayoutModel.settingsPageForTile(id);
        switch (id) {
        case "wifi":
            return {
                visible: true,
                icon: root.networkService ? root.networkService.iconText : "󰤨",
                title: "Wi-Fi",
                shortLabel: "Wi-Fi",
                checked: root.wifiEnabled,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { if (root.networkService) root.networkService.setWifiEnabled(!root.wifiEnabled); },
                pageId: pageId
            };
        case "bluetooth":
            return {
                visible: true,
                icon: root.bluetoothService ? root.bluetoothService.iconText : "󰂯",
                title: "Bluetooth",
                shortLabel: "BT",
                checked: root.btEnabled,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { if (root.bluetoothService) root.bluetoothService.setEnabled(!root.btEnabled); },
                pageId: pageId
            };
        case "tailscale":
            return {
                visible: true,
                icon: "󰖂",
                title: "Tailscale",
                shortLabel: "VPN",
                checked: root.tailscaleConnected,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { root.tailscaleRequested(); },
                pageId: pageId
            };
        case "dnd":
            return {
                visible: true,
                icon: root.dndEnabled ? "󰂛" : "󰂚",
                title: label,
                shortLabel: "おやすみ",
                checked: root.dndEnabled,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    const next = !root.dndEnabled;
                    if (root.notificationService) root.notificationService.setDnd(next);
                    else Config.setStateValue("notifications.dnd", next);
                },
                pageId: pageId
            };
        case "rotationLock":
            return {
                visible: true,
                icon: root.rotationLocked ? "󰌾" : "󰑓",
                title: label,
                shortLabel: root.rotationLocked ? "ロック中" : "回転",
                checked: root.rotationLocked,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    const next = !root.rotationLocked;
                    if (root.sensorService) root.sensorService.setRotationLocked(next);
                    else Config.setStateValue("tablet.autoRotate", !next);
                },
                pageId: pageId
            };
        case "nightlight":
            return {
                visible: true,
                icon: "󰖔",
                title: label,
                shortLabel: (root.nightlightEnabled && root.nightlightForce)
                    ? ("常時 " + root.nightTempValue + "K")
                    : "ナイト",
                checked: root.nightlightEnabled,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { Config.setStateValue("nightlight.enabled", !root.nightlightEnabled); },
                pageId: pageId
            };
        case "windowed":
            return {
                visible: true,
                icon: "󰕮",
                title: label,
                shortLabel: "ウィンドウ",
                checked: Profile.isTabletWindowed,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed"); },
                pageId: pageId
            };
        case "gameMode":
            return {
                visible: true,
                icon: "󰊗",
                title: label,
                shortLabel: "ゲーム",
                checked: root.gameModeActive,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    if (root.gameModeService) root.gameModeService.toggle();
                    else Config.setStateValue("tablet.gameModeManual", !(Config.tablet && Config.tablet.gameModeManual));
                },
                pageId: pageId
            };
        case "extraDim":
            return {
                visible: true,
                icon: "󰃞",
                title: label,
                shortLabel: "減光",
                checked: root.extraDimEnabled,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { if (root.extraDimOverlay) root.extraDimOverlay.toggle(); },
                pageId: pageId
            };
        case "quickNote":
            return {
                visible: root.quickNoteEnabled,
                icon: "󰎚",
                title: label,
                shortLabel: "メモ",
                checked: false,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    root.closeRequested();
                    root.quickNoteRequested();
                },
                pageId: pageId
            };
        case "android":
        case "droidloom":
            return {
                visible: true,
                icon: "󰀲",
                title: label,
                shortLabel: "Android",
                checked: root.droidloomRunning,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    if (root.droidloomService) root.droidloomService.toggle();
                    else root.droidloomRequested();
                },
                pageId: pageId
            };
        case "clipboard":
            return {
                visible: true,
                icon: "󰅌",
                title: label,
                shortLabel: "履歴",
                checked: false,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    root.closeRequested();
                    root.clipboardRequested();
                },
                pageId: pageId
            };
        case "refreshRate":
            return {
                visible: root.refreshRateVisible,
                icon: "󰑐",
                title: (root.displayModeService && root.displayModeService.currentHz > 0)
                    ? (root.displayModeService.currentHz + " Hz")
                    : label,
                shortLabel: (root.displayModeService && root.displayModeService.currentHz > 0)
                    ? (root.displayModeService.currentHz + "Hz")
                    : "Hz",
                checked: !!(root.displayModeService && root.displayModeService.currentHz >= 90),
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { if (root.displayModeService) root.displayModeService.cycleRefreshRate(); },
                pageId: pageId
            };
        case "chargeLimit":
            return {
                visible: root.chargeLimitVisible,
                icon: "󰂄",
                title: label,
                shortLabel: (root.chargeLimitService && root.chargeLimitService.enabled)
                    ? (root.chargeLimitService.backend === "conservation"
                        ? "保全"
                        : ((typeof root.chargeLimitService.currentLimit === "number" && root.chargeLimitService.currentLimit > 0)
                            ? (root.chargeLimitService.currentLimit + "%")
                            : "充電上限"))
                    : "充電上限",
                checked: !!(root.chargeLimitService && root.chargeLimitService.enabled),
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { if (root.chargeLimitService) root.chargeLimitService.toggle(); },
                pageId: pageId
            };
        case "convergence":
            return {
                visible: true,
                icon: "󰍹",
                title: label,
                shortLabel: root.convergenceAuto ? "自動接続" : "手動",
                checked: root.convergenceAuto,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    const next = !root.convergenceAuto;
                    if (root.convergenceService) root.convergenceService.setAutoSwitch(next);
                    else Config.setStateValue("convergence.autoSwitch", next);
                },
                pageId: pageId
            };
        case "navBarMode":
            return {
                visible: true,
                icon: "󰍜",
                title: label,
                shortLabel: root.threeButtonNav ? "3ボタン" : "ジェスチャー",
                checked: root.threeButtonNav,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() { Profile.setNavBarMode(root.threeButtonNav ? "gestures" : "buttons"); },
                pageId: pageId
            };
        case "osk":
            return {
                visible: true,
                icon: "󰌌",
                title: label,
                shortLabel: "OSK",
                checked: false,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    root.closeRequested();
                    if (root.oskAutoService && typeof root.oskAutoService.requestOskCommand === "function") {
                        root.oskAutoService.requestOskCommand("toggle");
                    } else {
                        CompositorAdapter.oskCommand("toggle");
                    }
                },
                pageId: pageId
            };
        case "autoOsk": {
            const enabled = root.oskAutoService
                ? root.oskAutoService.autoShowEnabled
                : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false);
            return {
                visible: true,
                icon: "󰌓",
                title: label,
                shortLabel: "自動OSK",
                checked: enabled,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    const next = !enabled;
                    if (root.oskAutoService) root.oskAutoService.setAutoShow(next);
                    else Config.setStateValue("tablet.osk.autoShow", next);
                },
                pageId: pageId
            };
        }
        case "recorder":
            return {
                visible: root.recorderEnabled,
                icon: "󰑋",
                title: label,
                shortLabel: root.recordingActive ? "録画中" : "録画",
                checked: root.recordingActive,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    root.closeRequested();
                    root.recorderToggleRequested();
                },
                pageId: pageId
            };
        case "caffeine": {
            const active = !!(root.idleService && root.idleService.inhibited);
            return {
                visible: true,
                icon: active ? "󰅶" : "󰛊",
                title: label,
                shortLabel: active ? "抑止中" : "スリープ抑止",
                checked: active,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: function() {
                    if (root.idleService) root.idleService.setInhibited(!active);
                },
                pageId: pageId
            };
        }
        case "powerProfile": {
            const svc = root.powerService;
            const rawKey = svc
                ? (svc.powerProfileKey !== undefined ? svc.powerProfileKey : svc.powerProfile)
                : 1;
            const idx = QuickSettingsLayoutModel.powerProfileIndex(rawKey);
            const profLabel = QuickSettingsLayoutModel.powerProfileLabelJa(rawKey);
            const steps = (svc && svc.hasPerformanceProfile === false) ? 2 : 3;
            return {
                visible: svc !== null,
                icon: idx === 0 ? "󰌪" : (idx === 2 ? "󰓅" : "󰾅"),
                title: label,
                shortLabel: profLabel,
                checked: idx === 2,
                stateSteps: steps,
                stateIndex: Math.min(steps - 1, idx),
                stateAccentColor: idx === 0 ? Theme.ok : (idx === 2 ? Theme.sparkAmber : Theme.chalkText),
                onToggle: function() {
                    if (root.powerService) root.powerService.cyclePowerProfile();
                },
                pageId: pageId
            };
        }
        default:
            return {
                visible: false,
                icon: "󰒓",
                title: label,
                shortLabel: label,
                checked: false,
                stateSteps: 0,
                stateIndex: -1,
                stateAccentColor: Theme.sparkAmber,
                onToggle: null,
                pageId: pageId
            };
        }
    }

    implicitWidth: 392
    implicitHeight: gridCol.implicitHeight

    component ConnectivityCell: Item {
        id: cell

        property string iconText: ""
        property string labelText: ""
        property bool checked: false
        property bool expandable: false
        property string toggleObjectName: ""
        property string expandObjectName: ""
        property string iconObjectName: ""

        signal toggled()
        signal expanded()
        signal longPressed()

        readonly property int expandSlotWidth: Math.min(Profile.isTablet ? 28 : 24, Math.max(20, width - 44))
        height: 64

        MouseArea {
            id: toggleArea
            objectName: cell.toggleObjectName
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: cell.expandable ? expandZone.left : parent.right
            hoverEnabled: !Profile.isTablet
            cursorShape: Qt.PointingHandCursor
            activeFocusOnTab: cell.visible && cell.enabled
            Accessible.role: Accessible.Button
            Accessible.name: String(cell.labelText || "")
            Accessible.checkable: true
            Accessible.checked: cell.checked
            Keys.onReturnPressed: function(event) { cell.toggled(); event.accepted = true; }
            Keys.onEnterPressed: function(event) { cell.toggled(); event.accepted = true; }
            Keys.onSpacePressed: function(event) { cell.toggled(); event.accepted = true; }
            onClicked: cell.toggled()
            onPressAndHold: {
                if (cell.expandable) cell.expanded();
                else cell.longPressed();
            }
        }

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, cell.width - cell.expandSlotWidth)
            spacing: 4

            ChamferSurface {
                id: iconBox
                objectName: cell.iconObjectName
                anchors.horizontalCenter: parent.horizontalCenter
                width: 40
                height: 40
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: toggleArea.pressed
                    ? (cell.checked ? Theme.chalkText : Theme.surfacePress)
                    : (cell.checked
                        ? Theme.chalkSurface
                        : ((!Profile.isTablet && toggleArea.containsMouse) ? Theme.surfaceHigh : Theme.flintWell))
                borderColor: toggleArea.activeFocus
                    ? Theme.focusRing
                    : (cell.checked ? Theme.chalkSurface : Theme.controlBorder)
                borderWidth: toggleArea.activeFocus ? 2 : Theme.borderWidth
                cornerNotch: cell.checked
                sparkColor: Theme.sparkAmber

                Text {
                    anchors.centerIn: parent
                    text: cell.iconText
                    color: cell.checked ? Theme.inkOnChalk : Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: 18
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 2
                height: 14
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: String(cell.labelText || "")
                color: cell.checked ? Theme.chalkText : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.4
                elide: Text.ElideRight
            }
        }

        Item {
            id: expandZone
            visible: cell.expandable
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: cell.expandSlotWidth

            Text {
                objectName: cell.expandObjectName ? (cell.expandObjectName + "Glyph") : ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: contentCol.y + iconBox.y + Math.round((iconBox.height - height) / 2)
                text: "󰅀"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 13
            }

            MouseArea {
                id: expandArea
                objectName: cell.expandObjectName
                anchors.fill: parent
                hoverEnabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
                activeFocusOnTab: cell.expandable && cell.visible && cell.enabled
                Accessible.role: Accessible.Button
                Accessible.name: String(cell.labelText || "") + " の詳細"
                Keys.onReturnPressed: function(event) { cell.expanded(); event.accepted = true; }
                Keys.onEnterPressed: function(event) { cell.expanded(); event.accepted = true; }
                Keys.onSpacePressed: function(event) { cell.expanded(); event.accepted = true; }
                onClicked: cell.expanded()
            }

            Rectangle {
                anchors.fill: parent
                visible: expandArea.activeFocus
                color: "transparent"
                border.width: 2
                border.color: Theme.focusRing
            }
        }
    }

    component SquareTile: ChamferSurface {
        id: sqTile

        property string iconText: ""
        property string labelText: ""
        property bool checked: false
        property int stateSteps: 0
        property int stateIndex: -1
        property color stateAccentColor: Theme.sparkAmber

        signal tapped()
        signal longPressed()

        readonly property bool _hasMultiState: sqTile.stateSteps > 1 && sqTile.stateIndex >= 0

        activeFocusOnTab: sqTile.enabled && sqTile.visible
        Accessible.role: Accessible.Button
        Accessible.name: String(sqTile.labelText || "")
        Accessible.checkable: true
        Accessible.checked: sqTile.checked

        Keys.onReturnPressed: function(event) { sqTile.tapped(); event.accepted = true; }
        Keys.onEnterPressed: function(event) { sqTile.tapped(); event.accepted = true; }
        Keys.onSpacePressed: function(event) { sqTile.tapped(); event.accepted = true; }

        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: sqTap.pressed
            ? Theme.surfacePress
            : (sqTile.checked
                ? Theme.chalkSurface
                : ((!Profile.isTablet && sqHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate))
        borderColor: sqTile.activeFocus
            ? Theme.focusRing
            : (sqTile.checked ? Theme.chalkSurface : Theme.controlBorder)
        borderWidth: sqTile.activeFocus ? 2 : Theme.borderWidth
        cornerNotch: sqTile.checked || (sqTile._hasMultiState && sqTile.stateIndex >= sqTile.stateSteps - 1)
        sparkColor: sqTile.stateAccentColor

        Column {
            anchors.centerIn: parent
            spacing: 4

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: sqTile.iconText
                color: sqTile.checked
                    ? Theme.inkOnChalk
                    : (sqTile._hasMultiState ? sqTile.stateAccentColor : Theme.chalkText)
                font.family: Theme.fontMono
                font.pixelSize: 20
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, sqTile.width - 10)
                horizontalAlignment: Text.AlignHCenter
                text: String(sqTile.labelText || "")
                color: sqTile.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Row {
                visible: sqTile._hasMultiState
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 3

                Repeater {
                    model: sqTile._hasMultiState ? sqTile.stateSteps : 0

                    Rectangle {
                        required property int index
                        readonly property bool lit: index <= sqTile.stateIndex
                        width: 10
                        height: 3
                        radius: 0
                        color: lit
                            ? (sqTile.checked ? Theme.inkOnChalk : sqTile.stateAccentColor)
                            : (sqTile.checked
                                ? Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.48)
                                : Qt.rgba(Theme.flintTextMuted.r, Theme.flintTextMuted.g, Theme.flintTextMuted.b, 0.78))
                    }
                }
            }
        }

        HoverHandler {
            id: sqHover
            enabled: !Profile.isTablet
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: sqTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: sqTile.tapped()
            onLongPressed: sqTile.longPressed()
        }
    }

    component StripIconButton: ChamferSurface {
        id: stripBtn

        property string iconText: ""
        property string labelText: ""
        property string accessibleLabel: ""
        property bool checked: false
        property int stateSteps: 0
        property int stateIndex: -1
        property color stateAccentColor: Theme.sparkAmber

        signal tapped()
        signal longPressed()

        readonly property bool _hasMultiState: stripBtn.stateSteps > 1 && stripBtn.stateIndex >= 0

        width: Math.max(56, btnCol.implicitWidth + 12)
        height: 56
        activeFocusOnTab: stripBtn.enabled && stripBtn.visible
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: stripTap.pressed
            ? Theme.surfacePress
            : (stripBtn.checked ? Theme.chalkSurface : Theme.flintWell)
        borderColor: stripBtn.activeFocus
            ? Theme.focusRing
            : (stripBtn.checked ? Theme.chalkSurface : Theme.controlBorder)
        borderWidth: stripBtn.activeFocus ? 2 : Theme.borderWidth
        cornerNotch: stripBtn.checked || (stripBtn._hasMultiState && stripBtn.stateIndex >= stripBtn.stateSteps - 1)
        sparkColor: stripBtn.stateAccentColor

        Accessible.role: Accessible.Button
        Accessible.name: stripBtn.accessibleLabel
        Accessible.checkable: true
        Accessible.checked: stripBtn.checked

        Keys.onReturnPressed: function(event) { stripBtn.tapped(); event.accepted = true; }
        Keys.onEnterPressed: function(event) { stripBtn.tapped(); event.accepted = true; }
        Keys.onSpacePressed: function(event) { stripBtn.tapped(); event.accepted = true; }

        Column {
            id: btnCol
            anchors.centerIn: parent
            anchors.verticalCenterOffset: stripBtn._hasMultiState ? -2 : 0
            spacing: 2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: stripBtn.iconText
                color: stripBtn.checked
                    ? Theme.inkOnChalk
                    : (stripBtn._hasMultiState ? stripBtn.stateAccentColor : Theme.chalkText)
                font.family: Theme.fontMono
                font.pixelSize: 18
            }

            Text {
                visible: stripBtn.labelText.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: stripBtn.labelText
                color: stripBtn.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(9)
                font.weight: Font.Medium
                maximumLineCount: 1
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 72)
                horizontalAlignment: Text.AlignHCenter
            }
        }

        Row {
            visible: stripBtn._hasMultiState
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            spacing: 2

            Repeater {
                model: stripBtn._hasMultiState ? stripBtn.stateSteps : 0

                Rectangle {
                    required property int index
                    readonly property bool lit: index <= stripBtn.stateIndex
                    width: 8
                    height: 3
                    radius: 0
                    color: lit
                        ? (stripBtn.checked ? Theme.inkOnChalk : stripBtn.stateAccentColor)
                        : (stripBtn.checked
                            ? Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.48)
                            : Qt.rgba(Theme.flintTextMuted.r, Theme.flintTextMuted.g, Theme.flintTextMuted.b, 0.78))
                }
            }
        }

        HoverHandler {
            enabled: !Profile.isTablet
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: stripTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: stripBtn.tapped()
            onLongPressed: stripBtn.longPressed()
        }
    }

    Column {
        id: gridCol
        width: parent.width
        spacing: root.moduleGap

        // Row 1: 2x2 Connectivity Module + Media Card
        Row {
            width: parent.width
            spacing: root.moduleGap

            ChamferSurface {
                id: connModule
                objectName: "ipadosConnModule"
                width: root.colWidth
                height: 152
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferMd
                fillColor: Theme.flintPlate
                borderColor: Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                insetHairline: true

                Grid {
                    id: connGrid
                    anchors.centerIn: parent
                    columns: 2
                    columnSpacing: 6
                    rowSpacing: 8

                    readonly property int cellW: Math.max(60, Math.floor((connModule.width - 16 - columnSpacing) / 2))
                    readonly property int cellH: Math.max(56, Math.floor((connModule.height - 16 - rowSpacing) / 2))
                    width: cellW * 2 + columnSpacing
                    height: cellH * 2 + rowSpacing

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosWifiIcon"
                        toggleObjectName: "ipadosWifiBtn"
                        expandObjectName: "ipadosWifiExpandBtn"
                        iconText: root.networkService ? root.networkService.iconText : "󰤨"
                        labelText: "Wi-Fi"
                        checked: root.wifiEnabled
                        expandable: true
                        onToggled: if (root.networkService) root.networkService.setWifiEnabled(!root.wifiEnabled)
                        onExpanded: root.expandDrawerRequested("wifi")
                        onLongPressed: root.openSettingsPageRequested("network")
                    }

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosBtIcon"
                        toggleObjectName: "ipadosBtBtn"
                        expandObjectName: "ipadosBtExpandBtn"
                        iconText: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                        labelText: "BT"
                        checked: root.btEnabled
                        expandable: true
                        onToggled: if (root.bluetoothService) root.bluetoothService.setEnabled(!root.btEnabled)
                        onExpanded: root.expandDrawerRequested("bluetooth")
                        onLongPressed: root.openSettingsPageRequested("network")
                    }

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosTailscaleIcon"
                        toggleObjectName: "ipadosTailscaleBtn"
                        expandObjectName: "ipadosTailscaleExpandBtn"
                        iconText: "󰖂"
                        labelText: "VPN"
                        checked: root.tailscaleConnected
                        expandable: true
                        onToggled: root.tailscaleToggleRequested()
                        onExpanded: root.tailscaleRequested()
                        onLongPressed: root.openSettingsPageRequested("network")
                    }

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosDndIcon"
                        toggleObjectName: "ipadosDndBtn"
                        iconText: root.dndEnabled ? "󰂛" : "󰂚"
                        labelText: "おやすみ"
                        checked: root.dndEnabled
                        expandable: false
                        onToggled: {
                            const next = !root.dndEnabled;
                            if (root.notificationService) root.notificationService.setDnd(next);
                            else Config.setStateValue("notifications.dnd", next);
                        }
                        onLongPressed: root.openSettingsPageRequested("audio")
                    }
                }
            }

            ChamferSurface {
                id: mediaCard
                objectName: "ipadosMediaCard"
                width: root.rightColWidth
                height: 152
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferMd
                fillColor: Theme.flintPlate
                borderColor: Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                insetHairline: true
                topSparkActive: !!(root.mprisService && root.mprisService.isPlaying)
                sparkColor: Theme.sparkAmber

                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    Row {
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            width: 40
                            height: 40
                            radius: 0
                            color: root.hasMediaPlayer ? Theme.flintWell : Theme.flintBase
                            border.width: Theme.borderWidth
                            border.color: (root.mprisService && root.mprisService.isPlaying) ? Theme.sparkAmber : Theme.hairlineOuter
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: 1
                                source: (root.mprisService && root.mprisService.trackArtUrl)
                                    ? String(root.mprisService.trackArtUrl)
                                    : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: root.hasMediaPlayer && status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !(root.hasMediaPlayer && root.mprisService && root.mprisService.trackArtUrl && String(root.mprisService.trackArtUrl).length > 0)
                                text: "󰎈"
                                color: root.hasMediaPlayer ? Theme.sparkAmber : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 16
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(40, parent.width - 50)
                            spacing: 2

                            Text {
                                width: parent.width
                                text: root.hasMediaPlayer
                                    ? ((root.mprisService && root.mprisService.trackTitle && String(root.mprisService.trackTitle).length > 0)
                                        ? String(root.mprisService.trackTitle)
                                        : ((root.mprisService && root.mprisService.identity) ? String(root.mprisService.identity) : "再生中"))
                                    : "メディアなし"
                                color: root.hasMediaPlayer ? Theme.chalkText : Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(13)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: root.hasMediaPlayer && root.mprisService
                                    ? String(root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                    : "待機中"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(10)
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: 1
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        IconButton {
                            objectName: "ipadosMediaPrev"
                            iconText: "󰒮"
                            variant: "tonal"
                            buttonSize: Profile.isTablet ? 48 : 40
                            radius: Theme.chamferSm
                            enabled: root.hasMediaPlayer
                            opacity: root.hasMediaPlayer ? 1.0 : 0.45
                            accessibleLabel: "前の曲"
                            onClicked: if (root.mprisService) root.mprisService.previous()
                        }

                        IconButton {
                            objectName: "ipadosMediaPlayPause"
                            iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                            variant: root.hasMediaPlayer ? "accent" : "tonal"
                            buttonSize: Profile.isTablet ? 48 : 40
                            radius: Theme.chamferSm
                            enabled: root.hasMediaPlayer
                            opacity: root.hasMediaPlayer ? 1.0 : 0.45
                            accessibleLabel: "再生 / 一時停止"
                            onClicked: if (root.mprisService) root.mprisService.togglePlaying()
                        }

                        IconButton {
                            objectName: "ipadosMediaNext"
                            iconText: "󰒭"
                            variant: "tonal"
                            buttonSize: Profile.isTablet ? 48 : 40
                            radius: Theme.chamferSm
                            enabled: root.hasMediaPlayer
                            opacity: root.hasMediaPlayer ? 1.0 : 0.45
                            accessibleLabel: "次の曲"
                            onClicked: if (root.mprisService) root.mprisService.next()
                        }
                    }
                }
            }
        }

        // Row 2: 2x2 Square Quick Tiles (with dynamic actionable slot 2) + Brightness/Volume Sliders & Mute/Mixer
        Row {
            width: parent.width
            spacing: root.moduleGap

            Grid {
                id: squareGrid
                objectName: "ipadosSquareTiles"
                width: root.colWidth
                height: 152
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                readonly property int tileW: Math.max(60, Math.floor((width - columnSpacing) / 2))
                readonly property int tileH: Math.max(60, Math.floor((height - rowSpacing) / 2))
                readonly property var slot2Meta: root._tileMeta(root.slot2Tile)

                SquareTile {
                    objectName: "ipadosRotationLockTile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: root.rotationLocked ? "󰌾" : "󰑓"
                    labelText: root.rotationLocked ? "ロック中" : "回転"
                    checked: root.rotationLocked
                    onTapped: {
                        const next = !root.rotationLocked;
                        if (root.sensorService) root.sensorService.setRotationLocked(next);
                        else Config.setStateValue("tablet.autoRotate", !next);
                    }
                    onLongPressed: root.openSettingsPageRequested("tablet")
                }

                SquareTile {
                    objectName: "ipadosNightlightTile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: "󰖔"
                    labelText: (root.nightlightEnabled && root.nightlightForce)
                        ? ("常時 " + root.nightTempValue + "K")
                        : "ナイト"
                    checked: root.nightlightEnabled
                    onTapped: Config.setStateValue("nightlight.enabled", !root.nightlightEnabled)
                    onLongPressed: root.openSettingsPageRequested("display")
                }

                SquareTile {
                    id: slot2Square
                    objectName: "ipadosSlot2Tile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: String(squareGrid.slot2Meta.icon || "󰒓")
                    labelText: String(squareGrid.slot2Meta.shortLabel || squareGrid.slot2Meta.title || "")
                    checked: !!squareGrid.slot2Meta.checked
                    stateSteps: Number(squareGrid.slot2Meta.stateSteps || 0)
                    stateIndex: Number(squareGrid.slot2Meta.stateIndex !== undefined ? squareGrid.slot2Meta.stateIndex : -1)
                    stateAccentColor: squareGrid.slot2Meta.stateAccentColor || Theme.sparkAmber
                    Accessible.role: Accessible.Button
                    Accessible.name: String(squareGrid.slot2Meta.title || "")
                    onTapped: {
                        if (squareGrid.slot2Meta && typeof squareGrid.slot2Meta.onToggle === "function") {
                            squareGrid.slot2Meta.onToggle();
                        }
                    }
                    onLongPressed: {
                        if (squareGrid.slot2Meta && squareGrid.slot2Meta.pageId) {
                            root.openSettingsPageRequested(squareGrid.slot2Meta.pageId);
                        }
                    }
                }

                SquareTile {
                    objectName: "ipadosWindowedTile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: "󰕮"
                    labelText: "ウィンドウ"
                    checked: Profile.isTabletWindowed
                    onTapped: Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed")
                    onLongPressed: root.openSettingsPageRequested("tablet")
                }
            }

            Row {
                id: sliderRow
                objectName: "ipadosSliderRow"
                width: root.rightColWidth
                height: 152
                spacing: root.sliderGap

                // Brightness vertical slider + readout base
                Column {
                    width: root.sliderWidth
                    height: 152
                    spacing: 4

                    ChannelSlider {
                        id: brightnessSlider
                        objectName: "ipadosBrightnessSlider"
                        orientation: Qt.Vertical
                        width: root.sliderWidth
                        height: 100
                        cornerChamfer: Theme.chamferMd
                        interactive: root.brightnessService !== null
                        value: root._brightnessVal
                        onMoved: function(v) {
                            if (root.brightnessService) root.brightnessService.setBrightness(v);
                        }
                    }

                    ChamferSurface {
                        width: root.sliderWidth
                        height: 48
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: Theme.flintWell
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰃠"
                                color: Theme.sparkAmber
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Math.round(root._brightnessVal * 100) + "%"
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }

                // Volume vertical slider (with overdrive 100% notch) + dedicated >=48px mute button
                Column {
                    width: root.sliderWidth
                    height: 152
                    spacing: 4

                    ChannelSlider {
                        id: volumeSlider
                        objectName: "ipadosVolumeSlider"
                        orientation: Qt.Vertical
                        width: root.sliderWidth
                        height: 100
                        cornerChamfer: Theme.chamferMd
                        from: 0.0
                        to: root._maxVolume
                        value: root._volumeVal
                        markerRatio: root._overdriveActive ? (1.0 / root._maxVolume) : -1.0
                        mutedStyle: root._audioMuted
                        interactive: root.audioService !== null
                        onMoved: function(v) {
                            if (root.audioService) root.audioService.setVolume(v);
                        }
                    }

                    ChamferSurface {
                        id: volumeMuteBtn
                        objectName: "ipadosVolumeMuteBtn"
                        width: root.sliderWidth
                        height: 48
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: volMuteTap.pressed
                            ? Theme.surfacePress
                            : (root._audioMuted ? Theme.dangerBg : Theme.flintPlate)
                        borderColor: volumeMuteBtn.activeFocus
                            ? Theme.focusRing
                            : (root._audioMuted ? Theme.dangerOxide : Theme.controlBorder)
                        borderWidth: volumeMuteBtn.activeFocus ? 2 : Theme.borderWidth

                        Accessible.role: Accessible.Button
                        Accessible.name: root._audioMuted ? "ミュート解除" : "ミュート"
                        Accessible.checkable: true
                        Accessible.checked: root._audioMuted

                        Keys.onReturnPressed: function(event) { if (root.audioService) root.audioService.toggleMute(); event.accepted = true; }
                        Keys.onEnterPressed: function(event) { if (root.audioService) root.audioService.toggleMute(); event.accepted = true; }
                        Keys.onSpacePressed: function(event) { if (root.audioService) root.audioService.toggleMute(); event.accepted = true; }

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root._audioMuted ? "󰝟" : "󰕾"
                                color: root._audioMuted
                                    ? Theme.dangerOxide
                                    : (root._volumeOver100 ? Theme.sparkAmber : Theme.chalkText)
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root._audioMuted
                                    ? "ミュート"
                                    : MixerModel.formatPercentWithCap(root._volumeVal, root._maxVolume)
                                color: root._audioMuted
                                    ? Theme.dangerOxide
                                    : (root._volumeOver100 ? Theme.sparkAmber : Theme.chalkText)
                                font.family: root._audioMuted ? Theme.fontSans : Theme.fontMono
                                font.pixelSize: Theme.px(root._audioMuted ? 9 : 10)
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        TapHandler {
                            id: volMuteTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: if (root.audioService) root.audioService.toggleMute()
                        }
                    }
                }

                // Mixer toggle (tap: inline mixer; long-press: audio sub-view)
                ChamferSurface {
                    id: mixerToggleBtn
                    objectName: "ipadosMixerToggleBtn"
                    width: root.mixerBtnWidth
                    height: 152
                    activeFocusOnTab: enabled && visible
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferMd
                    fillColor: mixerTap.pressed
                        ? Theme.surfacePress
                        : (root.mixerExpanded ? Theme.chalkSurface : Theme.flintPlate)
                    borderColor: mixerToggleBtn.activeFocus
                        ? Theme.focusRing
                        : (root.mixerExpanded ? Theme.chalkSurface : Theme.controlBorder)
                    borderWidth: mixerToggleBtn.activeFocus ? 2 : Theme.borderWidth
                    cornerNotch: root.mixerExpanded
                    sparkColor: Theme.sparkAmber

                    Accessible.role: Accessible.Button
                    Accessible.name: "オーディオミキサー"
                    Accessible.checkable: true
                    Accessible.checked: root.mixerExpanded

                    Keys.onReturnPressed: function(event) { root.mixerToggleRequested(); event.accepted = true; }
                    Keys.onEnterPressed: function(event) { root.mixerToggleRequested(); event.accepted = true; }
                    Keys.onSpacePressed: function(event) { root.mixerToggleRequested(); event.accepted = true; }

                    Column {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰓃"
                            color: root.mixerExpanded ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: 16
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.mixerExpanded ? "󰅃" : "󰅀"
                            color: root.mixerExpanded ? Theme.inkOnChalk : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                        }
                    }

                    InlayBadge {
                        visible: root.streamCount > 0
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 5
                        anchors.rightMargin: 5
                        text: String(root.streamCount)
                        active: !root.mixerExpanded
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        horizontalPadding: 4
                        verticalPadding: 1
                        fontPixelSize: Theme.px(9)
                        inactiveFillColor: Theme.flintWell
                        inactiveTextColor: Theme.sparkAmber
                        borderColor: Theme.sparkAmber
                    }

                    TapHandler {
                        id: mixerTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.mixerToggleRequested()
                        onLongPressed: root.expandDrawerRequested("audio")
                    }
                }
            }
        }

        // Row 3: Data-driven overflow-safe horizontal elastic tile strip (labeled 56x56 cells)
        ChamferSurface {
            objectName: "ipadosTileStrip"
            visible: root.stripTiles.length > 0
            width: parent.width
            height: 68
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintPlate
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Flickable {
                id: stripFlick
                objectName: "ipadosStripFlick"
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: stripOverflowCue.visible ? 22 : 6
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                contentWidth: Math.max(width, stripRow.implicitWidth)
                contentHeight: height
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

                Row {
                    id: stripRow
                    x: Math.max(0, Math.round((stripFlick.width - implicitWidth) / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Repeater {
                        model: root.stripTiles

                        delegate: StripIconButton {
                            required property var modelData
                            readonly property string tileId: String(modelData.id || "")
                            readonly property var meta: root._tileMeta(modelData)

                            objectName: modelData.isCustom
                                ? ("ipadosStrip_custom_" + String(modelData.customName || ""))
                                : ("ipadosStrip_" + tileId)
                            visible: !!meta.visible
                            iconText: String(meta.icon || "󰒓")
                            labelText: String(meta.shortLabel || meta.title || tileId)
                            accessibleLabel: String(meta.title || tileId)
                            checked: !!meta.checked
                            stateSteps: Number(meta.stateSteps || 0)
                            stateIndex: Number(meta.stateIndex !== undefined ? meta.stateIndex : -1)
                            stateAccentColor: meta.stateAccentColor || Theme.sparkAmber
                            onTapped: {
                                if (meta && typeof meta.onToggle === "function") {
                                    meta.onToggle();
                                }
                            }
                            onLongPressed: {
                                if (meta && meta.pageId) {
                                    root.openSettingsPageRequested(meta.pageId);
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: stripOverflowCue
                objectName: "ipadosStripOverflowCue"
                visible: stripRow.implicitWidth > (parent.width - 12) && (stripFlick.contentX + stripFlick.width < stripFlick.contentWidth - 2)
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 1
                width: 18
                color: Theme.flintBase

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: Theme.hairlineOuter
                }

                Text {
                    anchors.centerIn: parent
                    text: "›"
                    color: Theme.sparkAmber
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(14)
                    font.weight: Font.Bold
                }
            }
        }
    }
}
