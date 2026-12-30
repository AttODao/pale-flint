.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure policy module for muting PipeWire audio streams belonging to hidden or
// non-visible applications on the tablet profile.
// Kept Qt6 QVariantList-safe (never calls Array.isArray on QML/QVariant lists).

var EXCLUDED_STREAM_NAMES = [
    "quickshell",
    ".quickshell-wrapped",
    "pipewire",
    "wireplumber",
    "speech-dispatcher",
    "libcanberra",
    "droidloom volume",
    "xdg-desktop-portal",
    "pale-flint-notify",
    "pw-play",
    "futaba"
];

var EXCLUDED_STREAM_PREFIXES = [
    "xdg-desktop-portal",
    "speech-dispatcher",
    "libcanberra"
];

var MAX_PPID_DEPTH = 32;

function _isListLike(val) {
    return !!(val && typeof val !== "string" && typeof val.length === "number");
}

function _normLower(val) {
    if (val === undefined || val === null) return "";
    return String(val).trim().toLowerCase();
}

function isExcludedStream(nodeName, appName, binaryName, mediaRole) {
    if (_normLower(mediaRole) === "notification") {
        return true;
    }
    var candidates = [
        _normLower(nodeName),
        _normLower(appName),
        _normLower(binaryName)
    ];
    for (var i = 0; i < candidates.length; i++) {
        var c = candidates[i];
        if (!c) continue;
        // Never exclude Android playback streams.
        if (c === "droidloom-audio" || c.indexOf("droidloom.playback.") === 0) {
            continue;
        }
        if (c.indexOf("waydroid") >= 0 || c.indexOf("android.hardware.audio") >= 0 || c.indexOf("audio_output") >= 0) {
            continue;
        }
        for (var j = 0; j < EXCLUDED_STREAM_NAMES.length; j++) {
            if (c === EXCLUDED_STREAM_NAMES[j]) {
                return true;
            }
        }
        for (var k = 0; k < EXCLUDED_STREAM_PREFIXES.length; k++) {
            if (c.indexOf(EXCLUDED_STREAM_PREFIXES[k]) === 0) {
                return true;
            }
        }
    }
    return false;
}

function isAndroidStream(stream) {
    if (!stream || typeof stream !== "object") return false;
    var candidates = [
        _normLower(stream.appName),
        _normLower(stream.nodeName),
        _normLower(stream.binaryName),
        _normLower(stream.mediaName)
    ];
    for (var i = 0; i < candidates.length; i++) {
        var c = candidates[i];
        if (!c) continue;
        // Legacy Droidloom playback streams are still treated as Android audio.
        if (c === "droidloom-audio" || c.indexOf("droidloom.playback.") === 0) return true;
        if (c.indexOf("waydroid") >= 0) return true;
        if (c.indexOf("android.hardware.audio") >= 0) return true;
        if (c.indexOf("audio_output") >= 0) return true;
    }
    return false;
}

function isDroidloomStream(stream) {
    return isAndroidStream(stream);
}

function _extractMuted(obj, info) {
    if (info && info.params && _isListLike(info.params.Props)) {
        var propsList = info.params.Props;
        for (var i = 0; i < propsList.length; i++) {
            var entry = propsList[i];
            if (entry && typeof entry === "object" && typeof entry.mute === "boolean") {
                return entry.mute;
            }
        }
    }
    if (info && typeof info.mute === "boolean") {
        return info.mute;
    }
    if (obj && typeof obj.muted === "boolean") {
        return obj.muted;
    }
    return false;
}

function _toPositiveInt(val) {
    var n = Number(val);
    if (!isFinite(n) || n <= 0) return 0;
    return Math.round(n);
}

