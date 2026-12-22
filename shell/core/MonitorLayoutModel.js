.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure per-monitor output layout resolution model (C5).
// Exact output name match > "*" wildcard fallback > profile defaults.

function resolveMonitorConfig(outputName, monitorsConfig, defaults) {
    var defs = (defaults && typeof defaults === "object") ? defaults : {};
    var resolved = {
        showBar: defs.showBar !== undefined ? !!defs.showBar : true,
        showDock: defs.showDock !== undefined ? !!defs.showDock : true,
        workspaceFilter: defs.workspaceFilter === "monitor" ? "monitor" : "all",
        compactBar: !!defs.compactBar
    };

    if (!monitorsConfig || typeof monitorsConfig !== "object") {
        return resolved;
    }

    var outName = String(outputName || "").trim();
    var rule = null;
    if (outName.length > 0 && Object.prototype.hasOwnProperty.call(monitorsConfig, outName)
            && monitorsConfig[outName] && typeof monitorsConfig[outName] === "object") {
        rule = monitorsConfig[outName];
    } else if (Object.prototype.hasOwnProperty.call(monitorsConfig, "*")
            && monitorsConfig["*"] && typeof monitorsConfig["*"] === "object") {
        rule = monitorsConfig["*"];
    }

    if (!rule) {
        return resolved;
    }

    if (typeof rule.bar === "boolean") {
        resolved.showBar = rule.bar;
    } else if (typeof rule.showBar === "boolean") {
        resolved.showBar = rule.showBar;
    }

    if (typeof rule.dock === "boolean") {
        resolved.showDock = rule.dock;
    } else if (typeof rule.showDock === "boolean") {
        resolved.showDock = rule.showDock;
    }

    if (typeof rule.compactBar === "boolean") {
        resolved.compactBar = rule.compactBar;
    }

    if (rule.workspaceFilter === "monitor" || rule.workspaceFilter === "all") {
        resolved.workspaceFilter = rule.workspaceFilter;
    }

    return resolved;
}

function filterWorkspacesForMonitor(workspaces, outputName, filterMode) {
    if (!Array.isArray(workspaces)) return [];
    var outName = String(outputName || "").trim();
    if (filterMode !== "monitor" || outName.length === 0) {
        return workspaces.slice();
    }

    var filtered = [];
    for (var i = 0; i < workspaces.length; i++) {
        var ws = workspaces[i];
        if (!ws || typeof ws !== "object") continue;
        var wsMonitor = "";
        if (typeof ws.monitorName === "string" && ws.monitorName.length > 0) {
            wsMonitor = ws.monitorName;
        } else if (ws.monitor && typeof ws.monitor === "object" && typeof ws.monitor.name === "string") {
            wsMonitor = ws.monitor.name;
        } else if (typeof ws.monitor === "string" && ws.monitor.length > 0) {
            wsMonitor = ws.monitor;
        } else if (typeof ws.output === "string" && ws.output.length > 0) {
            wsMonitor = ws.output;
        }
        if (wsMonitor === outName) {
            filtered.push(ws);
        }
    }
    return filtered;
}
