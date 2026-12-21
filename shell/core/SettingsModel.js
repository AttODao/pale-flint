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

    // Category 5: Shell / Bar / Dock (Wave S4 placeholder)
    {
        id: "shell.bar",
        categoryId: "shell",
        label: "ステータスバー",
        description: "バーの位置・時計形式・モジュール構成 (Wave S4)",
        configKey: "bar.position",
        keywords: "bar status clock position ステータスバー 時計 位置",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "shell.dock",
        categoryId: "shell",
        label: "ドック",
        description: "表示・自動隠蔽・最近使ったアプリ (Wave S4)",
        configKey: "dock.enabled",
        keywords: "dock pin autohide ドック ピン 自動",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "shell.quickSettings",
        categoryId: "shell",
        label: "クイック設定タイル",
        description: "タイルの表示・並び替え (Wave S4)",
        configKey: "quickSettings.tiles",
        keywords: "quick settings tiles layout クイック設定 タイル 並び替え",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 6: Tablet & Windowing (Wave S4 placeholder)
    {
        id: "tablet.displayMode",
        categoryId: "tablet",
        label: "タブレット表示モード",
        description: "全画面 / ウィンドウモード切替 (Wave S4)",
        configKey: "tablet.displayMode",
        keywords: "tablet windowed fullscreen mode タブレット ウィンドウ 全画面",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.navBarMode",
        categoryId: "tablet",
        label: "ナビゲーションバー",
        description: "ジェスチャー / 3 ボタン切替 (Wave S4)",
        configKey: "tablet.navBarMode",
        keywords: "gesture nav bar buttons ジェスチャー ナビ ボタン",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.osk.autoShow",
        categoryId: "tablet",
        label: "ソフトウェアキーボード自動表示",
        description: "futaba OSK の自動表示・物理キーボード抑制 (Wave S4)",
        configKey: "tablet.osk.autoShow",
        keywords: "osk keyboard futaba キーボード 自動",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "tablet.muteHiddenApps",
        categoryId: "tablet",
        label: "非表示アプリの自動消音",
        description: "バックグラウンドアプリの音声を自動ミュート (Wave S4)",
        configKey: "tablet.muteHiddenApps",
        keywords: "mute hidden background audio バックグラウンド 消音 ミュート",
        tabletOnly: true,
        nixReadOnly: false,
        legacyOnly: false
    },

    // Category 7: System / Power / Nix (Wave S4 placeholder)
    {
        id: "system.powerProfile",
        categoryId: "system",
        label: "電源プロファイル",
        description: "省電力・バランス・パフォーマンス切替 (Wave S4)",
        configKey: "",
        keywords: "power profile saver balanced performance 電源 プロファイル 省電力",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.idle",
        categoryId: "system",
        label: "アイドル・スリープ時間",
        description: "ロック・DPMS・サスペンドまでの秒数 (Wave S4)",
        configKey: "idle.lockAfterSec",
        keywords: "idle lock dpms suspend timeout アイドル スリープ ロック",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.chargeLimit",
        categoryId: "system",
        label: "充電上限",
        description: "バッテリー保護のための充電上限 (Wave S4)",
        configKey: "tablet.power.chargeLimitPercent",
        keywords: "charge limit battery 充電上限 バッテリー 保護",
        tabletOnly: false,
        nixReadOnly: false,
        legacyOnly: false
    },
    {
        id: "system.overrides",
        categoryId: "system",
        label: "Nix オーバーライド一覧",
        description: "state.json の全変更を確認・一括リセット (Wave S4)",
        configKey: "",
        keywords: "nix override reset default オーバーライド リセット 既定値",
        tabletOnly: false,
        nixReadOnly: false,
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

        if (tokens.length > 0) {
            var cat = getCategory(item.categoryId);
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
            categoryId: item.categoryId,
            categoryTitle: getCategory(item.categoryId).shortTitle,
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