function parsePwDump(jsonOrArray) {
    var arr = null;
    if (typeof jsonOrArray === "string") {
        var trimmed = jsonOrArray.trim();
        if (!trimmed) return [];
        try {
            arr = JSON.parse(trimmed);
        } catch (e) {
            return [];
        }
    } else if (_isListLike(jsonOrArray)) {
        arr = jsonOrArray;
    }
    if (!_isListLike(arr)) return [];

    var out = [];
    for (var i = 0; i < arr.length; i++) {
        var obj = arr[i];
        if (!obj || typeof obj !== "object") continue;
        if (obj.type && String(obj.type) !== "PipeWire:Interface:Node") continue;

        var info = (obj.info && typeof obj.info === "object") ? obj.info : null;
        var props = (info && info.props && typeof info.props === "object")
            ? info.props
            : ((obj.props && typeof obj.props === "object") ? obj.props : null);
        if (!props) continue;

        if (String(props["media.class"] || "") !== "Stream/Output/Audio") continue;

        var id = _toPositiveInt(obj.id);
        if (id <= 0) continue;

        var nodeName = String(props["node.name"] || "");
        var appName = String(props["application.name"] || "");
        var binaryName = String(props["application.process.binary"] || "");
        var mediaRole = String(props["media.role"] || "");
        if (isExcludedStream(nodeName, appName, binaryName, mediaRole)) continue;

        var pid = _toPositiveInt(props["application.process.id"]);
        var muted = _extractMuted(obj, info);

        out.push({
            id: id,
            nodeName: nodeName,
            appName: appName,
            pid: pid,
            muted: muted
        });
    }
    return out;
}

function extractStreamsFromNodes(nodes) {
    var list = _isListLike(nodes) ? nodes : [];
    var seen = {};
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var node = list[i];
        if (!node || typeof node !== "object") continue;
        if (!node.isStream || !node.audio) continue;
        if (node.ready === false) continue;

        var props = (node.properties && typeof node.properties === "object") ? node.properties : null;
        if (!props) continue;
        if (String(props["media.class"] || "") !== "Stream/Output/Audio") continue;

        var id = _toPositiveInt(node.id);
        if (id <= 0) continue;
        var idKey = String(id);
        if (seen[idKey]) continue;
        seen[idKey] = true;

        var nodeName = String(props["node.name"] || node.name || "");
        var appName = String(props["application.name"] || "");
        var binaryName = String(props["application.process.binary"] || "");
        var mediaRole = String(props["media.role"] || "");
        if (isExcludedStream(nodeName, appName, binaryName, mediaRole)) continue;

        var pid = _toPositiveInt(props["application.process.id"]);
        var muted = !!node.audio.muted;

        out.push({
            id: id,
            nodeName: nodeName,
            appName: appName,
            pid: pid,
            muted: muted
        });
    }
    return out;
}

function findUnmappedStreamPids(streams, ppidCache) {
    var list = _isListLike(streams) ? streams : [];
    var cache = (ppidCache && typeof ppidCache === "object") ? ppidCache : {};
    var seen = {};
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var stream = list[i];
        if (!stream || typeof stream !== "object") continue;
        if (isDroidloomStream(stream)) continue;
        var pid = _toPositiveInt(stream.pid);
        if (pid <= 0) continue;
        var key = String(pid);
        if (seen[key]) continue;
        if (Object.prototype.hasOwnProperty.call(cache, key)) continue;
        seen[key] = true;
        out.push(pid);
    }
    return out;
}

function prunePpidCache(ppidCache, streams) {
    var cache = (ppidCache && typeof ppidCache === "object") ? ppidCache : {};
    var list = _isListLike(streams) ? streams : [];
    var keep = {};
    for (var i = 0; i < list.length; i++) {
        var stream = list[i];
        if (!stream || typeof stream !== "object") continue;
        var cur = _toPositiveInt(stream.pid);
        for (var depth = 0; depth < MAX_PPID_DEPTH && cur > 0; depth++) {
            var key = String(cur);
            if (keep[key]) break;
            keep[key] = true;
            if (!Object.prototype.hasOwnProperty.call(cache, key)) break;
            var next = Number(cache[key]);
            if (!isFinite(next) || next <= 0 || next === cur) break;
            cur = Math.round(next);
        }
    }
    var pruned = {};
    var keys = Object.keys(cache);
    for (var j = 0; j < keys.length; j++) {
        var k = keys[j];
        if (keep[k]) {
            pruned[k] = cache[k];
        }
    }
    return pruned;
}

