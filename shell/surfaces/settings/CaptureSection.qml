pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../components"

// Shared Capture settings section (screen recorder source & screenshot preview toast).
// Accessible on both tablet (TabletWindowingPage) and PC (SystemPowerPage).
SettingSection {
    id: root

    property string highlightItemId: ""

    readonly property string recorderSource: (Config.integrations && Config.integrations.recorder && Config.integrations.recorder.source === "portal")
        ? "portal"
        : "focused"
    readonly property bool previewToastEnabled: !Config.integrations
        || !Config.integrations.screenshot
        || Config.integrations.screenshot.previewToast !== false

    title: "CAPTURE // RECORDER & SCREENSHOT"

    SettingRow {
        configKey: "integrations.recorder.source"
        label: "画面録画の入力ソース"
        description: "録画対象をフォーカス中ウィンドウまたはポータル選択から指定します"
        stacked: true
        highlighted: root.highlightItemId === "integrations.recorder.source"
        valueFormatter: function(val) {
            return String(val) === "portal" ? "ポータル選択" : "フォーカス中ウィンドウ";
        }

        SegmentedChoiceRow {
            width: parent.width
            monospace: false
            fontSize: Theme.px(11)
            currentValue: root.recorderSource
            options: [
                { value: "focused", label: "フォーカス中ウィンドウ" },
                { value: "portal", label: "ポータル選択" }
            ]
            onSelected: function(v) {
                Config.setStateValue("integrations.recorder.source", String(v));
            }
        }
    }

    SettingRow {
        configKey: "integrations.screenshot.previewToast"
        label: "スクリーンショットプレビュートースト"
        description: "撮影後にサムネイルとコピー/注釈/削除アクション通知を表示します"
        highlighted: root.highlightItemId === "integrations.screenshot.previewToast"

        SettingToggle {
            checked: root.previewToastEnabled
            onToggled: function(nextOn) {
                Config.setStateValue("integrations.screenshot.previewToast", !!nextOn);
            }
        }
    }
}
