import QtQuick
import "../core"
import "../compositor"
import "../core/TabletWindowPolicy.js" as Policy
import "../core/FreeformStashModel.js" as Stash

// Android-like default maximized window manager for tablet profile, plus
// 2-split ratio/swap (Feature C) and floating 4-corner snap/stash (Feature D).
// Pure QtObject (zero Quickshell imports) so qmltestrunner tests it directly.
QtObject {
    id: root

    property var policyState: Policy.createState()
    property var stashState: Stash.createStashState()
    property bool active: Profile.isTabletFullscreen && Profile.defaultWindowMode === "maximized"

    readonly property var splitPair: policyState ? policyState.splitPair : null
    readonly property bool isSplitActive: !!(splitPair && splitPair.primary)
    readonly property real splitRatio: (splitPair && splitPair.splitRatio !== undefined) ? splitPair.splitRatio : 0.5
    readonly property string splitRatioLabel: Policy.formatSplitRatioLabel(splitRatio)

    readonly property var stashedWindows: (stashState && Array.isArray(stashState.stashed)) ? stashState.stashed : []
    readonly property int stashedCount: stashedWindows.length
    readonly property string stashEdge: (Config.tablet && Config.tablet.freeform && Config.tablet.freeform.stashEdge === "left")
        ? "left"
        : "right"
    readonly property int snapMargin: (Config.tablet && Config.tablet.freeform && typeof Config.tablet.freeform.snapMargin === "number")
        ? Config.tablet.freeform.snapMargin
        : Stash.DEFAULT_SNAP_MARGIN

    signal windowModeChanged(string address, string mode)
    signal splitChanged(var pair)
    signal stashChanged(var stashed)

    property Connections _compConn: Connections {
        target: CompositorAdapter
        function onToplevelOpened(toplevel) {
            root.handleToplevelOpened(toplevel);
        }
        function onToplevelClosed(address) {
            root.handleToplevelClosed(address);
        }
    }

    property Connections _profileConn: Connections {
        target: Profile
        function onActiveProfileChanged() {
            if (!Profile.isTablet) {
                root._cleanupTransientState();
            }
        }
        function onTabletDisplayModeChanged() {
            if (!Profile.isTabletFullscreen && root.isSplitActive) {
                root.policyState = Policy.createState();
                root.splitChanged(null);
            }
        }
    }

    function _cleanupTransientState() {
        const hadSplit = isSplitActive;
        if (hadSplit) {
            policyState = Policy.createState();
            splitChanged(null);
        }
        while (stashedWindows.length > 0) {
            const top = stashedWindows[stashedWindows.length - 1];
            if (!top || !top.address) break;
            if (!unstashWindow(top.address)) break;
        }
    }

    function reset() {
        policyState = Policy.createState();
        stashState = Stash.createStashState();
        splitChanged(null);
        stashChanged([]);
    }

    function windowModeFor(address) {
        const addr = String(address || "");
        if (!addr || !policyState || !policyState.modes) return "maximized";
        return policyState.modes[addr] || "maximized";
    }

    function stashedAddressMap() {
        return Stash.stashedAddressMap(stashState);
    }

    function _floatingPatterns() {
        if (Config.tablet && Array.isArray(Config.tablet.floatingClassPatterns)) {
            return Config.tablet.floatingClassPatterns;
        }
        return Policy.DEFAULT_FLOATING_PATTERNS;
    }

    function _splitPresets() {
        if (Config.tablet && Config.tablet.split && Array.isArray(Config.tablet.split.presets) && Config.tablet.split.presets.length > 0) {
            return Config.tablet.split.presets;
        }
        return Policy.SPLIT_RATIOS;
    }

    function _defaultSplitRatio() {
        if (Config.tablet && Config.tablet.split && typeof Config.tablet.split.defaultRatio === "number") {
            return Policy.normalizeSplitRatio(Config.tablet.split.defaultRatio);
        }
        return 0.5;
    }

    function _findToplevel(address) {
        const addr = String(address || "");
        if (!addr) return null;
        const wins = CompositorAdapter.toplevels;
        if (!Array.isArray(wins)) return null;
        for (let i = 0; i < wins.length; i++) {
            if (wins[i] && String(wins[i].address || "") === addr) {
                return wins[i];
            }
        }
        return null;
    }

    function _viewportSize() {
        const mon = CompositorAdapter.focusedMonitor;
        if (!mon) return { width: 1600, height: 1068 };
        const transform = Number(mon.transform || 0);
        const rotated = (transform === 1 || transform === 3 || transform === 5 || transform === 7);
        const rawW = Number(mon.width || 1600);
        const rawH = Number(mon.height || 1068);
        return {
            width: rotated ? rawH : rawW,
            height: rotated ? rawW : rawH
        };
    }

    function _executeCommands(commands) {
        if (!Array.isArray(commands)) return;
        for (let i = 0; i < commands.length; i++) {
            const cmd = commands[i];
            if (!cmd) continue;
            if (cmd.type === "maximize" && cmd.address) {
                CompositorAdapter.setMaximized(cmd.address, true);
            } else if (cmd.type === "unmaximizeIfMaximized" && cmd.address) {
                CompositorAdapter.setMaximized(cmd.address, false);
            } else if (cmd.type === "unfloatIfFloating" && cmd.address) {
                CompositorAdapter.setFloating(cmd.address, false);
            } else if (cmd.type === "floatIfTiled" && cmd.address) {
                CompositorAdapter.setFloating(cmd.address, true);
            } else if (cmd.type === "snap" && cmd.address) {
                CompositorAdapter.snapToplevel(cmd.address, cmd.edge || "left");
            } else if (cmd.type === "splitRatio" && cmd.address) {
                CompositorAdapter.setSplitRatio(cmd.address, cmd.ratio);
            } else if (cmd.type === "swapSplit" && cmd.primary) {
                CompositorAdapter.swapSplit(cmd.primary, cmd.secondary || "", cmd.orientation || "horizontal");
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
        if (Stash.isStashed(stashState, address)) {
            stashState = Stash.removeWindow(stashState, address);
            stashChanged(stashedWindows);
        } else {
            stashState = Stash.removeWindow(stashState, address);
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
        const defRatio = _defaultSplitRatio();
        if (Math.abs(defRatio - 0.5) >= 0.02) {
            setSplitRatio(defRatio);
        } else {
            splitChanged(policyState.splitPair);
        }
        windowModeChanged(primary, "split-primary");
        if (secondary) {
            windowModeChanged(secondary, "split-secondary");
        }
        return true;
    }

    function setSplitRatio(ratio) {
        if (!isSplitActive) return false;
        const res = Policy.transitionSetSplitRatio(policyState, ratio);
        policyState = res.state;
        _executeCommands(res.commands);
        splitChanged(policyState.splitPair);
        return res.commands.length > 0;
    }

    function cycleSplitRatio() {
        if (!isSplitActive) return false;
        const res = Policy.transitionCycleSplitRatio(policyState, _splitPresets());
        policyState = res.state;
        _executeCommands(res.commands);
        splitChanged(policyState.splitPair);
        return res.commands.length > 0;
    }

    function swapSplit() {
        if (!isSplitActive) return false;
        const res = Policy.transitionSwapSplit(policyState);
        policyState = res.state;
        _executeCommands(res.commands);
        splitChanged(policyState.splitPair);
        return res.commands.length > 0;
    }

    function toggleFreeform(address) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return false;
        const win = _findToplevel(addr);
        const currentlyFloating = !!(win && win.floating);
        const res = Policy.transitionToggleFreeform(policyState, addr, currentlyFloating);
        policyState = res.state;
        _executeCommands(res.commands);
        windowModeChanged(addr, res.mode);
        splitChanged(policyState.splitPair);
        return true;
    }

    function snapCorner(address, cornerSpec) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return null;
        const win = _findToplevel(addr);
        if (!win || !win.floating) {
            CompositorAdapter.setMaximized(addr, false);
            CompositorAdapter.setFloating(addr, true);
        }
        const curCorner = (stashState && stashState.cornerByAddress) ? (stashState.cornerByAddress[addr] || "") : "";
        const spec = String(cornerSpec || "next").trim().toLowerCase();
        const targetCorner = (spec === "" || spec === "next")
            ? Stash.nextCorner(curCorner)
            : Stash.normalizeCorner(spec);

        const vp = _viewportSize();
        const topBarH = Profile.barHeight;
        const navBarH = Profile.navBarHeight;
        const winW = (win && typeof win.width === "number" && win.width > 0) ? win.width : 0;
        const winH = (win && typeof win.height === "number" && win.height > 0) ? win.height : 0;

        const rect = Stash.computeCornerRect(targetCorner, vp.width, vp.height, topBarH, navBarH, winW, winH, snapMargin);
        CompositorAdapter.moveResizeFloating(addr, rect.x, rect.y, rect.width, rect.height);
        stashState = Stash.setWindowCorner(stashState, addr, rect.corner);
        return rect;
    }

    function stashWindow(address) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return false;
        const win = _findToplevel(addr);
        if (!win || !win.floating) {
            CompositorAdapter.setMaximized(addr, false);
            CompositorAdapter.setFloating(addr, true);
        }
        const corner = (stashState && stashState.cornerByAddress && stashState.cornerByAddress[addr])
            ? stashState.cornerByAddress[addr]
            : "top-right";
        const vp = _viewportSize();
        const savedRect = (win && typeof win.width === "number" && win.width > 0 && typeof win.height === "number" && win.height > 0)
            ? { x: Number(win.x || 0), y: Number(win.y || 0), width: Number(win.width), height: Number(win.height) }
            : Stash.computeCornerRect(corner, vp.width, vp.height, Profile.barHeight, Profile.navBarHeight, 0, 0, snapMargin);
        const wsId = (win && typeof win.workspaceId === "number" && win.workspaceId > 0)
            ? win.workspaceId
            : (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number" ? CompositorAdapter.activeWorkspace.id : 1);

        stashState = Stash.stashWindow(stashState, {
            address: addr,
            appId: win ? String(win.appId || win.class || "") : "",
            title: win ? String(win.title || win.appId || "Window") : "Window",
            iconSource: "",
            corner: corner,
            rect: savedRect,
            workspaceId: wsId
        }, stashEdge);

        CompositorAdapter.stashFloating(addr, true, -99, null);
        stashChanged(stashedWindows);
        return true;
    }

    function unstashWindow(address) {
        const res = Stash.unstashWindow(stashState, address);
        if (!res.entry) return false;
        stashState = res.state;
        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : res.entry.workspaceId;
        CompositorAdapter.stashFloating(res.entry.address, false, activeWsId, res.entry.rect);
        stashChanged(stashedWindows);
        return true;
    }
}
