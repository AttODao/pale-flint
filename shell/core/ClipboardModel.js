.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure clipboard history ordering, pinning, and clear filtering model (U2).
// Zero Quickshell imports; deterministic and unit-tested.

function _cloneEntry(entry, isPinned) {
    var out = {};
    if (entry && typeof entry === "object") {
        var keys = Object.keys(entry);
        for (var i = 0; i < keys.length; i++) {
            out[keys[i]] = entry[keys[i]];
        }
    }
    out.pinned = !!isPinned;
    return out;
}

function _buildPinSet(pinnedIds) {
    var set = {};
    if (!Array.isArray(pinnedIds)) return set;
    for (var i = 0; i < pinnedIds.length; i++) {
        var id = String(pinnedIds[i] === undefined || pinnedIds[i] === null ? "" : pinnedIds[i]).trim();
        if (id.length > 0) {
            set[id] = true;
        }
    }
    return set;
}

function orderEntries(entries, pinnedIds) {
    if (!Array.isArray(entries) || entries.length === 0) return [];
    var pinSet = _buildPinSet(pinnedIds);
    var pinned = [];
    var unpinned = [];

    for (var i = 0; i < entries.length; i++) {
        var item = entries[i];
        if (!item || typeof item !== "object") continue;
        var id = String(item.id === undefined || item.id === null ? "" : item.id).trim();
        if (id.length > 0 && pinSet[id]) {
            pinned.push(_cloneEntry(item, true));
        } else {
            unpinned.push(_cloneEntry(item, false));
        }
    }

    return pinned.concat(unpinned);
}

function togglePin(pinnedIds, id) {
    var target = String(id === undefined || id === null ? "" : id).trim();
    var list = Array.isArray(pinnedIds) ? pinnedIds : [];
    var out = [];
    var seen = {};
    var existed = false;

    for (var i = 0; i < list.length; i++) {
        var cur = String(list[i] === undefined || list[i] === null ? "" : list[i]).trim();
        if (cur.length === 0 || seen[cur]) continue;
        seen[cur] = true;
        if (target.length > 0 && cur === target) {
            existed = true;
        } else {
            out.push(cur);
        }
    }

    if (target.length > 0 && !existed) {
        out.push(target);
    }
    return out;
}

function filterUnpinnedForClear(entries, pinnedIds, includePinned) {
    if (!Array.isArray(entries) || entries.length === 0) return [];
    var pinSet = includePinned === true ? ({}) : _buildPinSet(pinnedIds);
    var ids = [];
    var seen = {};

    for (var i = 0; i < entries.length; i++) {
        var item = entries[i];
        if (!item || typeof item !== "object") continue;
        var id = String(item.id === undefined || item.id === null ? "" : item.id).trim();
        if (id.length === 0 || seen[id]) continue;
        if (!pinSet[id]) {
            seen[id] = true;
            ids.push(id);
        }
    }
    return ids;
}
