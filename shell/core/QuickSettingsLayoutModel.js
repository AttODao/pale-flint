.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

var DEFAULT_TABLET_TILES = [
    "wifi",
    "bluetooth",
    "nightlight",
    "windowed",
    "recorder",
    "gameMode",
    "rotationLock",
    "refreshRate",
    "chargeLimit",
    "extraDim",
    "quickNote",
    "droidloom",
    "convergence",
    "navBarMode",
    "dnd",
    "caffeine",
    "clipboard"
];

var DEFAULT_DESKTOP_TILES = [
    "wifi",
    "bluetooth",
    "tailscale",
    "dnd",
    "caffeine",
    "powerProfile",
    "nightlight",
    "recorder",
    "quickNote",
    "refreshRate",
    "chargeLimit",
    "extraDim"
];

var DEFAULT_TILES = DEFAULT_TABLET_TILES;

var KNOWN_BUILTINS = [
    "wifi",
    "bluetooth",
    "nightlight",
    "windowed",
    "gameMode",
    "rotationLock",
    "refreshRate",
    "chargeLimit",
    "extraDim",
    "quickNote",
    "droidloom",
    "android",
    "convergence",
    "navBarMode",
    "dnd",
    "caffeine",
    "powerProfile",
    "clipboard",
    "tailscale",
    "osk",
    "autoOsk",
    "recorder"
];

var _TILE_LABELS = {
    "wifi": "Wi-Fi",
    "bluetooth": "Bluetooth",
    "nightlight": "ナイトライト",
    "windowed": "ウィンドウモード",
    "gameMode": "ゲームモード",
    "rotationLock": "回転ロック",
    "refreshRate": "リフレッシュレート",
    "chargeLimit": "充電上限",
    "extraDim": "さらに減光",
    "quickNote": "クイックメモ",
    "droidloom": "Android",
    "android": "Android",
    "convergence": "コンバージェンス",
    "navBarMode": "3ボタンナビ",
    "dnd": "おやすみモード",
    "caffeine": "スリープ抑止",
    "powerProfile": "電源プロファイル",
    "clipboard": "クリップボード",
    "tailscale": "Tailscale",
    "osk": "futaba OSK",
    "autoOsk": "自動 OSK",
    "recorder": "画面録画"
};

var _TILE_ICONS = {
    "wifi": "󰤨",
    "bluetooth": "󰂯",
    "nightlight": "󰖔",
    "windowed": "󰕮",
    "gameMode": "󰊗",
    "rotationLock": "󰑓",
    "refreshRate": "󰍹",
    "chargeLimit": "󰂄",
    "extraDim": "󰃞",
    "quickNote": "󰎚",
    "droidloom": "󰀲",
    "android": "󰀲",
    "convergence": "󰍹",
    "navBarMode": "󰍜",
    "dnd": "󰂛",
    "caffeine": "󰅶",
    "powerProfile": "󰾅",
    "clipboard": "󰅌",
    "tailscale": "󰖂",
    "osk": "󰌌",
    "autoOsk": "󰌌",
    "recorder": "󰑋"
};

var _IPADOS_PINNED_TILES = {
    "wifi": true,
    "bluetooth": true,
    "tailscale": true,
    "dnd": true,
    "rotationLock": true,
    "nightlight": true,
    "windowed": true
};

var _SETTINGS_PAGE_BY_TILE = {
    "wifi": "network",
    "bluetooth": "network",
    "tailscale": "network",
    "nightlight": "display",
    "extraDim": "display",
    "refreshRate": "display",
    "dnd": "audio",
    "audio": "audio",
    "windowed": "tablet",
    "gameMode": "tablet",
    "rotationLock": "tablet",
    "convergence": "tablet",
    "navBarMode": "tablet",
    "osk": "tablet",
    "autoOsk": "tablet",
    "recorder": "tablet",
    "chargeLimit": "system",
    "caffeine": "system",
    "powerProfile": "system"
};

