.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure JS state model for iPadOS-style Slide Over floating side app drawer (Feature H).

var DEFAULT_WIDTH_RATIO = 0.28;
var DEFAULT_MIN_WIDTH = 340;
var DEFAULT_MAX_WIDTH = 440;
var DEFAULT_MARGIN = 16;
var DEFAULT_BAR_RESERVE = 48;
var DEFAULT_OSK_INSET_PX = 300;

function _normEdge(edge) {
    return String(edge || "right").toLowerCase() === "left" ? "left" : "right";
}

function createState(edge) {
    return {
        stack: [],
        activeIndex: -1,
        visible: false,
        edge: _normEdge(edge)
    };
}

function _cloneState(state) {
    const s = state || createState("right");
    return {
        stack: Array.isArray(s.stack) ? s.stack.slice() : [],
        activeIndex: (typeof s.activeIndex === "number") ? s.activeIndex : -1,
        visible: !!s.visible,
        edge: _normEdge(s.edge)
    };
}

function computeDrawerRect(edge, viewportW, viewportH, topBarH, navBarH, opts, oskInsetPx) {
    const e = _normEdge(edge);
    const vw = Math.max(320, Math.round(Number(viewportW || 1600)));
    const vh = Math.max(320, Math.round(Number(viewportH || 1068)));
    const topH = Math.max(0, Math.round(Number(topBarH || 0)));
    const navH = Math.max(0, Math.round(Number(navBarH || 0)));
    const o = opts || {};

    const margin = (typeof o.margin === "number" && isFinite(o.margin)) ? Math.max(0, Math.round(o.margin)) : DEFAULT_MARGIN;
    const widthRatio = (typeof o.widthRatio === "number" && isFinite(o.widthRatio) && o.widthRatio > 0)
        ? o.widthRatio
        : DEFAULT_WIDTH_RATIO;
    const minWidth = (typeof o.minWidth === "number" && isFinite(o.minWidth) && o.minWidth > 0)
        ? Math.round(o.minWidth)
        : DEFAULT_MIN_WIDTH;
    const maxWidth = (typeof o.maxWidth === "number" && isFinite(o.maxWidth) && o.maxWidth >= minWidth)
        ? Math.round(o.maxWidth)
        : Math.max(minWidth, DEFAULT_MAX_WIDTH);
    const barReserve = (typeof o.barReserve === "number" && isFinite(o.barReserve) && o.barReserve >= 0)
        ? Math.round(o.barReserve)
        : DEFAULT_BAR_RESERVE;
    const rawOsk = (oskInsetPx !== undefined && oskInsetPx !== null)
        ? Number(oskInsetPx)
        : ((o.oskInsetPx !== undefined && o.oskInsetPx !== null) ? Number(o.oskInsetPx) : 0);
    const oskH = (isFinite(rawOsk) && rawOsk > 0) ? Math.round(rawOsk) : 0;
    const bottomInset = Math.max(navH, oskH);

    const maxAvailW = Math.max(200, vw - margin * 2);
    const rawW = Math.round(vw * widthRatio);
    const clampedW = Math.max(minWidth, Math.min(maxWidth, rawW));
    const width = Math.min(maxAvailW, clampedW);

    const minY = topH + margin;
    const maxBottom = Math.max(minY + 120, vh - bottomInset - margin);
    const y = Math.min(maxBottom - 120, minY + barReserve);
    const height = Math.max(120, maxBottom - y);

    const x = (e === "left") ? margin : Math.max(margin, vw - margin - width);

    return {
        x: x,
        y: y,
        width: width,
        height: height,
        barY: minY,
        edge: e
    };
}

function activeAddress(state) {
    if (!state || !Array.isArray(state.stack) || state.stack.length === 0) return "";
    const idx = (typeof state.activeIndex === "number") ? state.activeIndex : -1;
    if (idx < 0 || idx >= state.stack.length) return "";
    return String(state.stack[idx] || "");
}

function hasAddress(state, address) {
    const addr = String(address || "");
    if (!addr || !state || !Array.isArray(state.stack)) return false;
    return state.stack.indexOf(addr) >= 0;
}

function attachWindow(state, address) {
    const next = _cloneState(state);
    const addr = String(address || "");
    if (!addr) return next;
    let idx = next.stack.indexOf(addr);
    if (idx < 0) {
        next.stack.push(addr);
        idx = next.stack.length - 1;
    }
    next.activeIndex = idx;
    next.visible = true;
    return next;
}

function detachWindow(state, address) {
    const next = _cloneState(state);
    const addr = String(address || "");
    if (!addr) return next;
    const idx = next.stack.indexOf(addr);
    if (idx < 0) return next;
    next.stack.splice(idx, 1);
    if (next.stack.length === 0) {
        next.activeIndex = -1;
        next.visible = false;
    } else if (next.activeIndex >= next.stack.length) {
        next.activeIndex = next.stack.length - 1;
    } else if (idx < next.activeIndex) {
        next.activeIndex = Math.max(0, next.activeIndex - 1);
    }
    return next;
}

function cycleStack(state, delta) {
    const next = _cloneState(state);
    const n = next.stack.length;
    if (n === 0) {
        next.activeIndex = -1;
        next.visible = false;
        return next;
    }
    const step = Number(delta) || 0;
    const cur = (next.activeIndex >= 0 && next.activeIndex < n) ? next.activeIndex : 0;
    next.activeIndex = ((cur + step) % n + n) % n;
    return next;
}

function setVisible(state, visible) {
    const next = _cloneState(state);
    if (next.stack.length === 0) {
        next.visible = false;
        next.activeIndex = -1;
        return next;
    }
    if (next.activeIndex < 0 || next.activeIndex >= next.stack.length) {
        next.activeIndex = next.stack.length - 1;
    }
    next.visible = !!visible;
    return next;
}

function setEdge(state, edge) {
    const next = _cloneState(state);
    const e = String(edge || "").toLowerCase();
    if (e === "toggle") {
        next.edge = (next.edge === "left") ? "right" : "left";
    } else if (e === "left" || e === "right") {
        next.edge = e;
    }
    return next;
}
