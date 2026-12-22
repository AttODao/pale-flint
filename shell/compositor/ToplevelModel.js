.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "../core/ListUtil.js" as ListUtil

// Canonical toplevel normalization across live Quickshell.Hyprland (HyprlandToplevel
// with lastIpcObject/workspace) and MockAdapter plain JS fixture objects.

function normalizeAddress(addr) {
    if (addr === undefined || addr === null) return "";
    var s = String(addr).trim();
    if (!s) return "";
    if (s.indexOf("0x") === 0) return s;
    if (s.indexOf("0X") === 0) return "0x" + s.slice(2);
    if (/^[0-9a-fA-F]+$/.test(s)) return "0x" + s;
    return s;
}

function addressKey(addr) {
    var norm = normalizeAddress(addr);
    if (!norm) return "";
    var lower = norm.toLowerCase();
    if (lower.indexOf("0x") === 0) {
        var rawHex = lower.slice(2);
        if (!rawHex) return "";
        var stripped = rawHex.replace(/^0+/, "");
        return "0x" + (stripped.length > 0 ? stripped : "0");
    }
    return lower;
}

function extractEventAddress(eventData) {
    if (eventData === undefined || eventData === null) return "";
    var parts = String(eventData).split(",");
    var token0 = parts.length > 0 ? parts[0].trim() : "";
    return normalizeAddress(token0);
}

function normalizeContentType(val) {
    if (val === undefined || val === null) return "none";
    if (typeof val === "number") {
        if (val === 1) return "photo";
        if (val === 2) return "video";
        if (val === 3) return "game";
        return "none";
    }
    var s = String(val).trim().toLowerCase();
    if (s === "photo" || s === "1") return "photo";
    if (s === "video" || s === "2") return "video";
    if (s === "game" || s === "3") return "game";
    return "none";
}

