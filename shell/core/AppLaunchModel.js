.pragma library

// N1 — Systemd App Launch Scoping helpers (pure JS, testable in qmltestrunner).
// Ensures GUI apps launched from pale-flint run in their own systemd user unit/scope
// (uwsm app -t service or systemd-run --user --scope --slice=app.slice) so they
// survive `systemctl --user restart pale-flint`.

function cleanExecCommand(execString) {
    var raw = String(execString || "");
    if (!raw) return "";
    // Preserve escaped literal %% via placeholder, strip XDG Desktop Entry field codes.
    var placeholder = "\u0001PERCENT\u0001";
    var cleaned = raw.replace(/%%/g, placeholder);
    cleaned = cleaned.replace(/(^|\s)%[fFuUdDnNickvm](?=\s|$)/g, "$1");
    cleaned = cleaned.replace(/%[fFuUdDnNickvm]/g, "");
    cleaned = cleaned.replace(new RegExp(placeholder, "g"), "%");
    return cleaned.replace(/\s+/g, " ").trim();
}

function splitCommandArgv(execString) {
    var cleaned = cleanExecCommand(execString);
    if (!cleaned) return [];
    var out = [];
    var cur = "";
    var quote = "";
    var escaped = false;
    for (var i = 0; i < cleaned.length; i++) {
        var ch = cleaned.charAt(i);
        if (escaped) {
            cur += ch;
            escaped = false;
            continue;
        }
        if (ch === "\\" && quote !== "'") {
            escaped = true;
            continue;
        }
        if (quote) {
            if (ch === quote) {
                quote = "";
            } else {
                cur += ch;
            }
            continue;
        }
        if (ch === "'" || ch === "\"") {
            quote = ch;
            continue;
        }
        if (/\s/.test(ch)) {
            if (cur.length > 0) {
                out.push(cur);
                cur = "";
            }
            continue;
        }
        cur += ch;
    }
    if (cur.length > 0) out.push(cur);
    return out;
}

function sanitizeUnitHint(hint) {
    var s = String(hint || "").trim().toLowerCase();
    s = s.replace(/\.desktop$/, "");
    s = s.replace(/[^a-z0-9._-]+/g, "-");
    s = s.replace(/-+/g, "-");
    s = s.replace(/^[-.]+|[-.]+$/g, "");
    if (s.length > 48) s = s.slice(0, 48).replace(/[-.]+$/g, "");
    return s || "app";
}

function _toList(val) {
    if (!val || typeof val === "string" || typeof val.length !== "number") return [];
    var out = [];
    for (var i = 0; i < val.length; i++) {
        out.push(val[i]);
    }
    return out;
}

function _normalizeArgv(commandArgv) {
    if (!commandArgv || typeof commandArgv === "string" || typeof commandArgv.length !== "number") return [];
    var out = [];
    for (var i = 0; i < commandArgv.length; i++) {
        var item = commandArgv[i];
        if (item === undefined || item === null) continue;
        var str = String(item);
        if (str.length > 0) out.push(str);
    }
    return out;
}

function buildScopedLaunchArgv(mode, commandArgv, unitHint, caps, suffixOpt) {
    var argv = _normalizeArgv(commandArgv);
    if (argv.length === 0) return [];

    var m = String(mode || "auto").trim().toLowerCase();
    if (m === "off") return argv;

    var hasUwsm = !!(caps && caps.hasUwsm);
    var hasSystemdRun = !!(caps && caps.hasSystemdRun);

    var useUwsm = (m === "uwsm" && (!caps || caps.hasUwsm !== false))
        || (m === "auto" && hasUwsm);
    if (useUwsm) {
        return ["uwsm", "app", "-t", "service", "--"].concat(argv);
    }

    var useSystemdRun = (m === "systemd-run" && (!caps || caps.hasSystemdRun !== false))
        || (m === "auto" && !hasUwsm && hasSystemdRun);
    if (useSystemdRun) {
        var hint = sanitizeUnitHint(unitHint || argv[0]);
        var rawSuffix = (suffixOpt !== undefined && suffixOpt !== null && String(suffixOpt).trim().length > 0)
            ? String(suffixOpt).trim()
            : (Date.now().toString(36) + "-" + String(Math.floor(Math.random() * 100000)));
        var suffix = sanitizeUnitHint(rawSuffix);
        return [
            "systemd-run",
            "--user",
            "--scope",
            "--slice=app.slice",
            "--unit=app-pale-flint-" + hint + "-" + suffix,
            "--"
        ].concat(argv);
    }

    return argv;
}

function _stripDesktop(s) {
    return String(s || "").trim().toLowerCase().replace(/\.desktop$/, "");
}

