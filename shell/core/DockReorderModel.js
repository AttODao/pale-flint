.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil
.import "DockDragModel.js" as DockDragModel

// Pure helpers for Dock pinned-list customization and long-press horizontal slide reorder.
// Zero Quickshell imports so qmltestrunner tests it directly offscreen.

var REORDER_HOLD_MS = 260;
var REORDER_MIN_DX_PX = 22;
var REORDER_MAX_DY_PX = 18;
var REORDER_PROMOTE_UP_PX = 36;
var REORDER_CANCEL_UP_PX = REORDER_PROMOTE_UP_PX;

function normalizePinnedList(list) {
    var arr = ListUtil.toArray(list);
    var out = [];
    var seen = {};
    for (var i = 0; i < arr.length; i++) {
        var id = String(arr[i] || "").trim();
        if (id.length === 0 || seen[id]) continue;
        seen[id] = true;
        out.push(id);
    }
    return out;
}

function computeInsertIndex(dragX, slotCenters, sourceIndex) {
    var centers = ListUtil.toArray(slotCenters);
    var count = centers.length;
    if (count === 0) {
        return 0;
    }
    var src = Number(sourceIndex);
    if (!isFinite(src)) src = 0;
    src = Math.max(0, Math.min(count - 1, Math.round(src)));

    var x = Number(dragX);
    if (!isFinite(x)) {
        return src;
    }

    var bestIdx = 0;
    var bestDist = Infinity;
    for (var i = 0; i < count; i++) {
        var c = Number(centers[i]);
        if (!isFinite(c)) continue;
        var d = Math.abs(x - c);
        if (d < bestDist) {
            bestDist = d;
            bestIdx = i;
        }
    }
    return Math.max(0, Math.min(count - 1, bestIdx));
}

function moveItem(list, fromIndex, toIndex) {
    var arr = ListUtil.toArray(list).slice();
    var len = arr.length;
    if (len === 0) {
        return [];
    }
    var from = Number(fromIndex);
    var to = Number(toIndex);
    if (!isFinite(from) || !isFinite(to)) {
        return arr;
    }
    from = Math.floor(from);
    to = Math.floor(to);
    if (from < 0 || from >= len || to < 0 || to >= len || from === to) {
        return arr;
    }
    var moved = arr.splice(from, 1)[0];
    arr.splice(to, 0, moved);
    return arr;
}

function pinApp(list, appId) {
    var out = normalizePinnedList(list);
    var id = String(appId || "").trim();
    if (id.length === 0) {
        return out;
    }
    for (var i = 0; i < out.length; i++) {
        if (out[i] === id) {
            return out;
        }
    }
    out.push(id);
    return out;
}

function unpinApp(list, appId) {
    var src = normalizePinnedList(list);
    var id = String(appId || "").trim();
    if (id.length === 0) {
        return src;
    }
    var out = [];
    for (var i = 0; i < src.length; i++) {
        if (src[i] !== id) {
            out.push(src[i]);
        }
    }
    return out;
}

function togglePin(list, appId) {
    var src = normalizePinnedList(list);
    var id = String(appId || "").trim();
    if (id.length === 0) {
        return src;
    }
    for (var i = 0; i < src.length; i++) {
        if (src[i] === id) {
            return unpinApp(src, id);
        }
    }
    return pinApp(src, id);
}

function classifyDockGesture(dx, dy, holdElapsedMs, holdActivated) {
    var x = Number(dx);
    var y = Number(dy);
    if (!isFinite(x) || !isFinite(y)) {
        return "none";
    }
    var elapsed = Number(holdElapsedMs);
    if (!isFinite(elapsed) || elapsed < 0) elapsed = 0;
    var held = !!holdActivated;
    var upPx = -y;

    if (held) {
        if (upPx >= REORDER_PROMOTE_UP_PX) {
            return "split-drag";
        }
        return "reorder";
    }

    if (upPx >= DockDragModel.DRAG_ACTIVATE_UP_PX) {
        return "split-drag";
    }

    if (elapsed >= REORDER_HOLD_MS && Math.abs(y) < REORDER_MAX_DY_PX && Math.abs(x) >= REORDER_MIN_DX_PX) {
        return "reorder";
    }

    return "none";
}
