.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil
.import "AppIdentityModel.js" as AppIdentity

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

function _normalizeArgv(commandArgv) {
    if (!ListUtil.isListLike(commandArgv)) return [];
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

function _shellQuote(arg) {
    return "'" + String(arg).replace(/'/g, "'\\''") + "'";
}

// Build `env` prefix argv to restore or unset pale-flint's private FONTCONFIG_FILE
// before spawning external user applications. Returns [] when no cleanup is needed.
function buildCleanFontconfigEnvArgs(envInfo) {
    if (!envInfo || typeof envInfo !== "object") return [];
    var saved = String(envInfo.saved || "");
    var origUnset = String(envInfo.origUnset || "");
    var origFc = (envInfo.origFontconfig === undefined || envInfo.origFontconfig === null)
        ? ""
        : String(envInfo.origFontconfig);
    var curFc = (envInfo.currentFontconfig === undefined || envInfo.currentFontconfig === null)
        ? ""
        : String(envInfo.currentFontconfig);

    if (saved === "1") {
        if (origUnset === "1") {
            return [
                "env",
                "-u", "FONTCONFIG_FILE",
                "-u", "PALE_FLINT_FONTCONFIG_SAVED",
                "-u", "PALE_FLINT_ORIG_FONTCONFIG_UNSET",
                "-u", "PALE_FLINT_ORIG_FONTCONFIG_FILE"
            ];
        }
        if (origFc !== curFc) {
            return [
                "env",
                "FONTCONFIG_FILE=" + origFc,
                "-u", "PALE_FLINT_FONTCONFIG_SAVED",
                "-u", "PALE_FLINT_ORIG_FONTCONFIG_UNSET",
                "-u", "PALE_FLINT_ORIG_FONTCONFIG_FILE"
            ];
        }
        return [];
    }

    if (curFc.indexOf("/pale-flint/fonts.conf") >= 0) {
        return ["env", "-u", "FONTCONFIG_FILE"];
    }
    return [];
}

function wrapShellCommandWithCleanFontconfig(command, envInfo) {
    var cmd = (command === undefined || command === null) ? "" : String(command).trim();
    if (!cmd) return "";
    var envArgs = buildCleanFontconfigEnvArgs(envInfo);
    if (envArgs.length === 0) return cmd;
    var parts = [];
    for (var i = 0; i < envArgs.length; i++) {
        parts.push(_shellQuote(envArgs[i]));
    }
    parts.push("sh", "-c", _shellQuote(cmd));
    return parts.join(" ");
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
    var list = ListUtil.toArray(toplevels);
    if (list.length === 0 || !appOrId) return null;

    var primarySet = {};
    var secondarySet = {};

    function addPrimary(val) {
        var aliases = AppIdentity.expandAliases(val, false);
        for (var i = 0; i < aliases.length; i++) {
            primarySet[aliases[i]] = true;
            var st = AppIdentity.stem(aliases[i]);
            if (st) secondarySet[st] = true;
        }
    }

    function addSecondary(val) {
        var s = AppIdentity.stripDesktop(val);
        if (s) secondarySet[s] = true;
    }

    if (typeof appOrId === "string") {
        addPrimary(appOrId);
    } else if (typeof appOrId === "object") {
        if (appOrId.id) addPrimary(appOrId.id);
        if (appOrId.startupWMClass) addPrimary(appOrId.startupWMClass);
        if (appOrId.startupClass) addPrimary(appOrId.startupClass);
        if (appOrId.execString) {
            var bin = AppIdentity.execBasename(appOrId.execString);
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
            var s = AppIdentity.stripDesktop(fv);
            if (!s) continue;
            var aliases = AppIdentity.expandAliases(s, false);
            for (var a = 0; a < aliases.length; a++) {
                if (primarySet[aliases[a]]) {
                    matchScore = 2;
                    break;
                }
            }
            if (matchScore === 2) break;
            var fStem = AppIdentity.stem(s);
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
