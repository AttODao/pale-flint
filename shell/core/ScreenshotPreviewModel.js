.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure JS state model for Screenshot Preview Toast (Feature J1).

var DEFAULT_AUTO_HIDE_MS = 6000;
var DEFAULT_MARGIN = 16;

function createState() {
    return {
        visible: false,
        path: "",
        mode: "",
        shownAt: 0,
        autoHideMs: DEFAULT_AUTO_HIDE_MS,
        paused: false
    };
}

function showPreview(state, path, mode, nowMs, autoHideMs) {
    const p = String(path || "").trim();
    const hideMs = (typeof autoHideMs === "number" && isFinite(autoHideMs) && autoHideMs >= 0)
        ? Math.round(autoHideMs)
        : (state && typeof state.autoHideMs === "number" ? state.autoHideMs : DEFAULT_AUTO_HIDE_MS);
    if (!p) {
        return {
            visible: false,
            path: "",
            mode: "",
            shownAt: 0,
            autoHideMs: hideMs,
            paused: false
        };
    }
    const ts = (typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : Date.now();
    return {
        visible: true,
        path: p,
        mode: String(mode || "region"),
        shownAt: ts,
        autoHideMs: hideMs,
        paused: false
    };
}

function dismissPreview(state) {
    const hideMs = (state && typeof state.autoHideMs === "number") ? state.autoHideMs : DEFAULT_AUTO_HIDE_MS;
    return {
        visible: false,
        path: "",
        mode: "",
        shownAt: 0,
        autoHideMs: hideMs,
        paused: false
    };
}

function pauseAutoHide(state, paused, nowMs) {
    const s = state || createState();
    const nextPaused = !!paused;
    const ts = (!nextPaused && typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : s.shownAt;
    return {
        visible: !!s.visible,
        path: String(s.path || ""),
        mode: String(s.mode || ""),
        shownAt: ts,
        autoHideMs: (typeof s.autoHideMs === "number") ? s.autoHideMs : DEFAULT_AUTO_HIDE_MS,
        paused: nextPaused
    };
}

function shouldAutoHide(state, nowMs) {
    if (!state || !state.visible || state.paused) return false;
    const hideMs = Number(state.autoHideMs || 0);
    if (!isFinite(hideMs) || hideMs <= 0) return false;
    const ts = (typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : Date.now();
    return (ts - Number(state.shownAt || 0)) >= hideMs;
}

function computeToastMarginBottom(navBarHeight, margin) {
    const navH = Math.max(0, Math.round(Number(navBarHeight || 0)));
    const m = (margin !== undefined && margin !== null && isFinite(Number(margin)))
        ? Math.max(0, Math.round(Number(margin)))
        : DEFAULT_MARGIN;
    return navH + m;
}
