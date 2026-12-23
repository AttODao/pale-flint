.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure File Browser, Archive Manager, Network Shares & OpenCloud app model.
// Zero Quickshell / QtQuick imports and zero Array.isArray calls (Qt6 QVariantList-safe).

var ARCHIVE_CREATE_FORMATS = ["zip", "tar.zst", "tar.gz", "7z", "tar.xz"];
var ARCHIVE_LEVELS = ["store", "fast", "normal", "max"];
var OPENCLOUD_SPACES = ["personal", "projects", "shared", "offline"];
var NETWORK_PROTOCOLS = ["opencloud", "sftp", "smb", "webdav"];

var ARCHIVE_SUFFIX_MAP = [
    { suffix: ".tar.zst", format: "tar.zst" },
    { suffix: ".tzst", format: "tar.zst" },
    { suffix: ".tar.gz", format: "tar.gz" },
    { suffix: ".tgz", format: "tar.gz" },
    { suffix: ".tar.xz", format: "tar.xz" },
    { suffix: ".txz", format: "tar.xz" },
    { suffix: ".tar.bz2", format: "tar.bz2" },
    { suffix: ".tbz2", format: "tar.bz2" },
    { suffix: ".tar", format: "tar" },
    { suffix: ".zip", format: "zip" },
    { suffix: ".cbz", format: "cbz" },
    { suffix: ".7z", format: "7z" },
    { suffix: ".rar", format: "rar" }
];

function resolvePaneMode(width) {
    var w = Number(width);
    if (!isFinite(w) || w < 520) return "drilldown";
    if (w < 720) return "rail";
    return "sidebar";
}

function canShowSplitPane(width) {
    var w = Number(width);
    return isFinite(w) && w >= 900;
}

function uiMetrics(isTablet) {
    if (Boolean(isTablet)) {
        return {
            captionPx: 12,
            bodyPx: 14,
            titlePx: 15,
            headingPx: 20,
            iconPx: 20,
            monoSmallPx: 12,
            titlebarH: 42,
            tabbarH: 52,
            toolbarH: 60,
            sidebarW: 266,
            railW: 68,
            inspectorW: 310,
            navRowH: 50,
            controlH: 48,
            toolBtnW: 48,
            smallBtnSize: 40,
            tapDragThreshold: 22,
            rowH: 56,
            gridCellMinW: 168,
            checkboxSize: 24,
            cardPad: 14,
            badgePadH: 12,
            badgePadV: 8
        };
    }
    return {
        captionPx: 10,
        bodyPx: 12,
        titlePx: 13,
        headingPx: 16,
        iconPx: 16,
        monoSmallPx: 10,
        titlebarH: 36,
        tabbarH: 36,
        toolbarH: 44,
        sidebarW: 222,
        railW: 54,
        inspectorW: 274,
        navRowH: 34,
        controlH: 34,
        toolBtnW: 34,
        smallBtnSize: 28,
        tapDragThreshold: 10,
        rowH: 38,
        gridCellMinW: 136,
        checkboxSize: 18,
        cardPad: 10,
        badgePadH: 8,
        badgePadV: 4
    };
}

function detectScheme(uri) {
    var s = String(uri || "").trim();
    var lower = s.toLowerCase();
    if (lower.indexOf("trash://") === 0) return "trash";
    if (lower.indexOf("opencloud://") === 0) return "opencloud";
    if (lower.indexOf("sftp://") === 0) return "sftp";
    if (lower.indexOf("smb://") === 0) return "smb";
    if (lower.indexOf("webdav://") === 0 || lower.indexOf("webdavs://") === 0 || lower.indexOf("dav://") === 0 || lower.indexOf("davs://") === 0) {
        return "webdav";
    }
    return "local";
}

function archiveFormatFromName(name) {
    var s = String(name || "").trim().toLowerCase();
    if (!s) return "";
    for (var i = 0; i < ARCHIVE_SUFFIX_MAP.length; i++) {
        var entry = ARCHIVE_SUFFIX_MAP[i];
        if (s.length > entry.suffix.length && s.slice(-entry.suffix.length) === entry.suffix) {
            return entry.format;
        }
    }
    return "";
}

var IMAGE_SUFFIXES = [
    ".png",
    ".jpg",
    ".jpeg",
    ".webp",
    ".svg",
    ".avif",
    ".bmp",
    ".gif"
];

function isArchiveName(name) {
    return archiveFormatFromName(name).length > 0;
}

