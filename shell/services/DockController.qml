// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/AppIdentityModel.js" as AppIdentity
import "../core/Geometry.js" as Geometry
import "../core/DockReorderModel.js" as DockReorder

// Pure, touch-safe Dock state controller (zero Quickshell imports so qmltestrunner runs offscreen).
// Guarantees:
// - Tablet dock NEVER hides on pointer Leave (only outside tap, app launch, explicit hide, or peek timeout).
// - Repeated peek() calls advance peekGeneration so stale timers cannot close a fresh peek.
// - All bottom margins offset cleanly by Profile.navBarHeight (0 in gesture/PC mode, 52 in 3-button mode).
QtObject {
    id: root

    property bool isHomeVisible: false
    property bool hasCoveringWindow: false
    property bool gameModeSuppressTouch: false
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
    readonly property bool showRecentsDivider: !Config.dock || Config.dock.showRecentsDivider !== false
    readonly property int maxRecentApps: (Config.dock && typeof Config.dock.maxRecentApps === "number" && Config.dock.maxRecentApps >= 0)
        ? Math.round(Config.dock.maxRecentApps)
        : 3
    readonly property bool showAppLibraryButton: !Config.dock || Config.dock.showAppLibraryButton !== false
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

    readonly property var pinnedApps: {
        if (Config.stateData && Config.stateData.dock && ListUtil.isListLike(Config.stateData.dock.pinned)) {
            return ListUtil.toArray(Config.stateData.dock.pinned);
        }
        if (Config.dock && ListUtil.isListLike(Config.dock.pinned)) {
            return ListUtil.toArray(Config.dock.pinned);
        }
        if (Config.dock && ListUtil.isListLike(Config.dock.pinnedApps)) {
            return ListUtil.toArray(Config.dock.pinnedApps);
        }
        return [];
    }

    readonly property bool isOverlayPeek: enabled && !(gameModeSuppressTouch && !isHomeVisible) && (
        (Profile.isTabletFullscreen && !isHomeVisible && peeking)
        || (Profile.isTabletWindowed && smartAutoHide && hasCoveringWindow && peeking)
    )
    readonly property bool isVisible: {
        if (!enabled) {
            return false;
        }
        if (gameModeSuppressTouch && !isHomeVisible) {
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

    function isPinned(appId) {
        const raw = String(appId || "").trim();
        if (!raw) return false;
        const target = AppIdentity.stripDesktop(raw);
        const pins = ListUtil.toArray(pinnedApps);
        for (let i = 0; i < pins.length; i++) {
            const cur = String(pins[i] || "").trim();
            if (!cur) continue;
            if (cur === raw || (target && AppIdentity.stripDesktop(cur) === target)) {
                return true;
            }
        }
        return false;
    }

    function pinApp(appId) {
        const raw = String(appId || "").trim();
        const cur = ListUtil.toArray(pinnedApps);
        if (!raw || isPinned(raw)) {
            return cur;
        }
        const next = DockReorder.pinApp(cur, raw);
        Config.setStateValue("dock.pinned", next);
        return next;
    }

    function unpinApp(appId) {
        const raw = String(appId || "").trim();
        const cur = ListUtil.toArray(pinnedApps);
        if (!raw) {
            return cur;
        }
        const target = AppIdentity.stripDesktop(raw);
        let next = DockReorder.unpinApp(cur, raw);
        if (next.length === cur.length && target) {
            const filtered = [];
            for (let i = 0; i < cur.length; i++) {
                const p = String(cur[i] || "").trim();
                if (!p) continue;
                if (AppIdentity.stripDesktop(p) !== target) {
                    filtered.push(p);
                }
            }
            next = filtered;
        }
        if (next.length !== cur.length) {
            Config.setStateValue("dock.pinned", next);
        }
        return next;
    }

    function togglePinApp(appId) {
        if (isPinned(appId)) {
            return unpinApp(appId);
        }
        return pinApp(appId);
    }

    function reorderPinned(fromIndex, toIndex) {
        const cur = ListUtil.toArray(pinnedApps);
        const next = DockReorder.moveItem(cur, fromIndex, toIndex);
        let changed = next.length !== cur.length;
        if (!changed) {
            for (let i = 0; i < cur.length; i++) {
                if (next[i] !== cur[i]) {
                    changed = true;
                    break;
                }
            }
        }
        if (changed) {
            Config.setStateValue("dock.pinned", next);
        }
        return next;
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
        const list = ListUtil.toArray(toplevels);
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

    function _markSeenKeys(seen, candidateKeys) {
        for (let i = 0; i < candidateKeys.length; i++) {
            const raw = candidateKeys[i];
            if (!raw) continue;
            const aliases = AppIdentity.expandAliases(raw, true);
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
            const aliases = AppIdentity.expandAliases(raw, true);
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

    function _buildDockItem(appId, matchedApp, wins, isPinned, extraKey, sectionName, dividerBefore) {
        const key = extraKey !== undefined ? extraKey : AppIdentity.stripDesktop(appId);
        return {
            appId: matchedApp ? String(matchedApp.id) : appId,
            label: (wins.length > 0 && wins[0].title)
                ? String(wins[0].title)
                : (matchedApp && matchedApp.name ? String(matchedApp.name) : appId),
            iconSource: matchedApp ? String(matchedApp.iconSource || "") : "",
            pinned: !!isPinned,
            section: sectionName || (isPinned ? "pinned" : "recent"),
            showDividerBefore: !!dividerBefore,
            running: wins.length > 0,
            windowCount: wins.length,
            address: wins.length > 0 ? String(wins[0].address || "") : "",
            workspaceId: (wins.length > 0 && typeof wins[0].workspaceId === "number") ? wins[0].workspaceId : -1,
            workspaceName: (wins.length > 0 && wins[0].workspaceName) ? String(wins[0].workspaceName) : "",
            isAndroid: (matchedApp && !!matchedApp.isAndroid)
                || key.indexOf("droidloom") >= 0
                || key.indexOf("android.") === 0
        };
    }

    // Merge pinned apps, unpinned running toplevels, and (on tablet) MRU recentAppIds.
    // Pinned items are tagged section: "pinned". Unpinned running windows always remain
    // visible in section: "recent"; non-running recentAppIds fill remaining slots up to
    // maxRecentApps so total recent items stay bounded at max(runningUnpinnedCount, maxRecentApps).
    // The first item in section: "recent" gets showDividerBefore: true when pinnedCount > 0.
    // The 3rd recentAppIds argument is optional for backward compatibility.
    function computeItems(toplevels, installedApps, recentAppIds) {
        const list = ListUtil.toArray(toplevels);
        const installed = ListUtil.toArray(installedApps);
        const recents = ListUtil.toArray(recentAppIds);
        const pins = ListUtil.toArray(pinnedApps);
        const hideMissing = !!(Config.dock && Config.dock.hideMissingPinned === true);
        const runningByClass = {};
        for (let i = 0; i < list.length; i++) {
            const win = list[i];
            if (!win) continue;
            const key = AppIdentity.stripDesktop(win.className || win["class"] || win.appId || "");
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
            const key = AppIdentity.stripDesktop(appId);
            const matchedApp = AppIdentity.matchApp(appId, installed);
            const candidateKeys = [
                appId,
                matchedApp ? String(matchedApp.id || "") : "",
                matchedApp ? String(matchedApp.startupWMClass || matchedApp.startupClass || "") : "",
                matchedApp ? AppIdentity.execBasename(matchedApp.execString) : ""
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

            items.push(_buildDockItem(appId, matchedApp, wins, true, key, "pinned", false));
        }

        // If built-in/default pins are empty or matched zero installed apps and zero running windows
        // (and the user did not explicitly unpin everything in runtime state), fall back cleanly to
        // up to 6 installed XDG apps so fresh installs show real icons instead of empty/broken placeholders.
        const hasExplicitEmptyStatePins = !!(Config.stateData && Config.stateData.dock
            && ListUtil.isListLike(Config.stateData.dock.pinned)
            && ListUtil.toArray(Config.stateData.dock.pinned).length === 0);
        if (installed.length > 0 && matchedPinnedCount === 0 && !hasExplicitEmptyStatePins) {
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
                    AppIdentity.execBasename(app.execString)
                ];
                const wins = _collectRunningWindows(candidateKeys, runningByClass);
                _markSeenKeys(seen, candidateKeys);
                for (let wi = 0; wi < wins.length; wi++) {
                    const wc = wins[wi] ? String(wins[wi].className || wins[wi]["class"] || wins[wi].appId || "") : "";
                    if (wc) _markSeenKeys(seen, [wc]);
                }
                items.push(_buildDockItem(fId, app, wins, true, "", "pinned", false));
            }
        }

        const pinnedCount = items.length;
        const recentItems = [];

        for (let j = 0; j < list.length; j++) {
            const w = list[j];
            if (!w) continue;
            const rawId = String(w.className || w["class"] || w.appId || "");
            const k = AppIdentity.stripDesktop(rawId);
            if (!k) continue;
            const aliases = AppIdentity.expandAliases(rawId, true);
            let alreadySeen = false;
            for (let ai = 0; ai < aliases.length; ai++) {
                if (seen[aliases[ai]]) {
                    alreadySeen = true;
                    break;
                }
            }
            if (alreadySeen) continue;
            const matchedRunning = AppIdentity.matchApp(rawId, installed);
            const runKeys = [
                rawId,
                matchedRunning ? String(matchedRunning.id || "") : "",
                matchedRunning ? String(matchedRunning.startupWMClass || matchedRunning.startupClass || "") : "",
                matchedRunning ? AppIdentity.execBasename(matchedRunning.execString) : ""
            ];
            _markSeenKeys(seen, runKeys);
            const ws = _collectRunningWindows([rawId], runningByClass);
            recentItems.push({
                appId: rawId,
                label: w.title ? String(w.title) : (matchedRunning && matchedRunning.name ? String(matchedRunning.name) : rawId),
                iconSource: matchedRunning ? String(matchedRunning.iconSource || "") : "",
                pinned: false,
                section: "recent",
                showDividerBefore: false,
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

        // On tablet, fill remaining recent slots up to maxRecentApps with installed non-running MRU apps.
        // Live unpinned running windows are never hidden, so recent count <= max(runningUnpinnedCount, maxRecentApps).
        // Desktop/laptop docks keep pinned + running windows only to avoid visual regressions.
        if (Profile.isTablet && recents.length > 0 && installed.length > 0) {
            const runningUnpinnedCount = recentItems.length;
            const nonRunningBudget = Math.max(0, maxRecentApps - runningUnpinnedCount);
            let addedRecents = 0;
            for (let r = 0; r < recents.length && addedRecents < nonRunningBudget; r++) {
                const rId = String(recents[r] || "").trim();
                if (!rId) continue;
                const matchedRecent = AppIdentity.matchApp(rId, installed);
                if (!matchedRecent || !matchedRecent.id) continue;
                const rKeys = [
                    rId,
                    String(matchedRecent.id || ""),
                    String(matchedRecent.startupWMClass || matchedRecent.startupClass || ""),
                    AppIdentity.execBasename(matchedRecent.execString)
                ];
                let recentSeen = false;
                for (let ci = 0; ci < rKeys.length && !recentSeen; ci++) {
                    if (!rKeys[ci]) continue;
                    const rAliases = AppIdentity.expandAliases(rKeys[ci], true);
                    for (let rai = 0; rai < rAliases.length; rai++) {
                        if (seen[rAliases[rai]]) {
                            recentSeen = true;
                            break;
                        }
                    }
                }
                if (recentSeen) continue;
                _markSeenKeys(seen, rKeys);
                const rKey = AppIdentity.stripDesktop(matchedRecent.id);
                recentItems.push(_buildDockItem(String(matchedRecent.id), matchedRecent, [], false, rKey, "recent", false));
                addedRecents++;
            }
        }

        if (recentItems.length > 0 && pinnedCount > 0) {
            recentItems[0].showDividerBefore = true;
        }
        for (let ri = 0; ri < recentItems.length; ri++) {
            items.push(recentItems[ri]);
        }

        return items;
    }
}