function normalizeToplevel(raw) {
    if (!raw || typeof raw !== "object") return null;

    var ipc = (raw.lastIpcObject && typeof raw.lastIpcObject === "object")
        ? raw.lastIpcObject
        : null;

    var rawAddr = (raw.address !== undefined && raw.address !== null) ? String(raw.address).trim() : "";
    var ipcAddr = (ipc && ipc.address !== undefined && ipc.address !== null) ? String(ipc.address).trim() : "";
    var address = "";
    if (rawAddr && (rawAddr.indexOf("0x") === 0 || rawAddr.indexOf("0X") === 0)) {
        address = normalizeAddress(rawAddr);
    } else if (ipcAddr && (ipcAddr.indexOf("0x") === 0 || ipcAddr.indexOf("0X") === 0)) {
        address = normalizeAddress(ipcAddr);
    } else if (rawAddr) {
        address = normalizeAddress(rawAddr);
    } else if (ipcAddr) {
        address = normalizeAddress(ipcAddr);
    }

    var wlAppId = (raw.wayland && raw.wayland.appId !== undefined && raw.wayland.appId !== null)
        ? String(raw.wayland.appId)
        : "";
    var wlTitle = (raw.wayland && raw.wayland.title !== undefined && raw.wayland.title !== null)
        ? String(raw.wayland.title)
        : "";

    var ipcClass = (ipc && ipc.class !== undefined && ipc.class !== null) ? String(ipc.class) : "";
    var rawClass = (raw.className !== undefined && raw.className !== null && String(raw.className).length > 0)
        ? String(raw.className)
        : ((raw["class"] !== undefined && raw["class"] !== null) ? String(raw["class"]) : "");
    var rawAppId = (raw.appId !== undefined && raw.appId !== null) ? String(raw.appId) : "";

    var className = ipcClass || rawClass || wlAppId || rawAppId;
    var appId = wlAppId || rawAppId || ipcClass || rawClass;
    var initialClass = (ipc && ipc.initialClass !== undefined && ipc.initialClass !== null)
        ? String(ipc.initialClass)
        : ((raw.initialClass !== undefined && raw.initialClass !== null) ? String(raw.initialClass) : "");

    var rawTitle = (raw.title !== undefined && raw.title !== null) ? String(raw.title) : "";
    var ipcTitle = (ipc && ipc.title !== undefined && ipc.title !== null) ? String(ipc.title) : "";
    var title = rawTitle || ipcTitle || wlTitle;

    var floating = (ipc && ipc.floating !== undefined)
        ? !!ipc.floating
        : !!raw.floating;

    var initialFloating = (raw.initialFloating !== undefined)
        ? !!raw.initialFloating
        : floating;

    var fullscreen = false;
    var maximized = false;
    var trueFullscreen = false;
    var ipcFsClient = (ipc && typeof ipc.fullscreenClient === "number") ? ipc.fullscreenClient : undefined;
    var rawFsClient = (typeof raw.fullscreenClient === "number") ? raw.fullscreenClient : undefined;
    if (ipc && ipc.fullscreen !== undefined) {
        if (typeof ipc.fullscreen === "number") {
            fullscreen = ipc.fullscreen > 0 || ipcFsClient === 2;
            maximized = (ipc.fullscreen === 1 || ipc.fullscreen === 3);
            trueFullscreen = (ipc.fullscreen === 2 || ipc.fullscreen === 3 || ipcFsClient === 2);
        } else {
            fullscreen = !!ipc.fullscreen || ipcFsClient === 2;
            maximized = raw.maximized !== undefined ? !!raw.maximized : false;
            trueFullscreen = (raw.trueFullscreen !== undefined)
                ? !!raw.trueFullscreen
                : (ipcFsClient === 2 || (fullscreen && !maximized));
        }
    } else {
        if (typeof raw.fullscreen === "number") {
            fullscreen = raw.fullscreen > 0 || rawFsClient === 2;
            maximized = (raw.maximized !== undefined) ? !!raw.maximized : (raw.fullscreen === 1 || raw.fullscreen === 3);
            trueFullscreen = (raw.fullscreen === 2 || raw.fullscreen === 3 || rawFsClient === 2);
        } else {
            fullscreen = !!raw.fullscreen || rawFsClient === 2;
            maximized = !!raw.maximized;
            trueFullscreen = (raw.trueFullscreen !== undefined)
                ? !!raw.trueFullscreen
                : (rawFsClient === 2 || (fullscreen && !maximized));
        }
    }

    var pinned = (ipc && ipc.pinned !== undefined)
        ? !!ipc.pinned
        : !!raw.pinned;

    var mapped = (ipc && ipc.mapped !== undefined)
        ? !!ipc.mapped
        : (raw.mapped !== undefined ? !!raw.mapped : true);

    var focused = (raw.focused !== undefined)
        ? !!raw.focused
        : !!raw.activated;

    var workspaceId = -1;
    if (raw.workspace && typeof raw.workspace.id === "number") {
        workspaceId = raw.workspace.id;
    } else if (ipc && ipc.workspace && typeof ipc.workspace.id === "number") {
        workspaceId = ipc.workspace.id;
    } else if (typeof raw.workspaceId === "number") {
        workspaceId = raw.workspaceId;
    }

    var workspaceName = "";
    if (raw.workspace && raw.workspace.name !== undefined && raw.workspace.name !== null) {
        workspaceName = String(raw.workspace.name);
    } else if (ipc && ipc.workspace && ipc.workspace.name !== undefined && ipc.workspace.name !== null) {
        workspaceName = String(ipc.workspace.name);
    } else if (raw.workspaceName !== undefined && raw.workspaceName !== null) {
        workspaceName = String(raw.workspaceName);
    }

    var monitorName = "";
    if (raw.monitor && raw.monitor.name !== undefined && raw.monitor.name !== null) {
        monitorName = String(raw.monitor.name);
    } else if (raw.monitorName !== undefined && raw.monitorName !== null) {
        monitorName = String(raw.monitorName);
    }

    var x = 0;
    var y = 0;
    if (ipc && ListUtil.isListLike(ipc.at) && ipc.at.length >= 2) {
        x = Number(ipc.at[0]) || 0;
        y = Number(ipc.at[1]) || 0;
    } else {
        x = typeof raw.x === "number" ? raw.x : 0;
        y = typeof raw.y === "number" ? raw.y : 0;
    }

    var width = 0;
    var height = 0;
    if (ipc && ListUtil.isListLike(ipc.size) && ipc.size.length >= 2) {
        width = Number(ipc.size[0]) || 0;
        height = Number(ipc.size[1]) || 0;
    } else {
        width = typeof raw.width === "number" ? raw.width : 0;
        height = typeof raw.height === "number" ? raw.height : 0;
    }

    var pid = 0;
    if (ipc && typeof ipc.pid === "number" && isFinite(ipc.pid) && ipc.pid > 0) {
        pid = Math.round(ipc.pid);
    } else if (typeof raw.pid === "number" && isFinite(raw.pid) && raw.pid > 0) {
        pid = Math.round(raw.pid);
    }

    var contentType = normalizeContentType(
        (ipc && ipc.contentType !== undefined && ipc.contentType !== null)
            ? ipc.contentType
            : raw.contentType
    );

    var rawRef = null;
    if (raw.raw !== undefined) {
        rawRef = raw.raw;
    } else if (ipc || raw.wayland) {
        rawRef = raw;
    }

    return {
        address: address,
        appId: appId,
        className: className,
        initialClass: initialClass,
        title: title,
        pid: pid,
        contentType: contentType,
        floating: floating,
        initialFloating: initialFloating,
        fullscreen: fullscreen,
        maximized: maximized,
        trueFullscreen: trueFullscreen,
        pinned: pinned,
        mapped: mapped,
        focused: focused,
        workspaceId: workspaceId,
        workspaceName: workspaceName,
        monitorName: monitorName,
        x: x,
        y: y,
        width: width,
        height: height,
        raw: rawRef
    };
}

