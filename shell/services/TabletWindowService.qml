// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../core/TabletWindowPolicy.js" as Policy
import "../core/FreeformStashModel.js" as Stash
import "../core/HomeWorkspaceModel.js" as HomeWorkspaceModel
import "../compositor/ToplevelModel.js" as ToplevelModel

// Android-like default maximized window manager for tablet profile, plus
// 2-split ratio/swap (Feature C) and floating 4-corner snap/stash (Feature D).
// Pure QtObject (zero Quickshell imports) so qmltestrunner tests it directly.
QtObject {
    id: root

    property var policyState: Policy.createState()
    property var stashState: Stash.createStashState()
    property var slideOverService: null
    property var oskAutoService: null
    property var _preOskCornerHeights: ({})
    property bool active: Profile.isTabletFullscreen && Profile.defaultWindowMode === "maximized"
    property var _pendingMaximizeVerify: ({})
    property var _gameUpgradeDispatched: ({})
    property Timer _verifyMaximizeTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: root._verifyPendingMaximizes()
    }

    readonly property var splitPair: policyState ? policyState.splitPair : null
    readonly property bool isSplitActive: !!(splitPair && splitPair.primary)
    readonly property bool isSplitActiveOnCurrentWorkspace: {
        const pair = splitPair;
        if (!pair || !pair.primary) return false;
        const ws = CompositorAdapter.activeWorkspace;
        if (!ws || typeof ws.id !== "number") return false;
        const activeWsId = ws.id;
        const priWin = _findToplevel(pair.primary);
        if (!priWin || priWin.workspaceId !== activeWsId) return false;
        if (pair.secondary && String(pair.secondary).length > 0) {
            const secWin = _findToplevel(pair.secondary);
            if (!secWin || secWin.workspaceId !== activeWsId) return false;
        }
        return true;
    }
    readonly property bool isAwaitingSplitPartner: Policy.isAwaitingSplitPartner(policyState)
    readonly property bool isSplitPaired: Policy.isSplitPaired(policyState)
    readonly property real splitRatio: (splitPair && splitPair.splitRatio !== undefined) ? splitPair.splitRatio : 0.5
    readonly property string splitRatioLabel: Policy.formatSplitRatioLabel(splitRatio)
    readonly property var splitPresets: _splitPresets()

    readonly property var stashedWindows: (stashState && stashState.stashed) ? ListUtil.toArray(stashState.stashed) : []
    readonly property int stashedCount: stashedWindows.length
    readonly property string stashEdge: (Config.tablet && Config.tablet.freeform && Config.tablet.freeform.stashEdge === "left")
        ? "left"
        : "right"
    readonly property int snapMargin: (Config.tablet && Config.tablet.freeform && typeof Config.tablet.freeform.snapMargin === "number")
        ? Config.tablet.freeform.snapMargin
        : Stash.DEFAULT_SNAP_MARGIN
    readonly property int configuredOskInsetPx: (Config.tablet && Config.tablet.osk && typeof Config.tablet.osk.insetPx === "number" && Config.tablet.osk.insetPx >= 0)
        ? Math.round(Config.tablet.osk.insetPx)
        : Stash.DEFAULT_OSK_INSET_PX
    readonly property int oskInsetPx: (oskAutoService && (oskAutoService.effectiveFocused || oskAutoService.oskVisible) && !Profile.hardwareInputAttached)
        ? configuredOskInsetPx
        : 0

    signal windowModeChanged(string address, string mode)
    signal splitChanged(var pair)
    signal stashChanged(var stashed)
    signal snapPreviewRequested(string zone, real ratio)

    property string _lastViewportKey: ""

    Component.onCompleted: {
        const vp = _viewportSize();
        _lastViewportKey = vp.width + "x" + vp.height;
        _syncTabletLayoutStyle();
    }

    onOskInsetPxChanged: relayoutForOrientation()

    property Connections _oskConn: Connections {
        target: root.oskAutoService
        ignoreUnknownSignals: true
        function onEffectiveFocusedChanged() {
            root.relayoutForOrientation();
        }
        function onOskVisibleChanged() {
            root.relayoutForOrientation();
        }
    }

    property Connections _compConn: Connections {
        target: CompositorAdapter
        function onAdapterReady(backendName) {
            const vp = root._viewportSize();
            root._lastViewportKey = vp.width + "x" + vp.height;
            root._syncTabletLayoutStyle();
        }
        function onConfigReloaded() {
            root._syncTabletLayoutStyle();
        }
        function onFocusedMonitorChanged() {
            root._handleViewportMaybeChanged();
        }
        function onStateUpdated() {
            root._handleViewportMaybeChanged();
        }
        function onToplevelsChanged() {
            root._upgradeGameWindowsToTrueFullscreen();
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
        function onIsPortraitChanged() {
            const vp = root._viewportSize();
            root._lastViewportKey = vp.width + "x" + vp.height;
            root.relayoutForOrientation();
        }
        function onActiveProfileChanged() {
            if (Profile.activeProfile !== "tablet") {
                root._clearPendingMaximizeVerify();
                root._cleanupTransientState();
                root._unmaximizeAllOnWindowed();
                if (root.slideOverService && typeof root.slideOverService.detachAll === "function") {
                    root.slideOverService.detachAll();
                }
            } else if (root._isTabletFullscreenNow()) {
                root._remaximizeAllInPlace();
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
                root._unmaximizeAllOnWindowed();
            } else {
                root._remaximizeAllInPlace();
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

    function _unmaximizeAllOnWindowed() {
        if (!_isTabletDeviceNow()) return;
        const wins = ListUtil.toArray(CompositorAdapter.toplevels);
        const nextModes = Object.assign({}, policyState ? policyState.modes : {});
        let modesChanged = false;
        for (let i = 0; i < wins.length; i++) {
            const w = wins[i];
            if (!w || !w.address) continue;
            if (ToplevelModel.isSpecialWorkspace(w)) continue;
            const addr = String(w.address);
            const trackedMax = (nextModes[addr] === "maximized");
            if (w.trueFullscreen === true && !(trackedMax && _wantsTrueFullscreen(w))) continue;
            if (trackedMax || w.maximized === true) {
                _dropGameUpgradeDispatched(addr);
                CompositorAdapter.setMaximized(addr, false, false);
                if (trackedMax) {
                    delete nextModes[addr];
                    modesChanged = true;
                }
            }
        }
        if (modesChanged) {
            policyState = {
                modes: nextModes,
                splitPair: policyState ? policyState.splitPair : null
            };
        }
    }

    function _remaximizeAllInPlace() {
        if (!_isTabletDeviceNow() || !_isTabletFullscreenNow()) return;
        const cfgDefaultMode = String((Config.tablet && Config.tablet.defaultWindowMode) || "maximized");
        if (cfgDefaultMode !== "maximized") return;
        const wins = ListUtil.toArray(CompositorAdapter.toplevels);
        const patterns = _floatingPatterns();
        const prevModes = policyState ? policyState.modes : {};
        const nextModes = Object.assign({}, prevModes);
        const prevActive = CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.address || "") : "";
        const prevWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1;
        let modesChanged = false;
        let touched = false;
        for (let i = 0; i < wins.length; i++) {
            const w = wins[i];
            if (!w || !w.address) continue;
            if (ToplevelModel.isSpecialWorkspace(w)) continue;
            if (w.floating === true) continue;
            if (w.trueFullscreen === true) continue;
            const addr = String(w.address);
            if (Policy.isInSplit(policyState, addr)) continue;
            if (Stash.isStashed(stashState, addr)) continue;
            if (slideOverService && typeof slideOverService.hasAddress === "function" && slideOverService.hasAddress(addr)) continue;
            if (Policy.isExemptFromAutoMaximize(w, patterns)) continue;
            if (nextModes[addr] !== "maximized") {
                nextModes[addr] = "maximized";
                modesChanged = true;
            }
            const wantTrueFs = _wantsTrueFullscreen(w);
            if (w.maximized !== true || (wantTrueFs && w.trueFullscreen !== true)) {
                CompositorAdapter.setMaximized(addr, true, wantTrueFs);
                touched = true;
            }
        }
        if (modesChanged) {
            policyState = {
                modes: nextModes,
                splitPair: policyState ? policyState.splitPair : null
            };
        }
        if (touched && prevWsId > 0) {
            CompositorAdapter.focusWorkspace(prevWsId, true);
        }
        if (touched && prevActive) {
            CompositorAdapter.focusToplevel(prevActive);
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

    function _gameModeEnabled() {
        return !Config.tablet || !Config.tablet.gameMode || Config.tablet.gameMode.enable !== false;
    }

    function _wantsTrueFullscreen(win) {
        return Policy.wantsTrueFullscreen(win, {
            isTabletFullscreen: Profile.isTabletFullscreen,
            gameModeEnabled: _gameModeEnabled()
        });
    }

    function _clearPendingMaximizeVerify() {
        _verifyMaximizeTimer.stop();
        _pendingMaximizeVerify = ({});
        _gameUpgradeDispatched = ({});
    }

    function _dropPendingMaximize(address) {
        const addr = String(address || "");
        if (!addr || !_pendingMaximizeVerify || !_pendingMaximizeVerify[addr]) return;
        const next = Object.assign({}, _pendingMaximizeVerify);
        delete next[addr];
        _pendingMaximizeVerify = next;
    }

    function _dropGameUpgradeDispatched(address) {
        const addr = String(address || "");
        if (!addr || !_gameUpgradeDispatched || !_gameUpgradeDispatched[addr]) return;
        const next = Object.assign({}, _gameUpgradeDispatched);
        delete next[addr];
        _gameUpgradeDispatched = next;
    }

    function _upgradeGameWindowsToTrueFullscreen() {
        if (!root.active) return;
        const wins = ListUtil.toArray(CompositorAdapter.toplevels);
        const patterns = _floatingPatterns();
        for (let i = 0; i < wins.length; i++) {
            const win = wins[i];
            if (!win || !win.address) continue;
            const addr = String(win.address);
            if (!_wantsTrueFullscreen(win)) {
                _dropGameUpgradeDispatched(addr);
                continue;
            }
            if (_pendingMaximizeVerify && _pendingMaximizeVerify[addr]) continue;
            if (!policyState || !policyState.modes || policyState.modes[addr] !== "maximized") continue;
            if (Policy.isInSplit(policyState, addr)) continue;
            if (Stash.isStashed(stashState, addr)) continue;
            if (slideOverService && typeof slideOverService.hasAddress === "function" && slideOverService.hasAddress(addr)) continue;
            if (ToplevelModel.isSpecialWorkspace(win)) continue;
            if (win.floating === true) continue;
            if (Policy.isExemptFromAutoMaximize(win, patterns)) continue;
            if (win.trueFullscreen === true) continue;
            if (win.maximized !== true && win.fullscreen !== true) continue;
            if (_gameUpgradeDispatched && _gameUpgradeDispatched[addr]) continue;
            const nextDispatched = Object.assign({}, _gameUpgradeDispatched);
            nextDispatched[addr] = true;
            _gameUpgradeDispatched = nextDispatched;
            CompositorAdapter.setMaximized(addr, true, true);
        }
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
            const wantTrueFs = _wantsTrueFullscreen(win);
            if (wantTrueFs) {
                if (win.trueFullscreen === true) continue;
            } else {
                if (win.fullscreen === true) continue;
            }
            CompositorAdapter.setMaximized(addr, true, wantTrueFs);
        }
    }

    function reset() {
        _clearPendingMaximizeVerify();
        _preOskCornerHeights = ({});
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

    function isWindowInSplit(address) {
        const addr = String(address || "");
        return addr.length > 0 && Policy.isInSplit(policyState, addr);
    }

    function isStashed(address) {
        const addr = String(address || "");
        return addr.length > 0 && Stash.isStashed(stashState, addr);
    }

    function removeFromSplit(address) {
        const addr = String(address || "");
        if (!addr || !Policy.isInSplit(policyState, addr)) return false;
        const prevSplit = policyState.splitPair;
        const other = (prevSplit.primary === addr) ? prevSplit.secondary : prevSplit.primary;
        const survivor = (other && other !== addr && _findToplevel(other) !== null) ? String(other) : "";
        const nextModes = Object.assign({}, policyState.modes);
        delete nextModes[addr];
        if (survivor && Profile.isTabletFullscreen) {
            nextModes[survivor] = "maximized";
        }
        policyState = {
            modes: nextModes,
            splitPair: null
        };
        splitChanged(null);
        if (survivor && Profile.isTabletFullscreen) {
            const survivorWin = _findToplevel(survivor);
            _dropGameUpgradeDispatched(survivor);
            CompositorAdapter.setFloating(survivor, false);
            CompositorAdapter.setMaximized(survivor, true, _wantsTrueFullscreen(survivorWin));
            windowModeChanged(survivor, "maximized");
        }
        return true;
    }

    function _detachFromSlideOverIfNeeded(address) {
        const addr = String(address || "");
        if (!addr || !slideOverService) return false;
        if (typeof slideOverService.hasAddress !== "function" || !slideOverService.hasAddress(addr)) return false;
        if (typeof slideOverService.detachForTransition !== "function") return false;
        return slideOverService.detachForTransition(addr);
    }

    function stashedAddressMap() {
        return Stash.stashedAddressMap(stashState);
    }

    function _floatingPatterns() {
        if (Config.tablet && ListUtil.isListLike(Config.tablet.floatingClassPatterns)) {
            return ListUtil.toArray(Config.tablet.floatingClassPatterns);
        }
        return Policy.DEFAULT_FLOATING_PATTERNS;
    }

    function _splitPresets() {
        if (Config.tablet && Config.tablet.split && ListUtil.isListLike(Config.tablet.split.presets)) {
            const list = ListUtil.toArray(Config.tablet.split.presets);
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
        const wins = ListUtil.toArray(CompositorAdapter.toplevels);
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
        const rect = CompositorAdapter.logicalMonitorRect(mon);
        let w = rect.width > 0 ? rect.width : 1600;
        let h = rect.height > 0 ? rect.height : 1068;
        if (Profile.isPortrait && w > h) {
            const tmp = w;
            w = h;
            h = tmp;
        }
        return { width: w, height: h };
    }

    function _effectiveTopReservePx() {
        if (!Profile.isTabletFullscreen) return Profile.barHeight;
        const alwaysVis = !!(Config.bar && Config.bar.tabletAlwaysVisible === true);
        const reserve = !Config.bar || Config.bar.tabletReserveSpace !== false;
        return (alwaysVis && reserve) ? Profile.barHeight : 0;
    }

    function _usableViewportSize() {
        const vp = _viewportSize();
        const topBarH = _effectiveTopReservePx();
        const navBarH = Profile.navBarHeight;
        return {
            width: vp.width,
            height: Math.max(200, vp.height - topBarH - navBarH),
            topBarH: topBarH,
            navBarH: navBarH
        };
    }

    function _handleViewportMaybeChanged() {
        const vp = _viewportSize();
        const key = vp.width + "x" + vp.height;
        if (key === _lastViewportKey) return;
        _lastViewportKey = key;
        relayoutForOrientation();
    }

    function relayoutForOrientation() {
        const vp = _viewportSize();
        const usable = _usableViewportSize();
        const portrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);

        if (isSplitPaired && policyState && policyState.splitPair) {
            const orientRes = Policy.transitionUpdateSplitOrientation(policyState, portrait);
            policyState = orientRes.state;
            const pair = policyState.splitPair;
            if (orientRes.changed) {
                CompositorAdapter.stackSplit(pair.primary, pair.secondary, orientRes.orientation);
            }
            const r = Policy.normalizeSplitRatio(pair.splitRatio);
            const comp = Policy.normalizeComplementRatio(r);
            CompositorAdapter.setSplitRatio(pair.primary, r, orientRes.orientation, usable.width, usable.height, false);
            CompositorAdapter.setSplitRatio(pair.secondary, comp, orientRes.orientation, usable.width, usable.height, true);
            splitChanged(pair);
        } else if (isAwaitingSplitPartner && policyState && policyState.splitPair) {
            const waitRes = Policy.transitionUpdateSplitOrientation(policyState, portrait);
            if (waitRes.changed) {
                policyState = waitRes.state;
                splitChanged(policyState.splitPair);
            }
        }

        const corners = (stashState && stashState.cornerByAddress) ? stashState.cornerByAddress : {};
        const addrs = Object.keys(corners);
        const nextPreOsk = Object.assign({}, _preOskCornerHeights || {});
        let preOskChanged = false;
        for (let i = 0; i < addrs.length; i++) {
            const addr = addrs[i];
            if (!addr || !corners[addr]) continue;
            if (Stash.isStashed(stashState, addr)) continue;
            if (slideOverService && typeof slideOverService.hasAddress === "function" && slideOverService.hasAddress(addr)) continue;
            const win = _findToplevel(addr);
            if (!win || !win.floating) continue;
            const winW = (typeof win.width === "number" && win.width > 0) ? win.width : 0;
            let winH = (typeof win.height === "number" && win.height > 0) ? win.height : 0;
            if (oskInsetPx > 0) {
                if (nextPreOsk[addr] === undefined && winH > 0) {
                    nextPreOsk[addr] = winH;
                    preOskChanged = true;
                }
            } else if (nextPreOsk[addr] !== undefined) {
                winH = nextPreOsk[addr];
                delete nextPreOsk[addr];
                preOskChanged = true;
            }
            const rect = Stash.computeCornerRect(corners[addr], vp.width, vp.height, usable.topBarH, usable.navBarH, winW, winH, snapMargin, oskInsetPx);
            CompositorAdapter.moveResizeFloating(addr, rect.x, rect.y, rect.width, rect.height);
        }
        if (preOskChanged) {
            _preOskCornerHeights = nextPreOsk;
        }
    }

    function _executeCommands(commands) {
        const list = ListUtil.toArray(commands);
        const usable = _usableViewportSize();
        const curOrient = (policyState && policyState.splitPair && policyState.splitPair.orientation)
            ? String(policyState.splitPair.orientation)
            : Policy.splitOrientation(Profile.isPortrait || CompositorAdapter.isPortrait(null));
        for (let i = 0; i < list.length; i++) {
            const cmd = list[i];
            if (!cmd) continue;
            if (cmd.type === "maximize" && cmd.address) {
                const maxWin = _findToplevel(cmd.address);
                _dropGameUpgradeDispatched(cmd.address);
                CompositorAdapter.setMaximized(cmd.address, true, _wantsTrueFullscreen(maxWin));
            } else if (cmd.type === "unmaximizeIfMaximized" && cmd.address) {
                _dropGameUpgradeDispatched(cmd.address);
                CompositorAdapter.setMaximized(cmd.address, false, false);
            } else if (cmd.type === "unfloatIfFloating" && cmd.address) {
                CompositorAdapter.setFloating(cmd.address, false);
            } else if (cmd.type === "floatIfTiled" && cmd.address) {
                CompositorAdapter.setFloating(cmd.address, true);
            } else if (cmd.type === "snap" && cmd.address) {
                CompositorAdapter.snapToplevel(cmd.address, cmd.edge || "left");
            } else if (cmd.type === "splitRatio" && cmd.address) {
                const isSec = !!(policyState && policyState.splitPair && policyState.splitPair.secondary
                    && String(cmd.address) === String(policyState.splitPair.secondary));
                CompositorAdapter.setSplitRatio(cmd.address, cmd.ratio, curOrient, usable.width, usable.height, isSec);
            } else if (cmd.type === "swapSplit" && cmd.primary) {
                CompositorAdapter.swapSplit(cmd.primary, cmd.secondary || "", cmd.orientation || curOrient);
            }
        }
    }

    function handleToplevelOpened(toplevel) {
        const decision = Policy.evaluateOpened(policyState, toplevel, {
            isTablet: Profile.isTablet,
            isTabletFullscreen: Profile.isTabletFullscreen,
            defaultWindowMode: Profile.defaultWindowMode,
            floatingClassPatterns: _floatingPatterns(),
            gameModeEnabled: _gameModeEnabled()
        });
        policyState = decision.state;
        if (decision.action === "maximize" && toplevel && toplevel.address) {
            const addr = String(toplevel.address);
            CompositorAdapter.setMaximized(addr, true, _wantsTrueFullscreen(toplevel));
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
                const portrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
                const orient = Policy.splitOrientation(portrait);
                const orientRes = Policy.transitionUpdateSplitOrientation(policyState, portrait);
                policyState = orientRes.state;
                const activePair = policyState.splitPair;
                if (portrait) {
                    CompositorAdapter.stackSplit(activePair.primary, activePair.secondary, "vertical");
                }
                const usable = _usableViewportSize();
                const r = Policy.normalizeSplitRatio(activePair.splitRatio);
                const comp = Policy.normalizeComplementRatio(r);
                CompositorAdapter.setSplitRatio(activePair.primary, r, orient, usable.width, usable.height, false);
                CompositorAdapter.setSplitRatio(activePair.secondary, comp, orient, usable.width, usable.height, true);
                windowModeChanged(activePair.secondary, "split-secondary");
                splitChanged(activePair);
            }
        }
        return decision;
    }

    function handleToplevelClosed(address) {
        const addr = String(address || "");
        _dropPendingMaximize(addr);
        _dropGameUpgradeDispatched(addr);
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
        if (_preOskCornerHeights && _preOskCornerHeights[addr] !== undefined) {
            const nextPre = Object.assign({}, _preOskCornerHeights);
            delete nextPre[addr];
            _preOskCornerHeights = nextPre;
        }
    }

    function maximize(address) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return false;
        if (isStashed(addr)) {
            unstashWindow(addr, { focus: false });
        }
        _detachFromSlideOverIfNeeded(addr);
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
        if (isStashed(primary)) {
            unstashWindow(primary, { focus: false });
        }
        _detachFromSlideOverIfNeeded(primary);
        if (secondary) {
            _dropPendingMaximize(secondary);
            if (isStashed(secondary)) {
                unstashWindow(secondary, { focus: false });
            }
            _detachFromSlideOverIfNeeded(secondary);
        }

        const prevPair = policyState ? policyState.splitPair : null;
        const priWin = _findToplevel(primary);
        const secWin = secondary ? _findToplevel(secondary) : null;
        const splitWsId = (priWin && typeof priWin.workspaceId === "number" && priWin.workspaceId > 0)
            ? priWin.workspaceId
            : -1;
        const homeWsId = (Config.tablet && typeof Config.tablet.homeWorkspaceId === "number")
            ? Config.tablet.homeWorkspaceId
            : 1;
        const evictedAddrs = [];
        if (prevPair && splitWsId > 0) {
            const prevPanes = [String(prevPair.primary || ""), String(prevPair.secondary || "")];
            const usedExcludes = [homeWsId, splitWsId];
            for (let p = 0; p < prevPanes.length; p++) {
                const oldAddr = prevPanes[p];
                if (!oldAddr || oldAddr === primary || oldAddr === secondary) continue;
                evictedAddrs.push(oldAddr);
                const oldWin = _findToplevel(oldAddr);
                if (oldWin && oldWin.workspaceId === splitWsId && !ToplevelModel.isSpecialWorkspace(oldWin)) {
                    const freeWs = HomeWorkspaceModel.findLowestFreeWorkspace(CompositorAdapter.toplevels, usedExcludes);
                    usedExcludes.push(freeWs);
                    CompositorAdapter.moveToplevelToWorkspace(oldAddr, freeWs, true);
                }
            }
        }
        if (secondary && priWin && secWin && splitWsId > 0 && secWin.workspaceId !== splitWsId) {
            CompositorAdapter.moveToplevelToWorkspace(secondary, splitWsId, true);
        }

        const preferredRatio = (policyState && policyState.splitPair && policyState.splitPair.splitRatio !== undefined)
            ? policyState.splitPair.splitRatio
            : _defaultSplitRatio();
        const portrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
        const res = Policy.transitionEnterSplit(policyState, primary, secondary, portrait, preferredRatio);
        if (evictedAddrs.length > 0 && res.state && res.state.modes) {
            for (let e = 0; e < evictedAddrs.length; e++) {
                delete res.state.modes[evictedAddrs[e]];
            }
        }
        policyState = res.state;
        if (portrait && secondary) {
            const preRatioCmds = [];
            const ratioCmds = [];
            const allCmds = ListUtil.toArray(res.commands);
            for (let c = 0; c < allCmds.length; c++) {
                if (allCmds[c] && allCmds[c].type === "splitRatio") ratioCmds.push(allCmds[c]);
                else preRatioCmds.push(allCmds[c]);
            }
            _executeCommands(preRatioCmds);
            CompositorAdapter.stackSplit(primary, secondary, "vertical");
            _executeCommands(ratioCmds);
        } else {
            _executeCommands(res.commands);
        }
        splitChanged(policyState.splitPair);
        windowModeChanged(primary, "split-primary");
        if (secondary) {
            windowModeChanged(secondary, "split-secondary");
        }
        return true;
    }

    function pairSplitSecondary(secondaryAddress) {
        if (!isAwaitingSplitPartner || !splitPair || !splitPair.primary) return false;
        const primary = String(splitPair.primary);
        const sec = String(secondaryAddress || "");
        if (!sec || sec === primary) return false;
        return enterSplit(primary, sec);
    }

    function cancelSplitPairing() {
        if (!isAwaitingSplitPartner || !splitPair || !splitPair.primary) return false;
        const primary = String(splitPair.primary);
        const autoMax = !!(Profile.isTabletFullscreen && _findToplevel(primary) !== null);
        const res = Policy.transitionCancelSplitPairing(policyState, autoMax);
        policyState = res.state;
        if (res.commands.length > 0) {
            _executeCommands(res.commands);
            windowModeChanged(primary, "maximized");
        }
        splitChanged(null);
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
        if (isStashed(addr)) {
            unstashWindow(addr, { focus: false });
        }
        const wasInSlideOver = _detachFromSlideOverIfNeeded(addr);
        if (wasInSlideOver) {
            const resSo = Policy.transitionEnterFreeform(policyState, addr);
            policyState = resSo.state;
            _executeCommands(resSo.commands);
            CompositorAdapter.setPinned(addr, false);
            const vp = _viewportSize();
            const usable = _usableViewportSize();
            const rect = Stash.computeDefaultFreeformRect(vp.width, vp.height, usable.topBarH, usable.navBarH, snapMargin);
            CompositorAdapter.moveResizeFloating(addr, rect.x, rect.y, rect.width, rect.height);
            CompositorAdapter.focusToplevel(addr);
            snapPreviewRequested("freeform", 0.5);
            windowModeChanged(addr, "freeform");
            splitChanged(policyState.splitPair);
            return true;
        }
        const win = _findToplevel(addr);
        const currentlyFloating = !!(win && win.floating);
        const wasMaximized = !!(win && (win.maximized || win.fullscreen)) || windowModeFor(addr) === "maximized";
        const prevW = win ? Number(win.width || 0) : 0;
        const prevH = win ? Number(win.height || 0) : 0;
        const res = Policy.transitionToggleFreeform(policyState, addr, currentlyFloating);
        policyState = res.state;
        _executeCommands(res.commands);
        if (res.mode === "freeform") {
            const vp2 = _viewportSize();
            const usable2 = _usableViewportSize();
            if (Stash.shouldApplyDefaultFreeformRect(prevW, prevH, usable2.width, usable2.height, wasMaximized)) {
                const defaultRect = Stash.computeDefaultFreeformRect(vp2.width, vp2.height, usable2.topBarH, usable2.navBarH, snapMargin);
                CompositorAdapter.moveResizeFloating(addr, defaultRect.x, defaultRect.y, defaultRect.width, defaultRect.height);
                snapPreviewRequested("freeform", 0.5);
            }
        }
        windowModeChanged(addr, res.mode);
        splitChanged(policyState.splitPair);
        return true;
    }

    function snapCorner(address, cornerSpec) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return null;
        const win = _findToplevel(addr);
        if (!win || !win.floating) {
            _dropGameUpgradeDispatched(addr);
            CompositorAdapter.setMaximized(addr, false, false);
            CompositorAdapter.setFloating(addr, true);
        }
        const curCorner = (stashState && stashState.cornerByAddress) ? (stashState.cornerByAddress[addr] || "") : "";
        const spec = String(cornerSpec || "next").trim().toLowerCase();
        const targetCorner = (spec === "" || spec === "next")
            ? Stash.nextCorner(curCorner)
            : Stash.normalizeCorner(spec);

        const vp = _viewportSize();
        const topBarH = _effectiveTopReservePx();
        const navBarH = Profile.navBarHeight;
        const winW = (win && typeof win.width === "number" && win.width > 0) ? win.width : 0;
        const winH = (win && typeof win.height === "number" && win.height > 0) ? win.height : 0;
        if (oskInsetPx === 0 && _preOskCornerHeights && _preOskCornerHeights[addr] !== undefined) {
            const nextPre = Object.assign({}, _preOskCornerHeights);
            delete nextPre[addr];
            _preOskCornerHeights = nextPre;
        }

        const rect = Stash.computeCornerRect(targetCorner, vp.width, vp.height, topBarH, navBarH, winW, winH, snapMargin, oskInsetPx);
        CompositorAdapter.moveResizeFloating(addr, rect.x, rect.y, rect.width, rect.height);
        stashState = Stash.setWindowCorner(stashState, addr, rect.corner);
        return rect;
    }

    function stashWindow(address) {
        const addr = String(address || (CompositorAdapter.activeToplevel ? CompositorAdapter.activeToplevel.address : ""));
        if (!addr) return false;
        _dropPendingMaximize(addr);
        _detachFromSlideOverIfNeeded(addr);
        if (isWindowInSplit(addr)) {
            removeFromSplit(addr);
        }
        const win = _findToplevel(addr);
        if (!win || !win.floating) {
            _dropGameUpgradeDispatched(addr);
            CompositorAdapter.setMaximized(addr, false, false);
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

    function unstashWindow(address, options) {
        const res = Stash.unstashWindow(stashState, address);
        if (!res.entry) return false;
        stashState = res.state;
        const shouldFocus = !(options && options.focus === false);
        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : res.entry.workspaceId;
        CompositorAdapter.stashFloating(res.entry.address, false, activeWsId, shouldFocus ? res.entry.rect : null, !shouldFocus);
        stashChanged(stashedWindows);
        return true;
    }
}
