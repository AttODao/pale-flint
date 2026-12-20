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
    property var _pendingMaximizeVerify: ({})
    property Timer _verifyMaximizeTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: root._verifyPendingMaximizes()
    }

    readonly property var splitPair: policyState ? policyState.splitPair : null
    readonly property bool isSplitActive: !!(splitPair && splitPair.primary)
    readonly property real splitRatio: (splitPair && splitPair.splitRatio !== undefined) ? splitPair.splitRatio : 0.5
    readonly property string splitRatioLabel: Policy.formatSplitRatioLabel(splitRatio)

    function _toList(val) {
        if (!val || typeof val === "string" || typeof val.length !== "number") return [];
        const out = [];
        for (let i = 0; i < val.length; i++) out.push(val[i]);
        return out;
    }

    readonly property var stashedWindows: (stashState && stashState.stashed) ? _toList(stashState.stashed) : []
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

    Component.onCompleted: {
        _syncTabletLayoutStyle();
    }

    property Connections _compConn: Connections {
        target: CompositorAdapter
        function onAdapterReady(backendName) {
            root._syncTabletLayoutStyle();
        }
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
            if (Profile.activeProfile !== "tablet") {
                root._clearPendingMaximizeVerify();
                root._cleanupTransientState();
            }
            root._syncTabletLayoutStyle();
        }
        function onTabletDisplayModeChanged() {
            if (!root._isTabletFullscreenNow()) {
                root._clearPendingMaximizeVerify();
                if (root.isSplitActive) {
                    root.policyState = Policy.createState();
                    root.splitChanged(null);
                }
                root._unfullscreenActiveOnWindowed();
            }
            root._syncTabletLayoutStyle();
        }
    }

    function _isTabletDeviceNow() {
        return Profile.configuredProfile === "tablet";
    }

    function _isTabletFullscreenNow() {
        return Profile.activeProfile === "tablet" && Profile.tabletDisplayMode === "fullscreen";
    }

    function _syncTabletLayoutStyle() {
        if (!_isTabletDeviceNow()) return;
        CompositorAdapter.setTabletGaplessStyle(_isTabletFullscreenNow());
    }

    function _unfullscreenActiveOnWindowed() {
        if (!_isTabletDeviceNow()) return;
        const win = CompositorAdapter.activeToplevel;
        if (!win || !win.address) return;
        if (win.fullscreen === true || win.maximized === true) {
            CompositorAdapter.setMaximized(String(win.address), false);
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

    function _clearPendingMaximizeVerify() {
        _verifyMaximizeTimer.stop();
        _pendingMaximizeVerify = ({});
    }

    function _dropPendingMaximize(address) {
        const addr = String(address || "");
        if (!addr || !_pendingMaximizeVerify || !_pendingMaximizeVerify[addr]) return;
        const next = Object.assign({}, _pendingMaximizeVerify);
        delete next[addr];
        _pendingMaximizeVerify = next;
    }

    function _verifyPendingMaximizes() {
        const pending = _pendingMaximizeVerify || ({});
        _pendingMaximizeVerify = ({});
        if (!root.active) return;
        const addrs = Object.keys(pending);
        const patterns = _floatingPatterns();
        for (let i = 0; i < addrs.length; i++) {
            const addr = addrs[i];
            if (!pending[addr]) continue;
            if (windowModeFor(addr) !== "maximized") continue;
            if (Policy.isInSplit(policyState, addr)) continue;
            if (Stash.isStashed(stashState, addr)) continue;
            const win = _findToplevel(addr);
            if (!win) continue;
            if (Policy.isExemptFromAutoMaximize(win, patterns)) continue;
            if (win.fullscreen === true) continue;
            CompositorAdapter.setMaximized(addr, true);
        }
    }

    function reset() {
        _clearPendingMaximizeVerify();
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
        if (Config.tablet && Config.tablet.floatingClassPatterns && typeof Config.tablet.floatingClassPatterns !== "string" && typeof Config.tablet.floatingClassPatterns.length === "number") {
            return _toList(Config.tablet.floatingClassPatterns);
        }
        return Policy.DEFAULT_FLOATING_PATTERNS;
    }

    function _splitPresets() {
        if (Config.tablet && Config.tablet.split && Config.tablet.split.presets && typeof Config.tablet.split.presets !== "string" && typeof Config.tablet.split.presets.length === "number") {
            const list = _toList(Config.tablet.split.presets);
            if (list.length > 0) return list;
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
        const wins = _toList(CompositorAdapter.toplevels);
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
        const list = _toList(commands);
        for (let i = 0; i < list.length; i++) {
            const cmd = list[i];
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
            const addr = String(toplevel.address);
            CompositorAdapter.setMaximized(addr, true);
            windowModeChanged(addr, "maximized");
            const nextPending = Object.assign({}, _pendingMaximizeVerify);
            nextPending[addr] = true;
            _pendingMaximizeVerify = nextPending;
            _verifyMaximizeTimer.restart();
        } else if (decision.reason === "joined-split-pair") {
            const pair = policyState ? policyState.splitPair : null;
            if (pair && pair.primary && pair.secondary) {
                const priWin = _findToplevel(pair.primary);
                const secWin = _findToplevel(pair.secondary);
                if (priWin && secWin
                        && typeof priWin.workspaceId === "number" && priWin.workspaceId > 0
                        && secWin.workspaceId !== priWin.workspaceId) {
                    CompositorAdapter.moveToplevelToWorkspace(pair.secondary, priWin.workspaceId, true);
                }
                const r = Policy.normalizeSplitRatio(pair.splitRatio);
                const comp = Policy.normalizeComplementRatio(r);
                CompositorAdapter.setSplitRatio(pair.primary, r);
                CompositorAdapter.setSplitRatio(pair.secondary, comp);
                windowModeChanged(pair.secondary, "split-secondary");
                splitChanged(pair);
            }
        }
        return decision;
    }

    function handleToplevelClosed(address) {
        const addr = String(address || "");
        _dropPendingMaximize(addr);
        const prevSplit = policyState ? policyState.splitPair : null;
        let candidateSurvivor = "";
        if (prevSplit && (prevSplit.primary === addr || prevSplit.secondary === addr)) {
            const other = (prevSplit.primary === addr) ? prevSplit.secondary : prevSplit.primary;
            if (other && other !== addr) {
                candidateSurvivor = String(other);
            }
        }
        const shouldMaximizeSurvivor = !!(Profile.isTabletFullscreen && candidateSurvivor.length > 0 && _findToplevel(candidateSurvivor) !== null);
        const res = Policy.transitionWindowClosed(policyState, addr, shouldMaximizeSurvivor);
        policyState = res.state;
        if (res.commands.length > 0) {
            _executeCommands(res.commands);
            if (res.survivor) {
                windowModeChanged(res.survivor, "maximized");
            }
        }
        if (prevSplit && !policyState.splitPair) {
            splitChanged(null);
        }
        if (Stash.isStashed(stashState, addr)) {
            stashState = Stash.removeWindow(stashState, addr);
            stashChanged(stashedWindows);
        } else {
            stashState = Stash.removeWindow(stashState, addr);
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
        _dropPendingMaximize(primary);
        let secondary = String(addrB || "");
        if (secondary === primary) {
            secondary = "";
        }
        if (secondary) {
            _dropPendingMaximize(secondary);
            const priWin = _findToplevel(primary);
            const secWin = _findToplevel(secondary);
            if (priWin && secWin
                    && typeof priWin.workspaceId === "number" && priWin.workspaceId > 0
                    && secWin.workspaceId !== priWin.workspaceId) {
                CompositorAdapter.moveToplevelToWorkspace(secondary, priWin.workspaceId, true);
            }
        }
        const preferredRatio = (policyState && policyState.splitPair && policyState.splitPair.splitRatio !== undefined)
            ? policyState.splitPair.splitRatio
            : _defaultSplitRatio();
        const portrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
        const res = Policy.transitionEnterSplit(policyState, primary, secondary, portrait, preferredRatio);
        policyState = res.state;
        _executeCommands(res.commands);
        splitChanged(policyState.splitPair);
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
        _dropPendingMaximize(addr);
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
        _dropPendingMaximize(addr);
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
