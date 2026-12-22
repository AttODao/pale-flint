.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure MRU quick-app-switch model for the tablet bottom gesture pill.
// Operates strictly on application MRU order without switching workspaces,
// ignoring minimized and stashed windows.

var DEFAULT_SWIPE_THRESHOLD_PX = 48;

function _isStashed(addr, stashedAddresses) {
    if (!addr || !stashedAddresses) return false;
    if (ListUtil.isListLike(stashedAddresses)) {
        for (var i = 0; i < stashedAddresses.length; i++) {
            if (String(stashedAddresses[i] || "") === addr) return true;
        }
        return false;
    }
    return !!stashedAddresses[addr];
}

function _isEligible(win, stashedAddresses) {
    if (!win || !win.address) return false;
    var addr = String(win.address);
    if (win.minimized === true || win.hidden === true) return false;
    if (typeof win.workspaceId === "number" && win.workspaceId < 0) return false;
    var wsName = String(win.workspaceName || "");
    if (wsName.indexOf("special:") === 0) return false;
    if (_isStashed(addr, stashedAddresses)) return false;
    return true;
}

function recordFocus(mruOrder, address) {
    var addr = String(address || "");
    var list = ListUtil.toArray(mruOrder);
    if (!addr) return list.slice();
    var out = [addr];
    for (var i = 0; i < list.length; i++) {
        var item = String(list[i] || "");
        if (item && item !== addr) {
            out.push(item);
        }
    }
    return out;
}

function buildMruList(mruOrder, toplevels, stashedAddresses) {
    var wins = ListUtil.toArray(toplevels);
    var order = ListUtil.toArray(mruOrder);
    var byAddr = {};
    var i;

    for (i = 0; i < wins.length; i++) {
        var w = wins[i];
        if (_isEligible(w, stashedAddresses)) {
            byAddr[String(w.address)] = w;
        }
    }

    var out = [];
    var used = {};
    for (i = 0; i < order.length; i++) {
        var addr = String(order[i] || "");
        if (addr && byAddr[addr] && !used[addr]) {
            out.push(addr);
            used[addr] = true;
        }
    }
    for (i = 0; i < wins.length; i++) {
        var w2 = wins[i];
        if (!_isEligible(w2, stashedAddresses)) continue;
        var addr2 = String(w2.address);
        if (!used[addr2]) {
            out.push(addr2);
            used[addr2] = true;
        }
    }
    return out;
}

function stepMru(mruOrder, toplevels, currentAddress, direction, stashedAddresses) {
    var list = buildMruList(mruOrder, toplevels, stashedAddresses);
    if (list.length === 0) return "";
    if (list.length === 1) return list[0];

    var cur = String(currentAddress || "");
    var idx = -1;
    for (var i = 0; i < list.length; i++) {
        if (list[i] === cur) {
            idx = i;
            break;
        }
    }
    if (idx < 0) idx = 0;

    var dir = String(direction || "next");
    var nextIdx = (dir === "prev")
        ? ((idx - 1 + list.length) % list.length)
        : ((idx + 1) % list.length);
    return list[nextIdx];
}

// Classify a bottom gesture pill drag:
//   dx: horizontal delta (endX - startX); > 0 swipe right, < 0 swipe left
//   dy: upward delta (startY - endY); > 0 swipe up
//   thresholdPx: horizontal activation threshold (default 48)
function classifyPillSwipe(dx, dy, thresholdPx) {
    var h = Number(dx || 0);
    var up = Number(dy || 0);
    var threshold = (typeof thresholdPx === "number" && thresholdPx > 0)
        ? thresholdPx
        : DEFAULT_SWIPE_THRESHOLD_PX;

    if (Math.abs(h) >= threshold && Math.abs(h) > Math.abs(up)) {
        return h > 0 ? "mru-prev" : "mru-next";
    }
    if (up >= 40) {
        return "home";
    }
    if (up >= 12) {
        return "dock-peek";
    }
    return "dock-peek";
}
