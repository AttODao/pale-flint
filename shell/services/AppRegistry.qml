import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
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

    function _toList(val) {
        if (!val || typeof val === "string" || typeof val.length !== "number") return [];
        const out = [];
        for (let i = 0; i < val.length; i++) out.push(val[i]);
        return out;
    }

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

    readonly property var pinnedIds: Config.dock ? _toList(Config.dock.pinnedApps) : []

    readonly property var usageCounts: (Config.stateData
        && Config.stateData.launcher
        && Config.stateData.launcher.usage)
        ? Config.stateData.launcher.usage
        : ({})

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
            const cats = _toList(entry.categories);
            let droidloomCat = false;
            for (let c = 0; c < cats.length; c++) {
                if (String(cats[c] || "").toLowerCase().indexOf("droidloom") >= 0) {
                    droidloomCat = true;
                    break;
                }
            }
            const isAndroidEntry = entryId.toLowerCase().indexOf("droidloom-") === 0
                || droidloomCat
                || execStr.indexOf("droidloomctl") >= 0;
            const showAndroidBadge = !Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false;
            result.push({
                id: entryId,
                name: String(entry.name || entryId),
                genericName: String(entry.genericName || ""),
                comment: String(entry.comment || ""),
                icon: String(entry.icon || ""),
                iconSource: entry.icon ? Quickshell.iconPath(entry.icon, true) : "",
                execString: execStr,
                startupWMClass: wmClass,
                noDisplay: false,
                pinned: !!pinnedSet[entryId],
                isAndroid: showAndroidBadge && isAndroidEntry,
                entry: entry
            });
        }

        const extraList = _toList(extraApps);
        for (let j = 0; j < extraList.length; j++) {
            const ex = extraList[j];
            if (!ex || !ex.id || seen[ex.id] || ex.noDisplay) continue;
            seen[ex.id] = true;
            result.push({
                id: String(ex.id),
                name: String(ex.name || ex.id),
                genericName: String(ex.genericName || ""),
                comment: String(ex.comment || ""),
                icon: String(ex.icon || ""),
                iconSource: ex.iconSource || (ex.icon ? Quickshell.iconPath(ex.icon, true) : ""),
                execString: String(ex.execString || ""),
                startupWMClass: String(ex.startupWMClass || ex.startupClass || ""),
                noDisplay: false,
                pinned: !!pinnedSet[String(ex.id)],
                isAndroid: !!ex.isAndroid,
                entry: null
            });
        }
        return result;
    }

    signal appLaunched(string appId)
    signal appLaunchStarted(var appInfo)
    signal appResumed(string appId, string address)

    onExtraDesktopDirsChanged: refreshExtraApps()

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

    function byId(appId) {
        const key = String(appId || "").trim();
        if (!key) return null;
        const stripped = _stripDesktop(key);
        const stem = _stem(key);

        // 1. Exact ID match
        for (let i = 0; i < apps.length; i++) {
            if (apps[i].id === key) return apps[i];
        }
        // 2. Case-insensitive / .desktop-stripped ID match
        for (let i = 0; i < apps.length; i++) {
            if (_stripDesktop(apps[i].id) === stripped) return apps[i];
        }
        // 3. startupWMClass match
        for (let i = 0; i < apps.length; i++) {
            const wm = _stripDesktop(apps[i].startupWMClass || "");
            if (wm && (wm === stripped || _stem(wm) === stem)) return apps[i];
        }
        // 4. Lowercase stem match (e.g. dev.zed.Zed <-> zed)
        for (let i = 0; i < apps.length; i++) {
            if (_stem(apps[i].id) === stem) return apps[i];
        }
        // 5. Binary basename of execString match
        for (let i = 0; i < apps.length; i++) {
            const bin = _execBasename(apps[i].execString);
            if (bin && (bin === stripped || bin === stem)) return apps[i];
        }

        const direct = DesktopEntries.byId(key) || DesktopEntries.heuristicLookup(key);
        if (direct) {
            return {
                id: String(direct.id || key),
                name: String(direct.name || key),
                genericName: String(direct.genericName || ""),
                comment: String(direct.comment || ""),
                icon: String(direct.icon || ""),
                iconSource: direct.icon ? Quickshell.iconPath(direct.icon, true) : "",
                execString: String(direct.execString || ""),
                startupWMClass: String(direct.startupClass || ""),
                noDisplay: !!direct.noDisplay,
                pinned: pinnedIds.indexOf(key) >= 0,
                isAndroid: false,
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

    function _extractCommandArgv(app) {
        if (!app) return [];
        const rawCmd = (app.entry && app.entry.command) ? _toList(app.entry.command) : [];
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

    function launchApp(appOrId, options) {
        const app = (typeof appOrId === "string") ? byId(appOrId) : appOrId;
        const appId = app ? app.id : String(appOrId || "");
        if (!appId) return false;

        const forceNew = !!(options && options.forceNewWindow);
        if (!forceNew && Profile.isTabletFullscreen) {
            const existing = AppLaunchModel.findMatchingToplevel(app || appId, CompositorAdapter.toplevels);
            if (existing && existing.address) {
                const addr = String(existing.address);
                recordUsage(appId);
                const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
                    ? CompositorAdapter.activeWorkspace.id
                    : -1;
                let wasStashed = false;
                if (tabletWindowService) {
                    const stashedMap = tabletWindowService.stashedAddressMap();
                    wasStashed = !!(stashedMap && stashedMap[addr]);
                    if (wasStashed) {
                        tabletWindowService.unstashWindow(addr);
                    }
                    const pair = tabletWindowService.splitPair;
                    const inActiveSplit = !!(tabletWindowService.isSplitActive
                        && pair
                        && (String(pair.primary || "") === addr || String(pair.secondary || "") === addr));
                    const winMode = (typeof tabletWindowService.windowModeFor === "function")
                        ? tabletWindowService.windowModeFor(addr)
                        : "";
                    const isFreeform = wasStashed || (winMode === "freeform") || !!existing.floating;
                    if (!wasStashed
                            && !ToplevelModel.isSpecialWorkspace(existing)
                            && typeof existing.workspaceId === "number"
                            && existing.workspaceId > 0
                            && existing.workspaceId !== activeWsId) {
                        CompositorAdapter.focusWorkspace(existing.workspaceId, true);
                    }
                    CompositorAdapter.focusToplevel(addr);
                    if (!inActiveSplit && !isFreeform && !existing.fullscreen && !existing.maximized) {
                        tabletWindowService.maximize(addr);
                    }
                } else {
                    if (!ToplevelModel.isSpecialWorkspace(existing)
                            && typeof existing.workspaceId === "number"
                            && existing.workspaceId > 0
                            && existing.workspaceId !== activeWsId) {
                        CompositorAdapter.focusWorkspace(existing.workspaceId, true);
                    }
                    CompositorAdapter.focusToplevel(addr);
                }
                appResumed(appId, addr);
                appLaunched(appId);
                return true;
            }
        }

        recordUsage(appId);

        const scopeMode = (Config.shell && Config.shell.launchAppsAsSystemdServices)
            ? String(Config.shell.launchAppsAsSystemdServices)
            : "auto";
        const cmdArgv = _extractCommandArgv(app);
        const canScope = scopeMode !== "off"
            && cmdArgv.length > 0
            && (hasUwsm || hasSystemdRun);

        const launchInfo = {
            id: appId,
            name: (app && app.name) ? String(app.name) : appId,
            iconSource: (app && app.iconSource) ? String(app.iconSource) : "",
            isAndroid: !!(app && app.isAndroid)
        };

        if (canScope) {
            const scopedArgv = AppLaunchModel.buildScopedLaunchArgv(
                scopeMode,
                cmdArgv,
                appId,
                { hasUwsm: hasUwsm, hasSystemdRun: hasSystemdRun }
            );
            if (scopedArgv.length > 0) {
                const detachedCmd = ["sh", "-c", "\"$@\" </dev/null >/dev/null 2>&1 &", "sh"].concat(scopedArgv);
                scopedLaunchProcComp.createObject(root, {
                    command: detachedCmd,
                    running: true
                });
                appLaunchStarted(launchInfo);
                appLaunched(appId);
                return true;
            }
        }

        if (app && app.entry && typeof app.entry.execute === "function") {
            app.entry.execute();
        } else if (app && app.execString) {
            const cleaned = AppLaunchModel.cleanExecCommand(app.execString);
            CompositorAdapter.execApp(cleaned || appId);
        } else {
            CompositorAdapter.execApp(appId);
        }
        appLaunchStarted(launchInfo);
        appLaunched(appId);
        return true;
    }

    function refreshExtraApps() {
        const extraDirs = _toList(extraDesktopDirs);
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
            "name=$(grep -m1 '^Name=' \"$f\" | cut -d= -f2-); " +
            "exec_s=$(grep -m1 '^Exec=' \"$f\" | cut -d= -f2-); " +
            "icon=$(grep -m1 '^Icon=' \"$f\" | cut -d= -f2-); " +
            "nodisp=$(grep -m1 '^NoDisplay=' \"$f\" | cut -d= -f2-); " +
            "cats=$(grep -m1 '^Categories=' \"$f\" | cut -d= -f2-); " +
            "dm=$(grep -m1 '^X-Droidloom-Managed=' \"$f\" | cut -d= -f2-); " +
            "printf '%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"$id\" \"$name\" \"$exec_s\" \"$icon\" \"$nodisp\" \"$cats\" \"$dm\"; " +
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
                const lowerId = String(parts[0]).toLowerCase();
                const lowerExec = String(parts[2] || "").toLowerCase();
                const lowerCats = String(parts[5] || "").toLowerCase();
                const lowerDm = String(parts[6] || "").toLowerCase();
                root._pendingExtra.push({
                    id: parts[0],
                    name: parts[1] || parts[0],
                    execString: parts[2] || "",
                    icon: parts[3] || "",
                    isAndroid: lowerId.indexOf("droidloom") >= 0
                        || lowerExec.indexOf("droidloomctl") >= 0
                        || lowerCats.indexOf("droidloom") >= 0
                        || lowerDm === "true"
                });
            }
        }
        onExited: function() {
            root.extraApps = root._pendingExtra.slice();
        }
    }
}
