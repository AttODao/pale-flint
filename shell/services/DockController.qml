import QtQuick
import "../core"
import "../core/Geometry.js" as Geometry

// Pure, touch-safe Dock state controller (zero Quickshell imports so qmltestrunner runs offscreen).
// Guarantees:
// - Tablet dock NEVER hides on pointer Leave (only outside tap, app launch, explicit hide, or peek timeout).
// - Repeated peek() calls advance peekGeneration so stale timers cannot close a fresh peek.
// - All bottom margins offset cleanly by Profile.navBarHeight (0 in gesture/PC mode, 52 in 3-button mode).
QtObject {
    id: root

    property bool isHomeVisible: false
    property bool peeking: false
    property bool pointerHovered: false
    property int peekGeneration: 0

    // Long-press Split / Maximize floating pill state.
    property bool longPressVisible: false
    property string longPressAppId: ""
    property string longPressAddress: ""

    readonly property bool autoHide: !!(Config.dock && Config.dock.autoHide === true)

    readonly property int peekTimeoutMs: {
        if (Config.dock && typeof Config.dock.peekTimeoutMs === "number" && Config.dock.peekTimeoutMs > 0) {
            return Config.dock.peekTimeoutMs;
        }
        if (Config.dock && typeof Config.dock.peekTimeoutSec === "number" && Config.dock.peekTimeoutSec > 0) {
            return Math.round(Config.dock.peekTimeoutSec * 1000);
        }
        return 4500;
    }

    readonly property var pinnedApps: {
        if (Config.dock && Array.isArray(Config.dock.pinned)) {
            return Config.dock.pinned;
        }
        if (Config.dock && Array.isArray(Config.dock.pinnedApps)) {
            return Config.dock.pinnedApps;
        }
        return [];
    }

    readonly property bool isOverlayPeek: Profile.isTabletFullscreen && !isHomeVisible && peeking
    readonly property bool isVisible: {
        if (Profile.isTabletWindowed) {
            return true;
        }
        if (Profile.isTabletFullscreen) {
            return isHomeVisible || peeking;
        }
        if (autoHide && Profile.interactionMode === "pointer") {
            return pointerHovered || peeking || longPressVisible;
        }
        return true;
    }

    // Tablet dock never claims exclusiveZone (0 while hidden and 0 in overlay peek / home docked).
    readonly property int exclusiveZone: 0

    // Bottom offset strictly above Profile.navBarHeight (52px in tablet 3-button mode, 0 otherwise).
    readonly property int bottomMargin: Geometry.bottomInset(
        Profile.isTablet,
        Profile.navBarMode,
        Profile.isTablet ? 16 : 12
    )

    // Floating 2-icon Split/Maximize pill directly above the dock.
    readonly property int longPressBottomMargin: Geometry.bottomInset(
        Profile.isTablet,
        Profile.navBarMode,
        96
    )

    signal peekTimerRestartRequested(int generation, int timeoutMs)
    signal peekTimerStopRequested()

    function peek() {
        peeking = true;
        peekGeneration = peekGeneration + 1;
        peekTimerRestartRequested(peekGeneration, peekTimeoutMs);
        return peekGeneration;
    }

    function show() {
        peeking = true;
        peekGeneration = peekGeneration + 1;
        peekTimerStopRequested();
    }

    function hide() {
        peeking = false;
        longPressVisible = false;
        longPressAppId = "";
        longPressAddress = "";
        peekGeneration = peekGeneration + 1;
        peekTimerStopRequested();
    }

    function toggle() {
        if (peeking) {
            hide();
        } else {
            peek();
        }
    }

    function handleAction(action) {
        if (action === "peek") {
            peek();
        } else if (action === "show") {
            show();
        } else if (action === "hide") {
            hide();
        } else if (action === "toggle") {
            toggle();
        }
    }

    function dismissOutside() {
        if (longPressVisible) {
            closeLongPressMenu();
        }
        if (peeking) {
            hide();
        }
    }

    function onAppLaunched() {
        closeLongPressMenu();
        if (Profile.isTabletFullscreen && peeking) {
            hide();
        }
    }

    // Called by peek Timer; ignores stale tokens from earlier peek() invocations.
    function onPeekTimeout(token) {
        if (token !== peekGeneration) {
            return false;
        }
        if (!peeking || longPressVisible) {
            return false;
        }
        hide();
        return true;
    }

    // Desktop/laptop pointer hover auto-hide ONLY.
    // Touch/tablet MUST ignore pointer enter/leave completely.
    function onPointerEnter() {
        if (Profile.isTablet || Profile.interactionMode === "touch") {
            return;
        }
        pointerHovered = true;
    }

    function onPointerLeave() {
        if (Profile.isTablet || Profile.interactionMode === "touch") {
            return;
        }
        pointerHovered = false;
    }

    function openLongPressMenu(appId, address) {
        longPressAppId = appId || "";
        longPressAddress = address || "";
        longPressVisible = longPressAppId.length > 0;
        if (longPressVisible) {
            // Pause auto-dismiss while user chooses Split / Maximize.
            peekGeneration = peekGeneration + 1;
            peekTimerStopRequested();
        }
    }

    function closeLongPressMenu() {
        longPressVisible = false;
        longPressAppId = "";
        longPressAddress = "";
    }

    // Merge pinned apps with running toplevels (pinned first, then unpinned running apps).
    function computeItems(toplevels) {
        const list = Array.isArray(toplevels) ? toplevels : [];
        const runningByClass = {};
        for (let i = 0; i < list.length; i++) {
            const win = list[i];
            if (!win) continue;
            const key = String(win.className || win.appId || "").toLowerCase();
            if (!key) continue;
            if (!runningByClass[key]) {
                runningByClass[key] = [];
            }
            runningByClass[key].push(win);
        }

        const items = [];
        const seen = {};

        for (let p = 0; p < pinnedApps.length; p++) {
            const appId = String(pinnedApps[p] || "");
            if (!appId) continue;
            const key = appId.toLowerCase();
            seen[key] = true;
            const wins = runningByClass[key] || [];
            items.push({
                appId: appId,
                label: wins.length > 0 && wins[0].title ? String(wins[0].title) : appId,
                pinned: true,
                running: wins.length > 0,
                windowCount: wins.length,
                address: wins.length > 0 ? String(wins[0].address || "") : "",
                isAndroid: key.indexOf("droidloom") >= 0 || key.indexOf("android.") === 0
            });
        }

        for (let j = 0; j < list.length; j++) {
            const w = list[j];
            if (!w) continue;
            const rawId = String(w.className || w.appId || "");
            const k = rawId.toLowerCase();
            if (!k || seen[k]) continue;
            seen[k] = true;
            const ws = runningByClass[k] || [w];
            items.push({
                appId: rawId,
                label: w.title ? String(w.title) : rawId,
                pinned: false,
                running: true,
                windowCount: ws.length,
                address: String(w.address || ""),
                isAndroid: k.indexOf("droidloom") >= 0 || k.indexOf("android.") === 0
            });
        }

        return items;
    }
}
