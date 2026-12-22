pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../core/Strings.js" as Strings
import "../../components"

// Category 5: Bar, Dock & Quick Settings (including reorderable QS tile editor).
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    property int _cfgRev: 0

    Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
        }
    }

    readonly property var dockCtrl: (ctx && ctx.dockController) ? ctx.dockController : null
    readonly property bool isTabletContext: Profile.isTabletDevice || Profile.isTablet
    readonly property var defaultQsTiles: root.isTabletContext
        ? QuickSettingsLayoutModel.DEFAULT_TABLET_TILES
        : QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES

    // Bar bindings
    readonly property string barPosition: (Config.bar && Config.bar.position === "bottom") ? "bottom" : "top"
    readonly property bool tabletAlwaysVisible: !!(Config.bar && Config.bar.tabletAlwaysVisible === true)
    readonly property string clockFormat: (Config.bar && typeof Config.bar.clockFormat === "string" && Config.bar.clockFormat.trim().length > 0)
        ? Config.bar.clockFormat.trim()
        : "HH:mm"
    readonly property bool hideClockOnHome: !!(Config.bar && Config.bar.hideClockOnHome === true)
    readonly property bool privacyIndicatorEnabled: !Config.bar || Config.bar.privacyIndicator !== false
    readonly property bool showCpu: !Config.bar || !Config.bar.sysmon || Config.bar.sysmon.showCpu !== false
    readonly property bool showMemory: !Config.bar || !Config.bar.sysmon || Config.bar.sysmon.showMemory !== false
    readonly property bool showTemp: !Config.bar || !Config.bar.sysmon || Config.bar.sysmon.showTemp !== false

    // Dock bindings
    readonly property bool dockEnabled: !Config.dock || Config.dock.enabled !== false
    readonly property bool dockAutoHide: !!(Config.dock && Config.dock.autoHide === true)
    readonly property bool dockSmartAutoHide: !!(Config.dock && Config.dock.smartAutoHide === true)
    readonly property string dockMode: {
        if (!root.dockEnabled) return "off";
        if (root.dockSmartAutoHide) return "smart";
        if (root.dockAutoHide) return "auto";
        return "always";
    }
    readonly property string dockNixModeLabel: {
        void root._cfgRev;
        const en = Config.nixBaseValue("dock.enabled") !== false;
        const smart = Config.nixBaseValue("dock.smartAutoHide") === true;
        const auto = Config.nixBaseValue("dock.autoHide") === true;
        if (!en) return "OFF";
        if (smart) return "スマート自動非表示";
        if (auto) return "自動非表示";
        return "常時表示";
    }
    readonly property bool dockReserveSpace: !!(Config.dock && Config.dock.reserveSpace === true)
    readonly property int dockMaxRecentApps: {
        if (Config.dock && typeof Config.dock.maxRecentApps === "number" && Config.dock.maxRecentApps >= 0) {
            return Math.max(0, Math.min(5, Math.round(Config.dock.maxRecentApps)));
        }
        return 3;
    }
    readonly property int dockPinnedCount: {
        void root._cfgRev;
        if (root.dockCtrl && ListUtil.isListLike(root.dockCtrl.pinnedApps)) {
            return ListUtil.toArray(root.dockCtrl.pinnedApps).length;
        }
        if (Config.stateData && Config.stateData.dock && ListUtil.isListLike(Config.stateData.dock.pinned)) {
            return ListUtil.toArray(Config.stateData.dock.pinned).length;
        }
        if (Config.dock && ListUtil.isListLike(Config.dock.pinned)) {
            return ListUtil.toArray(Config.dock.pinned).length;
        }
        if (Config.dock && ListUtil.isListLike(Config.dock.pinnedApps)) {
            return ListUtil.toArray(Config.dock.pinnedApps).length;
        }
        return 0;
    }
    readonly property bool dockPinnedOverridden: {
        void root._cfgRev;
        return Config.hasStateOverride("dock.pinned");
    }

    // Quick Settings bindings
    readonly property string qsLayout: (Config.quickSettings && typeof Config.quickSettings.layout === "string" && Config.quickSettings.layout.length > 0)
        ? String(Config.quickSettings.layout).trim().toLowerCase()
        : "auto"
    readonly property var qsConfiguredTiles: (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles))
        ? ListUtil.toArray(Config.quickSettings.tiles)
        : []
    readonly property var qsHiddenTilesRaw: (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.hiddenTiles))
        ? ListUtil.toArray(Config.quickSettings.hiddenTiles)
        : []
    readonly property var qsCustomTiles: (Config.quickSettings && Config.quickSettings.customTiles && typeof Config.quickSettings.customTiles === "object")
        ? Config.quickSettings.customTiles
        : ({})
    readonly property var activeTileIds: {
        void root._cfgRev;
        return QuickSettingsLayoutModel.effectiveActiveTileIds(
            root.qsConfiguredTiles,
            root.qsCustomTiles,
            root.qsHiddenTilesRaw,
            root.defaultQsTiles
        );
    }
    readonly property var hiddenTilePoolIds: {
        void root._cfgRev;
        return QuickSettingsLayoutModel.hiddenTileIds(
            root.qsConfiguredTiles,
            root.qsCustomTiles,
            root.qsHiddenTilesRaw,
            root.defaultQsTiles
        );
    }
    readonly property bool qsOrderOverridden: {
        void root._cfgRev;
        return Config.hasStateOverride("quickSettings.tiles") || Config.hasStateOverride("quickSettings.hiddenTiles");
    }

    function _applyDockMode(mode) {
        const m = String(mode || "always");
        if (m === "off") {
            Config.setStateValue("dock.enabled", false);
            Config.setStateValue("dock.smartAutoHide", false);
            Config.setStateValue("dock.autoHide", false);
        } else if (m === "smart") {
            Config.setStateValue("dock.enabled", true);
            Config.setStateValue("dock.smartAutoHide", true);
            Config.setStateValue("dock.autoHide", false);
        } else if (m === "auto") {
            Config.setStateValue("dock.enabled", true);
            Config.setStateValue("dock.smartAutoHide", false);
            Config.setStateValue("dock.autoHide", true);
        } else {
            Config.setStateValue("dock.enabled", true);
            Config.setStateValue("dock.smartAutoHide", false);
            Config.setStateValue("dock.autoHide", false);
        }
    }

    function _moveActiveTile(index, delta) {
        const next = QuickSettingsLayoutModel.moveTile(root.activeTileIds, index, delta);
        Config.setStateValue("quickSettings.tiles", next);
    }

    function _setTileVisible(tileId, isVisible) {
        const res = QuickSettingsLayoutModel.toggleTileVisibility(
            root.activeTileIds,
            root.qsHiddenTilesRaw,
            tileId,
            isVisible,
            root.qsCustomTiles,
            root.defaultQsTiles
        );
        Config.setStateValue("quickSettings.tiles", res.tiles);
        Config.setStateValue("quickSettings.hiddenTiles", res.hiddenTiles);
    }

    function _resetQsTileOrder() {
        Config.clearStateValue("quickSettings.tiles");
        Config.clearStateValue("quickSettings.hiddenTiles");
    }

    spacing: 16

    // ==================== STATUS BAR ====================
    SettingSection {
        width: parent.width
        title: "STATUS BAR"

        SettingRow {
            visible: !root.isTabletContext
            configKey: "bar.position"
            label: "バーの位置"
            description: "ステータスバーを画面の上端または下端に配置します"
            stacked: true
            highlighted: root.highlightItemId === "bar.position"
            valueFormatter: function(val) {
                return String(val) === "bottom" ? "下端 (Bottom)" : "上端 (Top)";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.barPosition
                options: [
                    { value: "top", label: "上端 (Top)" },
                    { value: "bottom", label: "下端 (Bottom)" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("bar.position", String(v));
                }
            }
        }

        SettingRow {
            visible: root.isTabletContext
            configKey: "bar.tabletAlwaysVisible"
            label: "タブレット上部バー常時表示"
            description: "全画面モード中も上部バーを常時表示します (ゲームモード時は自動非表示)"
            highlighted: root.highlightItemId === "bar.tabletAlwaysVisible"

            SettingToggle {
                checked: root.tabletAlwaysVisible
                onToggled: function(nextOn) {
                    Config.setStateValue("bar.tabletAlwaysVisible", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "bar.clockFormat"
            label: "時計のフォーマット"
            description: "ステータスバーの時刻・日付表示形式"
            stacked: true
            highlighted: root.highlightItemId === "bar.clockFormat"

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.clockFormat
                options: [
                    { value: "HH:mm", label: "HH:mm" },
                    { value: "HH:mm:ss", label: "HH:mm:ss" },
                    { value: "MM/dd HH:mm", label: "MM/dd HH:mm" },
                    { value: "M月d日(ddd) HH:mm", label: "日付+時刻" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("bar.clockFormat", String(v));
                }
            }
        }

        SettingRow {
            visible: root.isTabletContext
            configKey: "bar.hideClockOnHome"
            label: "ホーム画面でバー時計を隠す"
            description: "ホームの大型時計ウィジェット表示中は重複するバー時計を非表示にします"
            highlighted: root.highlightItemId === "bar.hideClockOnHome"

            SettingToggle {
                checked: root.hideClockOnHome
                onToggled: function(nextOn) {
                    Config.setStateValue("bar.hideClockOnHome", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "bar.privacyIndicator"
            label: "プライバシーインジケーター"
            description: "マイク入力・画面録画のアクティブ時にバーへドットを表示します"
            highlighted: root.highlightItemId === "bar.privacyIndicator"

            SettingToggle {
                checked: root.privacyIndicatorEnabled
                onToggled: function(nextOn) {
                    Config.setStateValue("bar.privacyIndicator", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "bar.sysmon.showCpu"
            label: "Sysmon: CPU 表示"
            description: "Sysmon モジュールに CPU 使用率を表示します"
            highlighted: root.highlightItemId === "bar.sysmon.showCpu"

            SettingToggle {
                checked: root.showCpu
                onToggled: function(nextOn) {
                    Config.setStateValue("bar.sysmon.showCpu", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "bar.sysmon.showMemory"
            label: "Sysmon: RAM 表示"
            description: "Sysmon モジュールにメモリ使用量を表示します"
            highlighted: root.highlightItemId === "bar.sysmon.showMemory"

            SettingToggle {
                checked: root.showMemory
                onToggled: function(nextOn) {
                    Config.setStateValue("bar.sysmon.showMemory", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "bar.sysmon.showTemp"
            label: "Sysmon: 温度表示"
            description: "温度センサーが検出された際に °C を表示します"
            highlighted: root.highlightItemId === "bar.sysmon.showTemp"

            SettingToggle {
                checked: root.showTemp
                onToggled: function(nextOn) {
                    Config.setStateValue("bar.sysmon.showTemp", !!nextOn);
                }
            }
        }
    }

    // ==================== DOCK ====================
    SettingSection {
        width: parent.width
        title: "DOCK"

        SettingRow {
            objectName: "dockModeRow"
            configKeys: ["dock.enabled", "dock.autoHide", "dock.smartAutoHide"]
            nixBaseText: root.dockNixModeLabel
            label: "表示・自動非表示モード"
            description: "ドックの常駐・自動非表示ポリシーを選択します"
            stacked: true
            highlighted: root.highlightItemId === "dock.mode"

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.dockMode
                options: [
                    { value: "always", label: "常時表示" },
                    { value: "smart", label: "スマート自動非表示" },
                    { value: "auto", label: "自動非表示" },
                    { value: "off", label: "OFF" }
                ]
                onSelected: function(v) {
                    root._applyDockMode(v);
                }
            }
        }

        SettingRow {
            visible: !Profile.isTablet
            configKey: "dock.reserveSpace"
            label: "ドック領域を予約"
            description: "常時表示ドックの領域をウィンドウ配置から除外します (PC)"
            highlighted: root.highlightItemId === "dock.reserveSpace"

            SettingToggle {
                checked: root.dockReserveSpace
                onToggled: function(nextOn) {
                    Config.setStateValue("dock.reserveSpace", !!nextOn);
                }
            }
        }

        SettingRow {
            visible: root.isTabletContext
            configKey: "dock.maxRecentApps"
            label: "最近使ったアプリの最大数"
            description: "タブレットのドックに表示する最近使ったアプリ件数 (現在: " + root.dockMaxRecentApps + " 件)"
            stacked: true
            highlighted: root.highlightItemId === "dock.maxRecentApps"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n) + " 件") : "3 件";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: root.dockMaxRecentApps
                options: [
                    { value: 0, label: "0" },
                    { value: 1, label: "1" },
                    { value: 2, label: "2" },
                    { value: 3, label: "3" },
                    { value: 4, label: "4" },
                    { value: 5, label: "5" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("dock.maxRecentApps", Math.max(0, Math.min(5, Math.round(Number(v)))));
                }
            }
        }

        SettingRow {
            id: dockPinnedRow
            configKey: "dock.pinned"
            label: Strings.t("dockPinnedLabel", Config.locale)
            description: root.dockPinnedOverridden
                ? Strings.t("dockPinnedCountRuntime", Config.locale, { count: root.dockPinnedCount })
                : Strings.t("dockPinnedCountNix", Config.locale, { count: root.dockPinnedCount })
            stacked: true
            highlighted: root.highlightItemId === "dock.pinned"
            valueFormatter: function(val) {
                if (ListUtil.isListLike(val)) {
                    return Strings.t("valueCountItems", Config.locale, { count: ListUtil.toArray(val).length });
                }
                return Strings.t("dockPinnedNixDefault", Config.locale);
            }

            Item {
                objectName: "dockPinnedResetBtn"
                implicitWidth: dockPinnedResetBadge.implicitWidth
                implicitHeight: Math.max(Profile.isTablet ? 48 : 30, dockPinnedResetBadge.implicitHeight)
                width: implicitWidth
                height: implicitHeight
                opacity: root.dockPinnedOverridden ? 1.0 : 0.45

                InlayBadge {
                    id: dockPinnedResetBadge
                    anchors.centerIn: parent
                    maxWidth: Math.max(80, dockPinnedRow.width - 20)
                    text: Strings.t("dockPinnedResetBtn", Config.locale)
                    uppercase: false
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(11)
                    horizontalPadding: 10
                    verticalPadding: Profile.isTablet ? 10 : 4
                    inactiveFillColor: dockPinnedResetTap.pressed ? Theme.surfacePress : Theme.flintPlate
                    inactiveTextColor: root.dockPinnedOverridden ? Theme.sparkAmber : Theme.flintTextMuted
                    borderColor: root.dockPinnedOverridden ? Theme.sparkDim : Theme.hairlineOuter
                }

                TapHandler {
                    id: dockPinnedResetTap
                    enabled: root.dockPinnedOverridden
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: Config.clearStateValue("dock.pinned")
                }
            }
        }
    }

    // ==================== QUICK SETTINGS ====================
    SettingSection {
        width: parent.width
        title: "QUICK SETTINGS"
        actionLabel: root.qsOrderOverridden ? "Nix配列に戻す" : ""
        onActionClicked: root._resetQsTileOrder()

        SettingRow {
            configKey: "quickSettings.layout"
            label: "レイアウトモード"
            description: "クイック設定パネルの表示スタイルを選択します"
            stacked: true
            highlighted: root.highlightItemId === "quickSettings.layout"
            valueFormatter: function(val) {
                const s = String(val || "auto").toLowerCase();
                if (s === "ipados") return "iPadOS";
                if (s === "material") return "Material";
                return "自動 (auto)";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.qsLayout
                options: [
                    { value: "auto", label: "自動 (auto)" },
                    { value: "ipados", label: "iPadOS" },
                    { value: "material", label: "Material" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("quickSettings.layout", String(v));
                }
            }
        }

        // Reorderable Active Tiles list
        SettingRow {
            objectName: "qsTileEditorRow"
            configKeys: ["quickSettings.tiles", "quickSettings.hiddenTiles"]
            label: "表示中のタイル (" + root.activeTileIds.length + " 件)"
            description: "↑ / ↓ で並び替え、× で非表示にします"
            stacked: true
            highlighted: root.highlightItemId === "quickSettings.tiles"
            valueFormatter: function(val) {
                if (ListUtil.isListLike(val) && ListUtil.toArray(val).length > 0) {
                    return ListUtil.toArray(val).length + " 件";
                }
                return "既定配列";
            }

            Column {
                id: activeTilesCol
                objectName: "qsActiveTilesList"
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.activeTileIds

                    delegate: ChamferSurface {
                        id: activeTileRow
                        required property string modelData
                        required property int index
                        readonly property bool canMoveUp: activeTileRow.index > 0
                        readonly property bool canMoveDown: activeTileRow.index < (root.activeTileIds.length - 1)
                        readonly property bool canHide: root.activeTileIds.length > 1
                        readonly property int btnSize: Profile.isTablet ? 44 : 30
                        readonly property bool narrowWrap: Profile.isTablet && activeTileRow.width < 340

                        objectName: "qsActiveTileRow_" + activeTileRow.modelData
                        width: activeTilesCol.width
                        height: activeTileRow.narrowWrap
                            ? (32 + activeTileRow.btnSize + 14)
                            : Math.max(Profile.isTablet ? 56 : 40, activeTileRow.btnSize + 8)
                        clip: true
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: Theme.flintBase
                        borderColor: Theme.hairlineInner
                        borderWidth: Theme.borderWidth

                        Text {
                            id: orderIdxText
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.top: activeTileRow.narrowWrap ? parent.top : undefined
                            anchors.topMargin: activeTileRow.narrowWrap ? 11 : 0
                            anchors.verticalCenter: activeTileRow.narrowWrap ? undefined : parent.verticalCenter
                            width: 20
                            text: String(activeTileRow.index + 1)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.features: ({ "tnum": 1 })
                        }

                        Text {
                            id: tileIconText
                            anchors.left: orderIdxText.right
                            anchors.leftMargin: 6
                            anchors.top: activeTileRow.narrowWrap ? parent.top : undefined
                            anchors.topMargin: activeTileRow.narrowWrap ? 8 : 0
                            anchors.verticalCenter: activeTileRow.narrowWrap ? undefined : parent.verticalCenter
                            width: 20
                            horizontalAlignment: Text.AlignHCenter
                            text: QuickSettingsLayoutModel.tileIcon(activeTileRow.modelData)
                            color: Theme.sparkAmber
                            font.family: Theme.fontMono
                            font.pixelSize: 15
                        }

                        Text {
                            anchors.left: tileIconText.right
                            anchors.leftMargin: 8
                            anchors.right: activeTileRow.narrowWrap ? parent.right : tileActionsRow.left
                            anchors.rightMargin: activeTileRow.narrowWrap ? 10 : 8
                            anchors.top: activeTileRow.narrowWrap ? parent.top : undefined
                            anchors.topMargin: activeTileRow.narrowWrap ? 10 : 0
                            anchors.verticalCenter: activeTileRow.narrowWrap ? undefined : parent.verticalCenter
                            text: QuickSettingsLayoutModel.tileLabel(activeTileRow.modelData)
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Row {
                            id: tileActionsRow
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.bottom: activeTileRow.narrowWrap ? parent.bottom : undefined
                            anchors.bottomMargin: activeTileRow.narrowWrap ? 6 : 0
                            anchors.verticalCenter: activeTileRow.narrowWrap ? undefined : parent.verticalCenter
                            spacing: 4

                            IconButton {
                                objectName: "qsTileMoveUp_" + activeTileRow.modelData
                                iconText: "↑"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                width: activeTileRow.btnSize
                                height: activeTileRow.btnSize
                                buttonSize: activeTileRow.btnSize
                                enabled: activeTileRow.canMoveUp
                                opacity: activeTileRow.canMoveUp ? 1.0 : 0.3
                                accessibleLabel: QuickSettingsLayoutModel.tileLabel(activeTileRow.modelData) + "を上へ移動"
                                onClicked: root._moveActiveTile(activeTileRow.index, -1)
                            }

                            IconButton {
                                objectName: "qsTileMoveDown_" + activeTileRow.modelData
                                iconText: "↓"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                width: activeTileRow.btnSize
                                height: activeTileRow.btnSize
                                buttonSize: activeTileRow.btnSize
                                enabled: activeTileRow.canMoveDown
                                opacity: activeTileRow.canMoveDown ? 1.0 : 0.3
                                accessibleLabel: QuickSettingsLayoutModel.tileLabel(activeTileRow.modelData) + "を下へ移動"
                                onClicked: root._moveActiveTile(activeTileRow.index, 1)
                            }

                            IconButton {
                                objectName: "qsTileHide_" + activeTileRow.modelData
                                iconText: "×"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                width: activeTileRow.btnSize
                                height: activeTileRow.btnSize
                                buttonSize: activeTileRow.btnSize
                                enabled: activeTileRow.canHide
                                opacity: activeTileRow.canHide ? 1.0 : 0.3
                                accessibleLabel: QuickSettingsLayoutModel.tileLabel(activeTileRow.modelData) + "を非表示"
                                onClicked: root._setTileVisible(activeTileRow.modelData, false)
                            }
                        }
                    }
                }
            }
        }

        // Hidden Tiles pool
        Column {
            objectName: "qsHiddenTilesPool"
            width: parent.width
            spacing: 8

            Text {
                width: parent.width
                text: "非表示タイル (" + root.hiddenTilePoolIds.length + " 件)"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
            }

            Text {
                visible: root.hiddenTilePoolIds.length === 0
                width: parent.width
                text: "すべての利用可能タイルが表示中です"
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(11)
                wrapMode: Text.Wrap
            }

            Flow {
                id: hiddenTilesFlow
                visible: root.hiddenTilePoolIds.length > 0
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.hiddenTilePoolIds

                    delegate: Item {
                        id: hiddenTileWrap
                        required property string modelData
                        objectName: "qsHiddenTileWrap_" + hiddenTileWrap.modelData
                        implicitWidth: hiddenTileBadge.width
                        implicitHeight: Math.max(Profile.isTablet ? 48 : 32, hiddenRow.implicitHeight + 10)
                        width: implicitWidth
                        height: implicitHeight

                        ChamferSurface {
                            id: hiddenTileBadge
                            anchors.centerIn: parent
                            implicitWidth: Math.min(hiddenTilesFlow.width, hiddenRow.implicitWidth + 18)
                            implicitHeight: Math.max(Profile.isTablet ? 48 : 32, hiddenRow.implicitHeight + 10)
                            width: implicitWidth
                            height: implicitHeight
                            clip: true
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: hiddenTap.pressed ? Theme.surfacePress : Theme.flintBase
                            borderColor: Theme.hairlineOuter
                            borderWidth: Theme.borderWidth

                            Row {
                                id: hiddenRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "+"
                                    color: Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(13)
                                    font.weight: Font.Bold
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: QuickSettingsLayoutModel.tileIcon(hiddenTileWrap.modelData)
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, Math.max(20, hiddenTilesFlow.width - 56))
                                    text: QuickSettingsLayoutModel.tileLabel(hiddenTileWrap.modelData)
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        TapHandler {
                            id: hiddenTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root._setTileVisible(hiddenTileWrap.modelData, true)
                        }
                    }
                }
            }
        }
    }
}