function normalizeToplevelList(list) {
    if (!ListUtil.isListLike(list)) return [];
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var norm = normalizeToplevel(list[i]);
        if (norm) out.push(norm);
    }
    return out;
}

function isLiveHyprlandToplevel(win, closedMap) {
    if (!win || typeof win !== "object") return false;
    var key = addressKey(win.address);
    if (key && closedMap && typeof closedMap === "object"
            && Object.prototype.hasOwnProperty.call(closedMap, key)
            && !!closedMap[key]) {
        return false;
    }
    if (win.mapped === false) return false;
    var hasNumericWs = win.workspaceId > 0;
    var hasNamedWs = String(win.workspaceName || "").length > 0;
    var ipcMappedTrue = !!(win.raw && win.raw.lastIpcObject && win.raw.lastIpcObject.mapped === true);
    if (!hasNumericWs && !hasNamedWs && !ipcMappedTrue) {
        return false;
    }
    return true;
}

function filterLiveHyprlandToplevels(list, closedMap) {
    var normalized = normalizeToplevelList(list);
    var out = [];
    for (var i = 0; i < normalized.length; i++) {
        var win = normalized[i];
        if (isLiveHyprlandToplevel(win, closedMap)) {
            out.push(win);
        }
    }
    return out;
}

function isSpecialWorkspace(tl, nameOpt) {
    if (!tl || typeof tl !== "object") return false;
    var wsName = "";
    if (tl.workspaceName !== undefined && tl.workspaceName !== null) {
        wsName = String(tl.workspaceName);
    } else if (tl.workspace && tl.workspace.name !== undefined && tl.workspace.name !== null) {
        wsName = String(tl.workspace.name);
    }
    if (wsName.indexOf("special:") !== 0) return false;
    if (nameOpt !== undefined && nameOpt !== null && String(nameOpt).length > 0) {
        var wanted = String(nameOpt);
        if (wanted.indexOf("special:") !== 0) wanted = "special:" + wanted;
        return wsName === wanted;
    }
    return true;
}
