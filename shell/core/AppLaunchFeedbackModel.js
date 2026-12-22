.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var DEFAULT_TIMEOUT_MS = 8000;

function createInitialState() {
    return {
        active: false,
        generation: 0,
        appId: "",
        appName: "",
        iconSource: "",
        isAndroid: false,
        subtitle: "起動中..."
    };
}

function startLaunch(state, appInfo) {
    var base = state || createInitialState();
    var appId = "";
    var appName = "";
    var iconSource = "";
    var isAndroid = false;

    if (typeof appInfo === "string") {
        appId = appInfo.trim();
        appName = appId;
    } else if (appInfo && typeof appInfo === "object") {
        appId = String(appInfo.id || "").trim();
        appName = String(appInfo.name || "").trim();
        iconSource = String(appInfo.iconSource || "");
        isAndroid = !!appInfo.isAndroid;
    }

    if (!appId && !appName) {
        return base;
    }
    if (!appName) {
        appName = appId;
    }
    if (!appId) {
        appId = appName;
    }

    return {
        active: true,
        generation: (Number(base.generation) || 0) + 1,
        appId: appId,
        appName: appName,
        iconSource: iconSource,
        isAndroid: isAndroid,
        subtitle: "起動中..."
    };
}

function dismiss(state) {
    var base = state || createInitialState();
    return {
        active: false,
        generation: Number(base.generation) || 0,
        appId: String(base.appId || ""),
        appName: String(base.appName || ""),
        iconSource: String(base.iconSource || ""),
        isAndroid: !!base.isAndroid,
        subtitle: String(base.subtitle || "起動中...")
    };
}

function handleTimeout(state, expectedGeneration) {
    if (state && state.active && Number(expectedGeneration) === Number(state.generation)) {
        return dismiss(state);
    }
    return state || createInitialState();
}

function handleToplevelOpened(state, toplevel) {
    if (state && state.active) {
        return dismiss(state);
    }
    return state || createInitialState();
}
