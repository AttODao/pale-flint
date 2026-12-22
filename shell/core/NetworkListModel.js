.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure nmcli terse-mode parser, network merger/sorter, and strict argv builders.
// Used by NetworkService.qml and unit-tested directly under qmltestrunner.

function splitNmcliTerseLine(line) {
    var src = String(line || "");
    var fields = [];
    var current = "";
    var escaped = false;
    for (var i = 0; i < src.length; i++) {
        var ch = src.charAt(i);
        if (escaped) {
            current += ch;
            escaped = false;
        } else if (ch === "\\") {
            escaped = true;
        } else if (ch === ":") {
            fields.push(current);
            current = "";
        } else {
            current += ch;
        }
    }
    if (escaped) {
        current += "\\";
    }
    fields.push(current);
    return fields;
}

function parseSavedConnections(output) {
    var map = {};
    var text = String(output || "");
    if (!text) return map;
    var lines = text.split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        if (!line) continue;
        var fields = splitNmcliTerseLine(line);
        if (fields.length < 2) continue;
        var name = String(fields[0] || "").trim();
        var type = String(fields[fields.length - 1] || "").trim().toLowerCase();
        if (name.length > 0 && (type === "802-11-wireless" || type === "wifi")) {
            map[name] = true;
        }
    }
    return map;
}

function parseWifiList(output, savedMap) {
    var saved = savedMap || {};
    var bySsid = {};
    var order = [];
    var text = String(output || "");
    if (!text) return [];
    var lines = text.split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        if (!line) continue;
        var fields = splitNmcliTerseLine(line);
        if (fields.length < 4) continue;
        var inUseRaw = String(fields[0] || "").trim();
        var ssid = String(fields[1] || "");
        var secRaw = String(fields[2] || "").trim();
        var sigRaw = Number(fields[3]);
        if (!ssid || ssid.trim().length === 0) continue;

        var active = (inUseRaw === "*");
        var signal = isFinite(sigRaw) ? Math.max(0, Math.min(100, Math.round(sigRaw))) : 0;
        var security = (secRaw && secRaw !== "--") ? secRaw : "";
        var secured = security.length > 0;
        var isSaved = !!saved[ssid];

        if (Object.prototype.hasOwnProperty.call(bySsid, ssid)) {
            var existing = bySsid[ssid];
            existing.active = existing.active || active;
            existing.connected = existing.active;
            if (signal > existing.signal) {
                existing.signal = signal;
                existing.signalStrength = signal / 100.0;
            }
            if (secured && !existing.secured) {
                existing.secured = true;
                existing.security = security;
            }
            existing.saved = existing.saved || isSaved;
        } else {
            bySsid[ssid] = {
                ssid: ssid,
                name: ssid,
                security: security,
                secured: secured,
                signal: signal,
                signalStrength: signal / 100.0,
                active: active,
                connected: active,
                saved: isSaved,
                qsNetwork: null
            };
            order.push(ssid);
        }
    }

    var out = [];
    for (var j = 0; j < order.length; j++) {
        out.push(bySsid[order[j]]);
    }
    return out;
}