function isImageName(name) {
    var s = String(name || "").trim().toLowerCase();
    if (!s) return false;
    for (var i = 0; i < IMAGE_SUFFIXES.length; i++) {
        var suf = IMAGE_SUFFIXES[i];
        if (s.length > suf.length && s.slice(-suf.length) === suf) {
            return true;
        }
    }
    return false;
}

function matchesPickerFilter(entry, pickerFilter) {
    if (!entry || typeof entry !== "object") return false;
    var isDir = Boolean(entry.isDir) || String(entry.kind || "").toLowerCase() === "folder";
    if (isDir) return true;
    var f = String(pickerFilter || "").trim().toLowerCase();
    if (!f || f === "all") return true;
    var kind = String(entry.kind || "").toLowerCase();
    if (f === "image") {
        return kind === "image" || isImageName(entry.name);
    }
    return kind === f;
}

function _stripTrailingSlashes(path) {
    var s = String(path || "");
    while (s.length > 1 && s.charAt(s.length - 1) === "/") {
        s = s.slice(0, -1);
    }
    return s;
}

function normalizeLocationUri(uri) {
    var s = String(uri || "").trim();
    if (!s) return "";
    var scheme = detectScheme(s);
    if (scheme !== "local") {
        return s;
    }
    var lower = s.toLowerCase();
    if (lower.indexOf("file://") === 0) {
        var rest = s.slice(7);
        var restLower = rest.toLowerCase();
        if (restLower === "localhost") {
            rest = "/";
        } else if (restLower.indexOf("localhost/") === 0) {
            rest = rest.slice(9);
        }
        try {
            rest = decodeURIComponent(rest);
        } catch (e) {
            // Keep raw rest on malformed percent-encoding.
        }
        if (!rest) rest = "/";
        return _stripTrailingSlashes(rest);
    }
    return _stripTrailingSlashes(s);
}

function tabTitle(uri, homeDir, archivePath) {
    var arc = String(archivePath || "").trim();
    if (arc.length > 0) {
        var arcClean = _stripTrailingSlashes(arc);
        var arcParts = arcClean.split("/");
        var arcBase = arcParts.length > 0 ? arcParts[arcParts.length - 1] : "";
        return arcBase || "Archive";
    }
    var u = String(uri || "").trim();
    var scheme = detectScheme(u);
    if (scheme === "trash") return "Trash";
    if (scheme === "opencloud") return "OpenCloud";
    if (scheme === "sftp" || scheme === "smb" || scheme === "webdav") {
        var parsed = _splitRemoteUri(u);
        var rp = _stripTrailingSlashes(parsed.path);
        if (rp && rp !== "/") {
            var rParts = rp.split("/");
            var rBase = rParts.length > 0 ? rParts[rParts.length - 1] : "";
            if (rBase) return rBase;
        }
        return _shortHostAlias(parsed.authority) || scheme;
    }
    var clean = normalizeLocationUri(u);
    if (!clean || clean === "/") return "/";
    var homeClean = normalizeLocationUri(homeDir);
    if (homeClean && homeClean !== "/" && clean === homeClean) {
        return "Home";
    }
    var parts = clean.split("/");
    var last = parts.length > 0 ? parts[parts.length - 1] : "";
    return last || clean;
}

function _shortHostAlias(host) {
    var h = String(host || "").trim();
    if (!h) return "";
    var atIdx = h.indexOf("@");
    var hostOnly = atIdx >= 0 ? h.slice(atIdx + 1) : h;
    var colonIdx = hostOnly.indexOf(":");
    if (colonIdx >= 0) hostOnly = hostOnly.slice(0, colonIdx);
    var dotIdx = hostOnly.indexOf(".");
    if (dotIdx > 0 && !/^\d+$/.test(hostOnly.slice(0, dotIdx))) {
        return hostOnly.slice(0, dotIdx);
    }
    return hostOnly;
}

function _splitRemoteUri(uri) {
    var s = String(uri || "").trim();
    var idx = s.indexOf("://");
    if (idx < 0) return { scheme: "local", authority: "", path: s };
    var scheme = s.slice(0, idx).toLowerCase();
    var rest = s.slice(idx + 3);
    var slash = rest.indexOf("/");
    if (slash < 0) {
        return { scheme: scheme, authority: rest, path: "/" };
    }
    return {
        scheme: scheme,
        authority: rest.slice(0, slash),
        path: rest.slice(slash) || "/"
    };
}

