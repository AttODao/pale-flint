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

function _normalizeArgv(commandArgv) {
    if (!commandArgv || typeof commandArgv.length !== "number") return [];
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