var _SETTINGS_PAGE_BY_SUBVIEW = {
    "wifi": "network",
    "bluetooth": "network",
    "tailscale": "network",
    "audio": "audio"
};

function _toNameList(names) {
    var list = [];
    if (ListUtil.isListLike(names)) {
        for (var i = 0; i < names.length; i++) {
            var n = String(names[i] || "").trim();
            if (n.length > 0) list.push(n);
        }
    } else if (names && typeof names === "object") {
        for (var k in names) {
            if (Object.prototype.hasOwnProperty.call(names, k)) {
                var key = String(k || "").trim();
                if (key.length > 0) list.push(key);
            }
        }
    }
    return list;
}

function _toSet(items) {
    var set = {};
    if (ListUtil.isListLike(items)) {
        for (var i = 0; i < items.length; i++) {
            var v = String(items[i] || "").trim();
            if (v.length > 0) set[v] = true;
        }
    } else if (items && typeof items === "object") {
        for (var k in items) {
            if (Object.prototype.hasOwnProperty.call(items, k) && items[k]) {
                set[String(k).trim()] = true;
            }
        }
    }
    return set;
}

function resolveTileOrder(configuredTiles, customTileNames, hiddenTiles, defaultTiles) {
    var customList = _toNameList(customTileNames);
    var customSet = _toSet(customList);
    var hiddenSet = _toSet(hiddenTiles);
    var builtinSet = _toSet(KNOWN_BUILTINS);
    var fallbackDefaults = ListUtil.isListLike(defaultTiles) ? ListUtil.toArray(defaultTiles) : DEFAULT_TILES;

    var source = [];
    var cfgArr = ListUtil.toArray(configuredTiles);
    if (cfgArr.length > 0) {
        for (var i = 0; i < cfgArr.length; i++) {
            source.push(String(cfgArr[i] || "").trim());
        }
    } else {
        for (var j = 0; j < fallbackDefaults.length; j++) {
            source.push(fallbackDefaults[j]);
        }
        for (var c = 0; c < customList.length; c++) {
            source.push("custom:" + customList[c]);
        }
    }

    var out = [];
    var seen = {};
    for (var idx = 0; idx < source.length; idx++) {
        var raw = source[idx];
        if (!raw || raw.length === 0) continue;
        if (hiddenSet[raw]) continue;

        if (raw.indexOf("custom:") === 0) {
            var cName = raw.slice(7).trim();
            if (cName.length === 0 || !customSet[cName]) continue;
            var canonical = "custom:" + cName;
            if (hiddenSet[canonical] || hiddenSet[cName] || seen[canonical]) continue;
            seen[canonical] = true;
            out.push({
                id: canonical,
                isCustom: true,
                customName: cName
            });
            continue;
        }

        if (!builtinSet[raw] || seen[raw]) continue;
        seen[raw] = true;
        out.push({
            id: raw,
            isCustom: false,
            customName: ""
        });
    }
    return out;
}

function resolveIpadosSlots(resolvedTiles, preferDefaultSlot2) {
    var list = ListUtil.toArray(resolvedTiles);
    var unpinned = [];
    var seen = {};
    for (var i = 0; i < list.length; i++) {
        var item = list[i];
        if (!item || !item.id) continue;
        var tid = String(item.id);
        if (_IPADOS_PINNED_TILES[tid] || seen[tid]) continue;
        seen[tid] = true;
        unpinned.push(item);
    }

    var slot2 = null;
    if (preferDefaultSlot2) {
        var preferred = ["recorder", "autoOsk"];
        for (var p = 0; p < preferred.length && !slot2; p++) {
            for (var u = 0; u < unpinned.length; u++) {
                if (String(unpinned[u].id) === preferred[p]) {
                    slot2 = unpinned[u];
                    break;
                }
            }
        }
    }
    if (!slot2 && unpinned.length > 0) {
        slot2 = unpinned[0];
    }
    if (!slot2) {
        slot2 = { id: "recorder", isCustom: false, customName: "" };
    }

    var stripTiles = [];
    for (var s = 0; s < unpinned.length; s++) {
        if (String(unpinned[s].id) === String(slot2.id)) continue;
        stripTiles.push(unpinned[s]);
    }

    return {
        slot2: slot2,
        stripTiles: stripTiles
    };
}