function _compactCrumbs(crumbs, mode) {
    var m = String(mode || "sidebar");
    var maxItems = m === "drilldown" ? 2 : (m === "rail" ? 3 : 6);
    if (crumbs.length <= maxItems) return crumbs;
    if (maxItems <= 2) {
        return [
            { label: "…", uri: crumbs[crumbs.length - 2].uri, innerPath: crumbs[crumbs.length - 2].innerPath, isArchive: crumbs[crumbs.length - 2].isArchive, collapsed: true },
            crumbs[crumbs.length - 1]
        ];
    }
    var out = [crumbs[0]];
    out.push({
        label: "…",
        uri: crumbs[crumbs.length - (maxItems - 1)].uri,
        innerPath: crumbs[crumbs.length - (maxItems - 1)].innerPath,
        isArchive: crumbs[crumbs.length - (maxItems - 1)].isArchive,
        collapsed: true
    });
    for (var i = crumbs.length - (maxItems - 2); i < crumbs.length; i++) {
        out.push(crumbs[i]);
    }
    return out;
}

function buildBreadcrumbs(uri, archiveInfo, innerPath, mode) {
    var scheme = detectScheme(uri);
    var crumbs = [];

    if (scheme === "trash") {
        crumbs.push({ label: "Trash", uri: "trash:///", innerPath: "", isArchive: false, collapsed: false });
    } else if (scheme === "local") {
        var clean = normalizeLocationUri(uri) || "/";
        crumbs.push({ label: "/", uri: "/", innerPath: "", isArchive: false, collapsed: false });
        if (clean !== "/") {
            var parts = clean.split("/");
            var acc = "";
            for (var i = 0; i < parts.length; i++) {
                if (!parts[i]) continue;
                acc += "/" + parts[i];
                crumbs.push({ label: parts[i], uri: acc, innerPath: "", isArchive: false, collapsed: false });
            }
        }
    } else {
        var parsed = _splitRemoteUri(uri);
        var hostLabel = _shortHostAlias(parsed.authority) || scheme;
        var rootUri = parsed.scheme + "://" + parsed.authority + "/";
        crumbs.push({ label: hostLabel, uri: rootUri, innerPath: "", isArchive: false, collapsed: false });
        var rPath = _stripTrailingSlashes(parsed.path);
        if (rPath && rPath !== "/") {
            var rParts = rPath.split("/");
            var rAcc = "";
            for (var j = 0; j < rParts.length; j++) {
                if (!rParts[j]) continue;
                rAcc += "/" + rParts[j];
                crumbs.push({
                    label: rParts[j],
                    uri: parsed.scheme + "://" + parsed.authority + rAcc,
                    innerPath: "",
                    isArchive: false,
                    collapsed: false
                });
            }
        }
    }

    if (archiveInfo && typeof archiveInfo === "object" && archiveInfo.archive) {
        var arcPath = String(archiveInfo.archive);
        var arcName = String(archiveInfo.name || arcPath.split("/").pop() || "archive");
        crumbs.push({ label: arcName, uri: arcPath, innerPath: "", isArchive: true, collapsed: false });
        var normInner = String(innerPath || "").replace(/^\/+|\/+$/g, "");
        if (normInner) {
            var iParts = normInner.split("/");
            var iAcc = "";
            for (var k = 0; k < iParts.length; k++) {
                if (!iParts[k]) continue;
                iAcc = iAcc ? (iAcc + "/" + iParts[k]) : iParts[k];
                crumbs.push({ label: iParts[k], uri: arcPath, innerPath: iAcc, isArchive: true, collapsed: false });
            }
        }
    }

    return _compactCrumbs(crumbs, mode);
}

