pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ExtraDimModel.js" as ExtraDimModel
import "../../core/DisplayModeModel.js" as DisplayModeModel
import "../../core/NightlightModel.js" as NightlightModel
import "../../compositor"
import "../../components"

// Category 1: Display & Nightlight (輝度・Extra Dim・Nightlight・リフレッシュレート・モニター構成).
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    readonly property var brightnessSvc: (ctx && ctx.brightnessService) ? ctx.brightnessService : null
    readonly property var extraDimSvc: (ctx && ctx.extraDimOverlay) ? ctx.extraDimOverlay : null
    readonly property var nightlightSvc: (ctx && ctx.nightlightService) ? ctx.nightlightService : null
    readonly property var displayModeSvc: (ctx && ctx.displayModeService) ? ctx.displayModeService : null
    readonly property var powerSvc: (ctx && ctx.powerService) ? ctx.powerService : null
    readonly property var comp: (ctx && ctx.compositorAdapter) ? ctx.compositorAdapter : CompositorAdapter

    readonly property bool brightnessAvailable: !!(brightnessSvc && brightnessSvc.available)
    readonly property real brightnessValue: brightnessSvc ? Number(brightnessSvc.brightness) : 0.7

    readonly property bool extraDimEnabled: {
        if (extraDimSvc && extraDimSvc.dimEnabled !== undefined) return !!extraDimSvc.dimEnabled;
        if (Config.display && Config.display.extraDim && typeof Config.display.extraDim === "object") {
            return !!Config.display.extraDim.enable;
        }
        return false;
    }
    readonly property real extraDimIntensity: {
        if (extraDimSvc && typeof extraDimSvc.dimIntensity === "number") {
            return ExtraDimModel.clampIntensity(extraDimSvc.dimIntensity);
        }
        if (Config.display && Config.display.extraDim && typeof Config.display.extraDim === "object"
                && typeof Config.display.extraDim.intensity === "number") {
            return ExtraDimModel.clampIntensity(Config.display.extraDim.intensity);
        }
        return ExtraDimModel.DEFAULT_INTENSITY;
    }

    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool nightlightForce: !!(Config.nightlight && Config.nightlight.force)
    readonly property int nightTempValue: NightlightModel.clampTemp(
        Config.nightlight ? Config.nightlight.nightTemp : undefined,
        NightlightModel.DEFAULT_NIGHT_TEMP
    )
    readonly property int dayTempValue: NightlightModel.clampTemp(
        Config.nightlight ? Config.nightlight.dayTemp : undefined,
        NightlightModel.DEFAULT_DAY_TEMP
    )
    readonly property bool nightlightDisableOnHdr: !(Config.nightlight && Config.nightlight.disableOnHdr === false)
    readonly property bool nightlightHdrDetected: !!(nightlightSvc && nightlightSvc.hdrDetected)
    readonly property bool nightlightSkippedForHdr: !!(nightlightSvc && nightlightSvc.skippedForHdr)
    readonly property int nightlightEffectiveTemp: (nightlightSvc && typeof nightlightSvc.effectiveTemp === "number" && nightlightSvc.effectiveTemp > 0)
        ? Math.round(nightlightSvc.effectiveTemp)
        : (nightlightForce ? nightTempValue : dayTempValue)

    readonly property bool refreshAvailable: !!(displayModeSvc && displayModeSvc.enabled && displayModeSvc.available
        && ListUtil.isListLike(displayModeSvc.availableRates)
        && ListUtil.toArray(displayModeSvc.availableRates).length > 0)
    readonly property bool battery60HzEnabled: !!(Config.tablet && Config.tablet.display && Config.tablet.display.battery60Hz === true)
    readonly property bool canToggleBattery60Hz: root.refreshAvailable
        && !!(root.powerSvc && root.powerSvc.hasBattery)
        && DisplayModeModel.pickBatteryRefreshRate(root.displayModeSvc ? root.displayModeSvc.availableRates : []) > 0
    readonly property var refreshOptions: {
        const rates = refreshAvailable ? ListUtil.toArray(displayModeSvc.availableRates) : [];
        const out = [];
        for (let i = 0; i < rates.length; i++) {
            const hz = Math.round(Number(rates[i]));
            if (isFinite(hz) && hz > 0) {
                out.push({ value: hz, label: hz + " Hz" });
            }
        }
        return out;
    }

    readonly property var monitorEntries: {
        const raw = (comp && ListUtil.isListLike(comp.monitors)) ? ListUtil.toArray(comp.monitors) : [];
        if (raw.length > 0) {
            const out = [];
            for (let i = 0; i < raw.length; i++) {
                const m = raw[i];
                if (!m) continue;
                const w = Number(m.width || 0);
                const h = Number(m.height || 0);
                const hz = (typeof m.refreshRate === "number" && m.refreshRate > 0)
                    ? Math.round(m.refreshRate) + "Hz"
                    : "";
                const scale = (typeof m.scale === "number" && m.scale > 0)
                    ? ("x" + (Math.round(m.scale * 100) / 100))
                    : "";
                out.push({
                    name: String(m.name || ("Output " + (i + 1))),
                    resolution: (w > 0 && h > 0) ? (w + "×" + h) : "不明",
                    refreshText: hz,
                    scaleText: scale
                });
            }
            return out;
        }
        const rawScreens = (root.ctx && ListUtil.isListLike(root.ctx.screens))
            ? root.ctx.screens
            : ((Qt.application && ListUtil.isListLike(Qt.application.screens)) ? Qt.application.screens : []);
        const screens = ListUtil.toArray(rawScreens);
        const fallback = [];
        for (let j = 0; j < screens.length; j++) {
            const s = screens[j];
            if (!s) continue;
            fallback.push({
                name: String(s.name || ("Screen " + (j + 1))),
                resolution: (s.width > 0 && s.height > 0) ? (s.width + "×" + s.height) : "不明",
                refreshText: "",
                scaleText: ""
            });
        }
        return fallback;
    }

    spacing: 16

    // Brightness & Extra Dim
    SettingSection {
        width: parent.width
        title: "BRIGHTNESS // EXTRA DIM"

        SettingRow {
            label: "画面の明るさ"
            description: root.brightnessAvailable
                ? ("現在のバックライト輝度: " + Math.round(root.brightnessValue * 100) + "%")
                : "バックライト制御デバイスが検出されていません"
            stacked: true
            highlighted: root.highlightItemId === "display.brightness"

            ChannelSlider {
                width: parent.width
                height: Profile.isTablet ? 48 : 38
                interactive: root.brightnessAvailable
                opacity: root.brightnessAvailable ? 1.0 : 0.45
                from: 0.02
                to: 1.0
                iconText: "󰃠"
                label: Math.round(root.brightnessValue * 100) + "%"
                value: root.brightnessValue
                onMoved: function(v) {
                    if (root.brightnessSvc) root.brightnessSvc.setBrightness(v);
                }
            }
        }

        SettingRow {
            configKey: "display.extraDim.enable"
            label: "Extra Dim (極低輝度)"
            description: "最小輝度よりさらに画面全体を暗くするクリックスルー層"
            highlighted: root.highlightItemId === "display.extraDim.enable"

            SettingToggle {
                checked: root.extraDimEnabled
                onToggled: function(nextOn) {
                    if (root.extraDimSvc && typeof root.extraDimSvc.setEnabled === "function") {
                        root.extraDimSvc.setEnabled(nextOn);
                    } else {
                        Config.setStateValue("display.extraDim.enable", !!nextOn);
                    }
                }
            }
        }

        SettingRow {
            configKey: "display.extraDim.intensity"
            label: "Extra Dim の強度"
            description: "減光レベル (" + ExtraDimModel.formatIntensityPercent(root.extraDimIntensity) + " / 安全上限 75%)"
            stacked: true
            highlighted: root.highlightItemId === "display.extraDim.intensity"
            valueFormatter: function(val) {
                return ExtraDimModel.formatIntensityPercent(val);
            }

            ChannelSlider {
                width: parent.width
                height: Profile.isTablet ? 48 : 38
                from: ExtraDimModel.MIN_INTENSITY
                to: ExtraDimModel.MAX_INTENSITY
                iconText: "󰖔"
                label: ExtraDimModel.formatIntensityPercent(root.extraDimIntensity)
                value: root.extraDimIntensity
                onMoved: function(v) {
                    const clamped = ExtraDimModel.clampIntensity(v);
                    if (root.extraDimSvc && typeof root.extraDimSvc.setIntensity === "function") {
                        root.extraDimSvc.setIntensity(clamped);
                    } else {
                        Config.setStateValue("display.extraDim.intensity", clamped);
                    }
                }
            }
        }
    }

    // Nightlight
    SettingSection {
        width: parent.width
        title: "NIGHTLIGHT // COLOR TEMP"
        badgeText: root.nightlightSkippedForHdr
            ? "HDR有効のため自動スキップ中"
            : (root.nightlightDisableOnHdr ? "MANAGED BY NIX (HDR自動無効)" : "")
        badgeAmber: root.nightlightSkippedForHdr

        SettingRow {
            configKey: "nightlight.enabled"
            label: "夜間照明 (Nightlight)"
            description: root.nightlightSkippedForHdr
                ? "HDR モニター検出中のため hyprsunset / wlsunset の適用をスキップしています"
                : (root.nightlightEnabled
                    ? (root.nightlightForce
                        ? ("常時適用中 " + root.nightTempValue + "K")
                        : ("スケジュール適用中 " + root.nightlightEffectiveTemp + "K"))
                    : "画面の色温度を暖色方向へ調整します")
            highlighted: root.highlightItemId === "nightlight.enabled"

            SettingToggle {
                checked: root.nightlightEnabled
                onToggled: function(nextOn) {
                    if (root.nightlightSvc && typeof root.nightlightSvc.setEnabled === "function") {
                        root.nightlightSvc.setEnabled(nextOn);
                    } else {
                        Config.setStateValue("nightlight.enabled", !!nextOn);
                    }
                }
            }
        }

        SettingRow {
            configKey: "nightlight.force"
            label: "常時適用 (時間帯を無視)"
            description: "ON にすると昼夜を問わず常に夜間の色温度を適用します（OFF 時は日中・夜間の色温度を時刻で切替）"
            highlighted: root.highlightItemId === "nightlight.force"

            SettingToggle {
                checked: root.nightlightForce
                onToggled: function(nextOn) {
                    if (root.nightlightSvc && typeof root.nightlightSvc.setForce === "function") {
                        root.nightlightSvc.setForce(nextOn);
                    } else {
                        Config.setStateValue("nightlight.force", !!nextOn);
                    }
                }
            }
        }

        SettingRow {
            configKey: "nightlight.nightTemp"
            label: "夜間の色温度"
            description: "2500K (強暖色) 〜 6500K (標準白): 現在 " + root.nightTempValue + "K"
            stacked: true
            highlighted: root.highlightItemId === "nightlight.nightTemp"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n) + "K") : "4500K";
            }

            ChannelSlider {
                width: parent.width
                height: Profile.isTablet ? 48 : 38
                from: NightlightModel.MIN_TEMP
                to: NightlightModel.MAX_TEMP
                iconText: "󰖨"
                label: root.nightTempValue + "K"
                value: root.nightTempValue
                onMoved: function(v) {
                    const snapped = NightlightModel.snapTemp(v, NightlightModel.DEFAULT_NIGHT_TEMP);
                    if (root.nightlightSvc && typeof root.nightlightSvc.setNightTemp === "function") {
                        root.nightlightSvc.setNightTemp(snapped);
                    } else {
                        Config.setStateValue("nightlight.nightTemp", snapped);
                    }
                }
            }
        }

        SettingRow {
            configKey: "nightlight.dayTemp"
            label: "日中の色温度"
            description: root.nightlightForce
                ? ("常時適用 ON のため現在は夜間色温度が優先されています (設定値: " + root.dayTempValue + "K)")
                : ("2500K (強暖色) 〜 6500K (標準白): 現在 " + root.dayTempValue + "K")
            stacked: true
            highlighted: root.highlightItemId === "nightlight.dayTemp"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n) + "K") : "6500K";
            }

            ChannelSlider {
                width: parent.width
                height: Profile.isTablet ? 48 : 38
                interactive: true
                opacity: root.nightlightForce ? 0.65 : 1.0
                from: NightlightModel.MIN_TEMP
                to: NightlightModel.MAX_TEMP
                iconText: "󰖙"
                label: root.dayTempValue + "K"
                value: root.dayTempValue
                onMoved: function(v) {
                    const snapped = NightlightModel.snapTemp(v, NightlightModel.DEFAULT_DAY_TEMP);
                    if (root.nightlightSvc && typeof root.nightlightSvc.setDayTemp === "function") {
                        root.nightlightSvc.setDayTemp(snapped);
                    } else {
                        Config.setStateValue("nightlight.dayTemp", snapped);
                    }
                }
            }
        }

        SettingRow {
            id: hdrRow
            label: "HDR 保護"
            description: root.nightlightHdrDetected
                ? "HDR 有効モニターを検出済み。自動スキップが動作しています。"
                : (root.nightlightDisableOnHdr
                    ? "HDR ディスプレイ接続時は Nightlight を自動的にスキップします"
                    : "Nix 設定により HDR 自動スキップが無効です")
            nixReadOnly: true
            highlighted: root.highlightItemId === "nightlight.disableOnHdr"

            InlayBadge {
                maxWidth: Math.max(80, hdrRow.width - 20)
                text: root.nightlightSkippedForHdr
                    ? "SKIPPING (HDR)"
                    : (root.nightlightDisableOnHdr ? "HDR保護 ON" : "HDR保護 OFF")
                active: root.nightlightSkippedForHdr
                showCornerNotch: root.nightlightSkippedForHdr
                uppercase: false
                chamferSize: Theme.chamferSm
                fontPixelSize: Theme.px(10)
                activeFillColor: Theme.flintBase
                activeTextColor: Theme.sparkAmber
                borderColor: root.nightlightSkippedForHdr ? Theme.sparkAmber : Theme.hairlineOuter
                inactiveFillColor: Theme.flintBase
                inactiveTextColor: Theme.flintTextMuted
            }
        }
    }

    // Refresh Rate
    SettingSection {
        visible: root.refreshAvailable
        width: parent.width
        title: "REFRESH RATE"

        SettingRow {
            configKey: "tablet.display.refreshRate"
            label: "駆動周波数 (Hz)"
            description: (root.displayModeSvc && root.displayModeSvc.monitorName)
                ? ("対象出力: " + root.displayModeSvc.monitorName)
                : "現在のディスプレイのリフレッシュレートを切り替えます"
            stacked: true
            highlighted: root.highlightItemId === "display.refreshRate"
            valueFormatter: function(val) {
                const n = Number(val);
                return (val !== null && val !== undefined && isFinite(n) && n > 0)
                    ? (Math.round(n) + " Hz")
                    : "既定 (自動)";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: root.displayModeSvc ? Math.round(Number(root.displayModeSvc.currentHz || 0)) : 0
                options: root.refreshOptions
                onSelected: function(v) {
                    if (root.displayModeSvc) root.displayModeSvc.setRefreshRate(Number(v));
                }
            }
        }

        SettingRow {
            visible: root.canToggleBattery60Hz
            configKey: "tablet.display.battery60Hz"
            label: "バッテリー駆動時に 60 Hz へ切り替え"
            description: "AC 接続時は元のリフレッシュレートへ自動復帰します"
            highlighted: root.highlightItemId === "display.battery60Hz"

            SettingToggle {
                checked: root.battery60HzEnabled
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.display.battery60Hz", !!nextOn);
                }
            }
        }
    }

    // Multi-monitor read-only Nix summary
    SettingSection {
        width: parent.width
        title: "MULTI-MONITOR TOPOLOGY"
        badgeText: "MANAGED BY NIX"

        Text {
            visible: root.monitorEntries.length === 0
            width: parent.width
            text: "出力情報を取得できませんでした"
            color: Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.Wrap
        }

        Repeater {
            model: root.monitorEntries

            delegate: SettingRow {
                required property var modelData
                label: String(modelData.name || "Output")
                description: {
                    const parts = [String(modelData.resolution || "不明")];
                    if (modelData.refreshText) parts.push(String(modelData.refreshText));
                    if (modelData.scaleText) parts.push("scale " + String(modelData.scaleText));
                    return parts.join(" · ");
                }
                nixReadOnly: true
                highlighted: root.highlightItemId === "display.monitors"
            }
        }
    }
}
