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

    function _stripDesktop(s) {
        return String(s || "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function _stem(s) {
        const cleaned = _stripDesktop(s);
        const parts = cleaned.split(".");
        return parts.length > 0 ? parts[parts.length - 1] : cleaned;
    }

    function _execBasename(execStr) {
        const tokens = String(execStr || "").trim().split(/\s+/);
        for (let i = 0; i < tokens.length; i++) {
            const tok = tokens[i].replace(/^["']|["']$/g, "");
            if (!tok || tok === "env" || tok.indexOf("=") > 0) continue;
            const slash = tok.lastIndexOf("/");
            return (slash >= 0 ? tok.slice(slash + 1) : tok).toLowerCase();
        }
        return "";
    }

    function _matchInstalledApp(appId, installedApps) {
        if (!Array.isArray(installedApps) || installedApps.length === 0) return null;
        const key = String(appId || "").trim();
        if (!key) return null;
        const stripped = _stripDesktop(key);
        const stem = _stem(key);

        for (let i = 0; i < installedApps.length; i++) {
            const a = installedApps[i];
            if (a && String(a.id || "") === key) return a;
        }
        for (let i = 0; i < installedApps.length; i++) {
            const a = installedApps[i];
            if (a && _stripDesktop(a.id) === stripped) return a;
        }
        for (let i = 0; i < installedApps.length; i++) {
            const a = installedApps[i];
            if (!a) continue;
            const wm = _stripDesktop(a.startupWMClass || a.startupClass || "");
            if (wm && (wm === stripped || _stem(wm) === stem)) return a;
        }
        for (let i = 0; i < installedApps.length; i++) {
            const a = installedApps[i];
            if (a && _stem(a.id) === stem) return a;
        }
        for (let i = 0; i < installedApps.length; i++) {
            const a = installedApps[i];
            if (!a) continue;
            const bin = _execBasename(a.execString);
            if (bin && (bin === stripped || bin === stem)) return a;
        }
        return null;
    }

    // Merge pinned apps with running toplevels (pinned first, then unpinned running apps).
    // Optional installedApps enables XDG icon resolution, hideMissingPinned filtering,
    // and graceful fallback to the first 6 installed apps when no configured pins exist on host.
    function computeItems(toplevels, installedApps) {
        const list = Array.isArray(toplevels) ? toplevels : [];
        const installed = Array.isArray(installedApps) ? installedApps : [];
        const hideMissing = !!(Config.dock && Config.dock.hideMissingPinned === true);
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
        let matchedPinnedCount = 0;

        for (let p = 0; p < pinnedApps.length; p++) {
            const appId = String(pinnedApps[p] || "");
            if (!appId) continue;
            const key = appId.toLowerCase();
            const matchedApp = _matchInstalledApp(appId, installed);
            const matchedKey = matchedApp ? String(matchedApp.id || "").toLowerCase() : "";
            const wins = runningByClass[key]
                || (matchedKey && runningByClass[matchedKey] ? runningByClass[matchedKey] : [])
                || runningByClass[_stem(appId)]
                || [];

            if (matchedApp || wins.length > 0) {
                matchedPinnedCount++;
            } else if (hideMissing && installed.length > 0) {
                continue;
            }

            seen[key] = true;
            if (matchedKey) seen[matchedKey] = true;
            seen[_stem(appId)] = true;

            items.push({
                appId: matchedApp ? String(matchedApp.id) : appId,
                label: (wins.length > 0 && wins[0].title)
                    ? String(wins[0].title)
                    : (matchedApp && matchedApp.name ? String(matchedApp.name) : appId),
                iconSource: matchedApp ? String(matchedApp.iconSource || "") : "",
                pinned: true,
                running: wins.length > 0,
                windowCount: wins.length,
                address: wins.length > 0 ? String(wins[0].address || "") : "",
                isAndroid: (matchedApp && !!matchedApp.isAndroid)
                    || key.indexOf("droidloom") >= 0
                    || key.indexOf("android.") === 0
            });
        }

        // If built-in/configured pins matched zero installed apps and zero running windows,
        // fall back cleanly to the first 6 installed XDG apps so fresh installs show real icons.
        if (installed.length > 0 && matchedPinnedCount === 0 && pinnedApps.length > 0) {
            items.length = 0;
            for (const k in seen) {
                delete seen[k];
            }
            const fallbackCount = Math.min(6, installed.length);
            for (let f = 0; f < fallbackCount; f++) {
                const app = installed[f];
                if (!app || !app.id) continue;
                const fId = String(app.id);
                const fKey = fId.toLowerCase();
                seen[fKey] = true;
                seen[_stem(fId)] = true;
                const wins = runningByClass[fKey] || runningByClass[_stem(fId)] || [];
                items.push({
                    appId: fId,
                    label: (wins.length > 0 && wins[0].title) ? String(wins[0].title) : String(app.name || fId),
                    iconSource: String(app.iconSource || ""),
                    pinned: true,
                    running: wins.length > 0,
                    windowCount: wins.length,
                    address: wins.length > 0 ? String(wins[0].address || "") : "",
                    isAndroid: !!app.isAndroid
                });
            }
        }

        for (let j = 0; j < list.length; j++) {
            const w = list[j];
            if (!w) continue;
            const rawId = String(w.className || w.appId || "");
            const k = rawId.toLowerCase();
            if (!k || seen[k] || seen[_stem(rawId)]) continue;
            seen[k] = true;
            seen[_stem(rawId)] = true;
            const ws = runningByClass[k] || [w];
            const matchedRunning = _matchInstalledApp(rawId, installed);
            items.push({
                appId: rawId,
                label: w.title ? String(w.title) : (matchedRunning && matchedRunning.name ? String(matchedRunning.name) : rawId),
                iconSource: matchedRunning ? String(matchedRunning.iconSource || "") : "",
                pinned: false,
                running: true,
                windowCount: ws.length,
                address: String(w.address || ""),
                isAndroid: (matchedRunning && !!matchedRunning.isAndroid)
                    || k.indexOf("droidloom") >= 0
                    || k.indexOf("android.") === 0
            });
        }

        return items;
    }
}