function parentLocation(uri, archiveInfo, innerPath) {
    if (archiveInfo && typeof archiveInfo === "object" && archiveInfo.archive) {
        var normInner = String(innerPath || "").replace(/^\/+|\/+$/g, "");
        if (normInner.length > 0) {
            var slash = normInner.lastIndexOf("/");
            var nextInner = slash >= 0 ? normInner.slice(0, slash) : "";
            return { uri: String(uri || ""), inArchive: true, innerPath: nextInner };
        }
        // Leaving archive root returns to containing directory
        var arcPath = _stripTrailingSlashes(String(archiveInfo.archive));
        var pIdx = arcPath.lastIndexOf("/");
        var parentDir = pIdx > 0 ? arcPath.slice(0, pIdx) : (pIdx === 0 ? "/" : String(uri || "/"));
        return { uri: parentDir, inArchive: false, innerPath: "" };
    }

    var scheme = detectScheme(uri);
    if (scheme === "trash") {
        return { uri: "trash:///", inArchive: false, innerPath: "" };
    }
    if (scheme === "local") {
        var clean = normalizeLocationUri(uri) || "/";
        if (!clean || clean === "/") {
            return { uri: "/", inArchive: false, innerPath: "" };
        }
        var last = clean.lastIndexOf("/");
        var up = last <= 0 ? "/" : clean.slice(0, last);
        return { uri: up, inArchive: false, innerPath: "" };
    }

    var parsed = _splitRemoteUri(uri);
    var rp = _stripTrailingSlashes(parsed.path);
    if (!rp || rp === "/") {
        return { uri: parsed.scheme + "://" + parsed.authority + "/", inArchive: false, innerPath: "" };
    }
    var rLast = rp.lastIndexOf("/");
    var rUp = rLast <= 0 ? "/" : rp.slice(0, rLast);
    return { uri: parsed.scheme + "://" + parsed.authority + rUp, inArchive: false, innerPath: "" };
}

function parentUri(uri) {
    return parentLocation(uri, null, "").uri;
}

function filterAndSortEntries(entries, opts) {
    var arr = ListUtil.toArray(entries);
    var o = (opts && typeof opts === "object") ? opts : {};
    var query = String(o.query || "").trim().toLowerCase();
    var kind = String(o.kind || "all").trim().toLowerCase();
    var showHidden = Boolean(o.showHidden);
    var sortBy = String(o.sortBy || "name").trim().toLowerCase();
    var sortDir = String(o.sortDir || "asc").trim().toLowerCase() === "desc" ? -1 : 1;
    var foldersFirst = o.foldersFirst !== undefined ? Boolean(o.foldersFirst) : true;

    var filtered = [];
    for (var i = 0; i < arr.length; i++) {
        var e = arr[i];
        if (!e || typeof e !== "object") continue;
        var name = String(e.name || "");
        var isHidden = Boolean(e.isHidden) || name.charAt(0) === ".";
        if (!showHidden && isHidden) continue;

        var entryKind = String(e.kind || (e.isDir ? "folder" : "file")).toLowerCase();
        if (kind && kind !== "all" && entryKind !== kind) continue;

        if (query.length > 0) {
            var nameLower = name.toLowerCase();
            var extLower = String(e.ext || "").toLowerCase();
            if (nameLower.indexOf(query) < 0 && extLower.indexOf(query) < 0) continue;
        }
        filtered.push(e);
    }

    filtered.sort(function (a, b) {
        if (foldersFirst) {
            var aDir = Boolean(a.isDir) || String(a.kind || "") === "folder";
            var bDir = Boolean(b.isDir) || String(b.kind || "") === "folder";
            if (aDir !== bDir) return aDir ? -1 : 1;
        }

        var cmp = 0;
        if (sortBy === "size") {
            cmp = (Number(a.sizeBytes) || 0) - (Number(b.sizeBytes) || 0);
        } else if (sortBy === "mtime" || sortBy === "date") {
            var mA = Number(a.mtimeEpoch) || 0;
            var mB = Number(b.mtimeEpoch) || 0;
            cmp = mA - mB;
            if (cmp === 0) {
                var tA = String(a.mtimeText || "");
                var tB = String(b.mtimeText || "");
                cmp = tA < tB ? -1 : (tA > tB ? 1 : 0);
            }
        } else if (sortBy === "type" || sortBy === "kind") {
            var kA = String(a.ext || a.kind || "").toLowerCase();
            var kB = String(b.ext || b.kind || "").toLowerCase();
            cmp = kA < kB ? -1 : (kA > kB ? 1 : 0);
        }

        if (cmp !== 0) return cmp * sortDir;

        var nA = String(a.name || "").toLowerCase();
        var nB = String(b.name || "").toLowerCase();
        var nameCmp = nA < nB ? -1 : (nA > nB ? 1 : 0);
        return sortBy === "name" ? nameCmp * sortDir : nameCmp;
    });

    return filtered;
}

