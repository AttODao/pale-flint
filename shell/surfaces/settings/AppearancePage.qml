pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ThemeTokens.js" as ThemeTokens
import "../../components"

// Category 4: Appearance (dark-only, zero Light Mode toggle, zero unwired placebo controls).
// Legacy Corner Style & Surface Opacity controls are hidden when Theme.isMineral === true.
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    spacing: 16

    // Dark-only theme indicator
    RecessedWell {
        width: parent.width
        height: 38
        clip: true
        fillColor: Theme.flintWell

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 0
                color: Theme.sparkAmber
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - 14)
                elide: Text.ElideRight
                text: Theme.isMineral
                    ? "ARCHITECTURAL MINERAL // DARK"
                    : (Theme.preset.toUpperCase() + " // DARK")
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
            }
        }
    }

    SettingSection {
        width: parent.width
        title: "PALETTE & TYPOGRAPHY"

        SettingRow {
            configKey: "theme.preset"
            label: "パレットプリセット"
            description: "ダーク専用の配色プリセットを選択します"
            stacked: true
            highlighted: root.highlightItemId === "theme.preset"

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: Theme.preset
                options: [
                    { value: "architectural-mineral", label: "Mineral" },
                    { value: "monochrome", label: "Monochrome" },
                    { value: "everforest", label: "Everforest" }
                ]
                onSelected: function(v) {
                    if (Config.theme && Config.theme.customPalettePath) {
                        Config.setStateValue("theme.customPalettePath", "");
                    }
                    Config.setStateValue("theme.preset", v);
                }
            }
        }

        SettingRow {
            configKey: "theme.fontScale"
            label: "文字サイズ (Font Scale)"
            description: "シェル全体のフォント倍率 (" + Math.round(Theme.fontScale * 100) + "%)"
            stacked: true
            highlighted: root.highlightItemId === "theme.fontScale"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n * 100) + "%") : "100%";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: Math.round(Theme.fontScale * 100) / 100
                options: [
                    { value: 0.9, label: "90%" },
                    { value: 1.0, label: "100%" },
                    { value: 1.15, label: "115%" },
                    { value: 1.3, label: "130%" },
                    { value: 1.5, label: "150%" },
                    { value: 1.75, label: "175%" }
                ]
                onSelected: function(v) {
                    Theme.setFontScale(Number(v));
                }
            }
        }

        SettingRow {
            configKey: "theme.reducedMotion"
            label: "モーション低減"
            description: "アニメーション時間を短縮して負荷と視差を抑えます"
            highlighted: root.highlightItemId === "theme.reducedMotion"

            SettingToggle {
                checked: Theme.reducedMotion
                onToggled: function(nextOn) {
                    Theme.setReducedMotion(nextOn);
                }
            }
        }

        SettingRow {
            configKey: "theme.badgeStyle"
            label: "通知バッジの色"
            description: "アプリアイコン未読バッジの配色スタイル"
            stacked: true
            highlighted: root.highlightItemId === "theme.badgeStyle"
            valueFormatter: function(val) {
                return String(val) === "accent" ? "Mineral Accent" : "Alert Oxide";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: Theme.badgeStyle
                options: [
                    { value: "alert", label: "Alert Oxide" },
                    { value: "accent", label: "Mineral Accent" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("theme.badgeStyle", String(v));
                }
            }
        }
    }

    // Legacy-only controls hidden in Architectural Mineral mode
    SettingSection {
        visible: !Theme.isMineral
        width: parent.width
        title: "LEGACY PRESET OPTIONS"

        SettingRow {
            configKey: "theme.radiusStyle"
            label: "コーナースタイル (レガシー)"
            description: "非 Mineral プリセット用の角丸スタイル"
            stacked: true
            highlighted: root.highlightItemId === "theme.radiusStyle"

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: Theme.radiusStyle
                options: [
                    { value: "sharp", label: "Sharp" },
                    { value: "rounded", label: "Rounded" },
                    { value: "pill", label: "Pill" }
                ]
                onSelected: function(v) {
                    Theme.setRadiusStyle(String(v));
                }
            }
        }

        SettingRow {
            configKey: "theme.surfaceOpacity"
            label: "サーフェス不透明度 (レガシー)"
            description: "非 Mineral プリセット用の背景不透明度 (" + Math.round(Theme.surfaceOpacity * 100) + "%)"
            stacked: true
            highlighted: root.highlightItemId === "theme.surfaceOpacity"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n * 100) + "%") : "100%";
            }

            ChannelSlider {
                width: parent.width
                height: Profile.isTablet ? 48 : 38
                from: ThemeTokens.MIN_SURFACE_OPACITY
                to: ThemeTokens.MAX_SURFACE_OPACITY
                iconText: "󰗘"
                label: Math.round(Theme.surfaceOpacity * 100) + "%"
                value: Theme.surfaceOpacity
                onMoved: function(v) {
                    Theme.setSurfaceOpacity(v);
                }
            }
        }
    }
}