function settingsPageForTile(tileId) {
    var s = String(tileId || "").trim();
    if (s.indexOf("custom:") === 0) return "";
    return _SETTINGS_PAGE_BY_TILE[s] || "";
}

function settingsPageForSubView(subView) {
    var s = String(subView || "").trim().toLowerCase();
    return _SETTINGS_PAGE_BY_SUBVIEW[s] || "";
}

function powerProfileLabelJa(profileValueOrKey) {
    if (typeof profileValueOrKey === "string") {
        var k = profileValueOrKey.trim().toLowerCase();
        if (k === "saver" || k === "power-saver" || k === "powersaver" || k === "power saver") return "省電力";
        if (k === "performance") return "高性能";
        return "バランス";
    }
    var n = Number(profileValueOrKey);
    if (n === 0) return "省電力";
    if (n === 2) return "高性能";
    return "バランス";
}

function powerProfileIndex(profileValueOrKey) {
    if (typeof profileValueOrKey === "string") {
        var k = profileValueOrKey.trim().toLowerCase();
        if (k === "saver" || k === "power-saver" || k === "powersaver" || k === "power saver") return 0;
        if (k === "performance") return 2;
        return 1;
    }
    var n = Number(profileValueOrKey);
    if (n === 0) return 0;
    if (n === 2) return 2;
    return 1;
}

function formatDurationJa(seconds) {
    var s = Number(seconds);
    if (!isFinite(s) || s <= 0) return "";
    var totalMin = Math.max(1, Math.round(s / 60));
    var hours = Math.floor(totalMin / 60);
    var mins = totalMin % 60;
    if (hours > 0 && mins > 0) return hours + "時間" + mins + "分";
    if (hours > 0) return hours + "時間";
    return mins + "分";
}

function networkSubtitleJa(rawStatus) {
    var s = String(rawStatus || "").trim();
    if (!s || s === "Off") return "オフ";
    if (s === "Disconnected") return "未接続";
    if (s === "Ethernet") return "有線接続";
    return s;
}

function bluetoothSubtitleJa(rawStatus) {
    var s = String(rawStatus || "").trim();
    if (!s || s === "Off") return "オフ";
    if (s === "On") return "オン";
    if (s === "Unavailable") return "利用不可";
    if (s === "Connected") return "接続済み";
    var m = s.match(/^(\d+)\s+connected$/i);
    if (m) return m[1] + "件接続";
    return s;
}

function tileLabel(tileId) {
    var s = String(tileId || "").trim();
    if (s.indexOf("custom:") === 0) {
        return s.slice(7).trim() || s;
    }
    return _TILE_LABELS[s] || s;
}

function tileIcon(tileId) {
    var s = String(tileId || "").trim();
    if (s.indexOf("custom:") === 0) {
        return "󰐱";
    }
    return _TILE_ICONS[s] || "󰒓";
}

function _allAvailableTileIds(customTileNames, defaultTiles) {
    var defaults = ListUtil.isListLike(defaultTiles) ? ListUtil.toArray(defaultTiles) : DEFAULT_TILES;
    var customList = _toNameList(customTileNames);
    var out = [];
    var seen = {};
    var i;
    for (i = 0; i < defaults.length; i++) {
        var dId = String(defaults[i] || "").trim();
        if (!dId || seen[dId]) continue;
        seen[dId] = true;
        out.push(dId);
    }
    for (i = 0; i < KNOWN_BUILTINS.length; i++) {
        var bId = KNOWN_BUILTINS[i];
        if (seen[bId]) continue;
        seen[bId] = true;
        out.push(bId);
    }
    for (i = 0; i < customList.length; i++) {
        var cId = "custom:" + customList[i];
        if (seen[cId]) continue;
        seen[cId] = true;
        out.push(cId);
    }
    return out;
}

