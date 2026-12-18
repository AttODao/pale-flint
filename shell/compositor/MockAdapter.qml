import QtQuick

QtObject {
    id: root

    property string fixturePath: ""
    property var monitors: []
    property var workspaces: []
    property var toplevels: []
    property var focusedMonitor: null
    property var activeWorkspace: null
    property var activeToplevel: null
    property var commandLog: []

    signal stateUpdated()
    signal toplevelOpened(var toplevel)
    signal toplevelClosed(string address)

    function openToplevel(toplevel) {
        if (!toplevel || !toplevel.address) return;
        const next = toplevels.slice();
        next.push(toplevel);
        toplevels = next;
        _recomputeFocused();
        toplevelOpened(toplevel);
        stateUpdated();
    }

    function loadFixture(path) {
        fixturePath = path || "";
        if (!fixturePath) return false;
        try {
            const xhr = new XMLHttpRequest();
            const url = fixturePath.indexOf("file://") === 0 ? fixturePath : ("file://" + fixturePath);
            xhr.open("GET", url, false);
            xhr.send();
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText) {
                loadFixtureObject(JSON.parse(xhr.responseText));
                return true;
            }
        } catch (e) {
            // Fixture failed to load.
        }
        return false;
    }

    function loadFixtureObject(data) {
        if (!data || typeof data !== "object") return;
        monitors = data.monitors ? data.monitors.slice() : [];
        workspaces = data.workspaces ? data.workspaces.slice() : [];
        toplevels = data.toplevels ? data.toplevels.slice() : [];
        commandLog = [];
        _recomputeFocused();
        stateUpdated();
    }

    function _recomputeFocused() {
        let fm = null;
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].focused) {
                fm = monitors[i];
                break;
            }
        }
        focusedMonitor = fm || (monitors.length > 0 ? monitors[0] : null);

        let aw = null;
        if (focusedMonitor && focusedMonitor.activeWorkspaceId !== undefined) {
            for (let j = 0; j < workspaces.length; j++) {
                if (workspaces[j].id === focusedMonitor.activeWorkspaceId) {
                    aw = workspaces[j];
                    break;
                }
            }
        }
        activeWorkspace = aw || (workspaces.length > 0 ? workspaces[0] : null);

        let at = null;
        for (let k = 0; k < toplevels.length; k++) {
            if (toplevels[k].focused) {
                at = toplevels[k];
                break;
            }
        }
        activeToplevel = at;
    }

    function _record(cmd, args) {
        const next = commandLog.slice();
        next.push({ command: cmd, args: args });
        commandLog = next;
    }

    function isPortrait(mon) {
        const m = mon || focusedMonitor;
        if (!m) return false;
        const transform = m.transform || 0;
        const rotated = (transform === 1 || transform === 3 || transform === 5 || transform === 7);
        const w = rotated ? m.height : m.width;
        const h = rotated ? m.width : m.height;
        return h > w;
    }

    function focusWorkspace(workspaceId) {
        _record("focusWorkspace", { workspaceId: workspaceId });
        if (focusedMonitor) {
            focusedMonitor.activeWorkspaceId = workspaceId;
        }
        for (let i = 0; i < workspaces.length; i++) {
            workspaces[i].active = (workspaces[i].id === workspaceId);
        }
        _recomputeFocused();
        stateUpdated();
    }

    function stepWorkspace(delta) {
        const step = Number(delta) || 0;
        if (step === 0) return;
        const curId = (activeWorkspace && typeof activeWorkspace.id === "number") ? activeWorkspace.id : 1;
        let targetId = Math.max(1, curId + (step > 0 ? 1 : -1));
        if (Array.isArray(workspaces) && workspaces.length > 0) {
            let idx = -1;
            for (let i = 0; i < workspaces.length; i++) {
                if (workspaces[i].id === curId) {
                    idx = i;
                    break;
                }
            }
            if (idx >= 0) {
                const nextIdx = Math.max(0, Math.min(workspaces.length - 1, idx + (step > 0 ? 1 : -1)));
                targetId = workspaces[nextIdx].id;
            }
        }
        focusWorkspace(targetId);
    }

    function moveToplevelToWorkspace(address, workspaceId) {
        _record("moveToplevelToWorkspace", { address: address, workspaceId: workspaceId });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].workspaceId = workspaceId;
                break;
            }
        }
        stateUpdated();
    }

    function focusToplevel(address) {
        _record("focusToplevel", { address: address });
        for (let i = 0; i < toplevels.length; i++) {
            toplevels[i].focused = (toplevels[i].address === address);
        }
        _recomputeFocused();
        stateUpdated();
    }

    function closeToplevel(address) {
        _record("closeToplevel", { address: address });
        const next = [];
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address !== address) {
                next.push(toplevels[i]);
            }
        }
        toplevels = next;
        _recomputeFocused();
        toplevelClosed(String(address || ""));
        stateUpdated();
    }

    function toggleFloat(address) {
        _record("toggleFloat", { address: address });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].floating = !toplevels[i].floating;
                break;
            }
        }
        stateUpdated();
    }

    function setFloating(address, floating) {
        _record("setFloating", { address: address, floating: !!floating });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].floating = !!floating;
                break;
            }
        }
        stateUpdated();
    }

    function toggleFullscreen(address) {
        _record("toggleFullscreen", { address: address });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].fullscreen = !toplevels[i].fullscreen;
                toplevels[i].maximized = toplevels[i].fullscreen;
                break;
            }
        }
        stateUpdated();
    }

    function setMaximized(address, maximized) {
        _record("setMaximized", { address: address, maximized: !!maximized });
        for (let i = 0; i < toplevels.length; i++) {
            if (toplevels[i].address === address) {
                toplevels[i].maximized = !!maximized;
                toplevels[i].fullscreen = !!maximized;
                break;
            }
        }
        stateUpdated();
    }

    function snapToplevel(address, edge) {
        _record("snapToplevel", { address: address, edge: edge });
        stateUpdated();
    }

    function layoutCommand(cmd) {
        _record("layoutCommand", { cmd: cmd });
    }

    function setMonitorPower(monitorName, on) {
        _record("setMonitorPower", { monitorName: monitorName, on: !!on });
        for (let i = 0; i < monitors.length; i++) {
            if (!monitorName || monitors[i].name === monitorName) {
                monitors[i].dpmsStatus = !!on;
            }
        }
        stateUpdated();
    }

    function setMonitorTransform(monitorName, transform) {
        _record("setMonitorTransform", { monitorName: monitorName, transform: transform });
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].name === monitorName) {
                monitors[i].transform = transform;
                break;
            }
        }
        _recomputeFocused();
        stateUpdated();
    }

    function oskCommand(action) {
        var valid = (action === "toggle" || action === "show" || action === "hide" || action === "toggle_split" || action === "reset");
        var normalized = (action === "split") ? "toggle_split" : (valid ? action : "toggle");
        _record("oskCommand", { action: normalized });
    }

    function execApp(command) {
        _record("execApp", { command: command });
    }
}