function _stem(s) {
    var cleaned = _stripDesktop(s);
    var parts = cleaned.split(".");
    return parts.length > 0 ? parts[parts.length - 1] : cleaned;
}

function _execBasename(execStr) {
    var tokens = String(execStr || "").trim().split(/\s+/);
    for (var i = 0; i < tokens.length; i++) {
        var tok = tokens[i].replace(/^["']|["']$/g, "");
        if (!tok || tok === "env" || tok.indexOf("=") > 0) continue;
        var slash = tok.lastIndexOf("/");
        return (slash >= 0 ? tok.slice(slash + 1) : tok).toLowerCase();
    }
    return "";
}

function _expandAliases(key) {
    var cleaned = _stripDesktop(key);
    var stem = _stem(key);
    var out = [];
    function add(val) {
        var s = _stripDesktop(val);
        if (!s) return;
        for (var i = 0; i < out.length; i++) {
            if (out[i] === s) return;
        }
        out.push(s);
    }
    add(cleaned);
    if (cleaned === "footclient" || stem === "footclient") {
        add("foot");
        add("org.codeberg.dnkl.foot");
        add("org.codeberg.dnkl.footclient");
    } else if (cleaned === "foot" || stem === "foot") {
        add("footclient");
        add("org.codeberg.dnkl.foot");
        add("org.codeberg.dnkl.footclient");
    }
    return out;
}

function _isSpecialToplevel(tl) {
    if (!tl || typeof tl !== "object") return false;
    var wsName = String(tl.workspaceName || (tl.workspace && tl.workspace.name) || "");
    if (wsName.indexOf("special:") === 0) return true;
    var wsId = (typeof tl.workspaceId === "number")
        ? tl.workspaceId
        : ((tl.workspace && typeof tl.workspace.id === "number") ? tl.workspace.id : 0);
    return wsId < 0;
}

// Find an existing open toplevel matching appOrId (string or app descriptor object).
// Qt6 QVariantList-safe; prefers non-special workspace windows over special:* stashed
// windows while still returning stashed windows so they can be unstashed & resumed.
function findMatchingToplevel(appOrId, toplevels) {
    var list = _toList(toplevels);
    if (list.length === 0 || !appOrId) return null;

    var primarySet = {};
    var secondarySet = {};

    function addPrimary(val) {
        var aliases = _expandAliases(val);
        for (var i = 0; i < aliases.length; i++) {
            primarySet[aliases[i]] = true;
            var st = _stem(aliases[i]);
            if (st) secondarySet[st] = true;
        }
    }

    function addSecondary(val) {
        var s = _stripDesktop(val);
        if (s) secondarySet[s] = true;
    }

    if (typeof appOrId === "string") {
        addPrimary(appOrId);
    } else if (typeof appOrId === "object") {
        if (appOrId.id) addPrimary(appOrId.id);
        if (appOrId.startupWMClass) addPrimary(appOrId.startupWMClass);
        if (appOrId.startupClass) addPrimary(appOrId.startupClass);
        if (appOrId.execString) {
            var bin = _execBasename(appOrId.execString);
            if (bin) addPrimary(bin);
        }
        if (appOrId.name) addSecondary(appOrId.name);
    }

    var bestMatch = null;
    var bestScore = 0;

    for (var i = 0; i < list.length; i++) {
        var tl = list[i];
        if (!tl || typeof tl !== "object" || !tl.address) continue;

        var rawInitial = (tl.initialClass !== undefined && tl.initialClass !== null)
            ? String(tl.initialClass)
            : ((tl.raw && tl.raw.lastIpcObject && tl.raw.lastIpcObject.initialClass !== undefined && tl.raw.lastIpcObject.initialClass !== null)
                ? String(tl.raw.lastIpcObject.initialClass)
                : "");
        var fields = [
            tl.className,
            tl["class"],
            tl.appId,
            rawInitial
        ];

        var matchScore = 0;
        for (var f = 0; f < fields.length; f++) {
            var fv = fields[f];
            if (fv === undefined || fv === null) continue;
            var s = _stripDesktop(fv);
            if (!s) continue;
            var aliases = _expandAliases(s);
            for (var a = 0; a < aliases.length; a++) {
                if (primarySet[aliases[a]]) {
                    matchScore = 2;
                    break;
                }
            }
            if (matchScore === 2) break;
            var fStem = _stem(s);
            if (primarySet[fStem] || secondarySet[s] || (fStem && secondarySet[fStem])) {
                if (matchScore < 1) matchScore = 1;
            }
        }

        if (matchScore === 0) continue;
        var totalScore = matchScore + (_isSpecialToplevel(tl) ? 0 : 10);
        if (totalScore > bestScore) {
            bestScore = totalScore;
            bestMatch = tl;
        }
    }

    return bestMatch;
}