function _canonicalizeEditableTileId(tileId, customTileNames) {
    var s = String(tileId || "").trim();
    if (!s) return "";
    var builtinSet = _toSet(KNOWN_BUILTINS);
    if (s.indexOf("custom:") === 0) {
        var cName = s.slice(7).trim();
        var customSet = _toSet(_toNameList(customTileNames));
        return (cName.length > 0 && customSet[cName]) ? ("custom:" + cName) : "";
    }
    return builtinSet[s] ? s : "";
}

function effectiveActiveTileIds(configuredTiles, customTileNames, hiddenTiles, defaultTiles) {
    var resolved = resolveTileOrder(configuredTiles, customTileNames, hiddenTiles, defaultTiles);
    var out = [];
    for (var i = 0; i < resolved.length; i++) {
        if (resolved[i] && resolved[i].id) {
            out.push(String(resolved[i].id));
        }
    }
    return out;
}

function hiddenTileIds(configuredTiles, customTileNames, hiddenTiles, defaultTiles) {
    var activeIds = effectiveActiveTileIds(configuredTiles, customTileNames, hiddenTiles, defaultTiles);
    var activeSet = _toSet(activeIds);
    var allIds = _allAvailableTileIds(customTileNames, defaultTiles);
    var out = [];
    for (var i = 0; i < allIds.length; i++) {
        if (!activeSet[allIds[i]]) {
            out.push(allIds[i]);
        }
    }
    return out;
}

function moveTile(list, index, delta) {
    var arr = ListUtil.toArray(list).slice();
    var idx = Math.floor(Number(index));
    var step = Math.floor(Number(delta));
    if (!isFinite(idx) || !isFinite(step) || idx < 0 || idx >= arr.length || step === 0) {
        return arr;
    }
    var target = Math.max(0, Math.min(arr.length - 1, idx + step));
    if (target === idx) {
        return arr;
    }
    var moved = arr.splice(idx, 1)[0];
    arr.splice(target, 0, moved);
    return arr;
}

function toggleTileVisibility(activeList, hiddenList, tileId, visible, customTileNames, defaultTiles) {
    var canonical = _canonicalizeEditableTileId(tileId, customTileNames);
    var active = effectiveActiveTileIds(activeList, customTileNames, [], defaultTiles);
    var hidden = [];
    var rawHidden = ListUtil.toArray(hiddenList);
    var hiddenSeen = {};
    var i;
    for (i = 0; i < rawHidden.length; i++) {
        var hRaw = String(rawHidden[i] || "").trim();
        if (!hRaw || hiddenSeen[hRaw]) continue;
        var hCanon = _canonicalizeEditableTileId(hRaw, customTileNames);
        if (!hCanon || hiddenSeen[hCanon]) continue;
        hiddenSeen[hCanon] = true;
        hidden.push(hCanon);
    }

    if (!canonical) {
        return { tiles: active, hiddenTiles: hidden };
    }

    var activeIdx = active.indexOf(canonical);
    var wantVisible = (visible === undefined || visible === null) ? (activeIdx === -1) : !!visible;

    if (wantVisible) {
        var nextHidden = [];
        for (i = 0; i < hidden.length; i++) {
            if (hidden[i] !== canonical) nextHidden.push(hidden[i]);
        }
        if (activeIdx === -1) {
            active.push(canonical);
        }
        return { tiles: active, hiddenTiles: nextHidden };
    }

    if (activeIdx >= 0) {
        if (active.length <= 1) {
            return { tiles: active, hiddenTiles: hidden };
        }
        active.splice(activeIdx, 1);
    }
    if (hidden.indexOf(canonical) === -1) {
        hidden.push(canonical);
    }
    return { tiles: active, hiddenTiles: hidden };
}

function resolveLayoutMode(configuredLayout, isTablet) {
    var raw = String(configuredLayout || "auto").trim().toLowerCase();
    if (raw === "ipados" || raw === "material") {
        return raw;
    }
    return isTablet ? "ipados" : "material";
}