function summarizeSelection(entries, selectedIds) {
    var arr = ListUtil.toArray(entries);
    var selList = ListUtil.toArray(selectedIds);
    var selSet = {};
    for (var i = 0; i < selList.length; i++) {
        selSet[String(selList[i])] = true;
    }

    var count = 0;
    var totalBytes = 0;
    var allDirs = true;
    var hasArchive = false;
    var firstItem = null;

    for (var j = 0; j < arr.length; j++) {
        var e = arr[j];
        if (!e || typeof e !== "object") continue;
        var id = String(e.id !== undefined ? e.id : (e.path || e.innerPath || e.name || ""));
        if (!selSet[id]) continue;
        count += 1;
        if (firstItem === null) firstItem = e;
        var isDir = Boolean(e.isDir) || String(e.kind || "") === "folder";
        if (!isDir) {
            allDirs = false;
            var sz = Number(e.sizeBytes);
            if (isFinite(sz) && sz > 0) totalBytes += sz;
        }
        if (Boolean(e.isArchive) || isArchiveName(e.name)) {
            hasArchive = true;
        }
    }

    if (count === 0) allDirs = false;
    return {
        count: count,
        totalBytes: totalBytes,
        allDirs: allDirs,
        hasArchive: hasArchive,
        firstItem: firstItem
    };
}

function formatSupportsEncryption(fmt) {
    var f = String(fmt || "").trim().toLowerCase();
    return f === "zip" || f === "7z";
}

function archiveOutputFilename(stem, fmt) {
    var cleanStem = String(stem || "").trim();
    if (!cleanStem) cleanStem = "archive";
    var f = String(fmt || "zip").trim().toLowerCase();
    var suffix = "." + f;
    if (cleanStem.toLowerCase().slice(-suffix.length) === suffix) {
        return cleanStem;
    }
    return cleanStem + suffix;
}

function computeSmartExtractDir(destDir, archiveName, multiRoot, smartEnabled) {
    var base = _stripTrailingSlashes(String(destDir || "/"));
    if (!Boolean(smartEnabled) || !Boolean(multiRoot)) {
        return base || "/";
    }
    var name = String(archiveName || "").split("/").pop() || "extracted";
    var lower = name.toLowerCase();
    var stem = name;
    for (var i = 0; i < ARCHIVE_SUFFIX_MAP.length; i++) {
        var suf = ARCHIVE_SUFFIX_MAP[i].suffix;
        if (lower.length > suf.length && lower.slice(-suf.length) === suf) {
            stem = name.slice(0, name.length - suf.length);
            break;
        }
    }
    if (!stem) stem = "extracted";
    return (base === "/" ? "" : base) + "/" + stem;
}

function formatSyncBadgeState(syncState, pct) {
    var st = String(syncState || "idle").trim().toLowerCase();
    var p = Number(pct);
    var clamped = isFinite(p) ? Math.max(0, Math.min(100, Math.round(p))) : 0;
    if (st === "syncing") {
        return { state: "syncing", tone: "amber", labelKey: "files.sync.syncing", percent: clamped, active: true };
    }
    if (st === "synced" || st === "idle") {
        return { state: "synced", tone: "green", labelKey: "files.sync.synced", percent: 100, active: false };
    }
    if (st === "conflict") {
        return { state: "conflict", tone: "amber", labelKey: "files.sync.conflict", percent: clamped, active: false };
    }
    if (st === "error") {
        return { state: "error", tone: "danger", labelKey: "files.sync.error", percent: clamped, active: false };
    }
    if (st === "offline") {
        return { state: "offline", tone: "muted", labelKey: "files.sync.offline", percent: 0, active: false };
    }
    return { state: "disconnected", tone: "muted", labelKey: "files.sync.disconnected", percent: 0, active: false };
}

