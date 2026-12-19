.pragma library

// Pure helper for returning to HomeScreen on Tablet Fullscreen mode.
// Moves any windows currently on the home workspace to the lowest unoccupied
// positive integer workspace (!== homeWs) so homeWs becomes empty and HomeScreen shows.

function _toList(val) {
    if (!val || typeof val === "string" || typeof val.length !== "number") return [];
    var out = [];
    for (var i = 0; i < val.length; i++) {
        out.push(val[i]);
    }
    return out;
}

function planHomeReturn(homeWorkspaceId, toplevels) {
    var homeWs = (typeof homeWorkspaceId === "number" && isFinite(homeWorkspaceId) && homeWorkspaceId >= 1)
        ? Math.floor(homeWorkspaceId)
        : 1;

    var list = _toList(toplevels);
    var occupied = {};
    var homeWindows = [];

    for (var i = 0; i < list.length; i++) {
        var win = list[i];
        if (!win) continue;
        var wsId = Number(win.workspaceId);
        if (!isFinite(wsId) || wsId < 1) continue;
        wsId = Math.floor(wsId);
        occupied[wsId] = true;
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

    var targetWs = 1;
    while (targetWs === homeWs || occupied[targetWs]) {
        targetWs += 1;
    }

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
