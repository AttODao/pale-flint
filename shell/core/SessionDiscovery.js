.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure Wayland session .desktop discovery matching noctalia-greeter behavior:
// 1. Parse [Desktop Entry] from wayland-sessions directories in priority order.
// 2. Drop Hidden=true and NoDisplay=true BEFORE deduplicating by Name= (first wins).
// 3. Parse Exec= into argv array (stripping freedesktop field codes).

const DEFAULT_SESSION_DIRS = [
    "/usr/local/share/wayland-sessions",
    "/usr/share/wayland-sessions",
    "/run/current-system/sw/share/wayland-sessions"
];

function resolveSessionDirs(xdgDataDirs, extraDirs) {
    const out = [];
    const seen = {};
    function pushDir(dir) {
        if (!dir || typeof dir !== "string") return;
        const clean = dir.replace(/\/+$/, "");
        if (!clean || seen[clean]) return;
        seen[clean] = true;
        out.push(clean);
    }

    if (Array.isArray(extraDirs)) {
        for (let i = 0; i < extraDirs.length; i++) {
            pushDir(extraDirs[i]);
        }
    }

    for (let i = 0; i < DEFAULT_SESSION_DIRS.length; i++) {
        pushDir(DEFAULT_SESSION_DIRS[i]);
    }

    if (typeof xdgDataDirs === "string" && xdgDataDirs.length > 0) {
        const parts = xdgDataDirs.split(":");
        for (let i = 0; i < parts.length; i++) {
            const p = parts[i].trim().replace(/\/+$/, "");
            if (p.length > 0) {
                pushDir(p + "/wayland-sessions");
            }
        }
    }

    return out;
}

function parseBool(value) {
    if (typeof value === "boolean") return value;
    if (typeof value !== "string") return false;
    const v = value.trim().toLowerCase();
    return v === "true" || v === "1" || v === "yes";
}

function splitExec(execLine) {
    if (!execLine || typeof execLine !== "string") return [];
    const raw = [];
    let current = "";
    let inSingle = false;
    let inDouble = false;
    let escaped = false;

    for (let i = 0; i < execLine.length; i++) {
        const ch = execLine.charAt(i);
        if (escaped) {
            current += ch;
            escaped = false;
            continue;
        }
        if (ch === "\\" && !inSingle) {
            escaped = true;
            continue;
        }
        if (ch === "'" && !inDouble) {
            inSingle = !inSingle;
            continue;
        }
        if (ch === "\"" && !inSingle) {
            inDouble = !inDouble;
            continue;
        }
        if (!inSingle && !inDouble && /\s/.test(ch)) {
            if (current.length > 0) {
                raw.push(current);
                current = "";
            }
            continue;
        }
        current += ch;
    }
    if (current.length > 0) {
        raw.push(current);
    }

    const argv = [];
    for (let i = 0; i < raw.length; i++) {
        const tok = raw[i];
        // Strip standard freedesktop Exec field codes (%f, %F, %u, %U, %d, %D, %n, %N, %i, %c, %k, %v, %m).
        if (/^%[fFuUdDnNickvm]$/.test(tok)) continue;
        argv.push(tok.replace(/%%/g, "%"));
    }
    return argv;
}

function parseDesktopEntry(text, filePath) {
    if (!text || typeof text !== "string") return null;
    const lines = text.split(/\r?\n/);
    let inDesktopEntry = false;
    const fields = {};

    for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim();
        if (!line || line.charAt(0) === "#") continue;
        if (line.charAt(0) === "[" && line.charAt(line.length - 1) === "]") {
            const section = line.slice(1, -1).trim();
            inDesktopEntry = (section === "Desktop Entry");
            continue;
        }
        if (!inDesktopEntry) continue;
        const eq = line.indexOf("=");
        if (eq <= 0) continue;
        const key = line.slice(0, eq).trim();
        const val = line.slice(eq + 1).trim();
        // Keep exact unlocalized keys; don't overwrite base key with localized key[xx].
        if (key.indexOf("[") !== -1) continue;
        fields[key] = val;
    }

    const name = fields["Name"] || "";
    const execLine = fields["Exec"] || "";
    const hidden = parseBool(fields["Hidden"]);
    const noDisplay = parseBool(fields["NoDisplay"]);
    const desktopNames = fields["DesktopNames"]
        ? fields["DesktopNames"].split(";").filter(function(x) { return x.length > 0; })
        : [];

    let id = "";
    if (filePath && typeof filePath === "string") {
        const parts = filePath.split("/");
        id = parts[parts.length - 1].replace(/\.desktop$/i, "");
    }

    return {
        id: id || name.toLowerCase().replace(/[^a-z0-9]+/g, "-"),
        name: name,
        comment: fields["Comment"] || "",
        exec: execLine,
        execArgv: splitExec(execLine),
        tryExec: fields["TryExec"] || "",
        type: fields["Type"] || "Application",
        desktopNames: desktopNames,
        hidden: hidden,
        noDisplay: noDisplay,
        filePath: filePath || ""
    };
}

// Discover sessions from an ordered list of { filePath, content } entries.
// CRITICAL: Drops Hidden=true and NoDisplay=true BEFORE deduplicating by Name= (first wins).
// Also tracks shadowed basenames when a higher-priority dir marks a .desktop file NoDisplay=true
// (matching XDG Desktop Entry Spec override behavior used by hyprland-uwsm-only).
function discoverSessions(rawEntries) {
    if (!Array.isArray(rawEntries)) return [];

    // First pass: resolve basename overrides (if a higher-priority dir has foo.desktop,
    // lower-priority foo.desktop files with the same filename are shadowed per XDG spec).
    const seenBasenames = {};
    const effectiveEntries = [];
    for (let i = 0; i < rawEntries.length; i++) {
        const item = rawEntries[i];
        if (!item || typeof item.content !== "string") continue;
        const fp = String(item.filePath || "");
        const parts = fp.split("/");
        const basename = parts[parts.length - 1] || ("entry-" + i + ".desktop");
        if (fp.length > 0 && seenBasenames[basename]) {
            continue;
        }
        if (fp.length > 0) {
            seenBasenames[basename] = true;
        }
        const parsed = parseDesktopEntry(item.content, fp);
        if (!parsed) continue;
        // Drop Hidden=true and NoDisplay=true BEFORE deduplicating by Name=!
        if (parsed.hidden || parsed.noDisplay) continue;
        if (!parsed.name || parsed.execArgv.length === 0) continue;
        effectiveEntries.push(parsed);
    }

    // Second pass: deduplicate by Name= (first visible entry wins).
    const seenNames = {};
    const result = [];
    for (let i = 0; i < effectiveEntries.length; i++) {
        const entry = effectiveEntries[i];
        const key = entry.name.trim();
        if (seenNames[key]) continue;
        seenNames[key] = true;
        result.push(entry);
    }

    return result;
}

function selectDefaultSession(sessions, preferredName) {
    if (!Array.isArray(sessions) || sessions.length === 0) return null;
    if (preferredName && typeof preferredName === "string") {
        const target = preferredName.trim();
        for (let i = 0; i < sessions.length; i++) {
            if (sessions[i].name === target || sessions[i].id === target) {
                return sessions[i];
            }
        }
    }
    return sessions[0];
}
