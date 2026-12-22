.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure launcher custom command prefix & snippet search model (C4).
// Zero eval() / Function() usage; deterministic and unit-tested.

function _normalizePrefix(rawKey) {
    var key = String(rawKey || "").trim();
    if (!key) return "";
    return key.charAt(0) === "/" ? key : ("/" + key);
}

function _stripLeadingSlash(rawKey) {
    var key = String(rawKey || "").trim();
    return key.charAt(0) === "/" ? key.slice(1) : key;
}

function shellQuote(str) {
    return "'" + String(str === undefined || str === null ? "" : str).replace(/'/g, "'\\''") + "'";
}

function parseCustomPrefix(rawQuery, customCommands) {
    var empty = {
        matched: false,
        prefix: "",
        token: "",
        commandDef: null,
        arg: ""
    };
    if (!customCommands || typeof customCommands !== "object") {
        return empty;
    }

    var text = String(rawQuery || "");
    var trimmedLeft = text.replace(/^\s+/, "");
    if (trimmedLeft.length === 0 || trimmedLeft.charAt(0) !== "/") {
        return empty;
    }

    var keys = Object.keys(customCommands);
    var bestMatch = null;
    var bestTokenLen = -1;

    for (var i = 0; i < keys.length; i++) {
        var key = keys[i];
        var def = customCommands[key];
        if (!def || typeof def !== "object") continue;

        var token = _normalizePrefix(key);
        if (token.length <= 1) continue;

        if (trimmedLeft === token || trimmedLeft.indexOf(token + " ") === 0) {
            if (token.length > bestTokenLen) {
                bestTokenLen = token.length;
                bestMatch = {
                    matched: true,
                    prefix: _stripLeadingSlash(key),
                    token: token,
                    commandDef: def,
                    arg: trimmedLeft.slice(token.length).trim()
                };
            }
        }
    }

    return bestMatch || empty;
}

function buildCustomExec(commandDef, arg) {
    var def = (commandDef && typeof commandDef === "object") ? commandDef : {};
    var mode = String(def.mode || "exec").trim().toLowerCase();
    var rawArg = String(arg === undefined || arg === null ? "" : arg);

    if (mode === "url") {
        var urlTpl = String(def.urlTemplate || def.command || "");
        var encoded = encodeURIComponent(rawArg);
        return {
            kind: "url",
            payload: urlTpl.split("{query}").join(encoded)
        };
    }

    if (mode === "copy") {
        var copyTpl = String(def.command || def.urlTemplate || "{query}");
        return {
            kind: "copy",
            payload: copyTpl.split("{query}").join(rawArg)
        };
    }

    var execTpl = String(def.command || "");
    var quoted = shellQuote(rawArg);
    return {
        kind: "exec",
        payload: execTpl.split("{query}").join(quoted)
    };
}

function _isWordBoundary(str, idx) {
    if (idx <= 0) return true;
    var prev = str.charAt(idx - 1);
    return prev === " " || prev === "-" || prev === "_" || prev === "." || prev === "/";
}

function _fuzzyScore(query, target) {
    var q = String(query || "").trim().toLowerCase();
    var t = String(target || "").toLowerCase();
    if (q.length === 0) return 1;
    if (t.length === 0 || q.length > t.length) return 0;

    if (t === q) return 1000;
    if (t.indexOf(q) === 0) {
        return 850 - Math.min(200, t.length - q.length);
    }

    var subIdx = t.indexOf(q);
    if (subIdx >= 0) {
        var boundaryBonus = _isWordBoundary(t, subIdx) ? 90 : 0;
        return 600 + boundaryBonus - Math.min(150, subIdx * 3);
    }

    var score = 0;
    var qi = 0;
    var consecutive = 0;
    for (var ti = 0; ti < t.length && qi < q.length; ti++) {
        if (t.charAt(ti) === q.charAt(qi)) {
            consecutive += 1;
            score += 18 + consecutive * 10;
            if (_isWordBoundary(t, ti)) {
                score += 22;
            }
            if (qi === 0) {
                score += Math.max(0, 20 - ti * 2);
            }
            qi += 1;
        } else {
            consecutive = 0;
        }
    }

    if (qi < q.length) return 0;
    return Math.max(1, score - Math.min(80, t.length - q.length));
}

function searchSnippets(snippets, query, limit) {
    if (!Array.isArray(snippets) || snippets.length === 0) return [];
    var q = String(query || "").trim();
    var maxItems = (typeof limit === "number" && limit > 0) ? limit : 32;
    var ranked = [];

    for (var i = 0; i < snippets.length; i++) {
        var item = snippets[i];
        if (!item || typeof item !== "object") continue;
        var name = String(item.name || "").trim();
        var text = String(item.text || "");
        var tagsArr = Array.isArray(item.tags) ? item.tags : [];
        var tagsStr = tagsArr.join(" ");
        if (name.length === 0 && text.length === 0) continue;

        var score = 0;
        if (q.length === 0) {
            score = 1000 - i;
        } else {
            var sName = _fuzzyScore(q, name);
            var sTags = Math.round(_fuzzyScore(q, tagsStr) * 0.8);
            var sText = Math.round(_fuzzyScore(q, text) * 0.6);
            score = Math.max(sName, sTags, sText);
            if (score <= 0) continue;
        }

        ranked.push({
            snippet: {
                name: name || text.slice(0, 32),
                text: text,
                tags: tagsArr,
                _isSnippet: true
            },
            score: score,
            idx: i
        });
    }

    ranked.sort(function(a, b) {
        if (b.score !== a.score) return b.score - a.score;
        return a.idx - b.idx;
    });

    var out = [];
    var count = Math.min(maxItems, ranked.length);
    for (var j = 0; j < count; j++) {
        out.push(ranked[j].snippet);
    }
    return out;
}

function listSlashCommands(rawQuery, customCommands, opts) {
    var text = String(rawQuery || "").replace(/^\s+/, "");
    if (text.length === 0 || text.charAt(0) !== "/") return [];
    if (text.indexOf(" ") !== -1) return [];

    var partial = text.slice(1).toLowerCase();
    var options = (opts && typeof opts === "object") ? opts : {};
    var candidates = [];
    var seen = {};

    function addCandidate(prefix, label, icon, description) {
        var p = _stripLeadingSlash(prefix);
        if (!p) return;
        var key = p.toLowerCase();
        if (seen[key]) return;
        seen[key] = true;
        candidates.push({
            _isSlashHint: true,
            prefix: p,
            label: String(label || ("/" + p)),
            icon: String(icon || "󰘳"),
            description: String(description || "")
        });
    }

    addCandidate("emo", "Emoji Picker", "󰞅", "Search and copy emojis");
    if (options.systemdUnitsEnabled !== false) {
        addCandidate("svc", "Systemd Units", "󰒓", "Inspect and control systemd units");
    }
    if (options.hasSnippets === true) {
        addCandidate("snip", "Snippets", "󰆏", "Search and copy saved snippets");
    }

    if (customCommands && typeof customCommands === "object") {
        var keys = Object.keys(customCommands);
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i];
            var def = customCommands[k];
            if (!def || typeof def !== "object") continue;
            var p = _stripLeadingSlash(k);
            if (!p) continue;
            var modeDesc = String(def.description || (def.mode ? ("Custom " + def.mode + " command") : "Custom command"));
            addCandidate(p, def.label || ("/" + p), def.icon || "󰘳", modeDesc);
        }
    }

    if (partial.length === 0) {
        return candidates;
    }

    var prefixMatches = [];
    for (var j = 0; j < candidates.length; j++) {
        var c = candidates[j];
        if (c.prefix.toLowerCase().indexOf(partial) === 0) {
            prefixMatches.push(c);
        }
    }
    if (prefixMatches.length > 0) {
        return prefixMatches;
    }

    var ranked = [];
    for (var m = 0; m < candidates.length; m++) {
        var cm = candidates[m];
        var sPrefix = _fuzzyScore(partial, cm.prefix);
        if (sPrefix > 0) {
            ranked.push({ item: cm, score: sPrefix, idx: m });
        }
    }

    ranked.sort(function(a, b) {
        if (b.score !== a.score) return b.score - a.score;
        return a.idx - b.idx;
    });

    var out = [];
    for (var r = 0; r < ranked.length; r++) {
        out.push(ranked[r].item);
    }
    return out;
}
