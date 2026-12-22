.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure geometry & state model for floating window 4-corner snapping
// (strictly respecting top StatusBar and 52px 3-button NavBar) and
// side-edge window stashing.

var CORNERS = [
    "top-right",
    "bottom-right",
    "bottom-left",
    "top-left"
];

var DEFAULT_SNAP_MARGIN = 16;
var DEFAULT_OSK_INSET_PX = 300;
var DEFAULT_FREEFORM_WIDTH_RATIO = 0.62;
var DEFAULT_FREEFORM_HEIGHT_RATIO = 0.68;
var FREEFORM_AUTO_RESIZE_THRESHOLD = 0.85;
var STASH_UNSTASH_SWIPE_PX = 28;
var EDGE_STASH_DROP_PX = 40;
var DRAG_HANDLE_WIDTH = 108;
var DRAG_HANDLE_HEIGHT = 28;

// Compute centered default Freeform rect (~62% width x 68% height of usable viewport).
function computeDefaultFreeformRect(monitorW, monitorH, topBarH, navBarH, margin) {
    var m = (typeof margin === "number" && margin >= 0) ? margin : DEFAULT_SNAP_MARGIN;
    var vw = Math.max(320, Number(monitorW || 1600));
    var vh = Math.max(320, Number(monitorH || 1068));
    var topH = Math.max(0, Number(topBarH || 0));
    var navH = Math.max(0, Number(navBarH || 0));

    var minX = m;
    var maxX = Math.max(minX + 160, vw - m);
    var minY = topH + m;
    var maxY = Math.max(minY + 120, vh - navH - m);

    var availW = maxX - minX;
    var availH = maxY - minY;

    var minW = Math.min(availW, 360);
    var minH = Math.min(availH, 280);
    var w = Math.round(Math.min(availW, Math.max(minW, availW * DEFAULT_FREEFORM_WIDTH_RATIO)));
    var h = Math.round(Math.min(availH, Math.max(minH, availH * DEFAULT_FREEFORM_HEIGHT_RATIO)));
    var x = Math.round(minX + Math.max(0, (availW - w) / 2));
    var y = Math.round(minY + Math.max(0, (availH - h) / 2));

    return {
        x: x,
        y: y,
        width: w,
        height: h
    };
}

function shouldApplyDefaultFreeformRect(winW, winH, usableW, usableH, wasMaximized) {
    if (wasMaximized === true) return true;
    var w = Number(winW);
    var h = Number(winH);
    if (!isFinite(w) || !isFinite(h) || w <= 0 || h <= 0) return true;
    var uw = Math.max(1, Number(usableW) || 1);
    var uh = Math.max(1, Number(usableH) || 1);
    if (w * h >= FREEFORM_AUTO_RESIZE_THRESHOLD * uw * uh) return true;
    if (w >= uw * FREEFORM_AUTO_RESIZE_THRESHOLD && h >= uh * FREEFORM_AUTO_RESIZE_THRESHOLD) return true;
    return false;
}

function isInwardUnstashSwipe(dx, onLeftEdge, thresholdPx) {
    var threshold = (typeof thresholdPx === "number" && isFinite(thresholdPx) && thresholdPx > 0)
        ? thresholdPx
        : STASH_UNSTASH_SWIPE_PX;
    var d = Number(dx);
    if (!isFinite(d)) return false;
    return onLeftEdge ? (d >= threshold) : (d <= -threshold);
}

function classifyEdgeStashDrop(pointerX, viewportW, thresholdPx) {
    var vw = Math.max(1, Number(viewportW) || 1600);
    var px = Number(pointerX);
    if (!isFinite(px)) return "";
    var thresh = (typeof thresholdPx === "number" && isFinite(thresholdPx) && thresholdPx > 0)
        ? thresholdPx
        : EDGE_STASH_DROP_PX;
    if (px <= thresh) return "left";
    if (px >= vw - thresh) return "right";
    return "";
}

