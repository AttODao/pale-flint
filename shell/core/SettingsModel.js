.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil
.import "Strings.js" as Strings

// Pure model for the decoupled responsive Settings app (categories, search index,
// responsive pane breakpoints, and Config override grouping).
// Zero Quickshell imports; Qt6 QVariantList-safe (uses ListUtil, never Array.isArray).

var DEFAULT_CATEGORY = "display";

var CATEGORIES = [
    {
        id: "display",
        titleKey: "settings.cat.display.title",
        shortTitleKey: "settings.cat.display.short",
        subtitleKey: "settings.cat.display.subtitle",
        title: Strings.t("settings.cat.display.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.display.short", Strings.DEFAULT_LOCALE),
        icon: "󰃟",
        subtitle: Strings.t("settings.cat.display.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: false,
        prefixes: ["display.", "nightlight.", "tablet.display."]
    },
    {
        id: "audio",
        titleKey: "settings.cat.audio.title",
        shortTitleKey: "settings.cat.audio.short",
        subtitleKey: "settings.cat.audio.subtitle",
        title: Strings.t("settings.cat.audio.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.audio.short", Strings.DEFAULT_LOCALE),
        icon: "󰕾",
        subtitle: Strings.t("settings.cat.audio.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: false,
        prefixes: ["audio.", "notifications.", "lockScreen."]
    },
    {
        id: "network",
        titleKey: "settings.cat.network.title",
        shortTitleKey: "settings.cat.network.short",
        subtitleKey: "settings.cat.network.subtitle",
        title: Strings.t("settings.cat.network.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.network.short", Strings.DEFAULT_LOCALE),
        icon: "󰤨",
        subtitle: Strings.t("settings.cat.network.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: false,
        prefixes: []
    },
    {
        id: "appearance",
        titleKey: "settings.cat.appearance.title",
        shortTitleKey: "settings.cat.appearance.short",
        subtitleKey: "settings.cat.appearance.subtitle",
        title: Strings.t("settings.cat.appearance.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.appearance.short", Strings.DEFAULT_LOCALE),
        icon: "󰏘",
        subtitle: Strings.t("settings.cat.appearance.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: false,
        prefixes: ["theme.", "wallpaper."]
    },
    {
        id: "shell",
        titleKey: "settings.cat.shell.title",
        shortTitleKey: "settings.cat.shell.short",
        subtitleKey: "settings.cat.shell.subtitle",
        title: Strings.t("settings.cat.shell.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.shell.short", Strings.DEFAULT_LOCALE),
        icon: "󰕮",
        subtitle: Strings.t("settings.cat.shell.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: false,
        prefixes: ["bar.", "dock.", "quickSettings."]
    },
    {
        id: "tablet",
        titleKey: "settings.cat.tablet.title",
        shortTitleKey: "settings.cat.tablet.short",
        subtitleKey: "settings.cat.tablet.subtitle",
        title: Strings.t("settings.cat.tablet.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.tablet.short", Strings.DEFAULT_LOCALE),
        icon: "󰓶",
        subtitle: Strings.t("settings.cat.tablet.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: true,
        prefixes: ["tablet.", "convergence."]
    },
    {
        id: "system",
        titleKey: "settings.cat.system.title",
        shortTitleKey: "settings.cat.system.short",
        subtitleKey: "settings.cat.system.subtitle",
        title: Strings.t("settings.cat.system.title", Strings.DEFAULT_LOCALE),
        shortTitle: Strings.t("settings.cat.system.short", Strings.DEFAULT_LOCALE),
        icon: "󰒓",
        subtitle: Strings.t("settings.cat.system.subtitle", Strings.DEFAULT_LOCALE),
        tabletOnly: false,
        prefixes: ["idle.", "profile", "shell.", "integrations.", "greeter.", "tablet.power."]
    }
];

function _materializeCategory(cat, locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    return {
        id: cat.id,
        titleKey: cat.titleKey,
        shortTitleKey: cat.shortTitleKey,
        subtitleKey: cat.subtitleKey,
        title: Strings.t(cat.titleKey, loc),
        shortTitle: Strings.t(cat.shortTitleKey, loc),
        icon: cat.icon,
        subtitle: Strings.t(cat.subtitleKey, loc),
        tabletOnly: cat.tabletOnly,
        prefixes: ListUtil.toArray(cat.prefixes)
    };
}

var SEARCH_ITEMS = [
    // Category 1: Display & Nightlight
    {
        id: "display.brightness",
        categoryId: "display",
        labelKey: "settings.item.display.brightness.label",
        descKey: "settings.item.display.brightness.desc",
        configKey: "",
        keywords: "brightness backlight screen 輝度 明るさ 画面 バックライト",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.extraDim.enable",
        categoryId: "display",
        labelKey: "settings.item.display.extraDim.enable.label",
        descKey: "settings.item.display.extraDim.enable.desc",
        configKey: "display.extraDim.enable",
        keywords: "extra dim overlay darken night 暗く 極低輝度 オーバーレイ",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.extraDim.intensity",
        categoryId: "display",
        labelKey: "settings.item.display.extraDim.intensity.label",
        descKey: "settings.item.display.extraDim.intensity.desc",
        configKey: "display.extraDim.intensity",
        keywords: "extra dim intensity opacity strength 暗さ 強度 減光",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.enabled",
        categoryId: "display",
        labelKey: "settings.item.nightlight.enabled.label",
        descKey: "settings.item.nightlight.enabled.desc",
        configKey: "nightlight.enabled",
        keywords: "nightlight night light hyprsunset wlsunset blue light 夜間照明 ブルーライト 色温度",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.force",
        categoryId: "display",
        labelKey: "settings.item.nightlight.force.label",
        descKey: "settings.item.nightlight.force.desc",
        configKey: "nightlight.force",
        keywords: "nightlight force always on constant continuous schedule 常時 適用 ずっと 固定 夜間照明 色温度",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.nightTemp",
        categoryId: "display",
        labelKey: "settings.item.nightlight.nightTemp.label",
        descKey: "settings.item.nightlight.nightTemp.desc",
        configKey: "nightlight.nightTemp",
        keywords: "night temperature kelvin warm 色温度 夜間 ケルビン 暖色",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.dayTemp",
        categoryId: "display",
        labelKey: "settings.item.nightlight.dayTemp.label",
        descKey: "settings.item.nightlight.dayTemp.desc",
        configKey: "nightlight.dayTemp",
        keywords: "day temperature kelvin 色温度 日中 ケルビン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.disableOnHdr",
        categoryId: "display",
        labelKey: "settings.item.nightlight.disableOnHdr.label",
        descKey: "settings.item.nightlight.disableOnHdr.desc",
        configKey: "nightlight.disableOnHdr",
        keywords: "hdr skip auto disable 自動スキップ 無効 nix",
        tabletOnly: false,
        nixReadOnly: true,
        legacyOnly: false
    },
    {
        id: "display.refreshRate",
        categoryId: "display",
        labelKey: "settings.item.display.refreshRate.label",
        descKey: "settings.item.display.refreshRate.desc",
        configKey: "tablet.display.refreshRate",
        keywords: "refresh rate hz fps 駆動周波数 リフレッシュレート",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.battery60Hz",
        categoryId: "display",
        labelKey: "settings.item.display.battery60Hz.label",
        descKey: "settings.item.display.battery60Hz.desc",
        configKey: "tablet.display.battery60Hz",
        keywords: "battery 60hz 60 refresh rate power save バッテリー 電池 省電力 リフレッシュレート 駆動周波数",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.monitors",
        categoryId: "display",
        labelKey: "settings.item.display.monitors.label",
        descKey: "settings.item.display.monitors.desc",
        configKey: "",
        keywords: "monitor topology output resolution scale マルチモニター 解像度 スケール 配置 nix",
        tabletOnly: false,
        nixReadOnly: true,
        legacyOnly: false
    },

    // Category 2: Audio & Notifications
    {
        id: "audio.outputSink",
        categoryId: "audio",
        labelKey: "settings.item.audio.outputSink.label",
        descKey: "settings.item.audio.outputSink.desc",
        configKey: "",
        keywords: "output sink speaker headphone audio 出力 スピーカー ヘッドホン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.volume",
        categoryId: "audio",
        labelKey: "settings.item.audio.volume.label",
        descKey: "settings.item.audio.volume.desc",
        configKey: "",
        keywords: "volume master mute sound 音量 ミュート 消音 マスター",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.overdrive",
        categoryId: "audio",
        labelKey: "settings.item.audio.overdrive.label",
        descKey: "settings.item.audio.overdrive.desc",
        configKey: "audio.overdrive",
        keywords: "overdrive boost 150 100 max volume 増幅 オーバードライブ 音量上限",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.inputSource",
        categoryId: "audio",
        labelKey: "settings.item.audio.inputSource.label",
        descKey: "settings.item.audio.inputSource.desc",
        configKey: "",
        keywords: "input source mic microphone 入力 マイク",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.micVolume",
        categoryId: "audio",
        labelKey: "settings.item.audio.micVolume.label",
        descKey: "settings.item.audio.micVolume.desc",
        configKey: "",
        keywords: "mic microphone volume mute マイク 音量 ミュート",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.appMixer",
        categoryId: "audio",
        labelKey: "settings.item.audio.appMixer.label",
        descKey: "settings.item.audio.appMixer.desc",
        configKey: "",
        keywords: "app mixer stream pipewire アプリ別 ミキサー 音量 ストリーム",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.dnd",
        categoryId: "audio",
        labelKey: "settings.item.notifications.dnd.label",
        descKey: "settings.item.notifications.dnd.desc",
        configKey: "notifications.dnd",
        keywords: "dnd do not disturb mute notification おやすみ サイレント 通知オフ",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.chimeEnabled",
        categoryId: "audio",
        labelKey: "settings.item.notifications.chimeEnabled.label",
        descKey: "settings.item.notifications.chimeEnabled.desc",
        configKey: "notifications.chimeEnabled",
        keywords: "chime sound notification bell 通知音 チャイム",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.wakeScreenOnLock",
        categoryId: "audio",
        labelKey: "settings.item.notifications.wakeScreenOnLock.label",
        descKey: "settings.item.notifications.wakeScreenOnLock.desc",
        configKey: "notifications.wakeScreenOnLock",
        keywords: "wake lock screen notification dpms 画面点灯 ロック 通知",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.peekDurationSec",
        categoryId: "audio",
        labelKey: "settings.item.notifications.peekDurationSec.label",
        descKey: "settings.item.notifications.peekDurationSec.desc",
        configKey: "notifications.peekDurationSec",
        keywords: "peek duration timeout seconds 点灯時間 秒 ロック 通知",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "lockScreen.hideNotificationContent",
        categoryId: "audio",
        labelKey: "settings.item.lockScreen.hideNotificationContent.label",
        descKey: "settings.item.lockScreen.hideNotificationContent.desc",
        configKey: "lockScreen.hideNotificationContent",
        keywords: "hide mask privacy content lock notification プライバシー 内容 隠す ロック",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "lockScreen.showMedia",
        categoryId: "audio",
        labelKey: "settings.item.lockScreen.showMedia.label",
        descKey: "settings.item.lockScreen.showMedia.desc",
        configKey: "lockScreen.showMedia",
        keywords: "media mpris music player lock メディア 再生 ロック画面",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 3: Network & VPN
    {
        id: "network.wifi",
        categoryId: "network",
        labelKey: "settings.item.network.wifi.label",
        descKey: "settings.item.network.wifi.desc",
        configKey: "",
        keywords: "wifi wi-fi wireless network ssid wpa 無線 ネットワーク",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "network.bluetooth",
        categoryId: "network",
        labelKey: "settings.item.network.bluetooth.label",
        descKey: "settings.item.network.bluetooth.desc",
        configKey: "",
        keywords: "bluetooth bt pair device battery ペアリング 周辺機器 バッテリー 電池",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "network.bluetoothUnnamed",
        categoryId: "network",
        labelKey: "settings.item.network.bluetoothUnnamed.label",
        descKey: "settings.item.network.bluetoothUnnamed.desc",
        configKey: "",
        keywords: "unnamed bluetooth hidden mac 名前なし 非表示",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "network.tailscale",
        categoryId: "network",
        labelKey: "settings.item.network.tailscale.label",
        descKey: "settings.item.network.tailscale.desc",
        configKey: "",
        keywords: "tailscale vpn peer exit node 出口ノード ピア",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 4: Appearance (dark-only; zero density placebo)
    {
        id: "wallpaper.path",
        categoryId: "appearance",
        labelKey: "settings.item.wallpaper.path.label",
        descKey: "settings.item.wallpaper.path.desc",
        configKey: "wallpaper.path",
        keywords: "wallpaper background image picture photo gallery file picker 壁紙 背景 画像 写真 変更 ギャラリー",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "wallpaper.mode",
        categoryId: "appearance",
        labelKey: "settings.item.wallpaper.mode.label",
        descKey: "settings.item.wallpaper.mode.desc",
        configKey: "wallpaper.mode",
        keywords: "wallpaper mode builtin external daemon linux-wallpaperengine neowall 壁紙 方式 内蔵 外部 デーモン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.preset",
        categoryId: "appearance",
        labelKey: "settings.item.theme.preset.label",
        descKey: "settings.item.theme.preset.desc",
        configKey: "theme.preset",
        keywords: "palette preset mineral monochrome everforest theme dark パレット テーマ 色 ダーク",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.fontScale",
        categoryId: "appearance",
        labelKey: "settings.item.theme.fontScale.label",
        descKey: "settings.item.theme.fontScale.desc",
        configKey: "theme.fontScale",
        keywords: "font scale size text typography 文字サイズ フォント スケール 大きさ",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.reducedMotion",
        categoryId: "appearance",
        labelKey: "settings.item.theme.reducedMotion.label",
        descKey: "settings.item.theme.reducedMotion.desc",
        configKey: "theme.reducedMotion",
        keywords: "reduced motion animation transition アニメーション モーション 低減",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.badgeStyle",
        categoryId: "appearance",
        labelKey: "settings.item.theme.badgeStyle.label",
        descKey: "settings.item.theme.badgeStyle.desc",
        configKey: "theme.badgeStyle",
        keywords: "badge color oxide accent alert 未読 バッジ 色",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.radiusStyle",
        categoryId: "appearance",
        labelKey: "settings.item.theme.radiusStyle.label",
        descKey: "settings.item.theme.radiusStyle.desc",
        configKey: "theme.radiusStyle",
        keywords: "corner radius style sharp rounded pill 角丸 スタイル レガシー",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: true
    },
    {
        id: "theme.surfaceOpacity",
        categoryId: "appearance",
        labelKey: "settings.item.theme.surfaceOpacity.label",
        descKey: "settings.item.theme.surfaceOpacity.desc",
        configKey: "theme.surfaceOpacity",
        keywords: "opacity alpha transparency surface 不透明度 透過 レガシー",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: true
    },

    // Category 5: Shell / Bar / Dock / Quick Settings
    {
        id: "bar.position",
        categoryId: "shell",
        labelKey: "settings.item.bar.position.label",
        descKey: "settings.item.bar.position.desc",
        configKey: "bar.position",
        keywords: "bar position top bottom ステータスバー 位置 上 下",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.tabletAlwaysVisible",
        categoryId: "shell",
        labelKey: "settings.item.bar.tabletAlwaysVisible.label",
        descKey: "settings.item.bar.tabletAlwaysVisible.desc",
        configKey: "bar.tabletAlwaysVisible",
        keywords: "tablet slim bar always visible スリムバー 常時表示 ステータスバー",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.clockFormat",
        categoryId: "shell",
        labelKey: "settings.item.bar.clockFormat.label",
        descKey: "settings.item.bar.clockFormat.desc",
        configKey: "bar.clockFormat",
        keywords: "clock time date format seconds 時計 時刻 日付 秒 フォーマット",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.hideClockOnHome",
        categoryId: "shell",
        labelKey: "settings.item.bar.hideClockOnHome.label",
        descKey: "settings.item.bar.hideClockOnHome.desc",
        configKey: "bar.hideClockOnHome",
        keywords: "clock home hide duplicate 時計 ホーム 重複 非表示",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.privacyIndicator",
        categoryId: "shell",
        labelKey: "settings.item.bar.privacyIndicator.label",
        descKey: "settings.item.bar.privacyIndicator.desc",
        configKey: "bar.privacyIndicator",
        keywords: "privacy indicator dot mic camera recording プライバシー ドット マイク 録画",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.sysmon.showCpu",
        categoryId: "shell",
        labelKey: "settings.item.bar.sysmon.showCpu.label",
        descKey: "settings.item.bar.sysmon.showCpu.desc",
        configKey: "bar.sysmon.showCpu",
        keywords: "sysmon cpu usage monitor モニター 使用率",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.sysmon.showMemory",
        categoryId: "shell",
        labelKey: "settings.item.bar.sysmon.showMemory.label",
        descKey: "settings.item.bar.sysmon.showMemory.desc",
        configKey: "bar.sysmon.showMemory",
        keywords: "sysmon ram memory usage メモリ 使用量",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.sysmon.showTemp",
        categoryId: "shell",
        labelKey: "settings.item.bar.sysmon.showTemp.label",
        descKey: "settings.item.bar.sysmon.showTemp.desc",
        configKey: "bar.sysmon.showTemp",
        keywords: "sysmon temp temperature thermal celsius 温度 サーマル",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.mode",
        categoryId: "shell",
        labelKey: "settings.item.dock.mode.label",
        descKey: "settings.item.dock.mode.desc",
        configKey: "dock.enabled",
        keywords: "dock visibility autohide smart off ドック 表示 自動非表示 スマート",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.reserveSpace",
        categoryId: "shell",
        labelKey: "settings.item.dock.reserveSpace.label",
        descKey: "settings.item.dock.reserveSpace.desc",
        configKey: "dock.reserveSpace",
        keywords: "dock reserve space exclusive zone ドック 領域 予約",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.maxRecentApps",
        categoryId: "shell",
        labelKey: "settings.item.dock.maxRecentApps.label",
        descKey: "settings.item.dock.maxRecentApps.desc",
        configKey: "dock.maxRecentApps",
        keywords: "dock recent apps count max ドック 最近 アプリ 件数",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.pinned",
        categoryId: "shell",
        labelKey: "settings.item.dock.pinned.label",
        descKey: "settings.item.dock.pinned.desc",
        configKey: "dock.pinned",
        keywords: "dock pinned reset nix default ピン留め リセット 既定値",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "quickSettings.layout",
        categoryId: "shell",
        labelKey: "settings.item.quickSettings.layout.label",
        descKey: "settings.item.quickSettings.layout.desc",
        configKey: "quickSettings.layout",
        keywords: "quick settings layout ipados material auto クイック設定 レイアウト",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "quickSettings.tiles",
        categoryId: "shell",
        labelKey: "settings.item.quickSettings.tiles.label",
        descKey: "settings.item.quickSettings.tiles.desc",
        configKey: "quickSettings.tiles",
        keywords: "quick settings tiles reorder editor hide show クイック設定 タイル 並び替え 編集",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 6: Tablet & Windowing (+ Capture shared on PC via desktopCategoryId)
    {
        id: "tablet.displayMode",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.displayMode.label",
        descKey: "settings.item.tablet.displayMode.desc",
        configKey: "tablet.displayMode",
        keywords: "tablet windowed fullscreen mode タブレット ウィンドウ 全画面 表示モード",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.defaultWindowMode",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.defaultWindowMode.label",
        descKey: "settings.item.tablet.defaultWindowMode.desc",
        configKey: "tablet.defaultWindowMode",
        keywords: "default window mode maximized freeform 最大化 フリーフォーム ウィンドウ",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.muteHiddenApps",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.muteHiddenApps.label",
        descKey: "settings.item.tablet.muteHiddenApps.desc",
        configKey: "tablet.muteHiddenApps",
        keywords: "mute hidden background audio bgm バックグラウンド 消音 ミュート 音声",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.slideOver.edge",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.slideOver.edge.label",
        descKey: "settings.item.tablet.slideOver.edge.desc",
        configKey: "tablet.slideOver.edge",
        keywords: "slide over edge left right スライドオーバー 端 左 右",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.freeform.stashEdge",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.freeform.stashEdge.label",
        descKey: "settings.item.tablet.freeform.stashEdge.desc",
        configKey: "tablet.freeform.stashEdge",
        keywords: "freeform stash edge left right スタッシュ 退避 端 左 右",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.autoSwitch",
        categoryId: "tablet",
        labelKey: "settings.item.convergence.autoSwitch.label",
        descKey: "settings.item.convergence.autoSwitch.desc",
        configKey: "convergence.autoSwitch",
        keywords: "convergence auto switch keyboard pointer コンバージェンス 自動切替 物理",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.tabletTargetMode",
        categoryId: "tablet",
        labelKey: "settings.item.convergence.tabletTargetMode.label",
        descKey: "settings.item.convergence.tabletTargetMode.desc",
        configKey: "convergence.tabletTargetMode",
        keywords: "convergence target mode windowed laptop コンバージェンス 移行先 ラップトップ",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.keepTabletGestures",
        categoryId: "tablet",
        labelKey: "settings.item.convergence.keepTabletGestures.label",
        descKey: "settings.item.convergence.keepTabletGestures.desc",
        configKey: "convergence.keepTabletGestures",
        keywords: "convergence keep tablet gestures ジェスチャー 維持",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.override",
        categoryId: "tablet",
        labelKey: "settings.item.convergence.override.label",
        descKey: "settings.item.convergence.override.desc",
        configKey: "convergence.override",
        keywords: "profile convergence override manual auto tablet laptop desktop プロファイル 手動 上書き",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.navBarMode",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.navBarMode.label",
        descKey: "settings.item.tablet.navBarMode.desc",
        configKey: "tablet.navBarMode",
        keywords: "gesture nav bar buttons ジェスチャー ナビ ボタン 3ボタン",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.autoRotate",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.autoRotate.label",
        descKey: "settings.item.tablet.autoRotate.desc",
        configKey: "tablet.autoRotate",
        keywords: "auto rotate rotation lock orientation 自動回転 回転ロック 向き",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.osk.autoShow",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.osk.autoShow.label",
        descKey: "settings.item.tablet.osk.autoShow.desc",
        configKey: "tablet.osk.autoShow",
        keywords: "osk keyboard futaba auto show キーボード 自動表示",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.osk.hideOnPhysicalKeyboard",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.osk.hideOnPhysicalKeyboard.label",
        descKey: "settings.item.tablet.osk.hideOnPhysicalKeyboard.desc",
        configKey: "tablet.osk.hideOnPhysicalKeyboard",
        keywords: "osk keyboard physical hide キーボード 物理 非表示 抑制",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.suppressTouchGestures",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.gameMode.suppressTouchGestures.label",
        descKey: "settings.item.tablet.gameMode.suppressTouchGestures.desc",
        configKey: "tablet.gameMode.suppressTouchGestures",
        keywords: "game mode suppress touch gestures overlay passthrough edge ゲームモード タッチ ジェスチャー 抑制 無効化 オーバーレイ",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.requireDoubleSwipe",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.gameMode.requireDoubleSwipe.label",
        descKey: "settings.item.tablet.gameMode.requireDoubleSwipe.desc",
        configKey: "tablet.gameMode.requireDoubleSwipe",
        keywords: "game mode double swipe guard ゲームモード ダブルスワイプ 誤操作",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.blockFullscreenGestures",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.gameMode.blockFullscreenGestures.label",
        descKey: "settings.item.tablet.gameMode.blockFullscreenGestures.desc",
        configKey: "tablet.gameMode.blockFullscreenGestures",
        keywords: "game mode block fullscreen gestures ゲームモード 全画面 ジェスチャー 遮断",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.suppressToasts",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.gameMode.suppressToasts.label",
        descKey: "settings.item.tablet.gameMode.suppressToasts.desc",
        configKey: "tablet.gameMode.suppressToasts",
        keywords: "game mode suppress toasts notification ゲームモード 通知 トースト 抑制",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.autoOnFullscreen",
        categoryId: "tablet",
        labelKey: "settings.item.tablet.gameMode.autoOnFullscreen.label",
        descKey: "settings.item.tablet.gameMode.autoOnFullscreen.desc",
        configKey: "tablet.gameMode.autoOnFullscreen",
        keywords: "game mode auto fullscreen ゲームモード 全画面 自動",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "integrations.recorder.source",
        categoryId: "tablet",
        desktopCategoryId: "system",
        labelKey: "settings.item.integrations.recorder.source.label",
        descKey: "settings.item.integrations.recorder.source.desc",
        configKey: "integrations.recorder.source",
        keywords: "recorder screen capture source focused portal 録画 ソース フォーカス ポータル",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "integrations.screenshot.previewToast",
        categoryId: "tablet",
        desktopCategoryId: "system",
        labelKey: "settings.item.integrations.screenshot.previewToast.label",
        descKey: "settings.item.integrations.screenshot.previewToast.desc",
        configKey: "integrations.screenshot.previewToast",
        keywords: "screenshot preview toast capture スクリーンショット プレビュー トースト 通知",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 7: System / Power / Nix
    {
        id: "shell.locale",
        categoryId: "system",
        labelKey: "settings.item.shell.locale.label",
        descKey: "settings.item.shell.locale.desc",
        configKey: "shell.locale",
        keywords: "locale language english japanese en ja 言語 日本語 英語",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.powerProfile",
        categoryId: "system",
        labelKey: "settings.item.system.powerProfile.label",
        descKey: "settings.item.system.powerProfile.desc",
        configKey: "tablet.power.powerProfile",
        keywords: "power profile saver balanced performance 電源 プロファイル 省電力 高性能",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.chargeLimit",
        categoryId: "system",
        labelKey: "settings.item.system.chargeLimit.label",
        descKey: "settings.item.system.chargeLimit.desc",
        configKey: "tablet.power.chargeLimitPercent",
        keywords: "charge limit battery conservation 75 80 85 90 充電上限 バッテリー 保護",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.caffeine",
        categoryId: "system",
        labelKey: "settings.item.system.caffeine.label",
        descKey: "settings.item.system.caffeine.desc",
        configKey: "",
        keywords: "caffeine idle inhibitor keep awake sleep スリープ抑止 アイドル カフェイン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.lockAfterSec",
        categoryId: "system",
        labelKey: "settings.item.idle.lockAfterSec.label",
        descKey: "settings.item.idle.lockAfterSec.desc",
        configKey: "idle.lockAfterSec",
        keywords: "idle lock timeout seconds アイドル ロック 自動ロック 時間",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.screenOffAfterSec",
        categoryId: "system",
        labelKey: "settings.item.idle.screenOffAfterSec.label",
        descKey: "settings.item.idle.screenOffAfterSec.desc",
        configKey: "idle.screenOffAfterSec",
        keywords: "idle screen off dpms timeout アイドル 画面オフ スリープ 時間",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.suspendAfterSec",
        categoryId: "system",
        labelKey: "settings.item.idle.suspendAfterSec.label",
        descKey: "settings.item.idle.suspendAfterSec.desc",
        configKey: "idle.suspendAfterSec",
        keywords: "idle suspend sleep timeout アイドル サスペンド スリープ 時間",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.suspendOnAc",
        categoryId: "system",
        labelKey: "settings.item.idle.suspendOnAc.label",
        descKey: "settings.item.idle.suspendOnAc.desc",
        configKey: "idle.suspendOnAc",
        keywords: "idle suspend ac charger power 充電 ac サスペンド",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.overrides",
        categoryId: "system",
        labelKey: "settings.item.system.overrides.label",
        descKey: "settings.item.system.overrides.desc",
        configKey: "",
        keywords: "nix override reset default state.json オーバーライド リセット 既定値",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.caldavSync",
        categoryId: "system",
        labelKey: "settings.item.system.caldavSync.label",
        descKey: "settings.item.system.caldavSync.desc",
        configKey: "",
        keywords: "caldav calendar sync refresh カレンダー 同期",
        tabletOnly: false,
        nixReadOnly: true,
        legacyOnly: false
    },
    {
        id: "system.managedByNix",
        categoryId: "system",
        labelKey: "settings.item.system.managedByNix.label",
        descKey: "settings.item.system.managedByNix.desc",
        configKey: "",
        keywords: "managed by nix config state path version profile パス バージョン",
        tabletOnly: false,
        nixReadOnly: true,
        legacyOnly: false
    }
];

function resolvePaneMode(width) {
    var w = Number(width);
    if (!isFinite(w)) return "drilldown";
    if (w >= 720) return "sidebar";
    if (w >= 520) return "rail";
    return "drilldown";
}

function isValidCategory(categoryId) {
    var target = String(categoryId || "").trim().toLowerCase();
    if (!target) return false;
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].id === target) return true;
    }
    return false;
}

function getCategory(categoryId, locale) {
    var target = String(categoryId || "").trim().toLowerCase();
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].id === target) return _materializeCategory(CATEGORIES[i], locale);
    }
    return _materializeCategory(CATEGORIES[0], locale);
}

function visibleCategories(isTabletContext, locale) {
    var out = [];
    for (var i = 0; i < CATEGORIES.length; i++) {
        var cat = CATEGORIES[i];
        if (cat.tabletOnly && !isTabletContext) continue;
        out.push(_materializeCategory(cat, locale));
    }
    return out;
}

function keyMatchesPrefix(dottedKey, prefix) {
    var k = String(dottedKey || "").trim();
    var p = String(prefix || "").trim();
    if (!k || !p) return false;
    if (p.charAt(p.length - 1) === ".") {
        return k.indexOf(p) === 0;
    }
    return k === p || k.indexOf(p + ".") === 0;
}

function resolveCategoryForKey(dottedKey) {
    var bestCategoryId = "";
    var bestPrefixLen = -1;
    for (var i = 0; i < CATEGORIES.length; i++) {
        var cat = CATEGORIES[i];
        var prefixes = ListUtil.toArray(cat.prefixes);
        for (var j = 0; j < prefixes.length; j++) {
            var p = String(prefixes[j] || "").trim();
            if (!p) continue;
            if (keyMatchesPrefix(dottedKey, p) && p.length > bestPrefixLen) {
                bestPrefixLen = p.length;
                bestCategoryId = cat.id;
            }
        }
    }
    return bestCategoryId;
}

function keyBelongsToCategory(dottedKey, categoryId) {
    var target = String(categoryId || "").trim().toLowerCase();
    if (!target || !isValidCategory(target)) return false;
    return resolveCategoryForKey(dottedKey) === target;
}

function buildOverrideKeySet(overrideList) {
    var set = {};
    var arr = ListUtil.toArray(overrideList);
    for (var i = 0; i < arr.length; i++) {
        var entry = arr[i];
        if (!entry) continue;
        var key = (typeof entry === "string") ? entry : String(entry.key || "");
        if (key.length > 0) set[key] = true;
    }
    return set;
}

function countCategoryOverrides(overrideList, categoryId) {
    var arr = ListUtil.toArray(overrideList);
    var count = 0;
    for (var i = 0; i < arr.length; i++) {
        var entry = arr[i];
        if (!entry) continue;
        var key = (typeof entry === "string") ? entry : String(entry.key || "");
        if (keyBelongsToCategory(key, categoryId)) {
            count++;
        }
    }
    return count;
}

function categoryPrefixes(categoryId) {
    var cat = getCategory(categoryId);
    if (!cat || cat.id !== String(categoryId || "").trim().toLowerCase()) return [];
    return ListUtil.toArray(cat.prefixes);
}

function filterItems(query, onlyOverridden, overrideSet, isTabletContext, options) {
    var q = String(query || "").trim().toLowerCase();
    var tokens = q.length > 0 ? q.split(/\s+/) : [];
    var ovSet = (overrideSet && typeof overrideSet === "object") ? overrideSet : {};
    var hideLegacy = !!(options && options.isMineral === true);
    var loc = Strings.normalizeLocale(options && options.locale) || Strings.DEFAULT_LOCALE;
    var out = [];

    for (var i = 0; i < SEARCH_ITEMS.length; i++) {
        var item = SEARCH_ITEMS[i];
        if (item.tabletOnly && !isTabletContext) continue;
        if (hideLegacy && item.legacyOnly) continue;

        var isItemOverridden = !!(item.configKey && ovSet[item.configKey]);
        if (onlyOverridden && !isItemOverridden) continue;

        var effectiveCategoryId = (!isTabletContext && item.desktopCategoryId)
            ? item.desktopCategoryId
            : item.categoryId;
        var cat = getCategory(effectiveCategoryId, loc);
        var label = Strings.t(item.labelKey, loc);
        var description = Strings.t(item.descKey, loc);
        var enLabel = Strings.t(item.labelKey, "en");
        var enDesc = Strings.t(item.descKey, "en");
        var jaLabel = Strings.t(item.labelKey, "ja");
        var jaDesc = Strings.t(item.descKey, "ja");

        if (tokens.length > 0) {
            var haystack = (
                enLabel + " " +
                enDesc + " " +
                jaLabel + " " +
                jaDesc + " " +
                item.configKey + " " +
                item.keywords + " " +
                (cat ? (cat.title + " " + cat.id) : "")
            ).toLowerCase();

            var matched = true;
            for (var t = 0; t < tokens.length; t++) {
                if (haystack.indexOf(tokens[t]) === -1) {
                    matched = false;
                    break;
                }
            }
            if (!matched) continue;
        }

        out.push({
            id: item.id,
            categoryId: effectiveCategoryId,
            categoryTitle: cat ? cat.shortTitle : "",
            label: label,
            description: description,
            configKey: item.configKey,
            tabletOnly: item.tabletOnly,
            nixReadOnly: item.nixReadOnly,
            legacyOnly: item.legacyOnly,
            overridden: isItemOverridden
        });
    }
    return out;
}

function formatValue(val, locale) {
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    if (val === undefined || val === null || val === "") return Strings.t("valueDefault", loc);
    if (typeof val === "boolean") return val ? "ON" : "OFF";
    if (typeof val === "number") {
        if (!isFinite(val)) return Strings.t("valueDefault", loc);
        return String(Math.round(val * 100) / 100);
    }
    if (ListUtil.isListLike(val)) {
        var arr = ListUtil.toArray(val);
        if (arr.length === 0) return Strings.t("valueEmptyDefault", loc);
        return Strings.t("valueCountItems", loc, { count: arr.length });
    }
    if (typeof val === "object") {
        return Strings.t("valueObject", loc);
    }
    return String(val);
}