function parsePpidTable(text) {
    var map = {};
    if (!text) return map;
    var lines = String(text).split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line) continue;
        var closeParen = line.lastIndexOf(")");
        if (closeParen >= 0) {
            // Raw /proc/<pid>/stat format: "<pid> (<comm>) <state> <ppid> ..."
            var pidStr = line.slice(0, line.indexOf(" ")).trim();
            var rest = line.slice(closeParen + 1).trim();
            var fields = rest.split(/\s+/);
            if (pidStr && fields.length >= 2) {
                var pStat = _toPositiveInt(pidStr);
                var ppStat = Number(fields[1]);
                if (pStat > 0 && isFinite(ppStat) && ppStat >= 0) {
                    map[String(pStat)] = Math.round(ppStat);
                }
            }
            continue;
        }
        var parts = line.split(/\s+/);
        if (parts.length >= 2) {
            var p = _toPositiveInt(parts[0]);
            var pp = Number(parts[1]);
            if (p > 0 && isFinite(pp) && pp >= 0) {
                map[String(p)] = Math.round(pp);
            }
        }
    }
    return map;
}

function _addAndroidId(setObj, raw) {
    var s = _normLower(raw);
    if (!s) return;
    if (s.slice(-8) === ".desktop") {
        s = s.slice(0, -8);
    }
    if (!s) return;
    setObj[s] = true;
    if (s.indexOf("droidloom-") === 0 && s.length > 10) {
        setObj[s.slice(10)] = true;
    }
    if (s.indexOf("waydroid.") === 0 && s.length > 9) {
        setObj[s.slice(9)] = true;
    }
    if (s.indexOf("waydroid-") === 0 && s.length > 9) {
        setObj[s.slice(9)] = true;
    }
}

function normalizeAndroidAppIds(androidAppIds) {
    var setObj = {};
    if (!androidAppIds) return setObj;
    if (_isListLike(androidAppIds)) {
        for (var i = 0; i < androidAppIds.length; i++) {
            var item = androidAppIds[i];
            if (typeof item === "string") {
                _addAndroidId(setObj, item);
            } else if (item && typeof item === "object") {
                _addAndroidId(setObj, item.id);
                _addAndroidId(setObj, item.startupWMClass);
                _addAndroidId(setObj, item.appId);
            }
        }
        return setObj;
    }
    if (typeof androidAppIds === "object") {
        var keys = Object.keys(androidAppIds);
        for (var j = 0; j < keys.length; j++) {
            var key = keys[j];
            if (androidAppIds[key]) {
                _addAndroidId(setObj, key);
            }
        }
    }
    return setObj;
}

function isAndroidToplevel(toplevel, droidloomWaylandPid, androidIdSet) {
    if (!toplevel || typeof toplevel !== "object") return false;
    var dlPid = _toPositiveInt(droidloomWaylandPid);
    var tlPid = _toPositiveInt(toplevel.pid);
    if (dlPid > 0 && tlPid === dlPid) return true;

    var ids = androidIdSet || {};
    var candidates = [
        _normLower(toplevel.appId),
        _normLower(toplevel.className),
        _normLower(toplevel.initialClass)
    ];
    for (var i = 0; i < candidates.length; i++) {
        var c = candidates[i];
        if (!c) continue;
        if (ids[c] === true) return true;
        if (c === "waydroid") return true;
        if (c.indexOf("droidloom-") === 0 || c.indexOf("droidloom.") === 0) return true;
        if (c.indexOf("waydroid.") === 0 || c.indexOf("waydroid-") === 0) return true;
    }
    return false;
}

function isPidVisible(pid, visiblePidsMap, ppidMap, shellPid) {
    var cur = _toPositiveInt(pid);
    var excludedPid = _toPositiveInt(shellPid);
    if (cur <= 0 || !visiblePidsMap) return false;
    var parents = ppidMap || {};
    var visited = {};
    for (var depth = 0; depth < MAX_PPID_DEPTH && cur > 0; depth++) {
        if (excludedPid > 0 && cur === excludedPid) return false;
        var key = String(cur);
        if (visited[key]) return false;
        visited[key] = true;
        if (visiblePidsMap[key] === true) return true;
        var next = Number(parents[key]);
        if (!isFinite(next) || next <= 0 || next === cur) return false;
        cur = Math.round(next);
    }
    return false;
}

