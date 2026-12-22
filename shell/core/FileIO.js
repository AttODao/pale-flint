.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Shared synchronous local file I/O helpers (XMLHttpRequest over file://).
// Requires QML_XHR_ALLOW_FILE_READ=1 / QML_XHR_ALLOW_FILE_WRITE=1 when enabled.

function _toFileUrl(path) {
    var s = (path === null || path === undefined) ? "" : String(path).trim();
    if (!s) return "";
    return s.indexOf("file://") === 0 ? s : ("file://" + s);
}

function readText(path) {
    var url = _toFileUrl(path);
    if (!url) return null;
    try {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", url, false);
        xhr.send();
        if (xhr.status === 0 || xhr.status === 200) {
            return (xhr.responseText !== undefined && xhr.responseText !== null)
                ? String(xhr.responseText)
                : "";
        }
    } catch (e) {
        // Missing or unreadable file returns null.
    }
    return null;
}

function readJsonResult(path) {
    var text = readText(path);
    if (text === null || text.trim().length === 0) {
        return { ok: true, exists: false, data: null, error: "" };
    }
    try {
        return { ok: true, exists: true, data: JSON.parse(text), error: "" };
    } catch (e) {
        var msg = (e && e.message) ? String(e.message) : String(e || "Invalid JSON");
        return { ok: false, exists: true, data: null, error: msg };
    }
}

function readJson(path) {
    var res = readJsonResult(path);
    return res.ok ? res.data : null;
}

function writeText(path, text) {
    var url = _toFileUrl(path);
    if (!url) return false;
    try {
        var xhr = new XMLHttpRequest();
        xhr.open("PUT", url, false);
        xhr.send(String(text !== undefined && text !== null ? text : ""));
        return true;
    } catch (e) {
        return false;
    }
}

function writeJson(path, obj) {
    try {
        return writeText(path, JSON.stringify(obj, null, 2) + "\n");
    } catch (e) {
        return false;
    }
}
