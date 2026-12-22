.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure local human user discovery from getent passwd / /etc/passwd output.
// Filters to UID >= 1000 (excluding nobody / UID 65534) with a valid login shell
// (excluding nologin, false, /dev/null, and empty shells).

function _shellBasename(shellPath) {
    var s = String(shellPath || "").trim();
    if (!s) return "";
    var parts = s.split("/");
    return parts[parts.length - 1];
}

function isLoginShellValid(shellPath) {
    var s = String(shellPath || "").trim();
    if (!s || s === "/dev/null") return false;
    var base = _shellBasename(s).toLowerCase();
    if (!base || base === "nologin" || base === "false" || base === "sync" || base === "halt" || base === "shutdown") {
        return false;
    }
    return true;
}

function parsePasswd(text) {
    if (typeof text !== "string" || text.length === 0) {
        return [];
    }
    var lines = text.split(/\r?\n/);
    var seen = {};
    var users = [];
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line || line.charAt(0) === "#") continue;
        var fields = line.split(":");
        if (fields.length < 7) continue;
        var name = String(fields[0] || "").trim();
        if (!name || name === "nobody") continue;
        if (Object.prototype.hasOwnProperty.call(seen, name)) continue;
        var uidRaw = String(fields[2] || "").trim();
        if (!/^\d+$/.test(uidRaw)) continue;
        var uid = parseInt(uidRaw, 10);
        if (isNaN(uid) || uid < 1000 || uid === 65534) continue;
        var shell = String(fields[6] || "").trim();
        if (!isLoginShellValid(shell)) continue;
        var gecos = String(fields[4] || "").trim();
        var displayName = gecos ? gecos.split(",")[0].trim() : name;
        if (!displayName) displayName = name;
        seen[name] = true;
        users.push({
            name: name,
            uid: uid,
            gecos: gecos,
            displayName: displayName,
            home: String(fields[5] || "").trim(),
            shell: shell
        });
    }
    users.sort(function(a, b) {
        if (a.uid !== b.uid) return a.uid - b.uid;
        if (a.name < b.name) return -1;
        if (a.name > b.name) return 1;
        return 0;
    });
    return users;
}

function selectDefaultUser(users, lastUser, defaultUser) {
    var last = (lastUser !== undefined && lastUser !== null) ? String(lastUser).trim() : "";
    if (last.length > 0) return last;
    var def = (defaultUser !== undefined && defaultUser !== null) ? String(defaultUser).trim() : "";
    if (def.length > 0) return def;
    var list = ListUtil.toArray(users);
    if (list.length > 0 && list[0] && list[0].name) {
        return String(list[0].name).trim();
    }
    return "";
}
