.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Qt 6.12 QVariantList-safe list helpers.
// In Qt 6.12 QML JS, Array.isArray(val) returns false for QVariantList sequence types.

function isListLike(val) {
    if (!val || typeof val !== "object" || (val instanceof String)) {
        return false;
    }
    var len = val.length;
    return typeof len === "number" && isFinite(len) && len >= 0 && Math.floor(len) === len;
}

function toArray(val) {
    if (!isListLike(val)) {
        return [];
    }
    var out = [];
    for (var i = 0; i < val.length; i++) {
        out.push(val[i]);
    }
    return out;
}
