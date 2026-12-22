// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../core/SlideOverModel.js" as Model

// iPadOS-style Slide Over floating side app drawer service (Feature H).
// Pure QtObject (zero Quickshell imports) so qmltestrunner tests it directly.
QtObject {
    id: root

    property var tabletWindowService: null
    property var oskAutoService: null

    readonly property bool enabled: !Config.tablet || !Config.tablet.slideOver || Config.tablet.slideOver.enable !== false
    readonly property string configuredEdge: (Config.tablet && Config.tablet.slideOver && Config.tablet.slideOver.edge === "left")
        ? "left"
        : "right"
    readonly property real widthRatio: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.widthRatio === "number")
        ? Config.tablet.slideOver.widthRatio
        : Model.DEFAULT_WIDTH_RATIO
    readonly property int minWidth: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.minWidth === "number")
        ? Config.tablet.slideOver.minWidth
        : Model.DEFAULT_MIN_WIDTH
    readonly property int maxWidth: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.maxWidth === "number")
        ? Config.tablet.slideOver.maxWidth
        : Model.DEFAULT_MAX_WIDTH
    readonly property int drawerMargin: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.margin === "number")
        ? Config.tablet.slideOver.margin
        : Model.DEFAULT_MARGIN
    property var topBarInsetOverride: undefined
    readonly property int defaultTopInset: {
        if (!Profile.isTabletFullscreen) return Profile.barHeight;
        const alwaysVis = !!(Config.bar && Config.bar.tabletAlwaysVisible === true);
        const reserve = !Config.bar || Config.bar.tabletReserveSpace !== false;
        return (alwaysVis && reserve) ? Profile.barHeight : 0;
    }
    readonly property int effectiveTopInset: (typeof topBarInsetOverride === "number" && isFinite(topBarInsetOverride) && topBarInsetOverride >= 0)
        ? Math.round(topBarInsetOverride)
        : defaultTopInset
    readonly property int configuredOskInsetPx: (Config.tablet && Config.tablet.osk && typeof Config.tablet.osk.insetPx === "number" && Config.tablet.osk.insetPx >= 0)
        ? Math.round(Config.tablet.osk.insetPx)
        : Model.DEFAULT_OSK_INSET_PX
    readonly property int oskInsetPx: (oskAutoService && (oskAutoService.effectiveFocused || oskAutoService.oskVisible) && !Profile.hardwareInputAttached)
        ? configuredOskInsetPx
        : 0
    readonly property int showToggleDebounceMs: 250

    property var _state: Model.createState(configuredEdge)
    property string _lastAppliedGeomKey: ""
    property double _lastShowMs: 0

    readonly property var stack: (_state && ListUtil.isListLike(_state.stack)) ? ListUtil.toArray(_state.stack) : []
    readonly property int stackCount: stack.length
    readonly property int activeIndex: (_state && typeof _state.activeIndex === "number") ? _state.activeIndex : -1
    readonly property string activeAddress: Model.activeAddress(_state)
    readonly property bool visible: !!(_state && _state.visible && activeAddress.length > 0)
    readonly property string edge: (_state && _state.edge === "left") ? "left" : "right"
    readonly property var drawerRect: computeCurrentRect()

    signal slideOverChanged()
    signal windowDetached(string address)

    onEffectiveTopInsetChanged: _relayoutIfVisible()
    onOskInsetPxChanged: _relayoutIfVisible()

    property Connections _oskConn: Connections {
        target: root.oskAutoService
        ignoreUnknownSignals: true
        function onEffectiveFocusedChanged() {
            root._relayoutIfVisible();
        }
        function onOskVisibleChanged() {
            root._relayoutIfVisible();
        }
    }

    property Connections _profileConn: Connections {
        target: Profile
        function onIsPortraitChanged() {
            root._relayoutIfVisible();
        }
    }

    property Connections _compConn: Connections {
        target: CompositorAdapter
        function onFocusedMonitorChanged() {
            root._relayoutIfVisible();
        }
        function onStateUpdated() {
            root._relayoutIfVisible();
        }
        function onToplevelClosed(address) {
            root._handleToplevelClosed(address);
        }
    }

    function reset() {
        _lastAppliedGeomKey = "";
        _lastShowMs = 0;
        _state = Model.createState(configuredEdge);
        slideOverChanged();
    }

    function hasAddress(address) {
        return Model.hasAddress(_state, address);
    }

    function _viewportSize() {
        const mon = CompositorAdapter.focusedMonitor;
        if (!mon) return { width: 1600, height: 1068, x: 0, y: 0 };
        const rect = CompositorAdapter.logicalMonitorRect(mon);
        let w = rect.width > 0 ? rect.width : 1600;
        let h = rect.height > 0 ? rect.height : 1068;
        if (Profile.isPortrait && w > h) {
            const tmp = w;
            w = h;
            h = tmp;
        }
        return {
            width: w,
            height: h,
            x: rect.x,
            y: rect.y
        };
    }

    function computeCurrentRect() {
        const vp = _viewportSize();
        const rect = Model.computeDrawerRect(edge, vp.width, vp.height, effectiveTopInset, Profile.navBarHeight, {
            widthRatio: widthRatio,
            minWidth: minWidth,
            maxWidth: maxWidth,
            margin: drawerMargin,
            barReserve: Model.DEFAULT_BAR_RESERVE,
            oskInsetPx: oskInsetPx
        }, oskInsetPx);
        if (rect) {
            rect.x += vp.x;
            rect.y += vp.y;
        }
        return rect;
    }

    function _applyDrawerGeometry() {
        if (!visible || !activeAddress) return false;
        const rect = computeCurrentRect();
        if (!rect) return false;
        _lastAppliedGeomKey = activeAddress + ":" + rect.x + "," + rect.y + "," + rect.width + "x" + rect.height;
        CompositorAdapter.moveResizeFloating(activeAddress, rect.x, rect.y, rect.width, rect.height);
        return true;
    }

    function _relayoutIfVisible() {
        if (!visible || !activeAddress) return false;
        const rect = computeCurrentRect();
        if (!rect) return false;
        const key = activeAddress + ":" + rect.x + "," + rect.y + "," + rect.width + "x" + rect.height;
        if (key === _lastAppliedGeomKey) return false;
        _lastAppliedGeomKey = key;
        CompositorAdapter.moveResizeFloating(activeAddress, rect.x, rect.y, rect.width, rect.height);
        slideOverChanged();
        return true;
    }

    function _resolveAddress(address) {
        const explicit = String(address || "");
        if (explicit.length > 0) return explicit;
        if (activeAddress.length > 0) return activeAddress;
        if (CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address) {
            return String(CompositorAdapter.activeToplevel.address);
        }
        return "";
    }

    function _showWindowInDrawer(addr) {
        if (!addr) return;
        const rect = computeCurrentRect();
        CompositorAdapter.setSlideOverHidden(addr, false, 0);
        CompositorAdapter.setMaximized(addr, false);
        CompositorAdapter.setFloating(addr, true);
        CompositorAdapter.setPinned(addr, true);
        _lastAppliedGeomKey = addr + ":" + rect.x + "," + rect.y + "," + rect.width + "x" + rect.height;
        CompositorAdapter.moveResizeFloating(addr, rect.x, rect.y, rect.width, rect.height);
        CompositorAdapter.focusToplevel(addr);
    }

    function _hideWindowFromDrawer(addr) {
        if (!addr) return;
        CompositorAdapter.setSlideOverHidden(addr, true, 0);
    }

    function attach(address) {
        if (!enabled) return false;
        const addr = String(address || (CompositorAdapter.activeToplevel ? (CompositorAdapter.activeToplevel.address || "") : ""));
        if (!addr) return false;

        if (tabletWindowService) {
            if (typeof tabletWindowService.isStashed === "function" && tabletWindowService.isStashed(addr)) {
                tabletWindowService.unstashWindow(addr, { focus: false });
            }
            if (typeof tabletWindowService.isWindowInSplit === "function" && tabletWindowService.isWindowInSplit(addr)) {
                tabletWindowService.removeFromSplit(addr);
            }
        }

        const prevActive = activeAddress;
        const wasVisible = visible;
        const nextState = Model.attachWindow(_state, addr);
        _state = nextState;

        if (wasVisible && prevActive && prevActive !== addr) {
            _hideWindowFromDrawer(prevActive);
        }
        _showWindowInDrawer(addr);
        slideOverChanged();
        return true;
    }

    function detachForTransition(address) {
        const addr = String(address || "");
        if (!addr || !Model.hasAddress(_state, addr)) return false;

        const wasActive = (addr === activeAddress);
        const wasVisible = visible;
        const nextState = Model.detachWindow(_state, addr);
        _state = nextState;
        if (!nextState.visible) {
            _lastAppliedGeomKey = "";
        }

        CompositorAdapter.setSlideOverHidden(addr, false, 0);
        CompositorAdapter.setPinned(addr, false);
        windowDetached(addr);

        if (wasActive && wasVisible && nextState.visible) {
            const replacement = Model.activeAddress(nextState);
            if (replacement) {
                _showWindowInDrawer(replacement);
            }
        }
        slideOverChanged();
        return true;
    }

    function detachAll() {
        const items = stack.slice();
        if (items.length === 0) return 0;
        _lastAppliedGeomKey = "";
        _state = Model.createState(configuredEdge);
        for (let i = 0; i < items.length; i++) {
            const addr = String(items[i] || "");
            if (!addr) continue;
            CompositorAdapter.setSlideOverHidden(addr, false, 0);
            CompositorAdapter.setPinned(addr, false);
            windowDetached(addr);
        }
        slideOverChanged();
        return items.length;
    }

    function detach(address) {
        const addr = _resolveAddress(address);
        if (!addr || !Model.hasAddress(_state, addr)) return false;

        detachForTransition(addr);
        if (tabletWindowService && Profile.isTabletFullscreen) {
            tabletWindowService.maximize(addr);
        } else {
            CompositorAdapter.focusToplevel(addr);
        }
        return true;
    }

    function show(nowMs) {
        if (!enabled || stackCount === 0) return false;
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        _lastShowMs = ts;
        const nextState = Model.setVisible(_state, true);
        _state = nextState;
        const addr = Model.activeAddress(nextState);
        if (addr) {
            _showWindowInDrawer(addr);
        }
        slideOverChanged();
        return true;
    }

    function hide() {
        if (!visible) return false;
        const cur = activeAddress;
        _lastAppliedGeomKey = "";
        _lastShowMs = 0;
        _state = Model.setVisible(_state, false);
        if (cur) {
            _hideWindowFromDrawer(cur);
        }
        slideOverChanged();
        return true;
    }

    function toggle(nowMs) {
        if (!enabled || stackCount === 0) return false;
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        if (visible && _lastShowMs > 0 && (ts - _lastShowMs) >= 0 && (ts - _lastShowMs) < showToggleDebounceMs) {
            return false;
        }
        return visible ? hide() : show(ts);
    }

    function edgeSwipe(edgeName, nowMs) {
        if (!enabled || stackCount === 0) return false;
        const e = String(edgeName || "").trim().toLowerCase();
        if ((e === "left" || e === "right") && e !== edge) {
            return false;
        }
        return toggle(nowMs);
    }

    function cycle(delta) {
        if (!enabled || stackCount === 0) return false;
        const step = Number(delta) || 1;
        const prevActive = activeAddress;
        const wasVisible = visible;
        const nextState = Model.setVisible(Model.cycleStack(_state, step), true);
        _state = nextState;
        const nextActive = Model.activeAddress(nextState);

        if (wasVisible && prevActive && prevActive !== nextActive) {
            _hideWindowFromDrawer(prevActive);
        }
        if (nextActive) {
            _showWindowInDrawer(nextActive);
        }
        slideOverChanged();
        return true;
    }

    function setEdge(newEdge) {
        const nextState = Model.setEdge(_state, newEdge);
        const changed = nextState.edge !== edge;
        _state = nextState;
        if (changed && visible && activeAddress) {
            _applyDrawerGeometry();
        }
        if (changed) {
            slideOverChanged();
        }
        return _state.edge;
    }

    function toggleEdge() {
        return setEdge("toggle");
    }

    function _handleToplevelClosed(address) {
        const addr = String(address || "");
        if (!addr || !Model.hasAddress(_state, addr)) return;
        const wasActive = (addr === activeAddress);
        const wasVisible = visible;
        const nextState = Model.detachWindow(_state, addr);
        _state = nextState;
        if (!nextState.visible) {
            _lastAppliedGeomKey = "";
        }
        if (wasActive && wasVisible && nextState.visible) {
            const replacement = Model.activeAddress(nextState);
            if (replacement) {
                _showWindowInDrawer(replacement);
            }
        }
        slideOverChanged();
    }
}
