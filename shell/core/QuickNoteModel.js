.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure JS model for Quick Note Markdown Scratchpad (Feature J2).

var DEFAULT_AUTO_SAVE_MS = 800;

function _pad2(n) {
    const v = Math.floor(Math.abs(Number(n || 0)));
    return (v < 10 ? "0" : "") + String(v);
}

function formatTimestampHeading(date) {
    const d = (date instanceof Date)
        ? date
        : ((typeof date === "number" && isFinite(date)) ? new Date(date) : new Date());
    const yyyy = d.getFullYear();
    const mm = _pad2(d.getMonth() + 1);
    const dd = _pad2(d.getDate());
    const hh = _pad2(d.getHours());
    const mi = _pad2(d.getMinutes());
    return "## " + yyyy + "-" + mm + "-" + dd + " " + hh + ":" + mi;
}

function appendEntry(existingText, text, date) {
    const existing = String(existingText || "");
    const body = String(text || "").trim();
    const heading = formatTimestampHeading(date);
    const entry = body.length > 0 ? (heading + "\n" + body + "\n") : (heading + "\n");
    if (existing.trim().length === 0) {
        return entry;
    }
    const base = existing.replace(/\s+$/, "");
    return base + "\n\n" + entry;
}

function textStats(content) {
    const str = String(content || "");
    const chars = str.length;
    if (chars === 0) {
        return { lines: 0, words: 0, chars: 0 };
    }
    const lines = str.split("\n").length;
    const trimmed = str.trim();
    const words = trimmed.length === 0 ? 0 : trimmed.split(/\s+/).length;
    return {
        lines: lines,
        words: words,
        chars: chars
    };
}

function resolveNotePath(configuredPath, homeDir, xdgDataHome) {
    const cfg = String(configuredPath || "").trim();
    if (cfg.length > 0) {
        return cfg;
    }
    const xdg = String(xdgDataHome || "").trim().replace(/\/+$/, "");
    if (xdg.length > 0) {
        return xdg + "/pale-flint/quick-note.md";
    }
    const home = String(homeDir || "").trim().replace(/\/+$/, "");
    if (home.length > 0) {
        return home + "/.local/share/pale-flint/quick-note.md";
    }
    return "/tmp/pale-flint/quick-note.md";
}
