import QtQuick
import "../core"
import "../compositor"
import "../core/TabletWindowPolicy.js" as Policy

// Android-like default maximized window manager for tablet profile.
// Pure QtObject (zero Quickshell imports) so qmltestrunner tests it directly.
QtObject {
    id: root

    property var policyState: Policy.createState()
    property bool active: Profile.isTabletFullscreen && Profile.defaultWindowMode === "maximized"

    readonly property var splitPair: policyState ? policyState.splitPair : null
    readonly property bool isSplitActive: !!(splitPair && splitPair.primary)

    signal windowModeChanged(string address, string mode)
    signal splitChanged(var pair)

    property Connections _compConn: Connections {
        target: CompositorAdapter
        function onToplevelOpened(toplevel) {
            root.handleToplevelOpened(toplevel);
        }
        function onToplevelClosed(address) {
            root.handleToplevelClosed(address);
        }
    }

    function reset() {
        policyState = Policy.createState();
        splitChanged(null);
    }

    function windowModeFor(address) {
        const addr = String(address || "");
        if (!addr || !policyState || !policyState.modes) return "maximized";
        return policyState.modes[addr] || "maximized";
    }

    function _floatingPatterns() {
        if (Config.tablet && Array.isArray(Config.tablet.floatingClassPatterns)) {
            return Config.tablet.floatingClassPatterns;
        }
        return Policy.DEFAULT_FLOATING_PATTERNS;
    }

    function _executeCommands(commands) {
        if (!Array.isArray(commands)) return;
        for (let i = 0; i < commands.length; i++) {
            const cmd = commands[i];
            if (!cmd || !cmd.address) continue;
            if (cmd.type === "maximize") {
                CompositorAdapter.setMaximized(cmd.address, true);
            } else if (cmd.type === "unmaximizeIfMaximized") {
                CompositorAdapter.setMaximized(cmd.address, false);
            } else if (cmd.type === "unfloatIfFloating") {
                CompositorAdapter.setFloating(cmd.address, false);
            } else if (cmd.type === "floatIfTiled") {
                CompositorAdapter.setFloating(cmd.address, true);
            } else if (cmd.type === "snap") {
                CompositorAdapter.snapToplevel(cmd.address, cmd.edge || "left");
            }
        }
    }

    function handleToplevelOpened(toplevel) {
        const decision = Policy.evaluateOpened(policyState, toplevel, {
            isTablet: Profile.isTablet,
            defaultWindowMode: Profile.defaultWindowMode,
            floatingClassPatterns: _floatingPatterns()
        });
        policyState = decision.state;
        if (decision.action === "maximize" && toplevel && toplevel.address) {
            CompositorAdapter.setMaximized(String(toplevel.address), true);
            windowModeChanged(String(toplevel.address), "maximized");
        }
        return decision;
    }

    function handleToplevelClosed(address) {
        const prevSplit = policyState ? policyState.splitPair : null;
        policyState = Policy.onWindowClosed(policyState, address);
        if (prevSplit && !policyState.splitPair) {
            splitChanged(null);
        }
    }

    function maximize(address) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return false;
        const res = Policy.transitionMaximize(policyState, addr);
        policyState = res.state;
        _executeCommands(res.commands);
        windowModeChanged(addr, "maximized");
        splitChanged(policyState.splitPair);
        return true;
    }

    function enterSplit(addrA, addrB) {
        const primary = String(addrA || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!primary) return false;
        const secondary = String(addrB || "");
        const portrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
        const res = Policy.transitionEnterSplit(policyState, primary, secondary, portrait);
        policyState = res.state;
        _executeCommands(res.commands);
        windowModeChanged(primary, "split-primary");
        if (secondary) {
            windowModeChanged(secondary, "split-secondary");
        }
        splitChanged(policyState.splitPair);
        return true;
    }

    function toggleFreeform(address) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return false;
        let currentlyFloating = false;
        const wins = CompositorAdapter.toplevels;
        if (Array.isArray(wins)) {
            for (let i = 0; i < wins.length; i++) {
                if (wins[i] && String(wins[i].address || "") === addr) {
                    currentlyFloating = !!wins[i].floating;
                    break;
                }
            }
        }
        const res = Policy.transitionToggleFreeform(policyState, addr, currentlyFloating);
        policyState = res.state;
        _executeCommands(res.commands);
        windowModeChanged(addr, res.mode);
        splitChanged(policyState.splitPair);
        return true;
    }
}
