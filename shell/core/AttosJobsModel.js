.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure attos-jobs status.json and systemd-logind inhibitor parser plus shutdown-hold 20s login grace state machine.

function formatDuration(sec) {
    const s = Math.max(0, Math.floor(Number(sec) || 0));
    if (s < 60) return s + "s";
    const m = Math.floor(s / 60);
    const rem = s % 60;
    if (m < 60) return m + ":" + (rem < 10 ? ("0" + rem) : String(rem));
    const h = Math.floor(m / 60);
    const rm = m % 60;
    return h + "h " + rm + "m";
}

function formatBytes(bytes) {
    const b = Number(bytes) || 0;
    if (b <= 0) return "";
    const gib = b / (1024 * 1024 * 1024);
    if (gib >= 1) return gib.toFixed(1) + "GiB";
    const mib = b / (1024 * 1024);
    if (mib >= 1) return Math.round(mib) + "MiB";
    return Math.round(b / 1024) + "KiB";
}

function normalizeJobItem(raw, idx) {
    if (!raw || typeof raw !== "object") return null;
    const id = String(raw.id !== undefined ? raw.id : (raw.jobId !== undefined ? raw.jobId : ("job-" + idx)));
    const title = String(raw.title || raw.name || raw.command || raw.label || id);
    const kind = String(raw.kind || raw.type || "job");
    const owner = String(raw.owner || raw.user || raw.from || raw.origin || "");
    let elapsedText = "";
    if (typeof raw.elapsed === "string" && raw.elapsed.length > 0) {
        elapsedText = raw.elapsed;
    } else if (typeof raw.elapsedSec === "number") {
        elapsedText = formatDuration(raw.elapsedSec);
    } else if (typeof raw.durationSec === "number") {
        elapsedText = formatDuration(raw.durationSec);
    }

    let memoryText = "";
    if (typeof raw.memory === "string" && raw.memory.length > 0) {
        memoryText = raw.memory;
    } else if (typeof raw.memBytes === "number") {
        memoryText = formatBytes(raw.memBytes);
    } else if (typeof raw.rssBytes === "number") {
        memoryText = formatBytes(raw.rssBytes);
    }

    const subtitleParts = [];
    if (kind.length > 0) subtitleParts.push(kind);
    if (owner.length > 0) subtitleParts.push(owner);
    if (elapsedText.length > 0) subtitleParts.push(elapsedText);
    if (memoryText.length > 0) subtitleParts.push(memoryText);

    return {
        id: id,
        title: title,
        kind: kind,
        owner: owner,
        elapsedText: elapsedText,
        memoryText: memoryText,
        subtitle: subtitleParts.join(" · "),
        pid: typeof raw.pid === "number" ? raw.pid : 0,
        stoppable: raw.stoppable !== undefined ? !!raw.stoppable : true
    };
}

function parseStatusJson(rawText) {
    const empty = {
        valid: false,
        host: "",
        preparingForShutdown: false,
        paused: false,
        shutdownCountdownSec: 0,
        items: []
    };
    if (!rawText || typeof rawText !== "string" || rawText.trim().length === 0) {
        return empty;
    }
    try {
        const obj = JSON.parse(rawText);
        if (!obj || typeof obj !== "object") return empty;
        const rawItems = Array.isArray(obj.items) ? obj.items : (Array.isArray(obj.jobs) ? obj.jobs : []);
        const items = [];
        for (let i = 0; i < rawItems.length; i++) {
            const norm = normalizeJobItem(rawItems[i], i);
            if (norm) items.push(norm);
        }
        const countdown = typeof obj.shutdownCountdownSec === "number"
            ? obj.shutdownCountdownSec
            : (typeof obj.countdownSec === "number"
                ? obj.countdownSec
                : (typeof obj.remainingSec === "number" ? obj.remainingSec : 0));

        return {
            valid: true,
            host: String(obj.hostname || obj.host || ""),
            preparingForShutdown: !!obj.preparingForShutdown,
            paused: !!obj.paused,
            shutdownCountdownSec: Math.max(0, Math.floor(countdown)),
            items: items
        };
    } catch (e) {
        return empty;
    }
}

function _hasShutdownWhat(whatRaw) {
    const parts = String(whatRaw || "").toLowerCase().split(":");
    for (let i = 0; i < parts.length; i++) {
        if (parts[i].trim() === "shutdown") {
            return true;
        }
    }
    return false;
}

