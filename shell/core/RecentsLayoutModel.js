.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure layout & filtering helper for the iPadOS-style Recents App Switcher grid.

var CARD_HEADER_HEIGHT = 48;
var CARD_HEADER_GAP = 8;
var HEADER_OVERHEAD = CARD_HEADER_HEIGHT + CARD_HEADER_GAP;

function _clamp(val, lo, hi) {
    return Math.max(lo, Math.min(hi, val));
}

function normalizeAddress(addr) {
    if (addr === undefined || addr === null) return "";
    var s = String(addr).trim();
    if (!s) return "";
    if (s.indexOf("0x") === 0) return s;
    if (s.indexOf("0X") === 0) return "0x" + s.slice(2);
    if (/^[0-9a-fA-F]+$/.test(s)) return "0x" + s;
    return s;
}

function computeGridMetrics(viewportWidth, viewportHeight, windowCount, isPortrait) {
    var portrait = !!isPortrait;
    var vw = Math.max(320, Number(viewportWidth) || (portrait ? 1068 : 1600));
    var vh = Math.max(320, Number(viewportHeight) || (portrait ? 1600 : 1068));
    var count = Math.max(0, Math.floor(Number(windowCount) || 0));

    var columns = 1;
    var spacingX = portrait ? 20 : 28;
    var spacingY = portrait ? 24 : 26;
    var cardWidth = 360;
    var idealH = 260;
    var cardHeight = 260;

    if (!portrait) {
        if (count <= 1) {
            columns = 1;
            cardWidth = Math.min(vw, _clamp(Math.round(vw * 0.52), 460, 680));
            idealH = Math.round(cardWidth * 10 / 16) + HEADER_OVERHEAD;
            cardHeight = Math.min(idealH, Math.max(220, Math.floor(vh * 0.86)));
        } else if (count === 2) {
            columns = 2;
            var maxColW2 = Math.max(240, Math.floor((vw - spacingX) / 2));
            cardWidth = Math.min(maxColW2, _clamp(Math.round(vw * 0.40), 360, 540));
            idealH = Math.round(cardWidth * 10 / 16) + HEADER_OVERHEAD;
            cardHeight = Math.min(idealH, Math.max(220, Math.floor(vh * 0.84)));
        } else {
            columns = (vw < 1040) ? 2 : 3;
            var maxColWN = Math.max(220, Math.floor((vw - spacingX * (columns - 1)) / columns));
            var targetW = (columns === 3)
                ? _clamp(Math.round(vw * 0.295), 280, 440)
                : _clamp(Math.round(vw * 0.42), 280, 460);
            cardWidth = Math.min(maxColWN, targetW);
            idealH = Math.round(cardWidth * 10 / 16) + HEADER_OVERHEAD;
            cardHeight = Math.min(idealH, Math.max(200, Math.floor((vh - spacingY) / 2)));
        }
    } else {
        if (count <= 1) {
            columns = 1;
            cardWidth = Math.min(vw, _clamp(Math.round(vw * 0.74), 320, 620));
            idealH = Math.round(cardWidth * 1.15) + HEADER_OVERHEAD;
            cardHeight = Math.min(idealH, Math.max(260, Math.floor(vh * 0.78)));
        } else {
            columns = 2;
            var maxColWP = Math.max(180, Math.floor((vw - spacingX) / 2));
            cardWidth = Math.min(maxColWP, _clamp(Math.round(vw * 0.45), 220, 440));
            idealH = Math.round(cardWidth * 1.15) + HEADER_OVERHEAD;
            var maxHP = (count <= 2)
                ? Math.max(240, Math.floor(vh * 0.72))
                : Math.max(220, Math.floor((vh - spacingY) / 2));
            cardHeight = Math.min(idealH, maxHP);
        }
    }

    var usedCols = count > 0 ? Math.min(columns, count) : 0;
    var rows = count > 0 ? Math.ceil(count / columns) : 0;
    var gridWidth = usedCols > 0 ? (usedCols * cardWidth + Math.max(0, usedCols - 1) * spacingX) : 0;
    var gridHeight = rows > 0 ? (rows * cardHeight + Math.max(0, rows - 1) * spacingY) : 0;

    return {
        columns: columns,
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        spacingX: spacingX,
        spacingY: spacingY,
        gridWidth: gridWidth,
        gridHeight: gridHeight
    };
}

function filterVisibleWindows(windows, dismissedMap) {
    var winList = ListUtil.toArray(windows);
    if (winList.length === 0) return [];
    if (!dismissedMap || typeof dismissedMap !== "object") {
        return winList;
    }

    var dismissed = {};
    for (var k in dismissedMap) {
        if (!Object.prototype.hasOwnProperty.call(dismissedMap, k)) continue;
        if (dismissedMap[k]) {
            var normKey = normalizeAddress(k);
            if (normKey) dismissed[normKey] = true;
        }
    }

    var out = [];
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i];
        if (!w) continue;
        var addr = normalizeAddress(w.address);
        if (addr && dismissed[addr]) continue;
        out.push(w);
    }
    return out;
}

// Extracts windows parked in special:pf-stash or special:pf-slideover for the Recents shelf.
function extractParkedWindows(toplevels) {
    var list = ListUtil.toArray(toplevels);
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var w = list[i];
        if (!w || typeof w !== "object") continue;
        var wsName = "";
        if (w.workspaceName !== undefined && w.workspaceName !== null) {
            wsName = String(w.workspaceName);
        } else if (w.workspace && w.workspace.name !== undefined && w.workspace.name !== null) {
            wsName = String(w.workspace.name);
        }
        var kind = "";
        var badge = "";
        if (wsName === "special:pf-stash") {
            kind = "stash";
            badge = "STASHED";
        } else if (wsName === "special:pf-slideover") {
            kind = "slideover";
            badge = "SLIDE OVER";
        } else {
            continue;
        }
        var addr = normalizeAddress(w.address);
        if (!addr) continue;
        var appId = String(w.className || w["class"] || w.appId || "");
        var title = String(w.title || appId || "Window");
        out.push({
            address: addr,
            appId: appId,
            title: title,
            kind: kind,
            badge: badge,
            workspaceName: wsName
        });
    }
    return out;
}