function mergeAndSortNetworks(nmcliList, qsNetworks, savedMap) {
    var saved = savedMap || {};
    var bySsid = {};
    var out = [];

    var nList = Array.isArray(nmcliList) ? nmcliList : [];
    for (var i = 0; i < nList.length; i++) {
        var entry = nList[i];
        if (!entry || !entry.ssid) continue;
        var ssid = String(entry.ssid);
        var copy = {
            ssid: ssid,
            name: ssid,
            security: String(entry.security || ""),
            secured: !!entry.secured,
            signal: Math.max(0, Math.min(100, Math.round(Number(entry.signal || 0)))),
            signalStrength: Math.max(0, Math.min(1, Number(entry.signalStrength !== undefined ? entry.signalStrength : (Number(entry.signal || 0) / 100.0)))),
            active: !!(entry.active || entry.connected),
            connected: !!(entry.active || entry.connected),
            saved: !!(entry.saved || saved[ssid]),
            qsNetwork: entry.qsNetwork || null
        };
        bySsid[ssid] = copy;
        out.push(copy);
    }

    var qList = Array.isArray(qsNetworks) ? qsNetworks : [];
    for (var j = 0; j < qList.length; j++) {
        var net = qList[j];
        if (!net || !net.name) continue;
        var qSsid = String(net.name);
        var qSig = Math.max(0, Math.min(100, Math.round(Number(net.signalStrength || 0) * 100)));
        var qActive = !!net.connected;
        var qSecured = (net.security !== undefined && net.security !== null && String(net.security) !== "" && String(net.security) !== "Open" && String(net.security) !== "0");
        if (Object.prototype.hasOwnProperty.call(bySsid, qSsid)) {
            var existing = bySsid[qSsid];
            existing.qsNetwork = net;
            existing.active = existing.active || qActive;
            existing.connected = existing.active;
            if (qSig > existing.signal) {
                existing.signal = qSig;
                existing.signalStrength = qSig / 100.0;
            }
            if (qSecured && !existing.secured) {
                existing.secured = true;
                existing.security = String(net.security);
            }
            existing.saved = existing.saved || !!saved[qSsid];
        } else {
            var created = {
                ssid: qSsid,
                name: qSsid,
                security: qSecured ? String(net.security) : "",
                secured: qSecured,
                signal: qSig,
                signalStrength: qSig / 100.0,
                active: qActive,
                connected: qActive,
                saved: !!saved[qSsid],
                qsNetwork: net
            };
            bySsid[qSsid] = created;
            out.push(created);
        }
    }

    out.sort(function(a, b) {
        if (!!b.active !== !!a.active) return b.active ? 1 : -1;
        if (!!b.saved !== !!a.saved) return b.saved ? 1 : -1;
        if (b.signal !== a.signal) return b.signal - a.signal;
        var na = String(a.ssid || "").toLowerCase();
        var nb = String(b.ssid || "").toLowerCase();
        if (na < nb) return -1;
        if (na > nb) return 1;
        return 0;
    });

    return out;
}

function signalIcon(signalPercent) {
    var sig = Number(signalPercent || 0);
    if (sig > 75) return "󰤨";
    if (sig > 50) return "󰤥";
    if (sig > 25) return "󰤢";
    if (sig > 0) return "󰤟";
    return "󰤯";
}

function formatPasswdStdin(password) {
    return String(password || "").replace(/[\r\n]/g, "") + "\n";
}

function resolveKeyMgmt(security) {
    var sec = String(security || "").trim();
    if (/sae|wpa3/i.test(sec) && !/wpa2|wpa1|psk/i.test(sec)) {
        return "sae";
    }
    return "wpa-psk";
}

function buildConnectArgv(ssid, password, isSaved, security) {
    var name = String(ssid || "");
    if (!name) return [];
    var pw = String(password || "");
    if (pw.length > 0) {
        // Never pass the Wi-Fi passphrase via argv; read it from stdin into a 0600 temp
        // passwd-file under XDG_RUNTIME_DIR and clean it up immediately on exit.
        var keyMgmt = resolveKeyMgmt(security);
        var script = [
            "set -eu",
            "umask 077",
            "ssid=\"$1\"",
            "is_saved=\"$2\"",
            "key_mgmt=\"$3\"",
            "rt=\"${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}\"",
            "pf=\"$(mktemp \"$rt/pale-flint-nm.XXXXXX\")\"",
            "trap 'rm -f -- \"$pf\"' EXIT INT TERM",
            "chmod 600 \"$pf\"",
            "IFS= read -r pw",
            "printf '802-11-wireless-security.psk:%s\\n' \"$pw\" > \"$pf\"",
            "unset pw",
            "if [ \"$is_saved\" = \"1\" ]; then",
            "  nmcli connection delete id \"$ssid\" >/dev/null 2>&1 || true",
            "fi",
            "nmcli connection add type wifi ifname '*' con-name \"$ssid\" ssid \"$ssid\" wifi-sec.key-mgmt \"$key_mgmt\" wifi-sec.psk-flags 0 >/dev/null",
            "rc=0",
            "nmcli connection up id \"$ssid\" passwd-file \"$pf\" || rc=$?",
            "exit \"$rc\""
        ].join("\n");
        return ["sh", "-c", script, "sh", name, isSaved ? "1" : "0", keyMgmt];
    }
    if (isSaved) {
        return ["nmcli", "connection", "up", "id", name];
    }
    return ["nmcli", "device", "wifi", "connect", name];
}

function isAuthFailure(hadPassword, errorText) {
    if (!hadPassword) return true;
    return /secret|password|key|psk|agent|4-way|auth/i.test(String(errorText || ""));
}

function buildDisconnectArgv(ssid) {
    var name = String(ssid || "");
    if (!name) return [];
    return ["nmcli", "connection", "down", "id", name];
}

function buildForgetArgv(ssid) {
    var name = String(ssid || "");
    if (!name) return [];
    return ["nmcli", "connection", "delete", "id", name];
}
