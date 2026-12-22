pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../core/SettingsModel.js" as SettingsModel
import "../../components"

// Category 7: Power & Battery, Idle & Caffeine, Nix Override Inspector & MANAGED BY NIX summary.
// Also exposes Capture settings on PC/desktop so non-tablet hosts can always configure Capture.
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    property int _cfgRev: 0
    property bool _confirmResetAll: false

    Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
        }
    }

    readonly property var powerSvc: (ctx && ctx.powerService) ? ctx.powerService : null
    readonly property var chargeLimitSvc: (ctx && ctx.chargeLimitService) ? ctx.chargeLimitService : null
    readonly property var idleSvc: (ctx && ctx.idleService) ? ctx.idleService : null
    readonly property var caldavSvc: (ctx && ctx.caldavService) ? ctx.caldavService : null
    readonly property bool isTabletContext: Profile.isTabletDevice || Profile.isTablet

    readonly property var overrideEntries: {
        void root._cfgRev;
        const raw = Config.listSettingOverrides();
        return ListUtil.isListLike(raw) ? ListUtil.toArray(raw) : [];
    }

    readonly property string batteryStateLabel: {
        if (!root.powerSvc || !root.powerSvc.hasBattery) return "";
        if (root.powerSvc.isFullyCharged) return "満充電";
        if (root.powerSvc.isCharging) {
            const toFull = QuickSettingsLayoutModel.formatDurationJa(root.powerSvc.timeToFull);
            return toFull ? ("充電中 · 満充電まで約" + toFull) : "充電中";
        }
        const toEmpty = QuickSettingsLayoutModel.formatDurationJa(root.powerSvc.timeToEmpty);
        return toEmpty ? ("バッテリー駆動 · 残り約" + toEmpty) : "バッテリー駆動";
    }

    readonly property var powerProfileOptions: (root.powerSvc && root.powerSvc.hasPerformanceProfile === false)
        ? [
            { value: "saver", label: "省電力" },
            { value: "balanced", label: "バランス" }
        ]
        : [
            { value: "saver", label: "省電力" },
            { value: "balanced", label: "バランス" },
            { value: "performance", label: "高性能" }
        ]

    readonly property string currentPowerProfileKey: {
        if (!root.powerSvc) return "balanced";
        if (typeof root.powerSvc.powerProfileKey === "string" && root.powerSvc.powerProfileKey.length > 0) {
            return root.powerSvc.powerProfileKey;
        }
        const idx = QuickSettingsLayoutModel.powerProfileIndex(root.powerSvc.powerProfile);
        return idx === 0 ? "saver" : (idx === 2 ? "performance" : "balanced");
    }

    readonly property var idleTimeoutOptions: [
        { value: 60, label: "1分" },
        { value: 120, label: "2分" },
        { value: 300, label: "5分" },
        { value: 600, label: "10分" },
        { value: 900, label: "15分" },
        { value: 1800, label: "30分" },
        { value: 0, label: "オフ" }
    ]

    readonly property int lockAfterSec: (Config.idle && typeof Config.idle.lockAfterSec === "number")
        ? Math.round(Config.idle.lockAfterSec)
        : 600
    readonly property int screenOffAfterSec: (Config.idle && typeof Config.idle.screenOffAfterSec === "number")
        ? Math.round(Config.idle.screenOffAfterSec)
        : 660
    readonly property int suspendAfterSec: (Config.idle && typeof Config.idle.suspendAfterSec === "number")
        ? Math.round(Config.idle.suspendAfterSec)
        : 0
    readonly property bool suspendOnAc: !(Config.idle && Config.idle.suspendOnAc === false)

    readonly property bool caldavEnabled: !!(Config.integrations && Config.integrations.caldav && Config.integrations.caldav.enabled)
    readonly property int caldavSourceCount: (Config.integrations && Config.integrations.caldav && ListUtil.isListLike(Config.integrations.caldav.sources))
        ? ListUtil.toArray(Config.integrations.caldav.sources).length
        : 0
    readonly property bool canSyncCaldav: !!(root.caldavSvc && root.caldavEnabled && root.caldavSourceCount > 0 && !root.caldavSvc.refreshing)

    readonly property string wallpaperMode: (Config.wallpaper && typeof Config.wallpaper.mode === "string" && Config.wallpaper.mode.length > 0)
        ? String(Config.wallpaper.mode)
        : "external"

    function _formatSecondsLabel(val) {
        const n = Number(val);
        if (!isFinite(n) || n <= 0) return "オフ";
        const sec = Math.round(n);
        if (sec % 60 === 0) return (sec / 60) + "分";
        return sec + "秒";
    }

    onOverrideEntriesChanged: {
        if (root.overrideEntries.length === 0 && root._confirmResetAll) {
            root._confirmResetAll = false;
        }
    }

    spacing: 16

    // ==================== POWER & BATTERY ====================
    SettingSection {
        width: parent.width
        title: "POWER & BATTERY"

        SettingRow {
            visible: root.powerSvc !== null
            configKey: "tablet.power.powerProfile"
            label: "電源プロファイル"
            description: "消費電力とパフォーマンスのバランスを切り替えます"
            stacked: true
            highlighted: root.highlightItemId === "system.powerProfile"
            valueFormatter: function(val) {
                const k = (val === null || val === undefined) ? "" : String(val).trim().toLowerCase();
                if (k === "saver") return "省電力";
                if (k === "balanced") return "バランス";
                if (k === "performance") return "高性能";
                return "既定 (システム)";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.currentPowerProfileKey
                options: root.powerProfileOptions
                onSelected: function(v) {
                    if (!root.powerSvc) return;
                    if (typeof root.powerSvc.setPowerProfileByKey === "function") {
                        root.powerSvc.setPowerProfileByKey(String(v));
                    } else {
                        const map = { saver: 0, balanced: 1, performance: 2 };
                        root.powerSvc.setPowerProfile(map[String(v)] !== undefined ? map[String(v)] : 1);
                    }
                }
            }
        }

        SettingRow {
            visible: !!(root.powerSvc && root.powerSvc.hasBattery)
            label: "バッテリー状態"
            description: root.batteryStateLabel

            Row {
                spacing: 8

                SegmentedMeter {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    height: 8
                    segments: 5
                    gap: 2
                    value: root.powerSvc ? Math.max(0, Math.min(1, Number(root.powerSvc.percentage || 0) / 100.0)) : 0
                    low: !!(root.powerSvc && Number(root.powerSvc.percentage || 0) <= 15 && !root.powerSvc.isCharging)
                    fillColor: (root.powerSvc && root.powerSvc.isCharging) ? Theme.sparkAmber : Theme.chalkSurface
                    lowColor: Theme.dangerOxide
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.powerSvc ? (root.powerSvc.percentage + "%") : "N/A"
                    color: (root.powerSvc && root.powerSvc.isCharging) ? Theme.sparkAmber : Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                }
            }
        }

        SettingRow {
            visible: !!(root.chargeLimitSvc && root.chargeLimitSvc.supported)
            label: "充電上限 / 保全モード"
            description: {
                if (!root.chargeLimitSvc) return "";
                let text = "現在: " + root.chargeLimitSvc.tileSubtitle + " (" + root.chargeLimitSvc.backend + ")";
                if (!root.chargeLimitSvc.writable) {
                    text += "（書込権限なし）";
                }
                const err = root.chargeLimitSvc.lastError ? String(root.chargeLimitSvc.lastError) : "";
                if (err.length > 0) {
                    text += " · エラー: " + err;
                }
                return text;
            }
            highlighted: root.highlightItemId === "system.chargeLimit"

            SettingToggle {
                enabledToggle: !!(root.chargeLimitSvc && root.chargeLimitSvc.writable)
                checked: !!(root.chargeLimitSvc && root.chargeLimitSvc.enabled)
                onToggled: function(nextOn) {
                    if (root.chargeLimitSvc && typeof root.chargeLimitSvc.setEnabled === "function") {
                        root.chargeLimitSvc.setEnabled(nextOn);
                    }
                }
            }
        }

        SettingRow {
            visible: !!(root.chargeLimitSvc && root.chargeLimitSvc.supported)
            configKey: "tablet.power.chargeLimitPercent"
            label: "充電上限の閾値"
            description: "バッテリー劣化を抑えるための充電停止レベル"
            stacked: true
            highlighted: root.highlightItemId === "system.chargeLimit"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n) + "%") : "80%";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: root.chargeLimitSvc ? root.chargeLimitSvc.targetLimit : 80
                options: [
                    { value: 75, label: "75%" },
                    { value: 80, label: "80%" },
                    { value: 85, label: "85%" },
                    { value: 90, label: "90%" }
                ]
                onSelected: function(v) {
                    if (root.chargeLimitSvc && typeof root.chargeLimitSvc.setLimit === "function") {
                        root.chargeLimitSvc.setLimit(Number(v));
                    } else {
                        Config.setStateValue("tablet.power.chargeLimitPercent", Number(v));
                    }
                }
            }
        }
    }

    // ==================== IDLE & CAFFEINE ====================
    SettingSection {
        width: parent.width
        title: "IDLE & CAFFEINE"
        badgeText: (root.idleSvc && root.idleSvc.inhibited) ? "抑止中" : ""
        badgeAmber: !!(root.idleSvc && root.idleSvc.inhibited)

        SettingRow {
            objectName: "systemCaffeineRow"
            label: "Caffeine (スリープ抑止)"
            description: (root.idleSvc && root.idleSvc.inhibited)
                ? "現在アクティブ: 自動ロック・画面オフ・サスペンドを抑止しています"
                : "オンの間、無操作によるロックやスリープを一時的に無効化します"
            highlighted: root.highlightItemId === "system.caffeine"

            SettingToggle {
                enabledToggle: root.idleSvc !== null
                checked: !!(root.idleSvc && root.idleSvc.inhibited)
                onToggled: function(nextOn) {
                    if (!root.idleSvc) return;
                    if (typeof root.idleSvc.setInhibited === "function") {
                        root.idleSvc.setInhibited(nextOn);
                    } else if (typeof root.idleSvc.toggleInhibit === "function") {
                        root.idleSvc.toggleInhibit();
                    }
                }
            }
        }

        SettingRow {
            configKey: "idle.lockAfterSec"
            label: "自動ロックまでの時間"
            description: "現在: " + root._formatSecondsLabel(root.lockAfterSec)
            stacked: true
            highlighted: root.highlightItemId === "idle.lockAfterSec"
            valueFormatter: function(val) {
                return root._formatSecondsLabel(val);
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.lockAfterSec
                options: root.idleTimeoutOptions
                onSelected: function(v) {
                    Config.setStateValue("idle.lockAfterSec", Number(v));
                }
            }
        }

        SettingRow {
            configKey: "idle.screenOffAfterSec"
            label: "画面オフまでの時間 (DPMS)"
            description: "現在: " + root._formatSecondsLabel(root.screenOffAfterSec)
            stacked: true
            highlighted: root.highlightItemId === "idle.screenOffAfterSec"
            valueFormatter: function(val) {
                return root._formatSecondsLabel(val);
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.screenOffAfterSec
                options: root.idleTimeoutOptions
                onSelected: function(v) {
                    Config.setStateValue("idle.screenOffAfterSec", Number(v));
                }
            }
        }

        SettingRow {
            configKey: "idle.suspendAfterSec"
            label: "自動サスペンドまでの時間"
            description: "現在: " + root._formatSecondsLabel(root.suspendAfterSec)
            stacked: true
            highlighted: root.highlightItemId === "idle.suspendAfterSec"
            valueFormatter: function(val) {
                return root._formatSecondsLabel(val);
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.suspendAfterSec
                options: root.idleTimeoutOptions
                onSelected: function(v) {
                    Config.setStateValue("idle.suspendAfterSec", Number(v));
                }
            }
        }

        SettingRow {
            configKey: "idle.suspendOnAc"
            label: "AC 電源接続時の自動サスペンド"
            description: "オフにすると充電中はアイドルサスペンドを実行しません"
            highlighted: root.highlightItemId === "idle.suspendOnAc"

            SettingToggle {
                checked: root.suspendOnAc
                onToggled: function(nextOn) {
                    Config.setStateValue("idle.suspendOnAc", !!nextOn);
                }
            }
        }
    }

    // ==================== CAPTURE (PC ONLY; TABLET HOSTS IT ON TABLET PAGE) ====================
    CaptureSection {
        visible: !root.isTabletContext
        width: parent.width
        highlightItemId: root.highlightItemId
    }

    // ==================== NIX & OVERRIDE INSPECTOR ====================
    SettingSection {
        width: parent.width
        title: "RUNTIME OVERRIDES"
        badgeText: root.overrideEntries.length > 0 ? (root.overrideEntries.length + " OVERRIDES") : "CLEAN"
        badgeAmber: root.overrideEntries.length > 0

        Text {
            visible: root.overrideEntries.length === 0
            width: parent.width
            text: "実行時オーバーライドはありません（すべて Nix 既定値で動作中）"
            color: Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.Wrap
        }

        Column {
            visible: root.overrideEntries.length > 0
            width: parent.width
            spacing: 6

            Repeater {
                model: root.overrideEntries

                delegate: Rectangle {
                    id: ovRow
                    required property var modelData
                    readonly property string keyText: String(ovRow.modelData.key || "")
                    readonly property string curText: SettingsModel.formatValue(ovRow.modelData.value, Config.locale)
                    readonly property string nixText: SettingsModel.formatValue(ovRow.modelData.nixValue, Config.locale)
                    readonly property int _padLeft: 10
                    readonly property int _padRight: 8
                    readonly property int _padV: 8
                    readonly property int _colGap: 8
                    readonly property real _innerWidth: Math.max(0, ovRow.width - ovRow._padLeft - ovRow._padRight)
                    readonly property real _resetWidth: ovResetBadge.implicitWidth
                    readonly property real _resetHeight: Math.max(Profile.isTablet ? 48 : 26, ovResetBadge.implicitHeight)
                    readonly property bool isStacked: ovRow.width > 0 && ovRow.width < 360
                    readonly property real _infoWidth: ovRow.isStacked
                        ? ovRow._innerWidth
                        : Math.max(0, ovRow._innerWidth - ovRow._resetWidth - ovRow._colGap)

                    objectName: "overrideInspectorRow_" + ovRow.keyText
                    width: parent ? parent.width : 600
                    implicitHeight: Math.max(
                        Profile.isTablet ? 52 : 42,
                        ovRow.isStacked
                            ? (ovInfoCol.implicitHeight + ovRow._resetHeight + 22)
                            : (Math.max(ovInfoCol.implicitHeight, ovRow._resetHeight) + 14)
                    )
                    height: implicitHeight
                    clip: true
                    radius: 0
                    color: Theme.flintWell
                    border.width: 1
                    border.color: Theme.sparkDim

                    Column {
                        id: ovInfoCol
                        objectName: "overrideInspectorInfoCol_" + ovRow.keyText
                        x: ovRow._padLeft
                        y: ovRow.isStacked
                            ? ovRow._padV
                            : Math.max(0, Math.round((ovRow.height - ovInfoCol.implicitHeight) / 2))
                        width: ovRow._infoWidth
                        spacing: 2

                        Text {
                            width: parent.width
                            text: ovRow.keyText
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: "現在: " + ovRow.curText + "  ·  Nix既定: " + ovRow.nixText
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        id: ovResetWrap
                        objectName: "overrideInspectorReset_" + ovRow.keyText
                        x: ovRow.isStacked
                            ? ovRow._padLeft
                            : Math.max(ovRow._padLeft, Math.round(ovRow.width - ovRow._padRight - ovRow._resetWidth))
                        y: ovRow.isStacked
                            ? (ovRow._padV + ovInfoCol.implicitHeight + 6)
                            : Math.max(0, Math.round((ovRow.height - ovRow._resetHeight) / 2))
                        implicitWidth: ovRow._resetWidth
                        implicitHeight: ovRow._resetHeight
                        width: ovRow._resetWidth
                        height: ovRow._resetHeight

                        InlayBadge {
                            id: ovResetBadge
                            anchors.centerIn: parent
                            maxWidth: Math.max(80, ovRow.width - 20)
                            text: "↺ Nixに戻す"
                            uppercase: false
                            chamferSize: Theme.chamferSm
                            fontPixelSize: Theme.px(10)
                            horizontalPadding: 8
                            verticalPadding: Profile.isTablet ? 10 : 3
                            inactiveFillColor: ovResetTap.pressed ? Theme.surfacePress : Theme.flintBase
                            inactiveTextColor: Theme.sparkAmber
                            borderColor: Theme.sparkDim
                        }

                        TapHandler {
                            id: ovResetTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: Config.clearStateValue(ovRow.keyText)
                        }
                    }
                }
            }
        }

        // 2-tap inline confirmation for clearing all setting overrides
        Flow {
            id: resetAllFlow
            width: parent.width
            spacing: 8

            Item {
                id: resetAllWrap
                objectName: "systemResetAllOverridesBtn"
                implicitWidth: resetAllBadge.implicitWidth
                implicitHeight: Math.max(Profile.isTablet ? 48 : 34, resetAllBadge.implicitHeight)
                width: implicitWidth
                height: implicitHeight
                opacity: root.overrideEntries.length > 0 ? 1.0 : 0.45

                InlayBadge {
                    id: resetAllBadge
                    anchors.centerIn: parent
                    maxWidth: Math.max(80, resetAllFlow.width)
                    text: root._confirmResetAll
                        ? "本当にリセットしますか？ (もう一度タップ)"
                        : "全実行時オーバーライドをリセット"
                    uppercase: false
                    active: root._confirmResetAll
                    showCornerNotch: root._confirmResetAll
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(11)
                    horizontalPadding: 12
                    verticalPadding: Profile.isTablet ? 10 : 6
                    inactiveFillColor: resetAllTap.pressed ? Theme.surfacePress : Theme.flintWell
                    inactiveTextColor: root.overrideEntries.length > 0 ? Theme.sparkAmber : Theme.flintTextMuted
                    activeFillColor: Theme.dangerBg
                    activeTextColor: Theme.dangerOxide
                    borderColor: root._confirmResetAll
                        ? Theme.dangerOxide
                        : (root.overrideEntries.length > 0 ? Theme.sparkDim : Theme.hairlineOuter)
                }

                TapHandler {
                    id: resetAllTap
                    enabled: root.overrideEntries.length > 0
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        if (!root._confirmResetAll) {
                            root._confirmResetAll = true;
                        } else {
                            root._confirmResetAll = false;
                            Config.clearAllSettingOverrides();
                        }
                    }
                }
            }

            Item {
                visible: root._confirmResetAll
                objectName: "systemResetAllCancelBtn"
                implicitWidth: cancelBadge.implicitWidth
                implicitHeight: Math.max(Profile.isTablet ? 48 : 34, cancelBadge.implicitHeight)
                width: implicitWidth
                height: implicitHeight

                InlayBadge {
                    id: cancelBadge
                    anchors.centerIn: parent
                    maxWidth: Math.max(80, resetAllFlow.width)
                    text: "キャンセル"
                    uppercase: false
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(11)
                    horizontalPadding: 10
                    verticalPadding: Profile.isTablet ? 10 : 6
                    inactiveFillColor: cancelTap.pressed ? Theme.surfacePress : Theme.flintWell
                    inactiveTextColor: Theme.chalkText
                    borderColor: Theme.hairlineOuter
                }

                TapHandler {
                    id: cancelTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root._confirmResetAll = false
                }
            }
        }

        Text {
            width: parent.width
            text: "※ launcher.usage / recentApps / quickNotes / clipboard などの実行時データは保持されます"
            color: Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(10)
            wrapMode: Text.Wrap
        }
    }

    // ==================== MANAGED BY NIX DIAGNOSTICS ====================
    SettingSection {
        width: parent.width
        title: "SYSTEM DIAGNOSTICS"
        badgeText: "MANAGED BY NIX"

        SettingRow {
            label: "構成ファイル (config.json)"
            description: Config.configPath.length > 0 ? Config.configPath : "~/.config/pale-flint/config.json"
            nixReadOnly: true
            highlighted: root.highlightItemId === "system.managedByNix"
        }

        SettingRow {
            label: "実行時状態ファイル (state.json)"
            description: Config.statePath.length > 0 ? Config.statePath : "~/.local/state/pale-flint/state.json"
            nixReadOnly: true
            highlighted: root.highlightItemId === "system.managedByNix"
        }

        SettingRow {
            label: "壁紙モード"
            description: root.wallpaperMode
                + ((Config.wallpaper && Config.wallpaper.path) ? (" · " + String(Config.wallpaper.path)) : "")
                + "（外観ページで変更可能）"
            nixReadOnly: true
            highlighted: root.highlightItemId === "system.managedByNix"
        }

        SettingRow {
            id: caldavSyncRow
            label: "CalDAV カレンダー同期"
            description: (root.caldavEnabled ? "有効" : "無効")
                + " · アカウント " + root.caldavSourceCount + " 件"
                + " · " + (root.caldavSvc
                    ? (root.caldavSvc.refreshing ? "同期中..." : String(root.caldavSvc.lastSyncSummary || "未同期"))
                    : "サービス未接続")
            nixReadOnly: true
            stacked: true
            highlighted: root.highlightItemId === "system.caldavSync"

            Item {
                objectName: "systemCaldavSyncBtn"
                implicitWidth: caldavSyncBadge.implicitWidth
                implicitHeight: Math.max(Profile.isTablet ? 48 : 30, caldavSyncBadge.implicitHeight)
                width: implicitWidth
                height: implicitHeight
                opacity: root.canSyncCaldav ? 1.0 : 0.45

                InlayBadge {
                    id: caldavSyncBadge
                    anchors.centerIn: parent
                    maxWidth: Math.max(80, caldavSyncRow.width - 20)
                    text: (root.caldavSvc && root.caldavSvc.refreshing) ? "同期中..." : "カレンダーを今すぐ同期"
                    uppercase: false
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(10)
                    horizontalPadding: 10
                    verticalPadding: Profile.isTablet ? 10 : 4
                    inactiveFillColor: caldavSyncTap.pressed ? Theme.surfacePress : Theme.flintBase
                    inactiveTextColor: root.canSyncCaldav ? Theme.chalkText : Theme.flintTextMuted
                    borderColor: Theme.hairlineOuter
                }

                TapHandler {
                    id: caldavSyncTap
                    enabled: root.canSyncCaldav
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        if (root.caldavSvc && typeof root.caldavSvc.refresh === "function") {
                            root.caldavSvc.refresh();
                        }
                    }
                }
            }
        }

        SettingRow {
            label: "pale-flint バージョン / プロファイル"
            description: "v0.0.1 · profile=" + Profile.activeProfile
                + (root.isTabletContext ? (" · displayMode=" + Profile.tabletDisplayMode) : "")
            nixReadOnly: true
            highlighted: root.highlightItemId === "system.managedByNix"
        }
    }
}
