.pragma library

.import "ListUtil.js" as ListUtil

// Pure model for the decoupled responsive Settings app (categories, search index,
// responsive pane breakpoints, and Config override grouping).
// Zero Quickshell imports; Qt6 QVariantList-safe (uses ListUtil, never Array.isArray).

var DEFAULT_CATEGORY = "display";

var CATEGORIES = [
    {
        id: "display",
        title: "ディスプレイ・夜間照明",
        shortTitle: "ディスプレイ",
        icon: "󰃟",
        subtitle: "輝度・Extra Dim・Nightlight・リフレッシュレート",
        tabletOnly: false,
        prefixes: ["display.", "nightlight."]
    },
    {
        id: "audio",
        title: "サウンド・通知",
        shortTitle: "サウンド",
        icon: "󰕾",
        subtitle: "入出力・Overdrive・アプリ別音量・通知とロック画面",
        tabletOnly: false,
        prefixes: ["audio.", "notifications.", "lockScreen."]
    },
    {
        id: "network",
        title: "通信・VPN",
        shortTitle: "通信",
        icon: "󰤨",
        subtitle: "Wi-Fi・Bluetooth・Tailscale",
        tabletOnly: false,
        prefixes: []
    },
    {
        id: "appearance",
        title: "外観",
        shortTitle: "外観",
        icon: "󰏘",
        subtitle: "パレット・文字サイズ・アニメーション・バッジ",
        tabletOnly: false,
        prefixes: ["theme."]
    },
    {
        id: "shell",
        title: "シェル・バー・ドック",
        shortTitle: "シェル",
        icon: "󰕮",
        subtitle: "ステータスバー・ドック・クイック設定タイル",
        tabletOnly: false,
        prefixes: ["bar.", "dock.", "quickSettings."]
    },
    {
        id: "tablet",
        title: "タブレット・ウィンドウ",
        shortTitle: "タブレット",
        icon: "󰓶",
        subtitle: "表示モード・ジェスチャー・OSK・Slide Over",
        tabletOnly: true,
        prefixes: ["tablet.", "convergence."]
    },
    {
        id: "system",
        title: "システム・電源・Nix",
        shortTitle: "システム",
        icon: "󰒓",
        subtitle: "電源・アイドル・充電制限・Nix オーバーライド",
        tabletOnly: false,
        prefixes: ["idle.", "profile", "shell.", "wallpaper.", "integrations.", "greeter."]
    }
];