function evaluateStreams(streams, context) {
    var list = _isListLike(streams) ? streams : [];
    var ctx = context || {};
    var allAppsHidden = !!(ctx.isHomeVisible || ctx.locked || ctx.recentsActive || ctx.dpmsOff);
    var activeWsId = Number(ctx.activeWorkspaceId);
    var hasActiveWs = isFinite(activeWsId);
    var toplevels = _isListLike(ctx.toplevels) ? ctx.toplevels : [];
    var stashedMap = (ctx.stashedAddresses && typeof ctx.stashedAddresses === "object")
        ? ctx.stashedAddresses
        : {};
    var ppidMap = (ctx.ppidMap && typeof ctx.ppidMap === "object")
        ? ctx.ppidMap
        : {};
    var dlPid = _toPositiveInt(ctx.droidloomWaylandPid);
    var shellPid = _toPositiveInt(ctx.shellPid);
    var androidIdSet = normalizeAndroidAppIds(ctx.androidAppIds);
    var prevManaged = (ctx.managedMutedIds && typeof ctx.managedMutedIds === "object")
        ? ctx.managedMutedIds
        : {};
    var prevObservedVisible = (ctx.observedVisibleIds && typeof ctx.observedVisibleIds === "object")
        ? ctx.observedVisibleIds
        : {};

    var visiblePids = {};
    var hasVisibleAndroid = false;

    if (!allAppsHidden) {
        for (var i = 0; i < toplevels.length; i++) {
            var tl = toplevels[i];
            if (!tl || typeof tl !== "object") continue;
            var addr = String(tl.address || "");
            if (addr && stashedMap[addr]) continue;
            var wsName = String(tl.workspaceName || "");
            if (wsName.indexOf("special:") === 0) continue;
            var wsId = Number(tl.workspaceId);
            var onActiveWs = hasActiveWs && isFinite(wsId) && wsId === activeWsId;
            if (!onActiveWs && tl.pinned !== true) continue;

            var tlPid = _toPositiveInt(tl.pid);
            if (tlPid > 0 && (shellPid <= 0 || tlPid !== shellPid)) {
                visiblePids[String(tlPid)] = true;
            }
            if (isAndroidToplevel(tl, dlPid, androidIdSet)) {
                hasVisibleAndroid = true;
            }
        }
    }

    var actions = [];
    var nextManaged = {};
    var nextObservedVisible = {};

    for (var j = 0; j < list.length; j++) {
        var stream = list[j];
        if (!stream || typeof stream !== "object") continue;
        var id = _toPositiveInt(stream.id);
        if (id <= 0) continue;
        var idKey = String(id);
        var streamMuted = !!stream.muted;

        var isAndroid = isDroidloomStream(stream);
        var shouldMute = false;
        if (isAndroid) {
            shouldMute = !hasVisibleAndroid;
        } else if (_toPositiveInt(stream.pid) > 0) {
            shouldMute = allAppsHidden || !isPidVisible(stream.pid, visiblePids, ppidMap, shellPid);
        } else {
            shouldMute = allAppsHidden;
        }

        if (shouldMute) {
            if (prevObservedVisible[idKey]) nextObservedVisible[idKey] = true;
            if (!streamMuted) {
                actions.push({ id: id, mute: true });
                nextManaged[idKey] = true;
            } else if (prevManaged[idKey]) {
                nextManaged[idKey] = true;
            }
        } else {
            nextObservedVisible[idKey] = true;
            if (prevManaged[idKey]) {
                actions.push({ id: id, mute: false });
            } else if (isAndroid && streamMuted && !prevObservedVisible[idKey]) {
                // Recover an Android/Waydroid stream left muted in PipeWire before this
                // shell instance started (e.g. a pale-flint restart or relogin). Once the
                // stream has been observed visible, a later manual user mute is respected.
                actions.push({ id: id, mute: false });
            }
        }
    }

    return {
        actions: actions,
        managedMutedIds: nextManaged,
        observedVisibleIds: nextObservedVisible,
        allAppsHidden: allAppsHidden,
        hasVisibleAndroid: hasVisibleAndroid,
        visiblePids: visiblePids
    };
}

function buildUnmuteAllActions(managedMutedIds) {
    var actions = [];
    if (!managedMutedIds || typeof managedMutedIds !== "object") return actions;
    var keys = Object.keys(managedMutedIds);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        if (!managedMutedIds[k]) continue;
        var id = _toPositiveInt(k);
        if (id > 0) {
            actions.push({ id: id, mute: false });
        }
    }
    return actions;
}