function validateConnectInput(proto, form) {
    var p = String(proto || "").trim().toLowerCase();
    var f = (form && typeof form === "object") ? form : {};

    var validProto = false;
    for (var i = 0; i < NETWORK_PROTOCOLS.length; i++) {
        if (NETWORK_PROTOCOLS[i] === p) {
            validProto = true;
            break;
        }
    }
    if (!validProto) {
        return { ok: false, errorKey: "files.connect.error.protocol", uri: "" };
    }

    if (p === "opencloud") {
        var url = String(f.serverUrl || f.url || "").trim();
        if (!url || (url.indexOf("https://") !== 0 && url.indexOf("http://") !== 0)) {
            return { ok: false, errorKey: "files.connect.error.url", uri: "" };
        }
        var cleanUrl = url.replace(/\/+$/, "");
        var hostPart = cleanUrl.replace(/^https?:\/\//, "");
        return { ok: true, errorKey: "", uri: "opencloud://" + hostPart + "/" };
    }

    if (p === "webdav") {
        var dUrl = String(f.url || f.serverUrl || "").trim();
        if (!dUrl || (dUrl.indexOf("https://") !== 0 && dUrl.indexOf("http://") !== 0 && dUrl.indexOf("webdav://") !== 0 && dUrl.indexOf("webdavs://") !== 0)) {
            return { ok: false, errorKey: "files.connect.error.url", uri: "" };
        }
        var davUri = dUrl.replace(/^https:\/\//, "webdavs://").replace(/^http:\/\//, "webdav://");
        return { ok: true, errorKey: "", uri: davUri };
    }

    var host = String(f.host || "").trim();
    if (!host || /\s/.test(host)) {
        return { ok: false, errorKey: "files.connect.error.host", uri: "" };
    }

    var user = String(f.user || "").trim();
    var portRaw = f.port;
    var port = (portRaw !== undefined && portRaw !== null && String(portRaw).trim() !== "") ? Number(portRaw) : NaN;
    if (portRaw !== undefined && portRaw !== null && String(portRaw).trim() !== "") {
        if (!isFinite(port) || port < 1 || port > 65535 || Math.floor(port) !== port) {
            return { ok: false, errorKey: "files.connect.error.port", uri: "" };
        }
    }

    var path = String(f.path || "/").trim();
    if (path.charAt(0) !== "/") path = "/" + path;

    if (p === "smb") {
        var share = String(f.share || "").trim().replace(/^\/+|\/+$/g, "");
        if (!share) {
            return { ok: false, errorKey: "files.connect.error.share", uri: "" };
        }
        var smbAuth = user ? (user + "@") : "";
        var smbPort = (isFinite(port) && port !== 445) ? (":" + port) : "";
        var smbSub = path === "/" ? "" : path;
        return { ok: true, errorKey: "", uri: "smb://" + smbAuth + host + smbPort + "/" + share + smbSub };
    }

    // sftp
    var sftpAuth = user ? (user + "@") : "";
    var sftpPort = (isFinite(port) && port !== 22) ? (":" + port) : "";
    return { ok: true, errorKey: "", uri: "sftp://" + sftpAuth + host + sftpPort + path };
}

function validateShareInput(form, passwordRequired) {
    var f = (form && typeof form === "object") ? form : {};
    var pw = String(f.password || "");
    if (Boolean(passwordRequired) && pw.trim().length < 6) {
        return { ok: false, errorKey: "files.share.error.passwordRequired" };
    }
    if (f.expiresInDays !== undefined && f.expiresInDays !== null && String(f.expiresInDays).trim() !== "") {
        var days = Number(f.expiresInDays);
        if (!isFinite(days) || days < 1 || days > 3650) {
            return { ok: false, errorKey: "files.share.error.expiry" };
        }
    }
    return { ok: true, errorKey: "" };
}

function formatBytes(bytes) {
    var n = Number(bytes);
    if (!isFinite(n) || n <= 0) return "0 B";
    var units = ["B", "KiB", "MiB", "GiB", "TiB"];
    var idx = 0;
    while (n >= 1024 && idx < units.length - 1) {
        n /= 1024;
        idx += 1;
    }
    if (idx === 0) return Math.round(n) + " B";
    var str = n >= 100 ? Math.round(n).toString() : n.toFixed(1);
    return str + " " + units[idx];
}

function formatCompactBytes(bytes) {
    var n = Number(bytes);
    if (!isFinite(n) || n <= 0) return "0B";
    var units = ["B", "K", "M", "G", "T"];
    var idx = 0;
    while (n >= 1024 && idx < units.length - 1) {
        n /= 1024;
        idx += 1;
    }
    if (idx === 0) return Math.round(n) + "B";
    var str = n >= 100 ? Math.round(n).toString() : n.toFixed(1);
    return str + units[idx];
}

function formatRate(bytesPerSec) {
    var n = Number(bytesPerSec);
    if (!isFinite(n) || n <= 0) return "0 B/s";
    return formatBytes(n) + "/s";
}

function formatRatio(ratioPercent) {
    var n = Number(ratioPercent);
    if (!isFinite(n)) return "0%";
    var clamped = Math.max(0, Math.min(100, Math.round(n)));
    return clamped + "%";
}