var SEARCH_ITEMS = [
    // Category 1: Display & Nightlight
    {
        id: "display.brightness",
        categoryId: "display",
        label: "画面の明るさ",
        description: "バックライト輝度を調整します",
        configKey: "",
        keywords: "brightness backlight screen 輝度 明るさ 画面 バックライト",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.extraDim.enable",
        categoryId: "display",
        label: "Extra Dim (極低輝度)",
        description: "最小輝度よりさらに画面を暗くします",
        configKey: "display.extraDim.enable",
        keywords: "extra dim overlay darken night 暗く 極低輝度 オーバーレイ",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.extraDim.intensity",
        categoryId: "display",
        label: "Extra Dim の強度",
        description: "減光の濃さ (10%–75% 安全上限)",
        configKey: "display.extraDim.intensity",
        keywords: "extra dim intensity opacity strength 暗さ 強度 減光",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.enabled",
        categoryId: "display",
        label: "夜間照明 (Nightlight)",
        description: "色温度を暖色にシフトして目の負担を軽減します",
        configKey: "nightlight.enabled",
        keywords: "nightlight night light hyprsunset wlsunset blue light 夜間照明 ブルーライト 色温度",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.nightTemp",
        categoryId: "display",
        label: "夜間の色温度",
        description: "2500K–5500K の範囲で暖かさを設定します",
        configKey: "nightlight.nightTemp",
        keywords: "night temperature kelvin warm 色温度 夜間 ケルビン 暖色",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.dayTemp",
        categoryId: "display",
        label: "日中の色温度",
        description: "wlsunset 使用時の基準色温度",
        configKey: "nightlight.dayTemp",
        keywords: "day temperature kelvin 色温度 日中 ケルビン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "nightlight.disableOnHdr",
        categoryId: "display",
        label: "HDR 時の自動スキップ",
        description: "HDR ディスプレイ検出時は色温度変更を自動無効化します",
        configKey: "nightlight.disableOnHdr",
        keywords: "hdr skip auto disable 自動スキップ 無効 nix",
        tabletOnly: false,
        nixReadOnly: true,
        legacyOnly: false
    },
    {
        id: "display.refreshRate",
        categoryId: "display",
        label: "リフレッシュレート",
        description: "接続中ディスプレイの駆動周波数 (Hz)",
        configKey: "",
        keywords: "refresh rate hz fps 駆動周波数 リフレッシュレート",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.battery60Hz",
        categoryId: "display",
        label: "バッテリー駆動時に 60 Hz へ切り替え",
        description: "バッテリー駆動中は 60 Hz に落とし、AC 接続時は元のリフレッシュレートへ自動復帰します",
        configKey: "tablet.display.battery60Hz",
        keywords: "battery 60hz 60 refresh rate power save バッテリー 電池 省電力 リフレッシュレート 駆動周波数",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "display.monitors",
        categoryId: "display",
        label: "マルチモニター構成",
        description: "解像度・スケール・配置は Nix で管理されています",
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
        label: "出力デバイス",
        description: "スピーカーやヘッドホンを選択します",
        configKey: "",
        keywords: "output sink speaker headphone audio 出力 スピーカー ヘッドホン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.volume",
        categoryId: "audio",
        label: "マスター音量・ミュート",
        description: "システム全体の音量と消音状態",
        configKey: "",
        keywords: "volume master mute sound 音量 ミュート 消音 マスター",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.overdrive",
        categoryId: "audio",
        label: "音量 Overdrive (最大 150%)",
        description: "出力上限を 100% から 150% に拡張します",
        configKey: "audio.overdrive",
        keywords: "overdrive boost 150 100 max volume 増幅 オーバードライブ 音量上限",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.inputSource",
        categoryId: "audio",
        label: "入力デバイス (マイク)",
        description: "音声入力に使うマイクを選択します",
        configKey: "",
        keywords: "input source mic microphone 入力 マイク",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.micVolume",
        categoryId: "audio",
        label: "マイク音量・ミュート",
        description: "入力レベルとマイク消音状態",
        configKey: "",
        keywords: "mic microphone volume mute マイク 音量 ミュート",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "audio.appMixer",
        categoryId: "audio",
        label: "アプリ別音量ミキサー",
        description: "再生中の PipeWire ストリームを個別に調整します",
        configKey: "",
        keywords: "app mixer stream pipewire アプリ別 ミキサー 音量 ストリーム",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.dnd",
        categoryId: "audio",
        label: "おやすみモード (DND)",
        description: "通知バナー・通知音・画面点灯を一時停止します",
        configKey: "notifications.dnd",
        keywords: "dnd do not disturb mute notification おやすみ サイレント 通知オフ",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.chimeEnabled",
        categoryId: "audio",
        label: "通知チャイム",
        description: "通知受信時にチャイム音を再生します",
        configKey: "notifications.chimeEnabled",
        keywords: "chime sound notification bell 通知音 チャイム",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.wakeScreenOnLock",
        categoryId: "audio",
        label: "ロック中の通知で画面点灯",
        description: "DPMS オフ中に通知が届いた際、一時的に点灯します",
        configKey: "notifications.wakeScreenOnLock",
        keywords: "wake lock screen notification dpms 画面点灯 ロック 通知",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "notifications.peekDurationSec",
        categoryId: "audio",
        label: "通知点灯時間 (Peek)",
        description: "ロック画面で通知を表示する秒数",
        configKey: "notifications.peekDurationSec",
        keywords: "peek duration timeout seconds 点灯時間 秒 ロック 通知",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "lockScreen.hideNotificationContent",
        categoryId: "audio",
        label: "ロック画面で通知内容を隠す",
        description: "ロック解除前は通知の本文や詳細をマスクします",
        configKey: "lockScreen.hideNotificationContent",
        keywords: "hide mask privacy content lock notification プライバシー 内容 隠す ロック",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "lockScreen.showMedia",
        categoryId: "audio",
        label: "ロック画面でメディア表示",
        description: "再生中の MPRIS コントロールをロック画面に表示します",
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
        label: "Wi-Fi ネットワーク",
        description: "接続・スキャン・WPA パスワード入力",
        configKey: "",
        keywords: "wifi wi-fi wireless network ssid wpa 無線 ネットワーク",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "network.bluetooth",
        categoryId: "network",
        label: "Bluetooth デバイス",
        description: "ペアリング・接続・周辺機器バッテリー確認",
        configKey: "",
        keywords: "bluetooth bt pair device battery ペアリング 周辺機器 バッテリー 電池",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "network.bluetoothUnnamed",
        categoryId: "network",
        label: "名前なし Bluetooth デバイスを表示",
        description: "MAC アドレスのみの周辺機器を一覧に含めます",
        configKey: "",
        keywords: "unnamed bluetooth hidden mac 名前なし 非表示",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "network.tailscale",
        categoryId: "network",
        label: "Tailscale VPN",
        description: "接続状態・ピア一覧・Exit Node 切替",
        configKey: "",
        keywords: "tailscale vpn peer exit node 出口ノード ピア",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 4: Appearance (dark-only; zero density placebo)
    {
        id: "theme.preset",
        categoryId: "appearance",
        label: "パレットプリセット",
        description: "ダーク専用テーマプリセットを切り替えます",
        configKey: "theme.preset",
        keywords: "palette preset mineral monochrome everforest theme dark パレット テーマ 色 ダーク",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.fontScale",
        categoryId: "appearance",
        label: "文字サイズ (Font Scale)",
        description: "シェル全体のフォント倍率を調整します (90%–120%)",
        configKey: "theme.fontScale",
        keywords: "font scale size text typography 文字サイズ フォント スケール 大きさ",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.reducedMotion",
        categoryId: "appearance",
        label: "モーション低減",
        description: "アニメーション時間を短縮して負荷と視差を抑えます",
        configKey: "theme.reducedMotion",
        keywords: "reduced motion animation transition アニメーション モーション 低減",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.badgeStyle",
        categoryId: "appearance",
        label: "通知バッジの色",
        description: "アプリアイコン未読バッジの配色",
        configKey: "theme.badgeStyle",
        keywords: "badge color oxide accent alert 未読 バッジ 色",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "theme.radiusStyle",
        categoryId: "appearance",
        label: "コーナースタイル (レガシー)",
        description: "Architectural Mineral 以外のプリセットでのみ有効です",
        configKey: "theme.radiusStyle",
        keywords: "corner radius style sharp rounded pill 角丸 スタイル レガシー",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: true
    },
    {
        id: "theme.surfaceOpacity",
        categoryId: "appearance",
        label: "サーフェス不透明度 (レガシー)",
        description: "Architectural Mineral 以外のプリセットでのみ有効です",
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
        label: "バーの位置",
        description: "ステータスバーを上端または下端に配置します (PC)",
        configKey: "bar.position",
        keywords: "bar position top bottom ステータスバー 位置 上 下",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.tabletAlwaysVisible",
        categoryId: "shell",
        label: "タブレット上部バー常時表示",
        description: "全画面モード中も上部バーを常時表示します (ゲームモード時は自動非表示)",
        configKey: "bar.tabletAlwaysVisible",
        keywords: "tablet slim bar always visible スリムバー 常時表示 ステータスバー",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.clockFormat",
        categoryId: "shell",
        label: "時計のフォーマット",
        description: "ステータスバーの時刻・日付表示形式を選択します",
        configKey: "bar.clockFormat",
        keywords: "clock time date format seconds 時計 時刻 日付 秒 フォーマット",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.hideClockOnHome",
        categoryId: "shell",
        label: "ホーム画面でバー時計を隠す",
        description: "ホームの大型時計ウィジェット表示中は重複するバー時計を非表示にします",
        configKey: "bar.hideClockOnHome",
        keywords: "clock home hide duplicate 時計 ホーム 重複 非表示",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.privacyIndicator",
        categoryId: "shell",
        label: "プライバシーインジケーター",
        description: "マイク使用中・画面録画中にバーのインジケータードットを表示します",
        configKey: "bar.privacyIndicator",
        keywords: "privacy indicator dot mic camera recording プライバシー ドット マイク 録画",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.sysmon.showCpu",
        categoryId: "shell",
        label: "Sysmon: CPU 表示",
        description: "ステータスバーの Sysmon モジュールに CPU 使用率を表示します",
        configKey: "bar.sysmon.showCpu",
        keywords: "sysmon cpu usage monitor モニター 使用率",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.sysmon.showMemory",
        categoryId: "shell",
        label: "Sysmon: RAM 表示",
        description: "ステータスバーの Sysmon モジュールにメモリ使用量を表示します",
        configKey: "bar.sysmon.showMemory",
        keywords: "sysmon ram memory usage メモリ 使用量",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "bar.sysmon.showTemp",
        categoryId: "shell",
        label: "Sysmon: 温度表示",
        description: "センサー取得時に温度 (°C) を Sysmon に表示します",
        configKey: "bar.sysmon.showTemp",
        keywords: "sysmon temp temperature thermal celsius 温度 サーマル",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.mode",
        categoryId: "shell",
        label: "ドックの表示・自動非表示",
        description: "常時表示・スマート自動非表示・自動非表示・OFF を切り替えます",
        configKey: "dock.enabled",
        keywords: "dock visibility autohide smart off ドック 表示 自動非表示 スマート",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.reserveSpace",
        categoryId: "shell",
        label: "ドック領域を予約",
        description: "常時表示ドックの領域をウィンドウ配置から除外します (PC)",
        configKey: "dock.reserveSpace",
        keywords: "dock reserve space exclusive zone ドック 領域 予約",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.maxRecentApps",
        categoryId: "shell",
        label: "ドックの最近使ったアプリ数",
        description: "タブレットのドックに表示する最近のアプリ最大件数 (0–5)",
        configKey: "dock.maxRecentApps",
        keywords: "dock recent apps count max ドック 最近 アプリ 件数",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "dock.pinned",
        categoryId: "shell",
        label: "Dock ピン留めを Nix 既定値に戻す",
        description: "実行時に変更したピン留め配列を破棄し Nix 構成へ戻します",
        configKey: "dock.pinned",
        keywords: "dock pinned reset nix default ピン留め リセット 既定値",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "quickSettings.layout",
        categoryId: "shell",
        label: "クイック設定レイアウト",
        description: "自動 (auto)・iPadOS・Material スタイルを切り替えます",
        configKey: "quickSettings.layout",
        keywords: "quick settings layout ipados material auto クイック設定 レイアウト",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "quickSettings.tiles",
        categoryId: "shell",
        label: "クイック設定タイルエディタ",
        description: "タイルの表示・非表示と並び順を編集し Nix 配列に戻せます",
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
        label: "タブレット表示モード",
        description: "全画面 (Fullscreen) とウィンドウモード (Windowed) を切り替えます",
        configKey: "tablet.displayMode",
        keywords: "tablet windowed fullscreen mode タブレット ウィンドウ 全画面 表示モード",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.defaultWindowMode",
        categoryId: "tablet",
        label: "既定のウィンドウモード",
        description: "全画面タブレットで新規アプリを開く際の配置 (最大化 / フリーフォーム)",
        configKey: "tablet.defaultWindowMode",
        keywords: "default window mode maximized freeform 最大化 フリーフォーム ウィンドウ",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.muteHiddenApps",
        categoryId: "tablet",
        label: "裏アプリの音声を自動ミュート",
        description: "裏にあるアプリの音声を自動ミュート（オフでBGM再生を維持）",
        configKey: "tablet.muteHiddenApps",
        keywords: "mute hidden background audio bgm バックグラウンド 消音 ミュート 音声",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.slideOver.edge",
        categoryId: "tablet",
        label: "Slide Over の端",
        description: "Slide Over ドロワーを配置する画面端 (左端 / 右端)",
        configKey: "tablet.slideOver.edge",
        keywords: "slide over edge left right スライドオーバー 端 左 右",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.freeform.stashEdge",
        categoryId: "tablet",
        label: "フリーフォーム退避の端",
        description: "スタッシュタブを収納する画面端 (左端 / 右端)",
        configKey: "tablet.freeform.stashEdge",
        keywords: "freeform stash edge left right スタッシュ 退避 端 左 右",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.autoSwitch",
        categoryId: "tablet",
        label: "コンバージェンス自動切替",
        description: "物理キーボード・マウス接続時にモードを自動で切り替えます",
        configKey: "convergence.autoSwitch",
        keywords: "convergence auto switch keyboard pointer コンバージェンス 自動切替 物理",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.tabletTargetMode",
        categoryId: "tablet",
        label: "コンバージェンス時の目標モード",
        description: "周辺機器接続時の移行先 (ウィンドウモード / ラップトップ)",
        configKey: "convergence.tabletTargetMode",
        keywords: "convergence target mode windowed laptop コンバージェンス 移行先 ラップトップ",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.keepTabletGestures",
        categoryId: "tablet",
        label: "タブレットジェスチャーを維持",
        description: "ラップトップ密度へ移行中もタッチジェスチャーを有効のままにします",
        configKey: "convergence.keepTabletGestures",
        keywords: "convergence keep tablet gestures ジェスチャー 維持",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "convergence.override",
        categoryId: "tablet",
        label: "手動プロファイル上書き",
        description: "自動検出を上書きしてプロファイルを固定します",
        configKey: "convergence.override",
        keywords: "profile convergence override manual auto tablet laptop desktop プロファイル 手動 上書き",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.navBarMode",
        categoryId: "tablet",
        label: "ナビゲーションバー",
        description: "ジェスチャー操作と 3 ボタンバーを切り替えます",
        configKey: "tablet.navBarMode",
        keywords: "gesture nav bar buttons ジェスチャー ナビ ボタン 3ボタン",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.autoRotate",
        categoryId: "tablet",
        label: "画面の自動回転",
        description: "加速度センサーに応じて画面の向きを自動で切り替えます",
        configKey: "tablet.autoRotate",
        keywords: "auto rotate rotation lock orientation 自動回転 回転ロック 向き",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.osk.autoShow",
        categoryId: "tablet",
        label: "futaba 自動 OSK 表示",
        description: "テキスト入力フォーカス時にソフトウェアキーボードを自動表示します",
        configKey: "tablet.osk.autoShow",
        keywords: "osk keyboard futaba auto show キーボード 自動表示",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.osk.hideOnPhysicalKeyboard",
        categoryId: "tablet",
        label: "物理キーボード接続時に OSK を隠す",
        description: "ハードウェアキーボード接続時は自動 OSK 表示を抑制します",
        configKey: "tablet.osk.hideOnPhysicalKeyboard",
        keywords: "osk keyboard physical hide キーボード 物理 非表示 抑制",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.requireDoubleSwipe",
        categoryId: "tablet",
        label: "ゲームモード: ダブルスワイプ確認",
        description: "誤操作防止のため端スワイプを 2 回連続時のみ実行します",
        configKey: "tablet.gameMode.requireDoubleSwipe",
        keywords: "game mode double swipe guard ゲームモード ダブルスワイプ 誤操作",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.blockFullscreenGestures",
        categoryId: "tablet",
        label: "ゲームモード: 全画面ジェスチャー遮断",
        description: "ゲームモード中は 3 本指スワイプなどの全画面ジェスチャーを無効化します",
        configKey: "tablet.gameMode.blockFullscreenGestures",
        keywords: "game mode block fullscreen gestures ゲームモード 全画面 ジェスチャー 遮断",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.suppressToasts",
        categoryId: "tablet",
        label: "ゲームモード: 通知トースト抑制",
        description: "プレイ中に非緊急の通知バナーを表示しないようにします",
        configKey: "tablet.gameMode.suppressToasts",
        keywords: "game mode suppress toasts notification ゲームモード 通知 トースト 抑制",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.gameMode.autoOnFullscreen",
        categoryId: "tablet",
        label: "ゲームモード: 全画面で自動有効化",
        description: "任意の全画面アプリで自動的にゲームモードガードを有効にします",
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
        label: "画面録画の入力ソース",
        description: "フォーカス中ウィンドウまたはポータル選択を指定します",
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
        label: "スクリーンショットプレビュートースト",
        description: "撮影後にサムネイル付きアクション通知を表示します",
        configKey: "integrations.screenshot.previewToast",
        keywords: "screenshot preview toast capture スクリーンショット プレビュー トースト 通知",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 7: System / Power / Nix
    {
        id: "system.powerProfile",
        categoryId: "system",
        label: "電源プロファイル",
        description: "省電力・バランス・高性能を切り替えます",
        configKey: "",
        keywords: "power profile saver balanced performance 電源 プロファイル 省電力 高性能",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.chargeLimit",
        categoryId: "system",
        label: "充電上限・保全モード",
        description: "バッテリー保護のための充電上限 ON/OFF と閾値 (75–90%)",
        configKey: "tablet.power.chargeLimitPercent",
        keywords: "charge limit battery conservation 75 80 85 90 充電上限 バッテリー 保護",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.caffeine",
        categoryId: "system",
        label: "Caffeine (スリープ抑止)",
        description: "アイドルロック・画面オフ・サスペンドを一時的に抑止します",
        configKey: "",
        keywords: "caffeine idle inhibitor keep awake sleep スリープ抑止 アイドル カフェイン",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.lockAfterSec",
        categoryId: "system",
        label: "自動ロックまでの時間",
        description: "無操作後に画面をロックする秒数",
        configKey: "idle.lockAfterSec",
        keywords: "idle lock timeout seconds アイドル ロック 自動ロック 時間",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.screenOffAfterSec",
        categoryId: "system",
        label: "画面オフまでの時間 (DPMS)",
        description: "無操作後にディスプレイ電源を切る秒数",
        configKey: "idle.screenOffAfterSec",
        keywords: "idle screen off dpms timeout アイドル 画面オフ スリープ 時間",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.suspendAfterSec",
        categoryId: "system",
        label: "自動サスペンドまでの時間",
        description: "無操作後にシステムをサスペンドする秒数",
        configKey: "idle.suspendAfterSec",
        keywords: "idle suspend sleep timeout アイドル サスペンド スリープ 時間",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "idle.suspendOnAc",
        categoryId: "system",
        label: "AC 電源接続時の自動サスペンド",
        description: "充電中でもアイドルタイムアウトでサスペンドするか選択します",
        configKey: "idle.suspendOnAc",
        keywords: "idle suspend ac charger power 充電 ac サスペンド",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.overrides",
        categoryId: "system",
        label: "Nix オーバーライド一覧",
        description: "state.json の全変更を確認し個別または一括で Nix 既定値へ戻します",
        configKey: "",
        keywords: "nix override reset default state.json オーバーライド リセット 既定値",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.caldavSync",
        categoryId: "system",
        label: "CalDAV カレンダー同期",
        description: "Nix 管理の CalDAV 状態確認と手動同期",
        configKey: "",
        keywords: "caldav calendar sync refresh カレンダー 同期",
        tabletOnly: false,
        nixReadOnly: true,
        legacyOnly: false
    },
    {
        id: "system.managedByNix",
        categoryId: "system",
        label: "MANAGED BY NIX 診断情報",
        description: "設定・状態ファイルパス、壁紙モード、バージョン、プロファイル",
        configKey: "",
        keywords: "managed by nix config state path wallpaper version profile パス 壁紙 バージョン",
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

function getCategory(categoryId) {
    var target = String(categoryId || "").trim().toLowerCase();
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].id === target) return CATEGORIES[i];
    }
    return CATEGORIES[0];
}

function visibleCategories(isTabletContext) {
    var out = [];
    for (var i = 0; i < CATEGORIES.length; i++) {
        var cat = CATEGORIES[i];
        if (cat.tabletOnly && !isTabletContext) continue;
        out.push(cat);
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

function keyBelongsToCategory(dottedKey, categoryId) {
    var cat = getCategory(categoryId);
    if (!cat || cat.id !== String(categoryId || "").trim().toLowerCase()) return false;
    var prefixes = ListUtil.toArray(cat.prefixes);
    for (var i = 0; i < prefixes.length; i++) {
        if (keyMatchesPrefix(dottedKey, prefixes[i])) return true;
    }
    return false;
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
        var cat = getCategory(effectiveCategoryId);

        if (tokens.length > 0) {
            var haystack = (
                item.label + " " +
                item.description + " " +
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
            label: item.label,
            description: item.description,
            configKey: item.configKey,
            tabletOnly: item.tabletOnly,
            nixReadOnly: item.nixReadOnly,
            legacyOnly: item.legacyOnly,
            overridden: isItemOverridden
        });
    }
    return out;
}

function formatValue(val) {
    if (val === undefined || val === null || val === "") return "既定値";
    if (typeof val === "boolean") return val ? "ON" : "OFF";
    if (typeof val === "number") {
        if (!isFinite(val)) return "既定値";
        return String(Math.round(val * 100) / 100);
    }
    if (ListUtil.isListLike(val)) {
        var arr = ListUtil.toArray(val);
        if (arr.length === 0) return "既定 (空)";
        return arr.length + " 件";
    }
    if (typeof val === "object") {
        return "オブジェクト";
    }
    return String(val);
}
