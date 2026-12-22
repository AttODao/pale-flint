.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure JS model for Battery Charge Limit / Conservation Mode (Feature M2).

var DEFAULT_TARGET_LIMIT = 80;
var MIN_LIMIT = 50;
var MAX_LIMIT = 100;

function clampLimit(pct) {
    const n = Number(pct);
    if (!isFinite(n)) return DEFAULT_TARGET_LIMIT;
    const rounded = Math.round(n);
    return Math.max(MIN_LIMIT, Math.min(MAX_LIMIT, rounded));
}

function parseStatusJson(raw) {
    const fallback = {
        supported: false,
        backend: "none",
        limit: 100,
        enabled: false,
        path: "",
        writable: false,
        error: ""
    };
    if (raw === null || raw === undefined) return fallback;

    let obj = null;
    if (typeof raw === "string") {
        const trimmed = raw.trim();
        if (!trimmed) return fallback;
        try {
            obj = JSON.parse(trimmed);
        } catch (e) {
            return {
                supported: false,
                backend: "none",
                limit: 100,
                enabled: false,
                path: "",
                writable: false,
                error: "invalid_json"
            };
        }
    } else if (typeof raw === "object") {
        obj = raw;
    } else {
        return fallback;
    }

    if (!obj || typeof obj !== "object") return fallback;
    const supported = obj.supported === true;
    const backend = String(obj.backend || (supported ? "threshold" : "none"));
    const limitVal = (typeof obj.limit === "number" && isFinite(obj.limit))
        ? clampLimit(obj.limit)
        : (supported && obj.enabled ? DEFAULT_TARGET_LIMIT : 100);
    const enabled = (typeof obj.enabled === "boolean")
        ? obj.enabled
        : (supported && limitVal < 100);

    return {
        supported: supported,
        backend: backend,
        limit: limitVal,
        enabled: enabled,
        path: String(obj.path || ""),
        writable: obj.writable === true,
        error: String(obj.error || "")
    };
}

function shouldAutoApply(status, desiredActive, desiredLimit) {
    if (!status || !status.supported || !status.writable || !desiredActive) {
        return { apply: false, value: "" };
    }
    if (status.backend === "conservation") {
        const need = !status.enabled;
        return { apply: need, value: need ? "1" : "" };
    }
    const clamped = clampLimit(desiredLimit);
    if (clamped >= 100) {
        return { apply: false, value: "" };
    }
    if (!status.enabled || status.limit !== clamped) {
        return { apply: true, value: String(clamped) };
    }
    return { apply: false, value: "" };
}

function formatTileSubtitle(status, targetLimit) {
    if (!status || !status.supported) {
        return "未対応";
    }
    if (status.enabled) {
        if (status.backend === "conservation") {
            return "保全モード";
        }
        const pct = (typeof status.limit === "number" && status.limit > 0 && status.limit < 100)
            ? Math.round(status.limit)
            : clampLimit(targetLimit);
        return pct + "% 上限";
    }
    return "100%";
}
