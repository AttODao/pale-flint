.pragma library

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
//   y in [topBarH + margin, viewportH - navBarH - margin]
function computeCornerRect(corner, viewportW, viewportH, topBarH, navBarH, winW, winH, margin) {
    var c = normalizeCorner(corner);
    var m = (typeof margin === "number" && margin >= 0) ? margin : DEFAULT_SNAP_MARGIN;
    var vw = Math.max(320, Number(viewportW || 1600));
    var vh = Math.max(320, Number(viewportH || 1068));
    var topH = Math.max(0, Number(topBarH || 0));
    var navH = Math.max(0, Number(navBarH || 0));

    var minX = m;
    var maxX = Math.max(minX + 160, vw - m);
    var minY = topH + m;
    var maxY = Math.max(minY + 120, vh - navH - m);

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
