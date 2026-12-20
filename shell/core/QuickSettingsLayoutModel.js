.pragma library

.import "ListUtil.js" as ListUtil

var DEFAULT_TABLET_TILES = [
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
    "convergence",
    "navBarMode",
    "dnd",
    "clipboard"
];

var DEFAULT_DESKTOP_TILES = [
    "wifi",
    "bluetooth",
    "tailscale",
    "nightlight",
    "recorder",
    "quickNote",
    "refreshRate",
    "chargeLimit",
    "extraDim",
    "themeMode"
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
    "convergence",
    "navBarMode",
    "dnd",
    "clipboard",
    "tailscale",
    "osk",
    "autoOsk",
    "recorder",
    "themeMode"
];

var _TILE_LABELS = {
    "wifi": "Wi-Fi",
    "bluetooth": "Bluetooth",
    "nightlight": "Nightlight",
    "windowed": "Windowed Mode",
    "gameMode": "Game Mode",
    "rotationLock": "Rotation Lock",
    "refreshRate": "Refresh Rate",
    "chargeLimit": "Charge Limit",
    "extraDim": "Extra Dim",
    "quickNote": "Quick Note",
    "droidloom": "Droidloom",
    "convergence": "Convergence",
    "navBarMode": "3-Button Nav",
    "dnd": "Do Not Disturb",
    "clipboard": "Clipboard",
    "tailscale": "Tailscale",
    "osk": "futaba OSK",
    "autoOsk": "Auto OSK",
    "recorder": "Recorder",
    "themeMode": "Dark / Light"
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

function resolveTileOrder(configuredTiles, customTileNames, hiddenTiles) {
    var customList = _toNameList(customTileNames);
    var customSet = _toSet(customList);
    var hiddenSet = _toSet(hiddenTiles);
    var builtinSet = _toSet(KNOWN_BUILTINS);

    var source = [];
    var cfgArr = ListUtil.toArray(configuredTiles);
    if (cfgArr.length > 0) {
        for (var i = 0; i < cfgArr.length; i++) {
            source.push(String(cfgArr[i] || "").trim());
        }
    } else {
        for (var j = 0; j < DEFAULT_TILES.length; j++) {
            source.push(DEFAULT_TILES[j]);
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

function tileLabel(tileId) {
    var s = String(tileId || "").trim();
    if (s.indexOf("custom:") === 0) {
        return s.slice(7).trim() || s;
    }
    return _TILE_LABELS[s] || s;
}

function resolveLayoutMode(configuredLayout, isTablet) {
    var raw = String(configuredLayout || "auto").trim().toLowerCase();
    if (raw === "ipados" || raw === "material") {
        return raw;
    }
    return isTablet ? "ipados" : "material";
}
