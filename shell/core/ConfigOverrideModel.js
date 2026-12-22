.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure model for inspecting and resetting runtime stateData overrides relative
// to the Nix-generated configData baseline while preserving non-setting runtime state.
// Zero Quickshell imports; Qt6 QVariantList-safe (uses ListUtil, never Array.isArray).

var NON_SETTING_PREFIXES = [
    "launcher.usage",
    "launcher.recentApps",
    "launcher.history",
    "quickNotes",
    "clipboard",
    "dock.pinned",
    "windowState",
    "runtime"
];

function _isPlainObject(val) {
    return !!(val && typeof val === "object" && !ListUtil.isListLike(val));
}

function _cloneValue(val) {
    if (ListUtil.isListLike(val)) {
        var arr = ListUtil.toArray(val);
        var clonedArr = [];
        for (var i = 0; i < arr.length; i++) {
            clonedArr.push(_cloneValue(arr[i]));
        }
        return clonedArr;
    }
    if (_isPlainObject(val)) {
        var out = {};
        var keys = Object.keys(val);
        for (var j = 0; j < keys.length; j++) {
            var k = keys[j];
            if (val[k] !== undefined) {
                out[k] = _cloneValue(val[k]);
            }
        }
        return out;
    }
    return val;
}

function _splitKey(dottedKey) {
    var s = String(dottedKey || "").trim();
    if (!s) return [];
    var raw = s.split(".");
    var parts = [];
    for (var i = 0; i < raw.length; i++) {
        var seg = raw[i].trim();
        if (!seg) return [];
        parts.push(seg);
    }
    return parts;
}

function isNonSettingKey(dottedKey) {
    var key = String(dottedKey || "").trim();
    if (!key) return false;
    for (var i = 0; i < NON_SETTING_PREFIXES.length; i++) {
        var prefix = NON_SETTING_PREFIXES[i];
        if (key === prefix || key.indexOf(prefix + ".") === 0) {
            return true;
        }
    }
    return false;
}

function getPath(obj, dottedKey) {
    var parts = _splitKey(dottedKey);
    if (parts.length === 0 || !_isPlainObject(obj)) {
        return { exists: false, value: undefined };
    }
    var cur = obj;
    for (var i = 0; i < parts.length; i++) {
        if (!_isPlainObject(cur)) {
            return { exists: false, value: undefined };
        }
        var seg = parts[i];
        if (!Object.prototype.hasOwnProperty.call(cur, seg) || cur[seg] === undefined) {
            return { exists: false, value: undefined };
        }
        cur = cur[seg];
    }
    return { exists: true, value: cur };
}

function deepEqual(a, b) {
    if (a === b) return true;
    if (typeof a === "number" && typeof b === "number" && isNaN(a) && isNaN(b)) {
        return true;
    }
    if (a === null || b === null || a === undefined || b === undefined) {
        return false;
    }
    if (typeof a !== "object" || typeof b !== "object") {
        return false;
    }
    var aList = ListUtil.isListLike(a);
    var bList = ListUtil.isListLike(b);
    if (aList || bList) {
        if (aList !== bList) return false;
        var arrA = ListUtil.toArray(a);
        var arrB = ListUtil.toArray(b);
        if (arrA.length !== arrB.length) return false;
        for (var i = 0; i < arrA.length; i++) {
            if (!deepEqual(arrA[i], arrB[i])) return false;
        }
        return true;
    }
    var keysA = [];
    var rawKeysA = Object.keys(a);
    for (var ka = 0; ka < rawKeysA.length; ka++) {
        if (a[rawKeysA[ka]] !== undefined) keysA.push(rawKeysA[ka]);
    }
    var keysB = [];
    var rawKeysB = Object.keys(b);
    for (var kb = 0; kb < rawKeysB.length; kb++) {
        if (b[rawKeysB[kb]] !== undefined) keysB.push(rawKeysB[kb]);
    }
    if (keysA.length !== keysB.length) return false;
    for (var j = 0; j < keysA.length; j++) {
        var key = keysA[j];
        if (!Object.prototype.hasOwnProperty.call(b, key) || b[key] === undefined) {
            return false;
        }
        if (!deepEqual(a[key], b[key])) return false;
    }
    return true;
}

function _hasSubtreeDiff(stateVal, nixVal) {
    if (_isPlainObject(stateVal)) {
        var keys = Object.keys(stateVal);
        if (keys.length === 0) {
            return false;
        }
        var nixObj = _isPlainObject(nixVal) ? nixVal : null;
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i];
            if (stateVal[k] === undefined) continue;
            var nextNix = (nixObj && Object.prototype.hasOwnProperty.call(nixObj, k))
                ? nixObj[k]
                : undefined;
            if (_hasSubtreeDiff(stateVal[k], nextNix)) {
                return true;
            }
        }
        return false;
    }
    return !deepEqual(stateVal, nixVal);
}

