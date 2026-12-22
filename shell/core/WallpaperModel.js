.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil
.import "Strings.js" as Strings

// Pure JS helpers for wallpaper validation, path/URL normalization, display labels,
// and gallery deduplication. Zero Quickshell/QtQuick imports; QVariantList-safe.

var SUPPORTED_EXTENSIONS = [".png", ".jpg", ".jpeg", ".webp", ".svg", ".avif", ".bmp"];
var MAX_GALLERY_ITEMS = 48;

function _cleanHome(homeDir) {
    var h = String(homeDir || "").trim();
    if (!h) return "";
    if (h === "/") return "/";
    return h.replace(/\/+$/, "");
}

function _stripFileUri(raw) {
    var s = String(raw || "").trim();
    if (!s) return "";
    if (/^file:\/\//i.test(s)) {
        var rest = s.slice(7);
        if (/^localhost\//i.test(rest)) {
            rest = rest.slice(9);
        }
        try {
            return decodeURIComponent(rest);
        } catch (e) {
            return rest;
        }
    }
    return s;
}

function normalizeLocalPath(path, homeDir) {
    if (path === null || path === undefined) return "";
    var s = _stripFileUri(path);
    if (!s) return "";
    var home = _cleanHome(homeDir);
    if (s === "~" && home) {
        return home;
    }
    if (s.indexOf("~/") === 0 && home) {
        return home === "/" ? s.slice(1) : (home + s.slice(1));
    }
    return s;
}

function isSupportedImagePath(path) {
    if (path === null || path === undefined) return false;
    var s = _stripFileUri(path);
    if (!s) return false;
    if (s.charAt(s.length - 1) === "/") return false;
    var lastSlash = s.lastIndexOf("/");
    var base = lastSlash >= 0 ? s.slice(lastSlash + 1) : s;
    if (!base) return false;
    var lower = base.toLowerCase();
    for (var i = 0; i < SUPPORTED_EXTENSIONS.length; i++) {
        var ext = SUPPORTED_EXTENSIONS[i];
        if (lower.length > ext.length && lower.slice(lower.length - ext.length) === ext) {
            return true;
        }
    }
    return false;
}

function toImageSourceUrl(path, homeDir) {
    var local = normalizeLocalPath(path, homeDir);
    if (!local) return "";
    var parts = local.split("/");
    for (var i = 0; i < parts.length; i++) {
        parts[i] = encodeURIComponent(parts[i]);
    }
    return "file://" + parts.join("/");
}

function displayName(path, locale) {
    var s = normalizeLocalPath(path, "");
    if (!s) {
        return Strings.t("wallpaperDefaultGradient", locale);
    }
    var trimmed = s.replace(/\/+$/, "");
    if (!trimmed) {
        return Strings.t("wallpaperDefaultGradient", locale);
    }
    var idx = trimmed.lastIndexOf("/");
    return idx >= 0 ? trimmed.slice(idx + 1) : trimmed;
}

function shortenPath(path, homeDir) {
    var local = normalizeLocalPath(path, homeDir);
    if (!local) return "";
    var home = _cleanHome(homeDir);
    if (home && home !== "/") {
        if (local === home) return "~";
        if (local.indexOf(home + "/") === 0) {
            return "~" + local.slice(home.length);
        }
    }
    return local;
}

function mergeGalleryEntries(scannedPaths, currentPath, nixPath, homeDir, maxItems) {
    var limit = (typeof maxItems === "number" && isFinite(maxItems) && maxItems > 0)
        ? Math.floor(maxItems)
        : MAX_GALLERY_ITEMS;
    var normNix = normalizeLocalPath(nixPath, homeDir);
    var normCur = normalizeLocalPath(currentPath, homeDir);
    var seen = {};
    var out = [];

    function pushEntry(candidate, requireSupported) {
        if (out.length >= limit) return;
        var norm = normalizeLocalPath(candidate, homeDir);
        if (!norm) return;
        if (Object.prototype.hasOwnProperty.call(seen, norm)) return;
        if (requireSupported && !isSupportedImagePath(norm)) return;
        seen[norm] = true;
        out.push({
            path: norm,
            sourceUrl: toImageSourceUrl(norm, homeDir),
            name: displayName(norm, ""),
            shortPath: shortenPath(norm, homeDir),
            isNixDefault: (normNix.length > 0 && norm === normNix),
            isCurrent: (normCur.length > 0 && norm === normCur)
        });
    }

    if (normNix.length > 0) pushEntry(normNix, false);
    if (normCur.length > 0) pushEntry(normCur, false);

    var scanned = ListUtil.toArray(scannedPaths);
    for (var i = 0; i < scanned.length; i++) {
        if (out.length >= limit) break;
        pushEntry(scanned[i], true);
    }

    return out;
}
