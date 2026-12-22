.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure helper for returning to HomeScreen on Tablet Fullscreen mode.
// Moves any windows currently on the home workspace to the lowest unoccupied
// positive integer workspace (!== homeWs) so homeWs becomes empty and HomeScreen shows.

function _isSpecialWindow(win) {
    if (!win) return false;
    var wsName = "";
    if (win.workspaceName !== undefined && win.workspaceName !== null) {
        wsName = String(win.workspaceName);
    } else if (win.workspace && win.workspace.name !== undefined && win.workspace.name !== null) {
        wsName = String(win.workspace.name);
    }
    return wsName.indexOf("special:") === 0;
}

function _isVisibleRegularWindow(win) {
    if (!win) return false;
    if (win.mapped === false) return false;
    if (_isSpecialWindow(win)) return false;
    var wsId = Number(win.workspaceId);
    return isFinite(wsId) && wsId >= 1;
}

function findLowestFreeWorkspace(toplevels, excludeWorkspaceIds) {
    var occupied = {};
    var excludes = ListUtil.toArray(excludeWorkspaceIds);
    for (var e = 0; e < excludes.length; e++) {
        var ex = Number(excludes[e]);
        if (isFinite(ex) && ex >= 1) {
            occupied[Math.floor(ex)] = true;
        }
    }
    var list = ListUtil.toArray(toplevels);
    for (var i = 0; i < list.length; i++) {
        var win = list[i];
        if (!_isVisibleRegularWindow(win)) continue;
        occupied[Math.floor(Number(win.workspaceId))] = true;
    }
    var targetWs = 1;
    while (occupied[targetWs]) {
        targetWs += 1;
    }
    return targetWs;
}

function hasVisibleWindowOnWorkspace(toplevels, workspaceId) {
    var target = Number(workspaceId);
    if (!isFinite(target) || target < 1) return false;
    var targetWs = Math.floor(target);
    var list = ListUtil.toArray(toplevels);
    for (var i = 0; i < list.length; i++) {
        var win = list[i];
        if (!_isVisibleRegularWindow(win)) continue;
        if (Math.floor(Number(win.workspaceId)) === targetWs) {
            return true;
        }
    }
    return false;
}

function shouldAutoReturnHome(ctx) {
    if (!ctx || typeof ctx !== "object") return false;
    if (!ctx.homeScreenEnabled) return false;
    if (ctx.locked) return false;
    if (ctx.overlayActive) return false;
    if (ctx.appLaunching) return false;
    if (ctx.splitPickerVisible) return false;
    if (ctx.settingsActive) return false;

    var homeWs = (typeof ctx.homeWorkspaceId === "number" && isFinite(ctx.homeWorkspaceId) && ctx.homeWorkspaceId >= 1)
        ? Math.floor(ctx.homeWorkspaceId)
        : 1;
    var activeWs = Number(ctx.activeWorkspaceId);
    if (!isFinite(activeWs) || activeWs < 1) return false;
    var activeWsId = Math.floor(activeWs);
    if (activeWsId === homeWs) return false;

    return !hasVisibleWindowOnWorkspace(ctx.toplevels, activeWsId);
}

function planHomeReturn(homeWorkspaceId, toplevels) {
    var homeWs = (typeof homeWorkspaceId === "number" && isFinite(homeWorkspaceId) && homeWorkspaceId >= 1)
        ? Math.floor(homeWorkspaceId)
        : 1;

    var list = ListUtil.toArray(toplevels);
    var homeWindows = [];

    for (var i = 0; i < list.length; i++) {
        var win = list[i];
        if (!_isVisibleRegularWindow(win)) continue;
        var wsId = Math.floor(Number(win.workspaceId));
        if (wsId === homeWs) {
            var addr = String(win.address || "");
            if (addr.length > 0) {
                homeWindows.push(addr);
            }
        }
    }

    if (homeWindows.length === 0) {
        return {
            moveCommands: [],
            focusWorkspace: homeWs
        };
    }

    var targetWs = findLowestFreeWorkspace(list, [homeWs]);

    var moveCommands = [];
    for (var j = 0; j < homeWindows.length; j++) {
        moveCommands.push({
            address: homeWindows[j],
            workspaceId: targetWs
        });
    }

    return {
        moveCommands: moveCommands,
        focusWorkspace: homeWs
    };
}
