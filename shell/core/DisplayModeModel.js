.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure JS model for Display Refresh Rate Switcher (Feature M1).

var DEFAULT_REFRESH_PRESETS = [60, 90, 120, 144];

function _isListLike(val) {
    return !!(val && typeof val !== "string" && typeof val.length === "number");
}

function _toArray(val) {
    if (Array.isArray(val)) return val;
    if (!_isListLike(val)) return [];
    const out = [];
    for (let i = 0; i < val.length; i++) {
        out.push(val[i]);
    }
    return out;
}

function _parseMonitorsInput(monitorsJson) {
    if (_isListLike(monitorsJson)) return _toArray(monitorsJson);
    if (typeof monitorsJson === "string") {
        const trimmed = monitorsJson.trim();
        if (!trimmed) return [];
        try {
            const parsed = JSON.parse(trimmed);
            return Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            return [];
        }
    }
    return [];
}

function _normalizePresets(configuredPresets) {
    const raw = _toArray(configuredPresets);
    if (raw.length === 0) return [];
    const seen = {};
    const out = [];
    for (let i = 0; i < raw.length; i++) {
        const v = Math.round(Number(raw[i]));
        if (isFinite(v) && v > 0 && !seen[v]) {
            seen[v] = true;
            out.push(v);
        }
    }
    out.sort(function(a, b) { return a - b; });
    return out;
}

function parseMonitorModes(monitorsJson, focusedName, configuredPresets) {
    const list = _parseMonitorsInput(monitorsJson);
    if (!list || list.length === 0) {
        return {
            available: false,
            monitor: null,
            currentHz: 0,
            availableRates: []
        };
    }

    const wantedName = String(focusedName || "").trim();
    let target = null;
    if (wantedName.length > 0) {
        for (let i = 0; i < list.length; i++) {
            if (list[i] && String(list[i].name || "") === wantedName) {
                target = list[i];
                break;
            }
        }
    }
    if (!target) {
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].focused === true) {
                target = list[i];
                break;
            }
        }
    }
    if (!target) {
        target = list[0];
    }
    if (!target || !target.name) {
        return {
            available: false,
            monitor: null,
            currentHz: 0,
            availableRates: []
        };
    }

    const width = Math.round(Number(target.width || 0));
    const height = Math.round(Number(target.height || 0));
    const currentHz = Math.round(Number(target.refreshRate || 0));
    const scaleRaw = Number(target.scale);
    const mon = {
        name: String(target.name),
        width: width,
        height: height,
        refreshRate: currentHz,
        x: Math.round(Number(target.x || 0)),
        y: Math.round(Number(target.y || 0)),
        scale: (isFinite(scaleRaw) && scaleRaw > 0) ? scaleRaw : 1,
        transform: Math.round(Number(target.transform || 0)),
        dpmsStatus: target.dpmsStatus !== false
    };

    const rateSet = {};
    const allRates = [];
    const modes = _toArray(target.availableModes);
    const modeRe = /^(\d+)x(\d+)@(\d+(?:\.\d+)?)Hz$/i;

    for (let i = 0; i < modes.length; i++) {
        const m = modeRe.exec(String(modes[i] || "").trim());
        if (!m) continue;
        const mw = parseInt(m[1], 10);
        const mh = parseInt(m[2], 10);
        if (width > 0 && height > 0 && (mw !== width || mh !== height)) continue;
        const hz = Math.round(parseFloat(m[3]));
        if (isFinite(hz) && hz > 0 && !rateSet[hz]) {
            rateSet[hz] = true;
            allRates.push(hz);
        }
    }

    if (currentHz > 0 && !rateSet[currentHz]) {
        rateSet[currentHz] = true;
        allRates.push(currentHz);
    }
    allRates.sort(function(a, b) { return a - b; });

    const presets = _normalizePresets(configuredPresets);
    let finalRates = allRates;
    if (presets.length > 0) {
        const intersected = [];
        for (let i = 0; i < allRates.length; i++) {
            if (presets.indexOf(allRates[i]) >= 0) {
                intersected.push(allRates[i]);
            }
        }
        if (intersected.length > 0) {
            finalRates = intersected;
        }
    }

    return {
        available: true,
        monitor: mon,
        currentHz: currentHz,
        availableRates: finalRates
    };
}