// Returns true iff dottedKey exists in stateData and differs from configData.
// Setting a value equal to the Nix baseline is treated as non-overridden.
// For plain object nodes, returns true iff at least one nested leaf differs.
function hasStateOverride(configData, stateData, dottedKey) {
    var st = getPath(stateData, dottedKey);
    if (!st.exists) return false;
    var nix = getPath(configData, dottedKey);
    var nixVal = nix.exists ? nix.value : undefined;
    return _hasSubtreeDiff(st.value, nixVal);
}

function nixBaseValue(configData, dottedKey) {
    var entry = getPath(configData, dottedKey);
    return entry.exists ? _cloneValue(entry.value) : undefined;
}

function _pruneParents(stack) {
    for (var i = stack.length - 1; i >= 0; i--) {
        var frame = stack[i];
        if (_isPlainObject(frame.node[frame.key]) && Object.keys(frame.node[frame.key]).length === 0) {
            delete frame.node[frame.key];
        } else {
            break;
        }
    }
}

// Returns a cloned stateData object with dottedKey removed and empty ancestors pruned.
function clearPath(stateData, dottedKey) {
    var root = _isPlainObject(stateData) ? _cloneValue(stateData) : {};
    var parts = _splitKey(dottedKey);
    if (parts.length === 0) return root;

    var stack = [];
    var cur = root;
    for (var i = 0; i < parts.length - 1; i++) {
        var seg = parts[i];
        if (!Object.prototype.hasOwnProperty.call(cur, seg) || !_isPlainObject(cur[seg])) {
            return root;
        }
        stack.push({ node: cur, key: seg });
        cur = cur[seg];
    }
    var leaf = parts[parts.length - 1];
    if (Object.prototype.hasOwnProperty.call(cur, leaf)) {
        delete cur[leaf];
        _pruneParents(stack);
    }
    return root;
}

// Removes all leaves under prefix (or the exact key prefix) and prunes empty parents.
// Accepts optional trailing dots (e.g. "dock." from SettingsModel.categoryPrefixes).
function clearPrefix(stateData, prefix) {
    var normalized = String(prefix || "").trim().replace(/\.+$/, "");
    return clearPath(stateData, normalized);
}

function _collectOverrides(configData, node, prefix, out) {
    if (!_isPlainObject(node)) return;
    var keys = Object.keys(node);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        var val = node[k];
        if (val === undefined) continue;
        var fullKey = prefix ? (prefix + "." + k) : k;
        if (isNonSettingKey(fullKey)) continue;
        if (_isPlainObject(val)) {
            _collectOverrides(configData, val, fullKey, out);
        } else {
            var nix = getPath(configData, fullKey);
            var nixVal = nix.exists ? _cloneValue(nix.value) : undefined;
            if (!deepEqual(val, nixVal)) {
                out.push({
                    key: fullKey,
                    value: _cloneValue(val),
                    nixValue: nixVal
                });
            }
        }
    }
}

// Returns sorted array of { key, value, nixValue } for setting leaves in stateData
// that differ from configData, excluding non-setting runtime state keys.
function listSettingOverrides(configData, stateData) {
    var out = [];
    if (!_isPlainObject(stateData)) return out;
    _collectOverrides(configData, stateData, "", out);
    out.sort(function(a, b) {
        if (a.key < b.key) return -1;
        if (a.key > b.key) return 1;
        return 0;
    });
    return out;
}

function _filterNonSetting(node, prefix) {
    var out = {};
    var keys = Object.keys(node);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        var val = node[k];
        if (val === undefined) continue;
        var fullKey = prefix ? (prefix + "." + k) : k;
        if (isNonSettingKey(fullKey)) {
            out[k] = _cloneValue(val);
        } else if (_isPlainObject(val)) {
            var sub = _filterNonSetting(val, fullKey);
            if (Object.keys(sub).length > 0) {
                out[k] = sub;
            }
        }
    }
    return out;
}

// Returns a cloned stateData object with all setting override keys removed while
// preserving non-setting runtime state (launcher.usage, launcher.recentApps, quickNotes, clipboard, etc.).
function clearAllSettingOverrides(stateData) {
    if (!_isPlainObject(stateData)) return {};
    return _filterNonSetting(stateData, "");
}
