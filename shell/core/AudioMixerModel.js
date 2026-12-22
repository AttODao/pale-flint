.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

function resolveMaxVolume(overdriveEnabled) {
    return overdriveEnabled === true ? 1.5 : 1.0;
}

function clampVolume(v, maxVolume) {
    var cap = Number(maxVolume);
    if (isNaN(cap) || cap <= 0.0) cap = 1.0;
    var num = Number(v);
    if (isNaN(num)) return 0.0;
    if (num < 0.0) return 0.0;
    if (num > cap) return cap;
    return num;
}

function clampStreamVolume(v) {
    return clampVolume(v, 1.0);
}

function formatPercent(v) {
    return Math.round(clampStreamVolume(v) * 100) + "%";
}

function formatPercentWithCap(v, maxVolume) {
    return Math.round(clampVolume(v, maxVolume) * 100) + "%";
}

function deriveStreamTitle(node) {
    if (!node) return "Application";
    var props = node.properties || {};
    var appName = props["application.name"] ? String(props["application.name"]).trim() : "";
    if (appName.length > 0) return appName;
    var mediaName = props["media.name"] ? String(props["media.name"]).trim() : "";
    if (mediaName.length > 0) return mediaName;
    var nick = node.nickname ? String(node.nickname).trim() : "";
    if (nick.length > 0) return nick;
    var desc = node.description ? String(node.description).trim() : "";
    if (desc.length > 0) return desc;
    var name = node.name ? String(node.name).trim() : "";
    if (name.length > 0) return name;
    return "Application";
}

function _classifyStreamKind(node) {
    if (!node) return "";
    var props = node.properties || {};
    var mediaClass = props["media.class"] ? String(props["media.class"]) : "";
    if (mediaClass.length > 0) {
        if (mediaClass.indexOf("Stream/Output/Audio") === 0) return "playback";
        if (mediaClass.indexOf("Stream/Input/Audio") === 0) return "capture";
        return "";
    }
    if (!node.isStream) return "";
    // Fallback when media.class is absent (e.g. lightweight test mocks):
    // In PipeWire, playback streams output audio (isSink === false),
    // while capture streams consume audio from a source (isSink === true).
    if (node.isSink === true) return "capture";
    return "playback";
}

// Filters PipeWire node list to playback or capture audio streams,
// deduplicates by node id, and sorts stably by title (case-insensitive) + id.
function extractStreams(nodes, kind) {
    var target = (kind === "capture") ? "capture" : "playback";
    if (!nodes || !nodes.length) return [];

    var seen = {};
    var items = [];
    for (var i = 0; i < nodes.length; i++) {
        var node = nodes[i];
        if (!node) continue;
        if (!node.isStream && !(node.properties && node.properties["media.class"])) continue;
        if (_classifyStreamKind(node) !== target) continue;
        if (target === "playback" && !node.audio) continue;

        var idKey = (node.id !== undefined && node.id !== null)
            ? String(node.id)
            : ("idx-" + i + "-" + deriveStreamTitle(node));
        if (seen[idKey]) continue;
        seen[idKey] = true;

        var vol = (node.audio && node.audio.volume !== undefined && !isNaN(Number(node.audio.volume)))
            ? clampStreamVolume(node.audio.volume)
            : 1.0;
        var muted = !!(node.audio && node.audio.muted);
        var title = deriveStreamTitle(node);

        items.push({
            id: node.id !== undefined ? node.id : i,
            title: title,
            volume: vol,
            muted: muted,
            percentText: formatPercent(vol),
            node: node
        });
    }

    items.sort(function(a, b) {
        var ta = a.title.toLowerCase();
        var tb = b.title.toLowerCase();
        if (ta < tb) return -1;
        if (ta > tb) return 1;
        var ia = Number(a.id) || 0;
        var ib = Number(b.id) || 0;
        return ia - ib;
    });

    return items;
}