function nextRefreshRate(currentHz, rates) {
    const list = _toArray(rates);
    if (list.length === 0) {
        return Math.round(Number(currentHz || 0));
    }
    const cur = Math.round(Number(currentHz || 0));
    const idx = list.indexOf(cur);
    if (idx >= 0) {
        return list[(idx + 1) % list.length];
    }
    for (let i = 0; i < list.length; i++) {
        if (list[i] > cur) return list[i];
    }
    return list[0];
}

function pickBatteryRefreshRate(availableRates) {
    const normalized = _normalizePresets(availableRates);
    if (normalized.length === 0) return 0;
    if (normalized.indexOf(60) >= 0) return 60;
    for (let i = 0; i < normalized.length; i++) {
        if (normalized[i] <= 60) {
            return normalized[i];
        }
    }
    return 0;
}

function pickPreferredAcRefreshRate(availableRates, currentHz, storedPreferredAcHz) {
    const normalized = _normalizePresets(availableRates);
    const stored = Math.round(Number(storedPreferredAcHz || 0));
    if (stored > 0 && (normalized.length === 0 || normalized.indexOf(stored) >= 0)) {
        return stored;
    }
    const cur = Math.round(Number(currentHz || 0));
    if (cur > 60 && (normalized.length === 0 || normalized.indexOf(cur) >= 0)) {
        return cur;
    }
    if (normalized.length > 0) {
        return normalized[normalized.length - 1];
    }
    return cur > 0 ? cur : 0;
}

function resolveAutoRefreshTarget(params) {
    const p = (params && typeof params === "object") ? params : {};
    if (!p.available) {
        return { targetHz: 0, reason: "unavailable" };
    }
    const rates = _normalizePresets(p.availableRates);
    const cur = Math.round(Number(p.currentHz || 0));
    const enabled = !!p.enabled;
    const hasBattery = !!p.hasBattery;
    const onBattery = hasBattery && !!p.onBattery;

    if (enabled && onBattery) {
        if (p.userOverrodeOnBattery) {
            return { targetHz: 0, reason: "user-override" };
        }
        const batHz = pickBatteryRefreshRate(rates);
        if (batHz <= 0) {
            return { targetHz: 0, reason: "no-battery-rate" };
        }
        if (cur !== batHz) {
            return { targetHz: batHz, reason: "battery-60hz" };
        }
        return { targetHz: 0, reason: "already-battery-rate" };
    }

    if (p.shouldRestore) {
        const pref = pickPreferredAcRefreshRate(rates, cur, p.preferredAcHz);
        if (pref > 0 && cur !== pref) {
            return { targetHz: pref, reason: enabled ? "ac-restore" : "toggle-off-restore" };
        }
        return { targetHz: 0, reason: "already-preferred" };
    }

    return { targetHz: 0, reason: enabled ? "on-ac" : "disabled" };
}

function buildHyprlandMonitorSpec(mon, targetHz) {
    if (!mon || !mon.name) return "";
    const hz = Math.round(Number(targetHz || mon.refreshRate || 60));
    const w = Math.round(Number(mon.width || 0));
    const h = Math.round(Number(mon.height || 0));
    if (w <= 0 || h <= 0 || hz <= 0) return "";
    const x = Math.round(Number(mon.x || 0));
    const y = Math.round(Number(mon.y || 0));
    const scaleNum = Number(mon.scale);
    const scale = (isFinite(scaleNum) && scaleNum > 0) ? scaleNum : 1;
    const transform = Math.round(Number(mon.transform || 0));
    return String(mon.name) + "," + w + "x" + h + "@" + hz + "," + x + "x" + y + "," + scale + ",transform," + transform;
}

function isHyprlandSessionLocked(monitorsJson) {
    const list = _parseMonitorsInput(monitorsJson);
    for (let i = 0; i < list.length; i++) {
        const mon = list[i];
        if (!mon || typeof mon !== "object") continue;
        const blocked = mon.solitaryBlockedBy;
        if (blocked === null || blocked === undefined) continue;
        if (typeof blocked === "string") {
            const parts = blocked.split(",");
            for (let j = 0; j < parts.length; j++) {
                if (parts[j].trim() === "LOCK") {
                    return true;
                }
            }
        } else if (_isListLike(blocked)) {
            for (let j = 0; j < blocked.length; j++) {
                if (String(blocked[j] || "").trim() === "LOCK") {
                    return true;
                }
            }
        }
    }
    return false;
}
