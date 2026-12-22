.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil
.import "Strings.js" as Strings

// Pure model for Architectural Mineral Home app drawer (zero Quickshell imports).
// Fixed category folder tabs, A->Z lexicographical sorting, looping swipe,
// tablet/PC tab geometry, and iPadOS-style long-press context menu descriptor.

var TABS = [
    { id: "ALL", label: "ALL" },
    { id: "DEV", label: "DEV" },
    { id: "NET", label: "NET" },
    { id: "MEDIA", label: "MEDIA" },
    { id: "GAMES", label: "GAMES" },
    { id: "ANDROID", label: "ANDROID" }
];

var TAB_IDS = ["ALL", "DEV", "NET", "MEDIA", "GAMES", "ANDROID"];

var SWIPE_MIN_DX = 56;
var SWIPE_RATIO = 1.35;

var _BUCKET_TOKENS = {
    DEV: ["development", "ide", "terminalemulator", "system", "programming"],
    NET: ["network", "webbrowser", "email", "instantmessaging", "chat", "filetransfer"],
    MEDIA: ["audio", "video", "audiovideo", "graphics", "photography", "music", "player"],
    GAMES: ["game", "emulator"]
};

function _normalizeCategories(rawCats) {
    var out = [];
    if (ListUtil.isListLike(rawCats)) {
        var list = ListUtil.toArray(rawCats);
        for (var i = 0; i < list.length; i++) {
            var item = String(list[i] || "").trim().toLowerCase();
            if (item.length > 0) {
                out.push(item);
            }
        }
        return out;
    }
    if (typeof rawCats === "string") {
        var parts = rawCats.split(";");
        for (var j = 0; j < parts.length; j++) {
            var tok = String(parts[j] || "").trim().toLowerCase();
            if (tok.length > 0) {
                out.push(tok);
            }
        }
    }
    return out;
}

function _hasAnyToken(cats, tokens) {
    for (var i = 0; i < cats.length; i++) {
        for (var j = 0; j < tokens.length; j++) {
            if (cats[i] === tokens[j]) {
                return true;
            }
        }
    }
    return false;
}

function _containsGameCategory(cats) {
    for (var i = 0; i < cats.length; i++) {
        if (cats[i] === "game" || cats[i].indexOf("game") >= 0) {
            return true;
        }
    }
    return false;
}

// Returns all matching tab buckets for an app (always includes "ALL").
function classifyBuckets(app) {
    if (!app) {
        return ["ALL"];
    }
    var buckets = ["ALL"];
    var cats = _normalizeCategories(app.categories);

    if (app.isAndroid) {
        if (_containsGameCategory(cats)) {
            buckets.push("GAMES");
        }
        buckets.push("ANDROID");
        return buckets;
    }

    if (_hasAnyToken(cats, _BUCKET_TOKENS.DEV)) {
        buckets.push("DEV");
    }
    if (_hasAnyToken(cats, _BUCKET_TOKENS.NET)) {
        buckets.push("NET");
    }
    if (_hasAnyToken(cats, _BUCKET_TOKENS.MEDIA)) {
        buckets.push("MEDIA");
    }
    if (_hasAnyToken(cats, _BUCKET_TOKENS.GAMES)) {
        buckets.push("GAMES");
    }
    return buckets;
}

// Returns the primary category bucket for an app ("ANDROID", "DEV", "NET",
// "MEDIA", "GAMES", or fallback "ALL").
function classifyCategory(app) {
    if (!app) {
        return "ALL";
    }
    if (app.isAndroid) {
        return "ANDROID";
    }
    var buckets = classifyBuckets(app);
    return buckets.length > 1 ? buckets[1] : "ALL";
}

function matchesTab(app, tabId) {
    if (!app || !app.id) {
        return false;
    }
    var target = String(tabId || "ALL").trim().toUpperCase();
    if (target === "ALL" || target.length === 0) {
        return true;
    }
    var buckets = classifyBuckets(app);
    for (var i = 0; i < buckets.length; i++) {
        if (buckets[i] === target) {
            return true;
        }
    }
    return false;
}

function _compareAppsAlpha(a, b) {
    var an = String((a && (a.name || a.id)) || "").toLowerCase();
    var bn = String((b && (b.name || b.id)) || "").toLowerCase();
    if (an < bn) return -1;
    if (an > bn) return 1;
    var ai = String((a && a.id) || "").toLowerCase();
    var bi = String((b && b.id) || "").toLowerCase();
    if (ai < bi) return -1;
    if (ai > bi) return 1;
    return 0;
}

