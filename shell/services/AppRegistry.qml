// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/AppIdentityModel.js" as AppIdentity
import "../compositor"
import "../core/AppSearch.js" as AppSearch
import "../core/AppLaunchModel.js" as AppLaunchModel
import "../compositor/ToplevelModel.js" as ToplevelModel

// Desktop application registry powered by Quickshell DesktopEntries + optional
// extra .desktop directories (reserved hook for Wave 4 Droidloom Android apps).
// Usage frequency is stored in runtime state.json (never config.json).
Scope {
    id: root

    // Reserved hook for Wave 4 Droidloom or user extra .desktop directories.
    property var extraDesktopDirs: []
    property var extraApps: []
    property var tabletWindowService: null
    property var slideOverService: null
    property var _pendingLaunchIntent: null

    // Cached launch scoping capabilities probed once at startup (N1).
    property bool hasUwsm: false
    property bool hasSystemdRun: false
    property bool _capsProbed: false

    Component.onCompleted: {
        capsProbeProc.running = true;
    }

    Process {
        id: capsProbeProc
        command: [
            "sh", "-c",
            "command -v uwsm >/dev/null 2>&1 && echo uwsm; command -v systemd-run >/dev/null 2>&1 && echo systemd-run; true"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                const tok = String(line || "").trim();
                if (tok === "uwsm") root.hasUwsm = true;
                else if (tok === "systemd-run") root.hasSystemdRun = true;
            }
        }
        onExited: function() {
            root._capsProbed = true;
        }
    }

    Component {
        id: scopedLaunchProcComp
        Process {
            onExited: destroy()
        }
    }

    readonly property var pinnedIds: Config.dock ? ListUtil.toArray(Config.dock.pinnedApps) : []

    readonly property int maxRecentHistory: 8

    readonly property var usageCounts: (Config.stateData
        && Config.stateData.launcher
        && Config.stateData.launcher.usage)
        ? Config.stateData.launcher.usage
        : ({})

    readonly property var recentAppIds: (Config.stateData
        && Config.stateData.launcher
        && ListUtil.isListLike(Config.stateData.launcher.recentApps))
        ? ListUtil.toArray(Config.stateData.launcher.recentApps)
        : []

    readonly property var apps: {
        const result = [];
        const seen = {};
        const pinnedSet = {};
        for (let p = 0; p < pinnedIds.length; p++) {
            pinnedSet[String(pinnedIds[p])] = true;
        }

        const rawEntries = (DesktopEntries.applications && DesktopEntries.applications.values)
            ? DesktopEntries.applications.values
            : [];
        for (let i = 0; i < rawEntries.length; i++) {
            const entry = rawEntries[i];
            if (!entry || entry.noDisplay) continue;
            const entryId = String(entry.id || "");
            if (!entryId || seen[entryId]) continue;
            seen[entryId] = true;
            const execStr = String(entry.execString || "");
            const wmClass = String(entry.startupClass || "");
            const cats = ListUtil.toArray(entry.categories);
            let androidCat = false;
            for (let c = 0; c < cats.length; c++) {
                const lowerCat = String(cats[c] || "").toLowerCase();
                if (lowerCat.indexOf("droidloom") >= 0 || lowerCat.indexOf("waydroid") >= 0) {
                    androidCat = true;
                    break;
                }
            }
            const lowerEntryId = entryId.toLowerCase();
            const isAndroidEntry = lowerEntryId.indexOf("droidloom-") === 0
                || lowerEntryId.indexOf("waydroid.") === 0
                || lowerEntryId.indexOf("waydroid-") === 0
                || androidCat
                || execStr.indexOf("droidloomctl") >= 0
                || execStr.indexOf("waydroid") >= 0;
            const androidPkg = _deriveAndroidPackage(entryId, "", isAndroidEntry);
            result.push({
                id: entryId,
                name: String(entry.name || entryId),
                genericName: String(entry.genericName || ""),
                comment: String(entry.comment || ""),
                icon: String(entry.icon || ""),
                iconSource: _resolveIconSource(entryId, entry.icon),
                execString: execStr,
                startupWMClass: wmClass,
                categories: cats,
                noDisplay: false,
                pinned: !!pinnedSet[entryId],
                isAndroid: isAndroidEntry,
                androidPackage: androidPkg,
                entry: entry
            });
        }

        const extraList = ListUtil.toArray(extraApps);
        for (let j = 0; j < extraList.length; j++) {
            const ex = extraList[j];
            if (!ex || !ex.id || seen[ex.id] || ex.noDisplay) continue;
            seen[ex.id] = true;
            const exId = String(ex.id);
            const exAndroid = !!ex.isAndroid;
            result.push({
                id: exId,
                name: String(ex.name || exId),
                genericName: String(ex.genericName || ""),
                comment: String(ex.comment || ""),
                icon: String(ex.icon || ""),
                iconSource: ex.iconSource || _resolveIconSource(exId, ex.icon),
                execString: String(ex.execString || ""),
                startupWMClass: String(ex.startupWMClass || ex.startupClass || ""),
                categories: ListUtil.toArray(ex.categories),
                noDisplay: false,
                pinned: !!pinnedSet[exId],
                isAndroid: exAndroid,
                androidPackage: _deriveAndroidPackage(exId, ex.androidPackage, exAndroid),
                entry: null
            });
        }
        return result;
    }

    function _resolveIconSource(appId, iconName) {
        const name = String(iconName || "").trim();
        const resolved = name ? String(Quickshell.iconPath(name, true) || "") : "";
        if (resolved.length > 0) return resolved;
        const normId = AppIdentity.stripDesktop(String(appId || ""));
        if (normId === "cc.attodao.paleflint.settings") {
            return String(Qt.resolvedUrl("../assets/icons/cc.attodao.PaleFlint.Settings.svg"));
        }
        if (normId === "cc.attodao.paleflint.systemmonitor") {
            return String(Qt.resolvedUrl("../assets/icons/cc.attodao.PaleFlint.SystemMonitor.svg"));
        }
        if (normId === "cc.attodao.paleflint.files") {
            return String(Qt.resolvedUrl("../assets/icons/cc.attodao.PaleFlint.Files.svg"));
        }
        if (normId === "cc.attodao.paleflint.clockcalendar") {
            return String(Qt.resolvedUrl("../assets/icons/cc.attodao.PaleFlint.ClockCalendar.svg"));
        }
        if (normId === "cc.attodao.paleflint.clock") {
            return String(Qt.resolvedUrl("../assets/icons/cc.attodao.PaleFlint.Clock.svg"));
        }
        if (normId === "cc.attodao.paleflint.calendar") {
            return String(Qt.resolvedUrl("../assets/icons/cc.attodao.PaleFlint.Calendar.svg"));
        }
        return "";
    }

    function _deriveAndroidPackage(entryId, explicitPkg, isAndroid) {
        const directPkg = String(explicitPkg || "").trim();
        if (directPkg.length > 0) {
            return directPkg;
        }
        const idStr = String(entryId || "").trim();
        const lowerId = idStr.toLowerCase();
        if (isAndroid && lowerId.indexOf("droidloom-") === 0) {
            return idStr.slice("droidloom-".length).trim();
        }
        if (isAndroid && lowerId.indexOf("waydroid.") === 0) {
            return idStr.slice("waydroid.".length).trim();
        }
        return "";
    }

    signal appLaunched(string appId)
    signal appLaunchStarted(var appInfo)
    signal appResumed(string appId, string address)
    signal settingsLaunchRequested(string page)

    onExtraDesktopDirsChanged: refreshExtraApps()

    Timer {
        id: launchIntentTimer
        interval: 5000
        repeat: false
        onTriggered: root._pendingLaunchIntent = null
    }

    Connections {
        target: CompositorAdapter
        function onToplevelOpened(toplevel) {
            const intent = root._pendingLaunchIntent;
            if (!intent || !toplevel || !toplevel.address) return;
            root._pendingLaunchIntent = null;
            launchIntentTimer.stop();
            const addr = String(toplevel.address);
            root._applyWindowIntent(intent.action, addr, intent.activeBefore || "");
        }
    }

    onAppResumed: function(appId) {
        const intent = root._pendingLaunchIntent;
        if (!intent) return;
        if (!intent.appId || !appId
                || AppIdentity.stripDesktop(intent.appId) === AppIdentity.stripDesktop(appId)) {
            root._pendingLaunchIntent = null;
            launchIntentTimer.stop();
        }
    }

    function _applyWindowIntent(action, addr, activeBefore) {
        if (!addr) return;
        if (action === "split") {
            if (root.tabletWindowService) {
                root.tabletWindowService.enterSplit(addr, activeBefore || "");
            } else {
                CompositorAdapter.focusToplevel(addr);
                CompositorAdapter.snapToplevel(addr, "left");
            }
        } else if (action === "split-secondary") {
            if (root.tabletWindowService) {
                if (activeBefore && activeBefore !== addr) {
                    root.tabletWindowService.enterSplit(activeBefore, addr);
                } else {
                    root.tabletWindowService.enterSplit(addr, "");
                }
            } else {
                const isPortrait = Profile.isPortrait || CompositorAdapter.isPortrait(null);
                CompositorAdapter.focusToplevel(addr);
                CompositorAdapter.snapToplevel(addr, isPortrait ? "down" : "right");
            }
        } else if (action === "maximize") {
            if (root.tabletWindowService) {
                root.tabletWindowService.maximize(addr);
            } else {
                CompositorAdapter.setMaximized(addr, true);
            }
        } else if (action === "freeform") {
            if (root.tabletWindowService) {
                root.tabletWindowService.toggleFreeform(addr);
            } else {
                CompositorAdapter.setFloating(addr, true);
            }
        } else if (action === "slideover") {
            if (root.slideOverService) {
                root.slideOverService.attach(addr);
            }
        } else if (action === "slideover-left" || action === "slideover-right") {
            if (root.slideOverService) {
                root.slideOverService.setEdge(action === "slideover-left" ? "left" : "right");
                root.slideOverService.attach(addr);
            }
        }
    }

    function _focusAndRaiseToplevel(existing, wasStashed) {
        const addr = String(existing.address);
        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1;
        if (!wasStashed
                && !ToplevelModel.isSpecialWorkspace(existing)
                && typeof existing.workspaceId === "number"
                && existing.workspaceId > 0
                && existing.workspaceId !== activeWsId) {
            CompositorAdapter.focusWorkspace(existing.workspaceId, true);
        }
        CompositorAdapter.focusToplevel(addr);
    }

    function byId(appId) {
        const key = String(appId || "").trim();
        if (!key) return null;
        const matched = AppIdentity.matchApp(key, apps);
        if (matched) return matched;

        const direct = DesktopEntries.byId(key) || DesktopEntries.heuristicLookup(key);
        if (direct) {
            const directId = String(direct.id || key);
            const directExec = String(direct.execString || "");
            const directCats = ListUtil.toArray(direct.categories);
            let directAndroidCat = false;
            for (let dc = 0; dc < directCats.length; dc++) {
                const lowerDirectCat = String(directCats[dc] || "").toLowerCase();
                if (lowerDirectCat.indexOf("droidloom") >= 0 || lowerDirectCat.indexOf("waydroid") >= 0) {
                    directAndroidCat = true;
                    break;
                }
            }
            const lowerDirectId = directId.toLowerCase();
            const directAndroid = lowerDirectId.indexOf("droidloom-") === 0
                || lowerDirectId.indexOf("waydroid.") === 0
                || lowerDirectId.indexOf("waydroid-") === 0
                || directAndroidCat
                || directExec.indexOf("droidloomctl") >= 0
                || directExec.indexOf("waydroid") >= 0;
            return {
                id: directId,
                name: String(direct.name || key),
                genericName: String(direct.genericName || ""),
                comment: String(direct.comment || ""),
                icon: String(direct.icon || ""),
                iconSource: _resolveIconSource(directId, direct.icon),
                execString: directExec,
                startupWMClass: String(direct.startupClass || ""),
                categories: directCats,
                noDisplay: !!direct.noDisplay,
                pinned: pinnedIds.indexOf(key) >= 0,
                isAndroid: directAndroid,
                androidPackage: _deriveAndroidPackage(directId, "", directAndroid),
                entry: direct
            };
        }
        return null;
    }

    function search(query) {
        return AppSearch.rankApps(apps, query, usageCounts);
    }

    function recordUsage(appId) {
        const key = String(appId || "");
        if (!key) return;
        const next = {};
        for (let k in usageCounts) {
            if (Object.prototype.hasOwnProperty.call(usageCounts, k)) {
                next[k] = usageCounts[k];
            }
        }
        next[key] = (Number(next[key]) || 0) + 1;
        Config.setStateValue("launcher.usage", next);
    }

    function recordRecent(appId) {
        const raw = String(appId || "").trim();
        if (!raw) return;
        const matched = byId(raw);
        const canonical = (matched && matched.id) ? String(matched.id) : raw;
        const canonicalNorm = AppIdentity.stripDesktop(canonical);
        const cur = recentAppIds;
        if (cur.length > 0 && cur.length <= maxRecentHistory
                && AppIdentity.stripDesktop(cur[0]) === canonicalNorm) {
            let clean = true;
            const check = {};
            check[canonicalNorm] = true;
            for (let j = 1; j < cur.length; j++) {
                const norm = AppIdentity.stripDesktop(cur[j]);
                if (!norm || check[norm]) {
                    clean = false;
                    break;
                }
                check[norm] = true;
            }
            if (clean) return;
        }
        const next = [canonical];
        const seen = {};
        seen[canonicalNorm] = true;
        for (let i = 0; i < cur.length && next.length < maxRecentHistory; i++) {
            const item = String(cur[i] || "").trim();
            if (!item) continue;
            const norm = AppIdentity.stripDesktop(item);
            if (!norm || seen[norm]) continue;
            seen[norm] = true;
            next.push(item);
        }
        Config.setStateValue("launcher.recentApps", next);
    }

    function _extractCommandArgv(app) {
        if (!app) return [];
        const rawCmd = (app.entry && app.entry.command) ? ListUtil.toArray(app.entry.command) : [];
        if (rawCmd.length > 0) {
            const out = [];
            for (let i = 0; i < rawCmd.length; i++) {
                const cleaned = AppLaunchModel.cleanExecCommand(String(rawCmd[i] || ""));
                if (cleaned.length > 0) out.push(cleaned);
            }
            if (out.length > 0) return out;
        }
        if (app.execString && String(app.execString).trim().length > 0) {
            return AppLaunchModel.splitCommandArgv(app.execString);
        }
        return [];
    }

    function launchWithIntent(appOrId, intent) {
        const app = (typeof appOrId === "string") ? byId(appOrId) : appOrId;
        const appId = app ? String(app.id || "") : String(appOrId || "");
        if (!appId) return false;
        const action = (intent && typeof intent === "object")
            ? String(intent.action || "")
            : String(intent || "");
        const activeBefore = (intent && typeof intent === "object" && intent.activeBefore)
            ? String(intent.activeBefore)
            : ((CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address)
                ? String(CompositorAdapter.activeToplevel.address)
                : "");
        if (action.length > 0) {
            _pendingLaunchIntent = {
                action: action,
                appId: appId,
                activeBefore: activeBefore
            };
            launchIntentTimer.restart();
        }
        const ok = launchApp(app || appId);
        if (!ok && _pendingLaunchIntent !== null) {
            _pendingLaunchIntent = null;
            launchIntentTimer.stop();
        }
        return ok;
    }

    function _executeAppCommand(app, appId) {
        const scopeMode = (Config.shell && Config.shell.launchAppsAsSystemdServices)
            ? String(Config.shell.launchAppsAsSystemdServices)
            : "auto";
        const cmdArgv = _extractCommandArgv(app);
        const canScope = scopeMode !== "off"
            && cmdArgv.length > 0
            && (hasUwsm || hasSystemdRun);

        if (canScope) {
            const scopedArgv = AppLaunchModel.buildScopedLaunchArgv(
                scopeMode,
                cmdArgv,
                appId,
                { hasUwsm: hasUwsm, hasSystemdRun: hasSystemdRun }
            );
            if (scopedArgv.length > 0) {
                const fcArgs = AppLaunchModel.buildCleanFontconfigEnvArgs({
                    saved: Quickshell.env("PALE_FLINT_FONTCONFIG_SAVED") || "",
                    origUnset: Quickshell.env("PALE_FLINT_ORIG_FONTCONFIG_UNSET") || "",
                    origFontconfig: Quickshell.env("PALE_FLINT_ORIG_FONTCONFIG_FILE") || "",
                    currentFontconfig: Quickshell.env("FONTCONFIG_FILE") || ""
                });
                const detachedCmd = ["sh", "-c", "\"$@\" </dev/null >/dev/null 2>&1 &", "sh"].concat(fcArgs).concat(scopedArgv);
                scopedLaunchProcComp.createObject(root, {
                    command: detachedCmd,
                    running: true
                });
                return;
            }
        }

        const fallbackFcArgs = AppLaunchModel.buildCleanFontconfigEnvArgs({
            saved: Quickshell.env("PALE_FLINT_FONTCONFIG_SAVED") || "",
            origUnset: Quickshell.env("PALE_FLINT_ORIG_FONTCONFIG_UNSET") || "",
            origFontconfig: Quickshell.env("PALE_FLINT_ORIG_FONTCONFIG_FILE") || "",
            currentFontconfig: Quickshell.env("FONTCONFIG_FILE") || ""
        });
        if (app && app.entry && typeof app.entry.execute === "function" && fallbackFcArgs.length === 0) {
            app.entry.execute();
        } else if (app && app.execString) {
            const cleaned = AppLaunchModel.cleanExecCommand(app.execString);
            CompositorAdapter.execApp(cleaned || appId);
        } else {
            CompositorAdapter.execApp(appId);
        }
    }

    function launchApp(appOrId, options) {
        const app = (typeof appOrId === "string") ? byId(appOrId) : appOrId;
        const appId = app ? app.id : String(appOrId || "");
        if (!appId) return false;

        const forceNew = !!(options && options.forceNewWindow);
        const normalizedLaunchId = AppIdentity.stripDesktop(appId);
        const isSingleInstanceApp = normalizedLaunchId === "cc.attodao.paleflint.systemmonitor"
            || normalizedLaunchId === "cc.attodao.paleflint.files"
            || normalizedLaunchId === "cc.attodao.paleflint.clockcalendar"
            || normalizedLaunchId === "cc.attodao.paleflint.clock"
            || normalizedLaunchId === "cc.attodao.paleflint.calendar";
        const pendingForMatch = root._pendingLaunchIntent;
        const hasMatchingIntent = !!(pendingForMatch && (!pendingForMatch.appId
            || AppIdentity.stripDesktop(pendingForMatch.appId) === normalizedLaunchId));
        if (!forceNew && (Profile.isTabletFullscreen || hasMatchingIntent || isSingleInstanceApp)) {
            const existing = AppLaunchModel.findMatchingToplevel(app || appId, CompositorAdapter.toplevels);
            if (existing && existing.address) {
                const addr = String(existing.address);
                recordUsage(appId);
                recordRecent(appId);
                const pendingIntent = root._pendingLaunchIntent;
                const matchesIntent = !!(pendingIntent && (!pendingIntent.appId
                    || AppIdentity.stripDesktop(pendingIntent.appId) === AppIdentity.stripDesktop(appId)));
                if (matchesIntent) {
                    root._pendingLaunchIntent = null;
                    launchIntentTimer.stop();
                }
                const intentAction = matchesIntent ? String(pendingIntent.action || "") : "";
                const isSlideOverIntent = (intentAction === "slideover"
                    || intentAction === "slideover-left"
                    || intentAction === "slideover-right");

                let wasStashed = false;
                if (tabletWindowService) {
                    const stashedMap = tabletWindowService.stashedAddressMap();
                    wasStashed = !!(stashedMap && stashedMap[addr]);
                    if (intentAction.length > 0) {
                        if (wasStashed && !isSlideOverIntent) {
                            tabletWindowService.unstashWindow(addr, { focus: false });
                        }
                        if (!isSlideOverIntent) {
                            _focusAndRaiseToplevel(existing, wasStashed);
                        }
                        if (!(intentAction === "freeform" && wasStashed)) {
                            root._applyWindowIntent(intentAction, addr, pendingIntent.activeBefore || "");
                        }
                    } else {
                        if (wasStashed) {
                            tabletWindowService.unstashWindow(addr);
                        }
                        const inActiveSplit = (typeof tabletWindowService.isWindowInSplit === "function")
                            ? tabletWindowService.isWindowInSplit(addr)
                            : !!(tabletWindowService.isSplitActive
                                && tabletWindowService.splitPair
                                && (String(tabletWindowService.splitPair.primary || "") === addr
                                    || String(tabletWindowService.splitPair.secondary || "") === addr));
                        const winMode = (typeof tabletWindowService.windowModeFor === "function")
                            ? tabletWindowService.windowModeFor(addr)
                            : "";
                        const isFreeform = wasStashed || (winMode === "freeform") || !!existing.floating;
                        _focusAndRaiseToplevel(existing, wasStashed);
                        if (!inActiveSplit && !isFreeform && !existing.fullscreen && !existing.maximized) {
                            tabletWindowService.maximize(addr);
                        }
                    }
                } else {
                    if (intentAction.length > 0) {
                        if (!isSlideOverIntent) {
                            _focusAndRaiseToplevel(existing, false);
                        }
                        root._applyWindowIntent(intentAction, addr, pendingIntent.activeBefore || "");
                    } else {
                        _focusAndRaiseToplevel(existing, false);
                    }
                }
                const existingClass = String(existing.className || existing["class"] || existing.appId || "").trim().toLowerCase();
                const isGenericWaydroidContainer = !!(app && app.isAndroid && app.androidPackage && existingClass === "waydroid");
                if (isGenericWaydroidContainer) {
                    _executeAppCommand(app, appId);
                }
                appResumed(appId, addr);
                appLaunched(appId);
                return true;
            }
        }

        recordUsage(appId);
        recordRecent(appId);

        const normalizedAppId = AppIdentity.stripDesktop(appId);
        if (normalizedAppId === "cc.attodao.paleflint.settings") {
            settingsLaunchRequested("");
            appLaunched(appId);
            return true;
        }

        const launchInfo = {
            id: appId,
            name: (app && app.name) ? String(app.name) : appId,
            iconSource: (app && app.iconSource) ? String(app.iconSource) : "",
            isAndroid: !!(app && app.isAndroid)
        };

        _executeAppCommand(app, appId);
        appLaunchStarted(launchInfo);
        appLaunched(appId);
        return true;
    }

    function refreshExtraApps() {
        const extraDirs = ListUtil.toArray(extraDesktopDirs);
        if (extraDirs.length === 0) {
            extraApps = [];
            return;
        }
        if (scanProc.running) return;
        const dirs = extraDirs.filter(function(d) { return typeof d === "string" && d.length > 0; });
        if (dirs.length === 0) {
            extraApps = [];
            return;
        }
        scanProc.command = [
            "sh", "-c",
            "for d in \"$@\"; do [ -d \"$d\" ] || continue; " +
            "for f in \"$d\"/*.desktop; do [ -r \"$f\" ] || continue; " +
            "id=$(basename \"$f\" .desktop); " +
            "awk -v id=\"$id\" '" +
            "BEGIN { in_entry=0 } " +
            "{ sub(/\\r$/, \"\"); gsub(/\\t/, \" \"); } " +
            "/^\\[Desktop Entry\\][[:space:]]*$/ { in_entry=1; next } " +
            "/^\\[/ { if (in_entry) exit; next } " +
            "!in_entry { next } " +
            "/^Name=/ && !name { name=substr($0, 6) } " +
            "/^Exec=/ && !exec_s { exec_s=substr($0, 6) } " +
            "/^Icon=/ && !icon { icon=substr($0, 6) } " +
            "/^NoDisplay=/ && !nodisp { nodisp=substr($0, 11) } " +
            "/^Categories=/ && !cats { cats=substr($0, 12) } " +
            "/^X-Droidloom-Managed=/ && !dm { dm=substr($0, 21) } " +
            "/^StartupWMClass=/ && !wm { wm=substr($0, 16) } " +
            "/^X-Droidloom-Package=/ && !pkg { pkg=substr($0, 21) } " +
            "END { printf \"%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n\", id, name, exec_s, icon, nodisp, cats, dm, wm, pkg }" +
            "' \"$f\"; " +
            "done; done",
            "sh"
        ].concat(dirs);
        _pendingExtra = [];
        scanProc.running = true;
    }

    property var _pendingExtra: []

    Process {
        id: scanProc
        stdout: SplitParser {
            onRead: function(line) {
                const parts = String(line || "").split("\t");
                if (parts.length < 3 || !parts[0]) return;
                if (String(parts[4] || "").toLowerCase() === "true") return;
                const rawCats = String(parts[5] || "");
                const rawCatParts = rawCats.split(";");
                const cats = [];
                for (let ci = 0; ci < rawCatParts.length; ci++) {
                    const tok = String(rawCatParts[ci] || "").trim();
                    if (tok.length > 0) cats.push(tok);
                }
                const lowerId = String(parts[0]).toLowerCase();
                const lowerExec = String(parts[2] || "").toLowerCase();
                const lowerCats = rawCats.toLowerCase();
                const lowerDm = String(parts[6] || "").toLowerCase();
                const explicitPkg = String(parts[8] || "").trim();
                const isAndroidEntry = lowerId.indexOf("droidloom") >= 0
                    || lowerId.indexOf("waydroid") >= 0
                    || lowerExec.indexOf("droidloomctl") >= 0
                    || lowerExec.indexOf("waydroid") >= 0
                    || lowerCats.indexOf("droidloom") >= 0
                    || lowerCats.indexOf("waydroid") >= 0
                    || lowerDm === "true"
                    || explicitPkg.length > 0;
                root._pendingExtra.push({
                    id: parts[0],
                    name: parts[1] || parts[0],
                    execString: parts[2] || "",
                    icon: parts[3] || "",
                    startupWMClass: parts[7] || "",
                    categories: cats,
                    androidPackage: root._deriveAndroidPackage(parts[0], explicitPkg, isAndroidEntry),
                    isAndroid: isAndroidEntry
                });
            }
        }
        onExited: function() {
            root.extraApps = root._pendingExtra.slice();
        }
    }
}
