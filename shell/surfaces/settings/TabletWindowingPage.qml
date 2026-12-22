pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../components"

// Category 6: Tablet, Windowing, Convergence, Input, Game Mode Guards & Capture.
// Hardware-tablet-only sections are hidden on PC/desktop while Capture remains accessible everywhere.
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    readonly property var slideOverSvc: (ctx && ctx.slideOverService) ? ctx.slideOverService : null
    readonly property var convergenceSvc: (ctx && ctx.convergenceService) ? ctx.convergenceService : null
    readonly property var oskAutoSvc: (ctx && ctx.oskAutoService) ? ctx.oskAutoService : null
    readonly property bool isTabletContext: Profile.isTabletDevice || Profile.isTablet

    readonly property string configuredDisplayMode: (Config.tablet && Config.tablet.displayMode === "windowed") ? "windowed" : "fullscreen"
    readonly property string defaultWindowMode: (Config.tablet && Config.tablet.defaultWindowMode === "freeform") ? "freeform" : "maximized"
    readonly property bool muteHiddenApps: !Config.tablet || Config.tablet.muteHiddenApps !== false
    readonly property string slideOverEdge: (Config.tablet && Config.tablet.slideOver && Config.tablet.slideOver.edge === "left") ? "left" : "right"
    readonly property string stashEdge: (Config.tablet && Config.tablet.freeform && Config.tablet.freeform.stashEdge === "left") ? "left" : "right"

    readonly property bool autoSwitchEnabled: !Config.convergence || Config.convergence.autoSwitch !== false
    readonly property string targetMode: (Config.convergence && Config.convergence.tabletTargetMode === "laptop") ? "laptop" : "windowed"
    readonly property bool keepTabletGestures: !Config.convergence || Config.convergence.keepTabletGestures !== false
    readonly property string convergenceOverride: Profile.convergenceOverride

    readonly property string navBarMode: Profile.navBarMode
    readonly property bool autoRotateEnabled: !Config.tablet || Config.tablet.autoRotate !== false
    readonly property bool oskAutoShow: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false
    readonly property bool oskHideOnPhysicalKbd: !Config.tablet || !Config.tablet.osk || Config.tablet.osk.hideOnPhysicalKeyboard !== false

    readonly property bool gmSuppressTouchGestures: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.suppressTouchGestures !== false
    readonly property bool gmRequireDoubleSwipe: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.requireDoubleSwipe !== false
    readonly property bool gmBlockFullscreenGestures: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.blockFullscreenGestures !== false
    readonly property bool gmSuppressToasts: !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.suppressToasts !== false
    readonly property bool gmAutoOnFullscreen: !!(Config.tablet && Config.tablet.gameMode && Config.tablet.gameMode.autoOnFullscreen === true)

    spacing: 16

    // ==================== TABLET WINDOWING & MULTITASKING ====================
    SettingSection {
        objectName: "tabletWindowingSection"
        visible: root.isTabletContext
        width: parent.width
        title: "WINDOWING & MULTITASKING"

        SettingRow {
            configKey: "tablet.displayMode"
            label: "表示モード"
            description: Profile.isConverged
                ? "物理入力接続中のため、切替は一時的にコンバージェンスモードへ適用されます"
                : "全画面 (Fullscreen) とウィンドウモード (Windowed) を切り替えます"
            stacked: true
            highlighted: root.highlightItemId === "tablet.displayMode"
            valueFormatter: function(val) {
                return String(val) === "windowed" ? "ウィンドウ" : "全画面";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: Profile.isConverged ? Profile.tabletDisplayMode : root.configuredDisplayMode
                options: [
                    { value: "fullscreen", label: "全画面 (Fullscreen)" },
                    { value: "windowed", label: "ウィンドウ (Windowed)" }
                ]
                onSelected: function(v) {
                    Profile.setTabletDisplayMode(String(v));
                }
            }
        }

        SettingRow {
            configKey: "tablet.defaultWindowMode"
            label: "既定のウィンドウモード"
            description: "全画面モードで新しいアプリを開く際の既定レイアウト"
            stacked: true
            highlighted: root.highlightItemId === "tablet.defaultWindowMode"
            valueFormatter: function(val) {
                return String(val) === "freeform" ? "フリーフォーム" : "最大化";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.defaultWindowMode
                options: [
                    { value: "maximized", label: "最大化 (Maximized)" },
                    { value: "freeform", label: "フリーフォーム (Freeform)" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("tablet.defaultWindowMode", String(v));
                }
            }
        }

        SettingRow {
            objectName: "muteHiddenAppsRow"
            configKey: "tablet.muteHiddenApps"
            label: "バックグラウンド音声"
            description: "裏にあるアプリの音声を自動ミュート（オフでBGM再生を維持）"
            highlighted: root.highlightItemId === "tablet.muteHiddenApps"

            SettingToggle {
                checked: root.muteHiddenApps
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.muteHiddenApps", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "tablet.slideOver.edge"
            label: "Slide Over の端"
            description: "Slide Over フローティングドロワーを配置する画面端"
            stacked: true
            highlighted: root.highlightItemId === "tablet.slideOver.edge"
            valueFormatter: function(val) {
                return String(val) === "left" ? "左端" : "右端";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.slideOverEdge
                options: [
                    { value: "left", label: "左端 (Left)" },
                    { value: "right", label: "右端 (Right)" }
                ]
                onSelected: function(v) {
                    const edge = String(v) === "left" ? "left" : "right";
                    Config.setStateValue("tablet.slideOver.edge", edge);
                    if (root.slideOverSvc && typeof root.slideOverSvc.setEdge === "function") {
                        root.slideOverSvc.setEdge(edge);
                    }
                }
            }
        }

        SettingRow {
            configKey: "tablet.freeform.stashEdge"
            label: "フリーフォーム退避 (Stash) の端"
            description: "フリーフォームウィンドウの退避タブを格納する画面端"
            stacked: true
            highlighted: root.highlightItemId === "tablet.freeform.stashEdge"
            valueFormatter: function(val) {
                return String(val) === "left" ? "左端" : "右端";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.stashEdge
                options: [
                    { value: "left", label: "左端 (Left)" },
                    { value: "right", label: "右端 (Right)" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("tablet.freeform.stashEdge", String(v) === "left" ? "left" : "right");
                }
            }
        }
    }

    // ==================== CONVERGENCE & INPUT ====================
    SettingSection {
        objectName: "tabletConvergenceSection"
        visible: root.isTabletContext
        width: parent.width
        title: "CONVERGENCE & INPUT"

        SettingRow {
            configKey: "convergence.autoSwitch"
            label: "コンバージェンス自動切替"
            description: "物理キーボード・ポインター接続時に操作モードを自動で切り替えます"
            highlighted: root.highlightItemId === "convergence.autoSwitch"

            SettingToggle {
                checked: root.autoSwitchEnabled
                onToggled: function(nextOn) {
                    if (root.convergenceSvc && typeof root.convergenceSvc.setAutoSwitch === "function") {
                        root.convergenceSvc.setAutoSwitch(nextOn);
                    } else {
                        Config.setStateValue("convergence.autoSwitch", !!nextOn);
                    }
                }
            }
        }

        SettingRow {
            configKey: "convergence.tabletTargetMode"
            label: "自動切替時の目標モード"
            description: "物理入力接続時の移行先プロファイル"
            stacked: true
            highlighted: root.highlightItemId === "convergence.tabletTargetMode"
            valueFormatter: function(val) {
                return String(val) === "laptop" ? "ラップトップ" : "ウィンドウモード";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.targetMode
                options: [
                    { value: "windowed", label: "ウィンドウモード" },
                    { value: "laptop", label: "ラップトップ" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("convergence.tabletTargetMode", String(v));
                }
            }
        }

        SettingRow {
            configKey: "convergence.keepTabletGestures"
            label: "タブレットジェスチャーを維持"
            description: "コンバージェンス中もタッチ向けジェスチャーを有効のままにします"
            highlighted: root.highlightItemId === "convergence.keepTabletGestures"

            SettingToggle {
                checked: root.keepTabletGestures
                onToggled: function(nextOn) {
                    Config.setStateValue("convergence.keepTabletGestures", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "convergence.override"
            label: "手動プロファイル上書き"
            description: "現在のアクティブプロファイル: " + Profile.activeProfile
            stacked: true
            highlighted: root.highlightItemId === "convergence.override"

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.convergenceOverride
                options: [
                    { value: "auto", label: "自動" },
                    { value: "tablet", label: "タブレット" },
                    { value: "laptop", label: "ラップトップ" },
                    { value: "desktop", label: "デスクトップ" }
                ]
                onSelected: function(v) {
                    Profile.setConvergenceOverride(String(v));
                }
            }
        }

        SettingRow {
            configKey: "tablet.navBarMode"
            label: "ナビゲーションバー"
            description: "下端の操作方式をジェスチャーまたは 3 ボタンから選択します"
            stacked: true
            highlighted: root.highlightItemId === "tablet.navBarMode"
            valueFormatter: function(val) {
                return String(val) === "buttons" ? "3ボタン" : "ジェスチャー";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.navBarMode
                options: [
                    { value: "gestures", label: "ジェスチャー" },
                    { value: "buttons", label: "3ボタン" }
                ]
                onSelected: function(v) {
                    Profile.setNavBarMode(String(v));
                }
            }
        }

        SettingRow {
            configKey: "tablet.autoRotate"
            label: "画面の自動回転"
            description: "加速度センサーに応じて画面の向きを自動で切り替えます"
            highlighted: root.highlightItemId === "tablet.autoRotate"

            SettingToggle {
                checked: root.autoRotateEnabled
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.autoRotate", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "tablet.osk.autoShow"
            label: "futaba 自動 OSK 表示"
            description: "テキスト入力欄フォーカス時にオンスクリーンキーボードを表示します"
            highlighted: root.highlightItemId === "tablet.osk.autoShow"

            SettingToggle {
                checked: root.oskAutoShow
                onToggled: function(nextOn) {
                    if (root.oskAutoSvc && typeof root.oskAutoSvc.setAutoShow === "function") {
                        root.oskAutoSvc.setAutoShow(nextOn);
                    } else {
                        Config.setStateValue("tablet.osk.autoShow", !!nextOn);
                    }
                }
            }
        }

        SettingRow {
            configKey: "tablet.osk.hideOnPhysicalKeyboard"
            label: "物理キーボード接続時に OSK を隠す"
            description: "ハードウェアキーボード接続中は自動 OSK 表示を抑制します"
            highlighted: root.highlightItemId === "tablet.osk.hideOnPhysicalKeyboard"

            SettingToggle {
                checked: root.oskHideOnPhysicalKbd
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.osk.hideOnPhysicalKeyboard", !!nextOn);
                }
            }
        }
    }

    // ==================== GAME MODE GUARDS ====================
    SettingSection {
        objectName: "tabletGameModeSection"
        visible: root.isTabletContext
        width: parent.width
        title: "GAME MODE GUARDS"

        SettingRow {
            configKey: "tablet.gameMode.suppressTouchGestures"
            label: "タッチジェスチャー完全無効化"
            description: "ゲーム中は画面端のタッチジェスチャー領域を完全に非表示にし、操作を一切奪わないようにします"
            highlighted: root.highlightItemId === "tablet.gameMode.suppressTouchGestures"

            SettingToggle {
                checked: root.gmSuppressTouchGestures
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.gameMode.suppressTouchGestures", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "tablet.gameMode.requireDoubleSwipe"
            label: "ダブルスワイプ確認"
            description: "誤操作防止のため端スワイプを 2 回連続時のみ実行します"
            highlighted: root.highlightItemId === "tablet.gameMode.requireDoubleSwipe"

            SettingToggle {
                checked: root.gmRequireDoubleSwipe
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.gameMode.requireDoubleSwipe", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "tablet.gameMode.blockFullscreenGestures"
            label: "全画面ジェスチャー遮断"
            description: "ゲームモード中は 3 本指スワイプなどの全画面ジェスチャーを無効化します"
            highlighted: root.highlightItemId === "tablet.gameMode.blockFullscreenGestures"

            SettingToggle {
                checked: root.gmBlockFullscreenGestures
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.gameMode.blockFullscreenGestures", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "tablet.gameMode.suppressToasts"
            label: "通知トースト抑制"
            description: "プレイ中に非緊急の通知バナーを表示しません"
            highlighted: root.highlightItemId === "tablet.gameMode.suppressToasts"

            SettingToggle {
                checked: root.gmSuppressToasts
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.gameMode.suppressToasts", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "tablet.gameMode.autoOnFullscreen"
            label: "全画面アプリで自動有効化"
            description: "任意の全画面ウィンドウで自動的にゲームモードガードを有効にします"
            highlighted: root.highlightItemId === "tablet.gameMode.autoOnFullscreen"

            SettingToggle {
                checked: root.gmAutoOnFullscreen
                onToggled: function(nextOn) {
                    Config.setStateValue("tablet.gameMode.autoOnFullscreen", !!nextOn);
                }
            }
        }
    }

    // ==================== CAPTURE (ALL HOSTS) ====================
    CaptureSection {
        width: parent.width
        highlightItemId: root.highlightItemId
    }
}