function filterAndSortApps(apps, tabId) {
    var raw = ListUtil.toArray(apps);
    var filtered = [];
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || !entry.id) {
            continue;
        }
        if (matchesTab(entry, tabId)) {
            filtered.push(entry);
        }
    }
    filtered.sort(_compareAppsAlpha);
    return filtered;
}

function computeTabCounts(apps) {
    var counts = {
        ALL: 0,
        DEV: 0,
        NET: 0,
        MEDIA: 0,
        GAMES: 0,
        ANDROID: 0
    };
    var raw = ListUtil.toArray(apps);
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || !entry.id) {
            continue;
        }
        var buckets = classifyBuckets(entry);
        for (var j = 0; j < buckets.length; j++) {
            var b = buckets[j];
            if (counts[b] !== undefined) {
                counts[b] += 1;
            }
        }
    }
    return counts;
}

function visibleTabs(droidloomEnabled, counts) {
    var androidCount = (counts && typeof counts.ANDROID === "number") ? counts.ANDROID : 0;
    if (!!droidloomEnabled || androidCount > 0) {
        return TABS.slice();
    }
    var out = [];
    for (var i = 0; i < TABS.length; i++) {
        if (TABS[i].id !== "ANDROID") {
            out.push(TABS[i]);
        }
    }
    return out;
}

function visibleTabIds(droidloomEnabled, counts) {
    var tabs = visibleTabs(droidloomEnabled, counts);
    var ids = [];
    for (var i = 0; i < tabs.length; i++) {
        ids.push(tabs[i].id);
    }
    return ids;
}

function tabIndex(tabId, tabIds) {
    var list = (tabIds && ListUtil.isListLike(tabIds) && tabIds.length > 0) ? ListUtil.toArray(tabIds) : TAB_IDS;
    var target = String(tabId || "ALL").trim().toUpperCase();
    for (var i = 0; i < list.length; i++) {
        if (list[i] === target) {
            return i;
        }
    }
    return 0;
}

function stepTabLoop(tabId, delta, tabIds) {
    var list = (tabIds && ListUtil.isListLike(tabIds) && tabIds.length > 0) ? ListUtil.toArray(tabIds) : TAB_IDS;
    var idx = tabIndex(tabId, list);
    var rawDelta = Number(delta);
    if (isNaN(rawDelta) || !isFinite(rawDelta) || rawDelta === 0) {
        return list[idx];
    }
    var step = rawDelta < 0 ? Math.ceil(rawDelta) : Math.floor(rawDelta);
    var len = list.length;
    var next = ((idx + step) % len + len) % len;
    return list[next];
}

function classifyDrawerSwipe(dx, dy) {
    var ndx = Number(dx) || 0;
    var ndy = Number(dy) || 0;
    var adx = Math.abs(ndx);
    var ady = Math.abs(ndy);
    if (adx >= SWIPE_MIN_DX && adx > ady * SWIPE_RATIO) {
        return ndx < 0 ? 1 : -1;
    }
    return 0;
}

function tabMetrics(isTablet) {
    if (isTablet) {
        return {
            activeH: 50,
            idleH: 44,
            minW: 96,
            padH: 22,
            fontPx: 14,
            countPx: 12,
            gap: 6
        };
    }
    return {
        activeH: 34,
        idleH: 30,
        minW: 68,
        padH: 14,
        fontPx: 11,
        countPx: 10,
        gap: 4
    };
}

function drawerContextMenuItems(app, isPinned, locale) {
    var pinned = !!isPinned;
    var loc = Strings.normalizeLocale(locale) || Strings.DEFAULT_LOCALE;
    var items = [
        { action: "split", label: Strings.t("drawerSplitView", loc), icon: "󰤼", danger: false },
        { action: "slideover", label: Strings.t("drawerSlideOver", loc), icon: "󰯌", danger: false },
        { action: "freeform", label: Strings.t("drawerFreeform", loc), icon: "󰖲", danger: false },
        {
            action: "toggle-pin",
            label: pinned ? Strings.t("drawerUnpinFromDock", loc) : Strings.t("drawerPinToDock", loc),
            icon: pinned ? "󰐄" : "󰐃",
            danger: false
        }
    ];
    if (app && app.isAndroid) {
        items.push({
            action: "uninstall",
            label: Strings.t("drawerUninstall", loc),
            icon: "󰆴",
            danger: true
        });
    }
    return items;
}