function _normalizeInhibitorTuple(what, who, why, mode, uid, pid, idx) {
    if (!_hasShutdownWhat(what)) return null;
    const whoText = String(who || "unknown").trim();
    const whyText = String(why || "").trim();
    const modeText = String(mode || "inhibit").trim().toLowerCase();
    const pidNum = (typeof pid === "number" && isFinite(pid)) ? Math.floor(pid) : 0;
    const ownerText = (uid !== undefined && uid !== null && uid !== "") ? ("uid:" + uid) : "";
    const subtitleParts = [modeText];
    if (ownerText.length > 0) subtitleParts.push(ownerText);
    if (pidNum > 0) subtitleParts.push("pid:" + pidNum);
    return {
        id: "inhibit-" + (pidNum > 0 ? pidNum : idx) + "-" + whoText.replace(/[^A-Za-z0-9._-]+/g, "_"),
        title: whyText.length > 0 ? (whoText + " — " + whyText) : whoText,
        kind: modeText,
        owner: ownerText,
        elapsedText: "",
        memoryText: "",
        subtitle: subtitleParts.join(" · "),
        pid: pidNum,
        stoppable: false
    };
}

// Parses output from either:
// - `busctl --system --json=short call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager ListInhibitors`
//   (`{"type":"a(ssssuu)","data":[[[what,who,why,mode,uid,pid],...]]}`)
// - `systemd-inhibit --list --json=short` / array of `{what,who,why,mode,uid,pid}` objects
function parseInhibitorsJson(rawText, preparingForShutdown) {
    const empty = {
        valid: false,
        host: "",
        preparingForShutdown: !!preparingForShutdown,
        paused: false,
        shutdownCountdownSec: 0,
        items: []
    };
    if (!rawText || typeof rawText !== "string" || rawText.trim().length === 0) {
        return empty;
    }
    try {
        const obj = JSON.parse(rawText);
        let rows = null;
        if (obj && typeof obj === "object" && Array.isArray(obj.data) && obj.data.length > 0 && Array.isArray(obj.data[0])) {
            rows = obj.data[0];
        } else if (Array.isArray(obj)) {
            rows = obj;
        } else if (obj && typeof obj === "object" && Array.isArray(obj.data)) {
            rows = obj.data;
        } else {
            return empty;
        }
        const items = [];
        for (let i = 0; i < rows.length; i++) {
            const row = rows[i];
            let norm = null;
            if (Array.isArray(row) && row.length >= 4) {
                norm = _normalizeInhibitorTuple(row[0], row[1], row[2], row[3], row[4], row[5], i);
            } else if (row && typeof row === "object") {
                norm = _normalizeInhibitorTuple(row.what, row.who, row.why, row.mode, row.uid, row.pid, i);
            }
            if (norm) items.push(norm);
        }
        return {
            valid: true,
            host: "systemd-logind",
            preparingForShutdown: !!preparingForShutdown,
            paused: false,
            shutdownCountdownSec: 0,
            items: items
        };
    } catch (e) {
        return empty;
    }
}

function parsePreparingForShutdownJson(rawText) {
    if (!rawText || typeof rawText !== "string") return false;
    try {
        const obj = JSON.parse(rawText.trim());
        if (obj && typeof obj === "object" && typeof obj.data === "boolean") {
            return obj.data;
        }
    } catch (e) {
        // Ignore parse failures.
    }
    return false;
}

function createGraceState(startMs, graceSec) {
    return {
        startMs: Number(startMs) || 0,
        graceMs: Math.max(0, Number(graceSec !== undefined ? graceSec : 20)) * 1000,
        autoOpenedForCurrentHold: false
    };
}

// Evaluates whether AttosJobsPanel should auto-open on shutdown-hold.
// - Suppresses auto-open during the initial loginGraceSec (20s) window.
// - Triggers once when preparingForShutdown && items.length > 0.
// - Resets the latch when preparingForShutdown clears so a subsequent hold triggers again.
function evaluateAutoOpen(graceState, parsedStatus, nowMs) {
    const next = {
        startMs: graceState.startMs,
        graceMs: graceState.graceMs,
        autoOpenedForCurrentHold: !!graceState.autoOpenedForCurrentHold
    };
    if (!parsedStatus || !parsedStatus.valid) {
        return { shouldOpen: false, state: next };
    }
    if (!parsedStatus.preparingForShutdown) {
        next.autoOpenedForCurrentHold = false;
        return { shouldOpen: false, state: next };
    }
    const elapsed = (Number(nowMs) || 0) - next.startMs;
    if (elapsed < next.graceMs) {
        return { shouldOpen: false, state: next };
    }
    if (parsedStatus.items.length > 0 && !next.autoOpenedForCurrentHold) {
        next.autoOpenedForCurrentHold = true;
        return { shouldOpen: true, state: next };
    }
    return { shouldOpen: false, state: next };
}