function computeDragHandleGeometry(winX, winY, winW, vpW, vpH, topBarH, navBarH) {
    var vw = Math.max(320, Math.round(Number(vpW) || 1600));
    var vh = Math.max(320, Math.round(Number(vpH) || 1068));
    var topH = Math.max(0, Math.round(Number(topBarH) || 0));
    var navH = Math.max(0, Math.round(Number(navBarH) || 0));
    var hw = DRAG_HANDLE_WIDTH;
    var hh = DRAG_HANDLE_HEIGHT;
    var margin = 8;

    var w = Number(winW);
    var centerX = (isFinite(w) && w > 0) ? (Number(winX || 0) + w / 2) : (vw / 2);
    var rawX = Math.round(centerX - hw / 2);
    var x = Math.max(margin, Math.min(Math.max(margin, vw - hw - margin), rawX));

    var rawY = (isFinite(Number(winY)) && Number(winY) > 0)
        ? Math.round(Number(winY) - hh - 4)
        : (topH + margin);
    var maxY = Math.max(topH + margin, vh - navH - hh - margin);
    var y = Math.max(topH + margin, Math.min(maxY, rawY));

    return {
        x: x,
        y: y,
        width: hw,
        height: hh
    };
}

function normalizeCorner(corner) {
    var c = String(corner || "").trim().toLowerCase();
    if (c === "tr" || c === "top-right") return "top-right";
    if (c === "br" || c === "bottom-right") return "bottom-right";
    if (c === "bl" || c === "bottom-left") return "bottom-left";
    if (c === "tl" || c === "top-left") return "top-left";
    return "top-right";
}

function nextCorner(currentCorner) {
    var c = String(currentCorner || "").trim().toLowerCase();
    if (!c) return CORNERS[0];
    var norm = normalizeCorner(c);
    var idx = CORNERS.indexOf(norm);
    if (idx < 0) return CORNERS[0];
    return CORNERS[(idx + 1) % CORNERS.length];
}

// Compute exact { corner, x, y, width, height } strictly inside:
//   x in [margin, viewportW - margin]
//   y in [topBarH + margin, viewportH - max(navBarH, oskInsetPx) - margin]
function computeCornerRect(corner, viewportW, viewportH, topBarH, navBarH, winW, winH, margin, oskInsetPx) {
    var c = normalizeCorner(corner);
    var m = (typeof margin === "number" && margin >= 0) ? margin : DEFAULT_SNAP_MARGIN;
    var vw = Math.max(320, Number(viewportW || 1600));
    var vh = Math.max(320, Number(viewportH || 1068));
    var topH = Math.max(0, Number(topBarH || 0));
    var navH = Math.max(0, Number(navBarH || 0));
    var rawOsk = (oskInsetPx !== undefined && oskInsetPx !== null) ? Number(oskInsetPx) : 0;
    var oskH = (isFinite(rawOsk) && rawOsk > 0) ? Math.round(rawOsk) : 0;
    var bottomInset = Math.max(navH, oskH);

    var minX = m;
    var maxX = Math.max(minX + 160, vw - m);
    var minY = topH + m;
    var maxY = Math.max(minY + 120, vh - bottomInset - m);

    var availW = maxX - minX;
    var availH = maxY - minY;

    var reqW = (typeof winW === "number" && winW > 0) ? winW : Math.round(availW * 0.44);
    var reqH = (typeof winH === "number" && winH > 0) ? winH : Math.round(availH * 0.50);

    var w = Math.round(Math.min(availW, Math.max(240, reqW)));
    var h = Math.round(Math.min(availH, Math.max(180, reqH)));

    var x = minX;
    var y = minY;
    if (c === "top-right") {
        x = maxX - w;
        y = minY;
    } else if (c === "bottom-right") {
        x = maxX - w;
        y = maxY - h;
    } else if (c === "bottom-left") {
        x = minX;
        y = maxY - h;
    } else {
        x = minX;
        y = minY;
    }

    return {
        corner: c,
        x: Math.round(x),
        y: Math.round(y),
        width: w,
        height: h
    };
}

function createStashState() {
    return {
        stashed: [],
        cornerByAddress: {}
    };
}

