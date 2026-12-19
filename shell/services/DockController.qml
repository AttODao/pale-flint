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
    property bool hasCoveringWindow: false
    property bool peeking: false
    property bool pointerHovered: false
    property int peekGeneration: 0
    property int dockHeight: Profile.isTablet ? 86 : 58

    // Long-press Split / Maximize floating pill state.
    property bool longPressVisible: false
    property string longPressAppId: ""
    property string longPressAddress: ""

    readonly property bool enabled: !Config.dock || Config.dock.enabled !== false
    readonly property bool autoHide: !!(Config.dock && Config.dock.autoHide === true)
    readonly property bool smartAutoHide: !!(Config.dock && Config.dock.smartAutoHide === true)
    readonly property bool reserveSpace: !!(Config.dock && Config.dock.reserveSpace === true)
    readonly property bool pointerAutoHideActive: enabled
        && !Profile.isTablet
        && Profile.interactionMode === "pointer"
        && (autoHide || (smartAutoHide && hasCoveringWindow))

    readonly property int peekTimeoutMs: {
        if (Config.dock && typeof Config.dock.peekTimeoutMs === "number" && Config.dock.peekTimeoutMs > 0) {
            return Config.dock.peekTimeoutMs;
        }
        if (Config.dock && typeof Config.dock.peekTimeoutSec === "number" && Config.dock.peekTimeoutSec > 0) {
            return Math.round(Config.dock.peekTimeoutSec * 1000);
        }
        return 4500;
    }

    function _isListLike(val) {
        return !!(val && typeof val !== "string" && typeof val.length === "number");
    }

    function _toList(val) {
        if (!_isListLike(val)) return [];
        const out = [];
        for (let i = 0; i < val.length; i++) out.push(val[i]);
        return out;
    }

    readonly property var pinnedApps: {
        if (Config.dock && _isListLike(Config.dock.pinned)) {
            return _toList(Config.dock.pinned);
        }
        if (Config.dock && _isListLike(Config.dock.pinnedApps)) {
            return _toList(Config.dock.pinnedApps);
        }
        return [];
    }

    readonly property bool isOverlayPeek: enabled && (
        (Profile.isTabletFullscreen && !isHomeVisible && peeking)
        || (Profile.isTabletWindowed && smartAutoHide && hasCoveringWindow && peeking)
    )
    readonly property bool isVisible: {
        if (!enabled) {
            return false;
        }
        if (Profile.isTabletWindowed) {
            if (smartAutoHide && hasCoveringWindow) {
                return peeking || longPressVisible;
            }
            return true;
        }
        if (Profile.isTabletFullscreen) {
            if (smartAutoHide && !hasCoveringWindow) {
                return true;
            }
            return isHomeVisible || peeking;
        }
        if (autoHide && Profile.interactionMode === "pointer") {
            return pointerHovered || peeking || longPressVisible;
        }
        if (smartAutoHide) {
            if (!hasCoveringWindow || isHomeVisible) {
                return true;
            }
            if (Profile.interactionMode === "pointer") {
                return pointerHovered || peeking || longPressVisible;
            }
            return peeking || longPressVisible;
        }
        return true;
    }

    // Reserve space ONLY on persistent desktop/laptop dock when enabled && reserveSpace
    // && !autoHide && !smartAutoHide && !Profile.isTablet; otherwise 0.
    readonly property int exclusiveZone: (enabled && reserveSpace && !autoHide && !smartAutoHide && !Profile.isTablet)
        ? (dockHeight + bottomMargin)
        : 0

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
        Profile.isTablet ? 112 : 96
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

    // Determine whether any visible non-special toplevel on the active workspace covers the dock band.
    function computeHasCoveringWindow(toplevels, activeWorkspaceId, screenRect, dockBandHeight) {
        const list = _toList(toplevels);
        if (list.length === 0) {
            return false;
        }
        const bandH = (typeof dockBandHeight === "number" && dockBandHeight > 0)
            ? dockBandHeight
            : (dockHeight + bottomMargin);
        const hasScreenRect = !!(screenRect && typeof screenRect.width === "number" && screenRect.width > 0
            && typeof screenRect.height === "number" && screenRect.height > 0);
        const scrName = (screenRect && screenRect.name) ? String(screenRect.name) : "";
        const scrX = (screenRect && typeof screenRect.x === "number") ? screenRect.x : 0;
        const scrY = (screenRect && typeof screenRect.y === "number") ? screenRect.y : 0;
        const scrW = hasScreenRect ? screenRect.width : 0;
        const scrH = hasScreenRect ? screenRect.height : 0;
        const bandTop = scrY + scrH - bandH;
        const bandBottom = scrY + scrH;

        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            if (!tl || typeof tl !== "object") continue;

            const wsName = String(tl.workspaceName || (tl.workspace && tl.workspace.name) || "");
            if (wsName.indexOf("special:") === 0) continue;

            const tlWsId = (typeof tl.workspaceId === "number")
                ? tl.workspaceId
                : ((tl.workspace && typeof tl.workspace.id === "number") ? tl.workspace.id : -1);
            if (tlWsId < 0 && wsName.indexOf("special:") === 0) continue;
            if (typeof activeWorkspaceId === "number" && activeWorkspaceId > 0 && tlWsId > 0 && tlWsId !== activeWorkspaceId) {
                continue;
            }

            const tlMon = String(tl.monitorName || (tl.monitor && tl.monitor.name) || "");
            if (scrName.length > 0 && tlMon.length > 0 && tlMon !== scrName) {
                continue;
            }

            if (tl.fullscreen || tl.maximized) {
                return true;
            }

            const w = (typeof tl.width === "number") ? tl.width : 0;
            const h = (typeof tl.height === "number") ? tl.height : 0;
            if (w > 0 && h > 0 && hasScreenRect) {
                const x = (typeof tl.x === "number") ? tl.x : 0;
                const y = (typeof tl.y === "number") ? tl.y : 0;
                const overlapsY = (y + h) > bandTop && y < bandBottom;
                const overlapsX = (x + w) > scrX && x < (scrX + scrW);
                if (overlapsY && overlapsX) {
                    return true;
                }
            } else {
                // No geometry available for this window: treat any non-special window on active workspace as covering.
                return true;
            }
        }
        return false;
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

    function _windowAliasesFor(name) {
        const cleaned = _stripDesktop(name);
        const stem = _stem(name);
        const out = [];
        function addUnique(val) {
            const s = _stripDesktop(val);
            if (!s) return;
            for (let i = 0; i < out.length; i++) {
                if (out[i] === s) return;
            }
            out.push(s);
        }
        addUnique(cleaned);
        addUnique(stem);
        if (cleaned === "footclient" || stem === "footclient") {
            addUnique("foot");
            addUnique("org.codeberg.dnkl.foot");
            addUnique("org.codeberg.dnkl.footclient");
        } else if (cleaned === "foot" || stem === "foot") {
            addUnique("footclient");
            addUnique("org.codeberg.dnkl.foot");
            addUnique("org.codeberg.dnkl.footclient");
        }
        return out;
    }

    function _markSeenKeys(seen, candidateKeys) {
        for (let i = 0; i < candidateKeys.length; i++) {
            const raw = candidateKeys[i];
            if (!raw) continue;
            const aliases = _windowAliasesFor(raw);
            for (let j = 0; j < aliases.length; j++) {
                seen[aliases[j]] = true;
            }
        }
    }

    function _collectRunningWindows(candidateKeys, runningByClass) {
        const matched = [];
        const seenWinAddr = {};
        const seenWinRefs = [];
        for (let i = 0; i < candidateKeys.length; i++) {
            const raw = candidateKeys[i];
            if (!raw) continue;
            const aliases = _windowAliasesFor(raw);
            for (let j = 0; j < aliases.length; j++) {
                const bucket = runningByClass[aliases[j]];
                if (!bucket) continue;
                for (let b = 0; b < bucket.length; b++) {
                    const win = bucket[b];
                    if (!win) continue;
                    const addr = String(win.address || "");
                    if (addr) {
                        if (seenWinAddr[addr]) continue;
                        seenWinAddr[addr] = true;
                    } else {
                        let dup = false;
                        for (let r = 0; r < seenWinRefs.length; r++) {
                            if (seenWinRefs[r] === win) {
                                dup = true;
                                break;
                            }
                        }
                        if (dup) continue;
                        seenWinRefs.push(win);
                    }
                    matched.push(win);
                }
            }
        }
        return matched;
    }

    function _matchInstalledApp(appId, installedApps) {
        const apps = _toList(installedApps);
        if (apps.length === 0) return null;
        const key = String(appId || "").trim();
        if (!key) return null;
        const stripped = _stripDesktop(key);
        const stem = _stem(key);

        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if (a && String(a.id || "") === key) return a;
        }
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if (a && _stripDesktop(a.id) === stripped) return a;
        }
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if (!a) continue;
            const wm = _stripDesktop(a.startupWMClass || a.startupClass || "");
            if (wm && (wm === stripped || _stem(wm) === stem)) return a;
        }
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if (a && _stem(a.id) === stem) return a;
        }
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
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
        const list = _toList(toplevels);
        const installed = _toList(installedApps);
        const pins = _toList(pinnedApps);
        const hideMissing = !!(Config.dock && Config.dock.hideMissingPinned === true);
        const runningByClass = {};
        for (let i = 0; i < list.length; i++) {
            const win = list[i];
            if (!win) continue;
            const key = _stripDesktop(win.className || win["class"] || win.appId || "");
            if (!key) continue;
            if (!runningByClass[key]) {
                runningByClass[key] = [];
            }
            runningByClass[key].push(win);
        }

        const items = [];
        const seen = {};
        let matchedPinnedCount = 0;

        for (let p = 0; p < pins.length; p++) {
            const appId = String(pins[p] || "");
            if (!appId) continue;
            const key = _stripDesktop(appId);
            const matchedApp = _matchInstalledApp(appId, installed);
            const candidateKeys = [
                appId,
                matchedApp ? String(matchedApp.id || "") : "",
                matchedApp ? String(matchedApp.startupWMClass || matchedApp.startupClass || "") : "",
                matchedApp ? _execBasename(matchedApp.execString) : ""
            ];
            const wins = _collectRunningWindows(candidateKeys, runningByClass);

            if (matchedApp || wins.length > 0) {
                matchedPinnedCount++;
            } else if (hideMissing && installed.length > 0) {
                continue;
            }

            _markSeenKeys(seen, candidateKeys);
            for (let wi = 0; wi < wins.length; wi++) {
                const wc = wins[wi] ? String(wins[wi].className || wins[wi]["class"] || wins[wi].appId || "") : "";
                if (wc) _markSeenKeys(seen, [wc]);
            }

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
                workspaceId: (wins.length > 0 && typeof wins[0].workspaceId === "number") ? wins[0].workspaceId : -1,
                workspaceName: (wins.length > 0 && wins[0].workspaceName) ? String(wins[0].workspaceName) : "",
                isAndroid: (matchedApp && !!matchedApp.isAndroid)
                    || key.indexOf("droidloom") >= 0
                    || key.indexOf("android.") === 0
            });
        }

        // If built-in/configured pins matched zero installed apps and zero running windows,
        // fall back cleanly to the first 6 installed XDG apps so fresh installs show real icons.
        if (installed.length > 0 && matchedPinnedCount === 0 && pins.length > 0) {
            items.length = 0;
            for (const k in seen) {
                delete seen[k];
            }
            const fallbackCount = Math.min(6, installed.length);
            for (let f = 0; f < fallbackCount; f++) {
                const app = installed[f];
                if (!app || !app.id) continue;
                const fId = String(app.id);
                const candidateKeys = [
                    fId,
                    String(app.startupWMClass || app.startupClass || ""),
                    _execBasename(app.execString)
                ];
                const wins = _collectRunningWindows(candidateKeys, runningByClass);
                _markSeenKeys(seen, candidateKeys);
                for (let wi = 0; wi < wins.length; wi++) {
                    const wc = wins[wi] ? String(wins[wi].className || wins[wi]["class"] || wins[wi].appId || "") : "";
                    if (wc) _markSeenKeys(seen, [wc]);
                }
                items.push({
                    appId: fId,
                    label: (wins.length > 0 && wins[0].title) ? String(wins[0].title) : String(app.name || fId),
                    iconSource: String(app.iconSource || ""),
                    pinned: true,
                    running: wins.length > 0,
                    windowCount: wins.length,
                    address: wins.length > 0 ? String(wins[0].address || "") : "",
                    workspaceId: (wins.length > 0 && typeof wins[0].workspaceId === "number") ? wins[0].workspaceId : -1,
                    workspaceName: (wins.length > 0 && wins[0].workspaceName) ? String(wins[0].workspaceName) : "",
                    isAndroid: !!app.isAndroid
                });
            }
        }

        for (let j = 0; j < list.length; j++) {
            const w = list[j];
            if (!w) continue;
            const rawId = String(w.className || w["class"] || w.appId || "");
            const k = _stripDesktop(rawId);
            if (!k) continue;
            const aliases = _windowAliasesFor(rawId);
            let alreadySeen = false;
            for (let ai = 0; ai < aliases.length; ai++) {
                if (seen[aliases[ai]]) {
                    alreadySeen = true;
                    break;
                }
            }
            if (alreadySeen) continue;
            _markSeenKeys(seen, [rawId]);
            const ws = _collectRunningWindows([rawId], runningByClass);
            const matchedRunning = _matchInstalledApp(rawId, installed);
            items.push({
                appId: rawId,
                label: w.title ? String(w.title) : (matchedRunning && matchedRunning.name ? String(matchedRunning.name) : rawId),
                iconSource: matchedRunning ? String(matchedRunning.iconSource || "") : "",
                pinned: false,
                running: true,
                workspaceId: (typeof w.workspaceId === "number") ? w.workspaceId : -1,
                workspaceName: w.workspaceName ? String(w.workspaceName) : "",
                windowCount: ws.length > 0 ? ws.length : 1,
                address: String(w.address || ""),
                isAndroid: (matchedRunning && !!matchedRunning.isAndroid)
                    || k.indexOf("droidloom") >= 0
                    || k.indexOf("android.") === 0
            });
        }

        return items;
    }
}