function _cloneMap(obj) {
    var out = {};
    if (!obj) return out;
    var keys = Object.keys(obj);
    for (var i = 0; i < keys.length; i++) {
        out[keys[i]] = obj[keys[i]];
    }
    return out;
}

function _cloneList(arr) {
    var out = [];
    if (!Array.isArray(arr)) return out;
    for (var i = 0; i < arr.length; i++) {
        out.push(arr[i]);
    }
    return out;
}

function setWindowCorner(state, address, corner) {
    var st = state || createStashState();
    var addr = String(address || "");
    var corners = _cloneMap(st.cornerByAddress);
    if (addr) {
        corners[addr] = normalizeCorner(corner);
    }
    return {
        stashed: _cloneList(st.stashed),
        cornerByAddress: corners
    };
}

function stashWindow(state, entry, edge) {
    var st = state || createStashState();
    var nextList = [];
    var addr = (entry && entry.address) ? String(entry.address) : "";
    if (!addr) {
        return {
            stashed: _cloneList(st.stashed),
            cornerByAddress: _cloneMap(st.cornerByAddress)
        };
    }

    for (var i = 0; i < st.stashed.length; i++) {
        if (st.stashed[i] && String(st.stashed[i].address) !== addr) {
            nextList.push(st.stashed[i]);
        }
    }

    var normEdge = (String(edge || "right") === "left") ? "left" : "right";
    nextList.push({
        address: addr,
        appId: String(entry.appId || ""),
        title: String(entry.title || entry.appId || "Window"),
        iconSource: String(entry.iconSource || ""),
        corner: entry.corner ? normalizeCorner(entry.corner) : (st.cornerByAddress[addr] || "top-right"),
        rect: entry.rect || null,
        workspaceId: (typeof entry.workspaceId === "number") ? entry.workspaceId : 1,
        edge: normEdge
    });

    return {
        stashed: nextList,
        cornerByAddress: _cloneMap(st.cornerByAddress)
    };
}

function unstashWindow(state, address) {
    var st = state || createStashState();
    var list = Array.isArray(st.stashed) ? st.stashed : [];
    if (list.length === 0) {
        return {
            entry: null,
            state: {
                stashed: [],
                cornerByAddress: _cloneMap(st.cornerByAddress)
            }
        };
    }

    var targetAddr = String(address || "");
    var found = null;
    var nextList = [];

    if (!targetAddr) {
        found = list[list.length - 1];
        for (var i = 0; i < list.length - 1; i++) {
            nextList.push(list[i]);
        }
    } else {
        for (var j = 0; j < list.length; j++) {
            if (!found && list[j] && String(list[j].address) === targetAddr) {
                found = list[j];
            } else {
                nextList.push(list[j]);
            }
        }
    }

    return {
        entry: found,
        state: {
            stashed: nextList,
            cornerByAddress: _cloneMap(st.cornerByAddress)
        }
    };
}

function isStashed(state, address) {
    var addr = String(address || "");
    if (!addr || !state || !Array.isArray(state.stashed)) return false;
    for (var i = 0; i < state.stashed.length; i++) {
        if (state.stashed[i] && String(state.stashed[i].address) === addr) {
            return true;
        }
    }
    return false;
}

function stashedAddressMap(state) {
    var out = {};
    if (!state || !Array.isArray(state.stashed)) return out;
    for (var i = 0; i < state.stashed.length; i++) {
        if (state.stashed[i] && state.stashed[i].address) {
            out[String(state.stashed[i].address)] = true;
        }
    }
    return out;
}

function removeWindow(state, address) {
    var st = state || createStashState();
    var addr = String(address || "");
    var corners = _cloneMap(st.cornerByAddress);
    if (addr && corners[addr] !== undefined) {
        delete corners[addr];
    }
    var nextList = [];
    for (var i = 0; i < st.stashed.length; i++) {
        if (st.stashed[i] && String(st.stashed[i].address) !== addr) {
            nextList.push(st.stashed[i]);
        }
    }
    return {
        stashed: nextList,
        cornerByAddress: corners
    };
}
