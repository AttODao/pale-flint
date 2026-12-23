// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/FileIO.js" as FileIO
import "../core/ListUtil.js" as ListUtil
import "../core/FilesAppModel.js" as FilesAppModel
import "../core/Strings.js" as Strings

// Live File Browser, Archive Manager, Network Shares (SFTP/SMB/WebDAV) & OpenCloud service.
// Drives pale-flint-files-{fs,archive,remote,opencloud,sync} and watches files-sync-state.json.
Scope {
    id: root

    property bool active: true
    property var daemonClient: null
    readonly property bool _hasHelperOverride:
        String(Quickshell.env("PALE_FLINT_FILES_FS_BIN") || "").trim().length > 0
        || String(Quickshell.env("PALE_FLINT_FILES_ARCHIVE_BIN") || "").trim().length > 0
        || String(Quickshell.env("PALE_FLINT_FILES_REMOTE_BIN") || "").trim().length > 0
        || String(Quickshell.env("PALE_FLINT_FILES_OPENCLOUD_BIN") || "").trim().length > 0
        || String(Quickshell.env("PALE_FLINT_FILES_SYNC_BIN") || "").trim().length > 0
    readonly property bool _useDaemon: !!root.daemonClient && !!root.daemonClient.connected && !root._hasHelperOverride
    property var _daemonJobCallbacks: ({})

    // Navigation & Tabs
    property var tabs: []
    property int activeTabIndex: 0
    readonly property var currentTab: {
        const list = ListUtil.toArray(root.tabs);
        if (list.length === 0) return null;
        const idx = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
        return list[idx];
    }
    readonly property string currentUri: root.currentTab ? String(root.currentTab.uri || "/") : "/"
    readonly property string currentScheme: FilesAppModel.detectScheme(root.currentUri)

    property var entries: []
    property bool loading: false
    property string errorText: ""
    property real freeBytes: 0
    property real totalBytes: 0

    // 2-Pane Split
    property bool splitPaneEnabled: false
    property string secondaryUri: ""
    property var secondaryEntries: []
    property real secondaryFreeBytes: 0
    property real secondaryTotalBytes: 0
    property bool secondaryLoading: false
    property string activePane: "primary" // "primary" | "secondary"

    // Sidebar data
    property var places: []
    property var bookmarks: []
    property var mounts: []
    property var trashSummary: ({ uri: "trash:///", path: "", count: 0, bytes: 0 })
    property var sshHosts: []
    property var opencloudAccount: ({
        configured: false,
        online: false,
        serverUrl: "",
        user: "",
        quotaUsedBytes: 0,
        quotaTotalBytes: 0,
        syncMode: "virtual",
        lastSyncAt: "",
        lastError: ""
    })
    property var opencloudSpaces: []
    property string activeOpencloudSpace: "personal" // "personal" | "projects" | "shared" | "offline"
    property bool syncDaemonRunning: false
    property int syncDaemonPid: 0
    property var syncStatus: ({})

    // Archive virtual mode
    property bool inArchive: false
    property var archiveInfo: null
    property string archiveInnerPath: ""

    // Selection & Clipboard
    property bool selectMode: false
    property var selectedIds: []
    property var focusedItem: null
    property var clipboard: null // { op: "copy"|"cut", sources: [] }

    // View / Sort / Filter
    property string viewMode: "list" // "list" | "grid"
    property bool showInspector: true
    property bool showFilter: false
    property string filterQuery: ""
    property string filterKind: "all"
    property bool showHidden: false
    property string sortBy: "name"
    property string sortDir: "asc"
    property bool foldersFirst: true

    // Inspector live data
    property var previewData: null
    property string sha256Value: ""
    property bool sha256Loading: false
    property var shareLinks: []

    // Background Transfers & Sync Jobs
    property var _localActiveJobs: []
    property var _localRecentJobs: []
    property var _daemonActiveJobs: []
    property var _daemonRecentJobs: []
    readonly property var activeJobs: ListUtil.toArray(_localActiveJobs).concat(ListUtil.toArray(_daemonActiveJobs))
    readonly property var recentJobs: ListUtil.toArray(_localRecentJobs).concat(ListUtil.toArray(_daemonRecentJobs))
    property string toastText: ""

    // Helper paths (with dev-checkout fallback)
    readonly property string _fsFallback: String(Qt.resolvedUrl("../../helpers/files-fs")).replace(/^file:\/\//, "")
    readonly property string _archiveFallback: String(Qt.resolvedUrl("../../helpers/files-archive")).replace(/^file:\/\//, "")
    readonly property string _remoteFallback: String(Qt.resolvedUrl("../../helpers/files-remote")).replace(/^file:\/\//, "")
    readonly property string _opencloudFallback: String(Qt.resolvedUrl("../../helpers/files-opencloud")).replace(/^file:\/\//, "")
    readonly property string _syncFallback: String(Qt.resolvedUrl("../../helpers/files-sync")).replace(/^file:\/\//, "")

    readonly property string _homeDir: Quickshell.env("HOME") || Config.homeDir || "/"
    readonly property string _stateDir: {
        const xdg = Quickshell.env("XDG_STATE_HOME");
        if (xdg && xdg.length > 0) return xdg + "/pale-flint";
        return root._homeDir + "/.local/state/pale-flint";
    }
    readonly property string _syncStatePath: root._stateDir + "/files-sync-state.json"

    property int _nextTabId: 1
    property int _nextJobId: 1
    property var _runningJobProcs: ({})
    property string _pendingListPane: "primary"
    property string _pendingListUri: ""
    property string _pendingArchivePath: ""
    property string _pendingArchiveInner: ""
    property string _pendingOpencloudDriveId: ""
    property string _pendingOpencloudRelPath: ""

    function _helperCommand(binName, fallbackPath, extraArgs) {
        const script =
            "bin=\"$1\"; fb=\"$2\"; shift 2; " +
            "if command -v \"$bin\" >/dev/null 2>&1; then exec \"$bin\" \"$@\"; fi; " +
            "if [ -x \"$fb\" ]; then exec \"$fb\" \"$@\"; fi; " +
            "exec python3 \"$fb\" \"$@\"";
        return ["sh", "-c", script, "sh", binName, fallbackPath].concat(extraArgs);
    }

    function showToast(msg) {
        root.toastText = String(msg || "");
        if (root.toastText.length > 0) {
            toastTimer.restart();
        }
    }

    Timer {
        id: toastTimer
        interval: 3200
        repeat: false
        onTriggered: root.toastText = ""
    }

    FileView {
        id: syncStateWatcher
        path: root._syncStatePath
        watchChanges: true
        printErrors: false
        onFileChanged: root._reloadSyncState()
        Component.onCompleted: root._reloadSyncState()
    }

    function _applySyncState(data) {
        if (!data || typeof data !== "object") return;
        root.syncStatus = data;
        root.syncDaemonRunning = !!data.daemonRunning;
        root.syncDaemonPid = Number(data.pid) || 0;
        if (data.account && typeof data.account === "object") {
            root.opencloudAccount = data.account;
        }
        if (ListUtil.isListLike(data.activeJobs)) {
            root._daemonActiveJobs = ListUtil.toArray(data.activeJobs);
        }
        if (ListUtil.isListLike(data.recentJobs)) {
            root._daemonRecentJobs = ListUtil.toArray(data.recentJobs);
        }
    }

    function _reloadSyncState() {
        if (!root._syncStatePath) return;
        const data = FileIO.readJson(root._syncStatePath);
        _applySyncState(data);
    }

    Connections {
        target: root.daemonClient
        enabled: !!root.daemonClient

        function onEventReceived(topic, data) {
            if (topic === "files.sync_state") {
                root._applySyncState(data);
                return;
            }
            if (topic === "files.job" && data && typeof data === "object") {
                const jobId = String(data.jobId || "");
                if (!jobId) return;
                const evName = String(data.event || "");
                if (evName === "progress" || evName === "start") {
                    root._updateJobFromEvent(jobId, data);
                } else if (evName === "done" || evName === "error") {
                    const ok = evName === "done" && data.ok !== false;
                    root._finishJob(jobId, ok);
                    const cb = root._daemonJobCallbacks[jobId];
                    if (typeof cb === "function") {
                        const next = Object.assign({}, root._daemonJobCallbacks);
                        delete next[jobId];
                        root._daemonJobCallbacks = next;
                        cb(ok, data);
                    }
                }
            }
        }

        function onConnectedChangedTo(isConnected) {
            if (isConnected && root.active) {
                root.refreshPlaces();
                root.refreshBookmarks();
                root.refreshSshHosts();
                root.refreshOpencloudSpaces();
            }
        }
    }

    Component.onCompleted: {
        if (root.active) {
            const initial = String(Quickshell.env("PALE_FLINT_FILES_INITIAL_PATH") || "").trim();
            const startUri = initial.length > 0 ? initial : root._homeDir;
            openNewTab(startUri);
            refreshPlaces();
            refreshBookmarks();
            refreshSshHosts();
            refreshOpencloudSpaces();
        }
    }

    // ==================== TAB & NAVIGATION MANAGEMENT ====================

    function _titleForLocation(uri, archivePath) {
        if (archivePath && String(archivePath).length > 0) {
            return String(archivePath).split("/").pop() || "Archive";
        }
        const scheme = FilesAppModel.detectScheme(uri);
        if (scheme === "trash") return Strings.t("files.place.trash", Config.locale);
        if (scheme === "opencloud") return "OpenCloud";
        const clean = String(uri || "/").replace(/\/+$/, "");
        if (!clean || clean === "/") return "/";
        const last = clean.split("/").pop();
        return last || clean;
    }

    function openNewTab(uri) {
        const target = String(uri || root._homeDir || "/");
        const id = "tab_" + (root._nextTabId++);
        const list = ListUtil.toArray(root.tabs);
        list.push({
            id: id,
            title: _titleForLocation(target, ""),
            uri: target,
            archivePath: "",
            archiveInner: "",
            history: [target],
            historyIdx: 0
        });
        root.tabs = list;
        root.activeTabIndex = list.length - 1;
        navigateTo(target, false);
    }

    function switchTab(index) {
        const list = ListUtil.toArray(root.tabs);
        if (index < 0 || index >= list.length) return;
        root.activeTabIndex = index;
        const tab = list[index];
        if (tab.archivePath && String(tab.archivePath).length > 0) {
            enterArchive(tab.archivePath, tab.archiveInner || "");
        } else {
            root.inArchive = false;
            root.archiveInfo = null;
            root.archiveInnerPath = "";
            _loadDirectory(tab.uri, "primary");
        }
    }

    function closeTab(index) {
        const list = ListUtil.toArray(root.tabs);
        if (list.length <= 1) return;
        const idx = (index === undefined || index === null) ? root.activeTabIndex : Number(index);
        if (idx < 0 || idx >= list.length) return;
        list.splice(idx, 1);
        root.tabs = list;
        const nextIdx = Math.min(root.activeTabIndex, list.length - 1);
        switchTab(nextIdx);
    }

    function navigateTo(uri, recordHistory) {
        const raw = String(uri || "").trim();
        if (!raw) return;
        const pushHist = recordHistory !== false;

        if (root.splitPaneEnabled && root.activePane === "secondary") {
            root.secondaryUri = raw;
            _loadDirectory(raw, "secondary");
            return;
        }

        // If target is a local archive file, enter archive browse mode
        if (FilesAppModel.detectScheme(raw) === "local" && FilesAppModel.isArchiveName(raw)) {
            enterArchive(raw, "");
            return;
        }

        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";

        const list = ListUtil.toArray(root.tabs);
        if (list.length === 0) {
            openNewTab(raw);
            return;
        }
        const idx = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
        const cur = list[idx];
        const hist = ListUtil.toArray(cur.history);
        let hIdx = Number(cur.historyIdx) || 0;
        if (pushHist) {
            hist.splice(hIdx + 1);
            if (hist.length === 0 || hist[hist.length - 1] !== raw) {
                hist.push(raw);
                hIdx = hist.length - 1;
            }
        }
        list[idx] = {
            id: cur.id,
            title: _titleForLocation(raw, ""),
            uri: raw,
            archivePath: "",
            archiveInner: "",
            history: hist,
            historyIdx: hIdx
        };
        root.tabs = list;
        _loadDirectory(raw, "primary");
    }

    function navigateBack() {
        const tab = root.currentTab;
        if (!tab) return;
        const hist = ListUtil.toArray(tab.history);
        const hIdx = Number(tab.historyIdx) || 0;
        if (hIdx <= 0) return;
        const nextIdx = hIdx - 1;
        const list = ListUtil.toArray(root.tabs);
        list[root.activeTabIndex] = {
            id: tab.id,
            title: _titleForLocation(hist[nextIdx], ""),
            uri: hist[nextIdx],
            archivePath: "",
            archiveInner: "",
            history: hist,
            historyIdx: nextIdx
        };
        root.tabs = list;
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        _loadDirectory(hist[nextIdx], "primary");
    }

    function navigateForward() {
        const tab = root.currentTab;
        if (!tab) return;
        const hist = ListUtil.toArray(tab.history);
        const hIdx = Number(tab.historyIdx) || 0;
        if (hIdx >= hist.length - 1) return;
        const nextIdx = hIdx + 1;
        const list = ListUtil.toArray(root.tabs);
        list[root.activeTabIndex] = {
            id: tab.id,
            title: _titleForLocation(hist[nextIdx], ""),
            uri: hist[nextIdx],
            archivePath: "",
            archiveInner: "",
            history: hist,
            historyIdx: nextIdx
        };
        root.tabs = list;
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        _loadDirectory(hist[nextIdx], "primary");
    }

    function navigateUp() {
        const up = FilesAppModel.parentLocation(
            root.currentUri,
            root.inArchive ? root.archiveInfo : null,
            root.archiveInnerPath
        );
        if (up.inArchive && root.archiveInfo && root.archiveInfo.archive) {
            enterArchive(root.archiveInfo.archive, up.innerPath);
        } else {
            navigateTo(up.uri, true);
        }
    }

    function refreshCurrent() {
        if (root.inArchive && root.archiveInfo && root.archiveInfo.archive) {
            enterArchive(root.archiveInfo.archive, root.archiveInnerPath);
        } else {
            _loadDirectory(root.currentUri, "primary");
        }
        if (root.splitPaneEnabled && root.secondaryUri.length > 0) {
            _loadDirectory(root.secondaryUri, "secondary");
        }
        refreshPlaces();
    }

    function toggleSplitPane() {
        root.splitPaneEnabled = !root.splitPaneEnabled;
        if (root.splitPaneEnabled) {
            if (!root.secondaryUri) {
                root.secondaryUri = root.currentUri || root._homeDir;
            }
            _loadDirectory(root.secondaryUri, "secondary");
        } else {
            root.activePane = "primary";
        }
    }

    function selectOpencloudSpace(spaceId) {
        root.activeOpencloudSpace = String(spaceId || "personal");
        const spaces = ListUtil.toArray(root.opencloudSpaces);
        let driveId = "";
        for (let i = 0; i < spaces.length; i++) {
            const sp = spaces[i];
            if (!sp) continue;
            if (String(sp.category || "").toLowerCase() === root.activeOpencloudSpace
                || String(sp.id || "") === root.activeOpencloudSpace) {
                driveId = String(sp.id || "");
                break;
            }
        }
        if (!driveId && spaces.length > 0 && spaces[0]) {
            driveId = String(spaces[0].id || "");
        }
        const host = root.opencloudAccount && root.opencloudAccount.serverUrl
            ? String(root.opencloudAccount.serverUrl).replace(/^https?:\/\//, "").replace(/\/+$/, "")
            : "cloud.attodao.cc";
        navigateTo("opencloud://" + host + "/" + (driveId || root.activeOpencloudSpace), true);
    }

    // ==================== SELECTION & CLIPBOARD ====================

    function clearSelection() {
        root.selectedIds = [];
        root.selectMode = false;
    }

    function toggleItemSelected(itemId) {
        const idStr = String(itemId || "");
        if (!idStr) return;
        const list = ListUtil.toArray(root.selectedIds);
        const idx = list.indexOf(idStr);
        if (idx >= 0) {
            list.splice(idx, 1);
        } else {
            list.push(idStr);
        }
        root.selectedIds = list;
        if (list.length > 0) root.selectMode = true;
    }

    function selectAllVisible(visibleEntries) {
        const arr = ListUtil.toArray(visibleEntries);
        const ids = [];
        for (let i = 0; i < arr.length; i++) {
            const e = arr[i];
            if (!e) continue;
            ids.push(String(e.id !== undefined ? e.id : (e.path || e.innerPath || e.name || "")));
        }
        root.selectedIds = ids;
        if (ids.length > 0) root.selectMode = true;
    }

    function focusItem(item) {
        root.focusedItem = item || null;
        root.sha256Value = "";
        root.shareLinks = [];
        if (!item) {
            root.previewData = null;
            return;
        }
        if (root.inArchive && root.archiveInfo && root.archiveInfo.archive && !item.isDir) {
            _loadArchivePreview(root.archiveInfo.archive, String(item.innerPath || item.name || ""));
        } else if (FilesAppModel.detectScheme(root.currentUri) === "local" && item.path) {
            _loadLocalPreview(String(item.path));
        } else {
            root.previewData = null;
        }
    }

    function setClipboard(op, sources) {
        const arr = ListUtil.toArray(sources);
        if (arr.length === 0) {
            root.clipboard = null;
            return;
        }
        root.clipboard = { op: op === "cut" ? "cut" : "copy", sources: arr };
    }

    // ==================== DIRECTORY & ARCHIVE LISTING ====================

    function _applyListResult(isSec, parsed, failed) {
        if (isSec) root.secondaryLoading = false;
        else root.loading = false;
        if (parsed && parsed.ok) {
            const ents = ListUtil.toArray(parsed.entries);
            if (isSec) {
                root.secondaryEntries = ents;
                root.secondaryFreeBytes = Number(parsed.freeBytes) || 0;
                root.secondaryTotalBytes = Number(parsed.totalBytes) || 0;
            } else {
                root.entries = ents;
                root.freeBytes = Number(parsed.freeBytes) || 0;
                root.totalBytes = Number(parsed.totalBytes) || 0;
                root.errorText = "";
            }
        } else if (!isSec) {
            root.errorText = (parsed && parsed.error)
                ? String(parsed.error)
                : (failed ? Strings.t("files.error.generic", Config.locale) : root.errorText);
        }
    }

    function _applyArchiveListResult(parsed, failed) {
        root.loading = false;
        if (parsed && parsed.ok) {
            root.inArchive = true;
            root.archiveInfo = {
                archive: String(parsed.archive || root._pendingArchivePath),
                name: String(parsed.archive || root._pendingArchivePath).split("/").pop() || "archive",
                format: String(parsed.format || ""),
                packedBytes: Number(parsed.packedBytes) || 0,
                unpackedBytes: Number(parsed.unpackedBytes) || 0,
                ratioPercent: Number(parsed.ratioPercent) || 0,
                entryCount: Number(parsed.entryCount) || 0,
                encrypted: !!parsed.encrypted,
                multiRoot: !!parsed.multiRoot
            };
            root.archiveInnerPath = String(parsed.inner || root._pendingArchiveInner || "");
            root.entries = ListUtil.toArray(parsed.entries);
            root.errorText = "";

            const list = ListUtil.toArray(root.tabs);
            if (list.length > 0 && root.activeTabIndex >= 0 && root.activeTabIndex < list.length) {
                const cur = list[root.activeTabIndex];
                list[root.activeTabIndex] = {
                    id: cur.id,
                    title: root.archiveInfo.name,
                    uri: cur.uri,
                    archivePath: root.archiveInfo.archive,
                    archiveInner: root.archiveInnerPath,
                    history: cur.history,
                    historyIdx: cur.historyIdx
                };
                root.tabs = list;
            }
        } else {
            root.errorText = (parsed && parsed.error)
                ? String(parsed.error)
                : (failed ? Strings.t("files.error.generic", Config.locale) : root.errorText);
        }
    }

    function _loadDirectory(uri, pane) {
        const target = String(uri || "/");
        const scheme = FilesAppModel.detectScheme(target);
        const isSec = (pane === "secondary");
        root._pendingListPane = pane || "primary";
        root._pendingListUri = target;

        if (isSec) {
            root.secondaryLoading = true;
        } else {
            root.loading = true;
            root.errorText = "";
        }

        if (root._useDaemon) {
            if (scheme === "local" || scheme === "trash") {
                root.daemonClient.call("files.list", { path: target, showHidden: !!root.showHidden }, function(ok, data, err) {
                    root._applyListResult(isSec, ok ? data : { ok: false, error: err }, !ok);
                });
            } else if (scheme === "opencloud") {
                const rest = target.replace(/^opencloud:\/\/[^/]*\/?/, "");
                const parts = rest.split("/");
                const driveId = parts.length > 0 ? parts[0] : "";
                const relPath = parts.length > 1 ? parts.slice(1).join("/") : "";
                root.daemonClient.call("files.opencloud.list", {
                    driveId: driveId || "personal",
                    relPath: relPath,
                    showHidden: !!root.showHidden
                }, function(ok, data, err) {
                    root._applyListResult(isSec, ok ? data : { ok: false, error: err }, !ok);
                });
            } else {
                root.daemonClient.call("files.remote.list", { uri: target, showHidden: !!root.showHidden }, function(ok, data, err) {
                    root._applyListResult(isSec, ok ? data : { ok: false, error: err }, !ok);
                });
            }
            return;
        }

        if (listProc.running) {
            listProc.running = false;
        }
        listStdout.buf = "";

        if (scheme === "local" || scheme === "trash") {
            const args = ["list", "--path", target];
            if (root.showHidden) args.push("--show-hidden");
            listProc.command = _helperCommand("pale-flint-files-fs", root._fsFallback, args);
            listProc.running = true;
        } else if (scheme === "opencloud") {
            const rest = target.replace(/^opencloud:\/\/[^/]*\/?/, "");
            const parts = rest.split("/");
            const driveId = parts.length > 0 ? parts[0] : "";
            const relPath = parts.length > 1 ? parts.slice(1).join("/") : "";
            const args = ["list", "--drive-id", driveId || "personal"];
            if (relPath) {
                args.push("--rel-path", relPath);
            }
            if (root.showHidden) args.push("--show-hidden");
            listProc.command = _helperCommand("pale-flint-files-opencloud", root._opencloudFallback, args);
            listProc.running = true;
        } else {
            const args = ["list", "--uri", target];
            if (root.showHidden) args.push("--show-hidden");
            listProc.command = _helperCommand("pale-flint-files-remote", root._remoteFallback, args);
            listProc.running = true;
        }
    }

    function enterArchive(archivePath, innerPath) {
        const arc = String(archivePath || "");
        if (!arc) return;
        root._pendingArchivePath = arc;
        root._pendingArchiveInner = String(innerPath || "");
        root.loading = true;
        root.errorText = "";

        if (root._useDaemon) {
            root.daemonClient.call("files.archive.list", {
                archive: arc,
                inner: root._pendingArchiveInner
            }, function(ok, data, err) {
                root._applyArchiveListResult(ok ? data : { ok: false, error: err }, !ok);
            });
            return;
        }

        if (archiveListProc.running) {
            archiveListProc.running = false;
        }
        archiveListStdout.buf = "";
        const args = ["list", "--archive", arc];
        if (root._pendingArchiveInner.length > 0) {
            args.push("--inner", root._pendingArchiveInner);
        }
        archiveListProc.command = _helperCommand("pale-flint-files-archive", root._archiveFallback, args);
        archiveListProc.running = true;
    }

    function exitArchive() {
        if (!root.inArchive || !root.archiveInfo || !root.archiveInfo.archive) return;
        const arcPath = String(root.archiveInfo.archive);
        const idx = arcPath.lastIndexOf("/");
        const parentDir = idx > 0 ? arcPath.slice(0, idx) : "/";
        navigateTo(parentDir, true);
    }

    Process {
        id: listProc
        stdout: SplitParser {
            id: listStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function(exitCode) {
            const isSec = root._pendingListPane === "secondary";
            if (isSec) root.secondaryLoading = false;
            else root.loading = false;

            const raw = listStdout.buf.trim();
            if (!raw) {
                if (!isSec && exitCode !== 0) root.errorText = Strings.t("files.error.generic", Config.locale);
                return;
            }
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    const ents = ListUtil.toArray(parsed.entries);
                    if (isSec) {
                        root.secondaryEntries = ents;
                        root.secondaryFreeBytes = Number(parsed.freeBytes) || 0;
                        root.secondaryTotalBytes = Number(parsed.totalBytes) || 0;
                    } else {
                        root.entries = ents;
                        root.freeBytes = Number(parsed.freeBytes) || 0;
                        root.totalBytes = Number(parsed.totalBytes) || 0;
                        root.errorText = "";
                    }
                } else if (!isSec) {
                    root.errorText = (parsed && parsed.error) ? String(parsed.error) : Strings.t("files.error.generic", Config.locale);
                }
            } catch (e) {
                if (!isSec) root.errorText = Strings.t("files.error.generic", Config.locale);
            }
        }
    }

    Process {
        id: archiveListProc
        stdout: SplitParser {
            id: archiveListStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function(exitCode) {
            root.loading = false;
            const raw = archiveListStdout.buf.trim();
            if (!raw) {
                if (exitCode !== 0) root.errorText = Strings.t("files.error.generic", Config.locale);
                return;
            }
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    root.inArchive = true;
                    root.archiveInfo = {
                        archive: String(parsed.archive || root._pendingArchivePath),
                        name: String(parsed.archive || root._pendingArchivePath).split("/").pop() || "archive",
                        format: String(parsed.format || ""),
                        packedBytes: Number(parsed.packedBytes) || 0,
                        unpackedBytes: Number(parsed.unpackedBytes) || 0,
                        ratioPercent: Number(parsed.ratioPercent) || 0,
                        entryCount: Number(parsed.entryCount) || 0,
                        encrypted: !!parsed.encrypted,
                        multiRoot: !!parsed.multiRoot
                    };
                    root.archiveInnerPath = String(parsed.inner || root._pendingArchiveInner || "");
                    root.entries = ListUtil.toArray(parsed.entries);
                    root.errorText = "";

                    const list = ListUtil.toArray(root.tabs);
                    if (list.length > 0 && root.activeTabIndex >= 0 && root.activeTabIndex < list.length) {
                        const cur = list[root.activeTabIndex];
                        list[root.activeTabIndex] = {
                            id: cur.id,
                            title: root.archiveInfo.name,
                            uri: cur.uri,
                            archivePath: root.archiveInfo.archive,
                            archiveInner: root.archiveInnerPath,
                            history: cur.history,
                            historyIdx: cur.historyIdx
                        };
                        root.tabs = list;
                    }
                } else {
                    root.errorText = (parsed && parsed.error) ? String(parsed.error) : Strings.t("files.error.generic", Config.locale);
                }
            } catch (e) {
                root.errorText = Strings.t("files.error.generic", Config.locale);
            }
        }
    }

    // ==================== PLACES, BOOKMARKS, SSH, OPENCLOUD SPACES ====================

    function refreshPlaces() {
        if (root._useDaemon) {
            root.daemonClient.call("files.places", {}, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    root.places = ListUtil.toArray(parsed.places);
                    root.mounts = ListUtil.toArray(parsed.mounts);
                    if (parsed.trash && typeof parsed.trash === "object") {
                        root.trashSummary = parsed.trash;
                    }
                }
            });
            return;
        }
        if (placesProc.running) return;
        placesStdout.buf = "";
        placesProc.command = _helperCommand("pale-flint-files-fs", root._fsFallback, ["places"]);
        placesProc.running = true;
    }

    Process {
        id: placesProc
        stdout: SplitParser {
            id: placesStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function() {
            const raw = placesStdout.buf.trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    root.places = ListUtil.toArray(parsed.places);
                    root.mounts = ListUtil.toArray(parsed.mounts);
                    if (parsed.trash && typeof parsed.trash === "object") {
                        root.trashSummary = parsed.trash;
                    }
                }
            } catch (e) {}
        }
    }

    function refreshBookmarks() {
        if (root._useDaemon) {
            root.daemonClient.call("files.remote.bookmarks_list", {}, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    root.bookmarks = ListUtil.toArray(parsed.bookmarks);
                }
            });
            return;
        }
        if (bookmarksProc.running) return;
        bookmarksStdout.buf = "";
        bookmarksProc.command = _helperCommand("pale-flint-files-remote", root._remoteFallback, ["bookmarks-list"]);
        bookmarksProc.running = true;
    }

    Process {
        id: bookmarksProc
        stdout: SplitParser {
            id: bookmarksStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function() {
            const raw = bookmarksStdout.buf.trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    root.bookmarks = ListUtil.toArray(parsed.bookmarks);
                }
            } catch (e) {}
        }
    }

    function refreshSshHosts() {
        if (root._useDaemon) {
            root.daemonClient.call("files.ssh_hosts", {}, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    root.sshHosts = ListUtil.toArray(parsed.hosts);
                }
            });
            return;
        }
        if (sshHostsProc.running) return;
        sshHostsStdout.buf = "";
        sshHostsProc.command = _helperCommand("pale-flint-files-fs", root._fsFallback, ["ssh-hosts"]);
        sshHostsProc.running = true;
    }

    Process {
        id: sshHostsProc
        stdout: SplitParser {
            id: sshHostsStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function() {
            const raw = sshHostsStdout.buf.trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    root.sshHosts = ListUtil.toArray(parsed.hosts);
                }
            } catch (e) {}
        }
    }

    function refreshOpencloudSpaces() {
        if (root._useDaemon) {
            root.daemonClient.call("files.opencloud.spaces", {}, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    root.opencloudSpaces = ListUtil.toArray(parsed.drives || parsed.spaces);
                }
            });
            return;
        }
        if (ocSpacesProc.running) return;
        ocSpacesStdout.buf = "";
        ocSpacesProc.command = _helperCommand("pale-flint-files-opencloud", root._opencloudFallback, ["spaces"]);
        ocSpacesProc.running = true;
    }

    Process {
        id: ocSpacesProc
        stdout: SplitParser {
            id: ocSpacesStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function() {
            const raw = ocSpacesStdout.buf.trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    root.opencloudSpaces = ListUtil.toArray(parsed.drives);
                }
            } catch (e) {}
        }
    }

    // ==================== PREVIEW & SHA-256 ====================

    function _loadLocalPreview(path) {
        if (root._useDaemon) {
            root.daemonClient.call("files.preview", { path: String(path) }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    root.previewData = parsed;
                }
            });
            return;
        }
        if (previewProc.running) previewProc.running = false;
        previewStdout.buf = "";
        previewProc.command = _helperCommand("pale-flint-files-fs", root._fsFallback, ["preview", "--path", String(path)]);
        previewProc.running = true;
    }

    function _loadArchivePreview(archivePath, innerPath) {
        if (root._useDaemon) {
            root.daemonClient.call("files.archive.preview_entry", {
                archive: String(archivePath),
                entry: String(innerPath)
            }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    root.previewData = parsed;
                }
            });
            return;
        }
        if (previewProc.running) previewProc.running = false;
        previewStdout.buf = "";
        previewProc.command = _helperCommand("pale-flint-files-archive", root._archiveFallback, [
            "preview-entry", "--archive", String(archivePath), "--entry", String(innerPath)
        ]);
        previewProc.running = true;
    }

    Process {
        id: previewProc
        stdout: SplitParser {
            id: previewStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function() {
            const raw = previewStdout.buf.trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok) {
                    root.previewData = parsed;
                }
            } catch (e) {}
        }
    }

    function computeSha256(path) {
        if (!path) return;
        if (root._useDaemon) {
            root.sha256Loading = true;
            root.sha256Value = "";
            root.daemonClient.call("files.sha256", { path: String(path) }, function(ok, parsed) {
                root.sha256Loading = false;
                if (ok && parsed && parsed.ok && parsed.sha256) {
                    root.sha256Value = String(parsed.sha256);
                }
            });
            return;
        }
        if (shaProc.running) return;
        root.sha256Loading = true;
        root.sha256Value = "";
        shaStdout.buf = "";
        shaProc.command = _helperCommand("pale-flint-files-fs", root._fsFallback, ["sha256", "--path", String(path)]);
        shaProc.running = true;
    }

    Process {
        id: shaProc
        stdout: SplitParser {
            id: shaStdout
            property string buf: ""
            splitMarker: ""
            onRead: function(chunk) { buf += chunk; }
        }
        onExited: function() {
            root.sha256Loading = false;
            const raw = shaStdout.buf.trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.ok && parsed.sha256) {
                    root.sha256Value = String(parsed.sha256);
                }
            } catch (e) {}
        }
    }

    // ==================== QUICK ONE-SHOT ACTIONS ====================

    Component {
        id: oneshotProcComp
        Process {
            property var onDoneFn: null
            property string outBuf: ""
            stdout: SplitParser {
                splitMarker: ""
                onRead: function(chunk) { parent.outBuf += chunk; }
            }
            onExited: function(code) {
                let parsed = null;
                try {
                    if (outBuf.trim().length > 0) parsed = JSON.parse(outBuf.trim());
                } catch (e) {}
                if (typeof onDoneFn === "function") onDoneFn(code, parsed);
                destroy();
            }
        }
    }

    function _runOneshot(binName, fallbackPath, args, envMap, cb) {
        const proc = oneshotProcComp.createObject(root, {
            command: _helperCommand(binName, fallbackPath, args),
            onDoneFn: cb || null
        });
        if (envMap && typeof envMap === "object") {
            proc.environment = envMap;
        }
        proc.running = true;
    }

    function openItemExternal(path) {
        if (!path) return;
        if (root._useDaemon) {
            root.daemonClient.call("files.open_xdg", { path: String(path) }, null);
            return;
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, ["open-xdg", "--path", String(path)], null, null);
    }

    function openInTerminal(dirPath) {
        const target = String(dirPath || root.currentUri || root._homeDir);
        if (root._useDaemon) {
            root.daemonClient.call("files.open_terminal", { path: target }, null);
            return;
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, ["open-terminal", "--path", target], null, null);
    }

    function copyTextToClipboard(text) {
        const s = String(text || "");
        if (!s) return;
        if (root._useDaemon) {
            root.daemonClient.call("clipboard.copy", { text: s }, null);
            showToast(Strings.t("files.toast.pathCopied", Config.locale));
            return;
        }
        const proc = oneshotProcComp.createObject(root, {
            command: ["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", s]
        });
        proc.running = true;
        showToast(Strings.t("files.toast.pathCopied", Config.locale));
    }

    function createFolder(name) {
        const n = String(name || "").trim();
        if (!n) return;
        const base = String(root.currentUri || "").replace(/\/+$/, "");
        const target = base + "/" + n;
        if (root._useDaemon) {
            root.daemonClient.call("files.mkdir", { path: target, parents: true }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    showToast(Strings.t("files.toast.created", Config.locale, { name: n }));
                    refreshCurrent();
                }
            });
            return;
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, ["mkdir", "--path", target, "--parents"], null, function(code) {
            if (code === 0) {
                showToast(Strings.t("files.toast.created", Config.locale, { name: n }));
                refreshCurrent();
            }
        });
    }

    function renameItem(srcPath, newName) {
        if (!srcPath || !newName) return;
        if (root._useDaemon) {
            root.daemonClient.call("files.rename", { src: String(srcPath), name: String(newName) }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    showToast(Strings.t("files.toast.renamed", Config.locale, { name: String(newName) }));
                    refreshCurrent();
                }
            });
            return;
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, ["rename", "--src", String(srcPath), "--name", String(newName)], null, function(code) {
            if (code === 0) {
                showToast(Strings.t("files.toast.renamed", Config.locale, { name: String(newName) }));
                refreshCurrent();
            }
        });
    }

    function trashPaths(paths) {
        const arr = ListUtil.toArray(paths);
        if (arr.length === 0) return;
        if (root._useDaemon) {
            root.daemonClient.call("files.trash", { paths: arr.map(function(p) { return String(p); }) }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    showToast(Strings.t("files.toast.trashed", Config.locale, { count: arr.length }));
                    clearSelection();
                    refreshCurrent();
                }
            });
            return;
        }
        const args = ["trash"];
        for (let i = 0; i < arr.length; i++) {
            args.push("--path", String(arr[i]));
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, args, null, function(code) {
            if (code === 0) {
                showToast(Strings.t("files.toast.trashed", Config.locale, { count: arr.length }));
                clearSelection();
                refreshCurrent();
            }
        });
    }

    function restoreTrashNames(names) {
        const arr = ListUtil.toArray(names);
        if (arr.length === 0) return;
        if (root._useDaemon) {
            root.daemonClient.call("files.restore", { names: arr.map(function(n) { return String(n); }) }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    showToast(Strings.t("files.toast.restored", Config.locale, { count: arr.length }));
                    clearSelection();
                    refreshCurrent();
                }
            });
            return;
        }
        const args = ["restore"];
        for (let i = 0; i < arr.length; i++) {
            args.push("--name", String(arr[i]));
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, args, null, function(code) {
            if (code === 0) {
                showToast(Strings.t("files.toast.restored", Config.locale, { count: arr.length }));
                clearSelection();
                refreshCurrent();
            }
        });
    }

    function emptyTrash() {
        if (root._useDaemon) {
            root.daemonClient.call("files.empty_trash", {}, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    clearSelection();
                    refreshCurrent();
                }
            });
            return;
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, ["empty-trash"], null, function(code) {
            if (code === 0) {
                clearSelection();
                refreshCurrent();
            }
        });
    }

    function ejectMount(deviceOrMount) {
        if (!deviceOrMount) return;
        if (root._useDaemon) {
            root.daemonClient.call("files.eject", { device: String(deviceOrMount) }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    showToast(Strings.t("files.storage.ejected", Config.locale, { device: String(deviceOrMount) }));
                    refreshPlaces();
                }
            });
            return;
        }
        _runOneshot("pale-flint-files-fs", root._fsFallback, ["eject", "--device", String(deviceOrMount)], null, function(code) {
            if (code === 0) {
                showToast(Strings.t("files.storage.ejected", Config.locale, { device: String(deviceOrMount) }));
                refreshPlaces();
            }
        });
    }

    function toggleOpencloudPin(driveId, relPath, currentlyPinned, isDir) {
        if (root._useDaemon) {
            root.daemonClient.call("files.opencloud.pin", {
                driveId: String(driveId || "personal"),
                relPath: String(relPath || ""),
                unpin: !!currentlyPinned,
                isDir: !!isDir
            }, function(ok, parsed) {
                if (ok && parsed && parsed.ok) {
                    refreshCurrent();
                }
            });
            return;
        }
        const args = ["pin", "--drive-id", String(driveId || "personal"), "--rel-path", String(relPath || "")];
        if (currentlyPinned) args.push("--unpin");
        if (isDir) args.push("--is-dir");
        _runOneshot("pale-flint-files-opencloud", root._opencloudFallback, args, null, function(code) {
            if (code === 0) {
                triggerOpencloudSync();
                refreshCurrent();
            }
        });
    }

    function triggerOpencloudSync() {
        if (root._useDaemon) {
            root.daemonClient.call("files.opencloud.sync_now", {}, function(ok, parsed) {
                if (ok && parsed && parsed.syncState) {
                    root._applySyncState(parsed.syncState);
                }
            });
            return;
        }
        if (root.syncDaemonRunning && root.syncDaemonPid > 0) {
            const proc = oneshotProcComp.createObject(root, {
                command: ["kill", "-USR1", String(root.syncDaemonPid)]
            });
            proc.running = true;
        } else {
            _runOneshot("pale-flint-files-sync", root._syncFallback, ["--once"], null, function() {
                root._reloadSyncState();
            });
        }
    }

    function createShareLink(driveId, itemId, shareType, password, expiresDays, cb) {
        if (root._useDaemon) {
            root.daemonClient.call("files.opencloud.share_create", {
                driveId: String(driveId || "personal"),
                itemId: String(itemId || ""),
                type: String(shareType || "view"),
                password: password ? String(password) : "",
                generatePassword: !(password && String(password).length > 0),
                expiresDays: (expiresDays && Number(expiresDays) > 0) ? Math.round(Number(expiresDays)) : 0
            }, function(ok, parsed) {
                const success = ok && parsed && parsed.ok;
                if (success) {
                    const urlStr = (parsed.link && parsed.link.webUrl) ? parsed.link.webUrl : (parsed.webUrl || "");
                    if (urlStr) copyTextToClipboard(urlStr);
                    showToast(Strings.t("files.share.copied", Config.locale));
                }
                if (typeof cb === "function") cb(!!success, parsed);
            });
            return;
        }
        const args = ["share-create", "--drive-id", String(driveId || "personal"), "--item-id", String(itemId || ""), "--type", String(shareType || "view")];
        const env = {};
        if (password && String(password).length > 0) {
            args.push("--password-env", "PALE_FLINT_SHARE_PASSWORD");
            env["PALE_FLINT_SHARE_PASSWORD"] = String(password);
        } else {
            args.push("--generate-password");
        }
        if (expiresDays && Number(expiresDays) > 0) {
            args.push("--expires-days", String(Math.round(Number(expiresDays))));
        }
        _runOneshot("pale-flint-files-opencloud", root._opencloudFallback, args, env, function(code, parsed) {
            if (code === 0 && parsed && parsed.ok) {
                if (parsed.link && parsed.link.webUrl) {
                    copyTextToClipboard(parsed.link.webUrl);
                }
                showToast(Strings.t("files.share.copied", Config.locale));
            }
            if (typeof cb === "function") cb(code === 0, parsed);
        });
    }

    function connectRemote(proto, form, cb) {
        const valid = FilesAppModel.validateConnectInput(proto, form);
        if (!valid.ok) {
            if (typeof cb === "function") cb(false, valid.errorKey);
            return;
        }
        if (proto === "opencloud") {
            const serverUrl = String(form.serverUrl || form.url || "").trim();
            const syncMode = String(form.syncMode || "") === "selective" ? "selective" : "virtual";
            if (root._useDaemon) {
                if (String(form.authMode || "") === "token" && String(form.password || "").length > 0) {
                    root.daemonClient.call("files.opencloud.login_token", {
                        server: serverUrl,
                        username: String(form.user || "").trim() || "opencloud",
                        syncMode: syncMode,
                        secret: String(form.password)
                    }, function(ok, parsed) {
                        const success = ok && parsed && parsed.ok;
                        if (success) {
                            refreshOpencloudSpaces();
                            navigateTo(valid.uri, true);
                        }
                        if (typeof cb === "function") cb(!!success, "");
                    });
                    return;
                }
                root.daemonClient.call("files.opencloud.login", {
                    server: serverUrl,
                    syncMode: syncMode
                }, function(ok, parsed) {
                    const success = ok && parsed && parsed.ok;
                    if (success) {
                        refreshOpencloudSpaces();
                        navigateTo(valid.uri, true);
                    }
                    if (typeof cb === "function") cb(!!success, "");
                });
                return;
            }
            if (String(form.authMode || "") === "token" && String(form.password || "").length > 0) {
                const tokArgs = [
                    "login-token",
                    "--server", serverUrl,
                    "--username", String(form.user || "").trim() || "opencloud",
                    "--sync-mode", syncMode,
                    "--secret-env", "PALE_FLINT_OPENCLOUD_TOKEN"
                ];
                _runOneshot(
                    "pale-flint-files-opencloud",
                    root._opencloudFallback,
                    tokArgs,
                    { "PALE_FLINT_OPENCLOUD_TOKEN": String(form.password) },
                    function(code) {
                        const ok = code === 0;
                        if (ok) {
                            refreshOpencloudSpaces();
                            navigateTo(valid.uri, true);
                        }
                        if (typeof cb === "function") cb(ok, "");
                    }
                );
                return;
            }
            const args = ["login", "--server", serverUrl, "--sync-mode", syncMode];
            _startStreamingJob("opencloud-login", "OpenCloud Login", "pale-flint-files-opencloud", root._opencloudFallback, args, null, function(ok) {
                if (ok) {
                    refreshOpencloudSpaces();
                    navigateTo(valid.uri, true);
                }
                if (typeof cb === "function") cb(ok, "");
            });
            return;
        }
        const userStr = String(form.user || "").trim();
        let hostKey = String(form.host || "").trim();
        if (!hostKey) {
            const m = String(valid.uri || "").match(/^[a-zA-Z0-9+.-]+:\/\/(?:[^@\/]+@)?([^\/:?#]+)/);
            hostKey = m ? m[1] : String(valid.uri || "");
        }
        const accountKey = (userStr.length > 0 ? (userStr + "@") : "") + hostKey;
        const bmObj = {
            id: proto + "_" + Date.now(),
            name: String(form.host || hostKey || valid.uri),
            protocol: proto,
            uri: valid.uri,
            username: userStr,
            account: accountKey
        };
        const bmPayload = JSON.stringify(bmObj);
        function saveAndNavigate() {
            if (root._useDaemon) {
                root.daemonClient.call("files.remote.bookmarks_save", bmObj, function(ok, parsed) {
                    const success = ok && parsed && parsed.ok;
                    refreshBookmarks();
                    navigateTo(valid.uri, true);
                    if (typeof cb === "function") cb(!!success, "");
                });
                return;
            }
            _runOneshot("pale-flint-files-remote", root._remoteFallback, ["bookmarks-save", "--json", bmPayload], null, function(code) {
                refreshBookmarks();
                navigateTo(valid.uri, true);
                if (typeof cb === "function") cb(code === 0, "");
            });
        }
        const secretVal = String(form.password || "");
        if (secretVal.length > 0 && form.saveToKeyring !== false) {
            if (root._useDaemon) {
                root.daemonClient.call("files.remote.credential_store", {
                    kind: proto,
                    account: accountKey,
                    secret: secretVal
                }, function(ok, parsed) {
                    if (!ok || !parsed || !parsed.ok) {
                        if (typeof cb === "function") cb(false, "files.error.generic");
                        return;
                    }
                    saveAndNavigate();
                });
                return;
            }
            _runOneshot(
                "pale-flint-files-remote",
                root._remoteFallback,
                ["credential-store", "--kind", proto, "--account", accountKey, "--secret-env", "PALE_FLINT_REMOTE_SECRET"],
                { "PALE_FLINT_REMOTE_SECRET": secretVal },
                function(credCode) {
                    if (credCode !== 0) {
                        if (typeof cb === "function") cb(false, "files.error.generic");
                        return;
                    }
                    saveAndNavigate();
                }
            );
            return;
        }
        saveAndNavigate();
    }

    function removeBookmark(bookmarkId) {
        if (!bookmarkId) return;
        if (root._useDaemon) {
            root.daemonClient.call("files.remote.bookmarks_remove", { id: String(bookmarkId) }, function() {
                refreshBookmarks();
            });
            return;
        }
        _runOneshot("pale-flint-files-remote", root._remoteFallback, ["bookmarks-remove", "--id", String(bookmarkId)], null, function() {
            refreshBookmarks();
        });
    }

    // ==================== STREAMING TRANSFER / ARCHIVE JOBS ====================

    Component {
        id: streamingJobComp
        Process {
            property string jobId: ""
            property var onCompleteFn: null
            stdout: SplitParser {
                onRead: function(line) {
                    const txt = String(line || "").trim();
                    if (!txt) return;
                    try {
                        const ev = JSON.parse(txt);
                        root._updateJobFromEvent(parent.jobId, ev);
                    } catch (e) {}
                }
            }
            onExited: function(code) {
                root._finishJob(jobId, code === 0);
                if (typeof onCompleteFn === "function") onCompleteFn(code === 0);
                delete root._runningJobProcs[jobId];
                destroy();
            }
        }
    }

    function _startStreamingJob(kind, title, binName, fallbackPath, args, envMap, onComplete) {
        const jobId = "job_" + (root._nextJobId++);
        const job = {
            id: jobId,
            kind: kind,
            title: title,
            percent: 0,
            status: "running",
            detail: "",
            rateBytesPerSec: 0
        };
        const active = ListUtil.toArray(root._localActiveJobs);
        active.push(job);
        root._localActiveJobs = active;

        const proc = streamingJobComp.createObject(root, {
            jobId: jobId,
            command: _helperCommand(binName, fallbackPath, args),
            onCompleteFn: onComplete || null
        });
        if (envMap && typeof envMap === "object") {
            proc.environment = envMap;
        }
        root._runningJobProcs[jobId] = proc;
        proc.running = true;
        return jobId;
    }

    function _updateJobFromEvent(jobId, ev) {
        if (!ev || typeof ev !== "object") return;
        const list = ListUtil.toArray(root._localActiveJobs);
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === jobId) {
                const updated = Object.assign({}, list[i]);
                if (ev.percent !== undefined) updated.percent = Math.max(0, Math.min(100, Math.round(Number(ev.percent) || 0)));
                if (ev.currentFile) updated.detail = String(ev.currentFile);
                if (ev.rateBytesPerSec !== undefined) updated.rateBytesPerSec = Number(ev.rateBytesPerSec) || 0;
                list[i] = updated;
                root._localActiveJobs = list;
                break;
            }
        }
    }

    function _finishJob(jobId, ok) {
        const active = ListUtil.toArray(root._localActiveJobs);
        let finished = null;
        const nextActive = [];
        for (let i = 0; i < active.length; i++) {
            if (active[i] && active[i].id === jobId) {
                finished = Object.assign({}, active[i], {
                    percent: ok ? 100 : active[i].percent,
                    status: ok ? "done" : "error"
                });
            } else {
                nextActive.push(active[i]);
            }
        }
        root._localActiveJobs = nextActive;
        if (finished) {
            const recent = ListUtil.toArray(root._localRecentJobs);
            recent.unshift(finished);
            if (recent.length > 20) recent.length = 20;
            root._localRecentJobs = recent;
        }
    }

    function _startDaemonStreamingJob(kind, title, method, params, onComplete) {
        const jobId = "job_" + (root._nextJobId++);
        const job = {
            id: jobId,
            kind: kind,
            title: title,
            percent: 0,
            status: "running",
            detail: "",
            rateBytesPerSec: 0
        };
        const active = ListUtil.toArray(root._localActiveJobs);
        active.push(job);
        root._localActiveJobs = active;

        if (typeof onComplete === "function") {
            const nextCbs = Object.assign({}, root._daemonJobCallbacks);
            nextCbs[jobId] = onComplete;
            root._daemonJobCallbacks = nextCbs;
        }
        const reqParams = Object.assign({ jobId: jobId }, params || {});
        root.daemonClient.call(method, reqParams, function(ok, parsed) {
            if (!ok || (parsed && parsed.ok === false)) {
                root._finishJob(jobId, false);
                const cb = root._daemonJobCallbacks[jobId];
                if (typeof cb === "function") {
                    const nextCbs = Object.assign({}, root._daemonJobCallbacks);
                    delete nextCbs[jobId];
                    root._daemonJobCallbacks = nextCbs;
                    cb(false, parsed);
                }
            }
        });
        return jobId;
    }

    function cancelJob(jobId) {
        if (root._useDaemon && !root._runningJobProcs[jobId]) {
            root.daemonClient.call("files.job.cancel", { jobId: String(jobId) }, null);
            return;
        }
        const proc = root._runningJobProcs[jobId];
        if (proc) {
            try { proc.signal(15); } catch (e) {}
            proc.running = false;
        }
    }

    function clearRecentJobs() {
        root._localRecentJobs = [];
    }

    function startCopyOrMove(op, sources, destDir, conflictPolicy) {
        const arr = ListUtil.toArray(sources);
        if (arr.length === 0 || !destDir) return;
        const cmd = op === "move" ? "move" : "copy";
        const title = (cmd === "move" ? "Move" : "Copy") + " (" + arr.length + ")";
        if (root._useDaemon) {
            _startDaemonStreamingJob(cmd, title, "files." + cmd, {
                sources: arr.map(function(s) { return String(s); }),
                dst: String(destDir),
                conflict: String(conflictPolicy || "rename")
            }, function(ok) {
                if (ok) refreshCurrent();
            });
            return;
        }
        const args = [cmd, "--dst", String(destDir), "--conflict", String(conflictPolicy || "rename")];
        for (let i = 0; i < arr.length; i++) {
            args.push("--src", String(arr[i]));
        }
        _startStreamingJob(cmd, title, "pale-flint-files-fs", root._fsFallback, args, null, function(ok) {
            if (ok) refreshCurrent();
        });
    }

    function startExtractArchive(opts) {
        if (!opts || !opts.archive || !opts.dest) return;
        const sel = ListUtil.toArray(opts.entries);
        const arcName = String(opts.archive).split("/").pop() || "archive";
        if (root._useDaemon) {
            _startDaemonStreamingJob("extract", "Extract " + arcName, "files.archive.extract", {
                archive: String(opts.archive),
                dest: String(opts.dest),
                conflict: String(opts.conflict || "ask"),
                smartFolder: !!opts.smartFolder,
                entries: sel.map(function(e) { return String(e); }),
                password: opts.password ? String(opts.password) : ""
            }, function(ok) {
                if (ok) {
                    showToast(Strings.t("files.toast.extracted", Config.locale, { dir: String(opts.dest) }));
                    refreshCurrent();
                    if (opts.openAfter) navigateTo(String(opts.dest), true);
                }
            });
            return;
        }
        const args = ["extract", "--archive", String(opts.archive), "--dest", String(opts.dest), "--conflict", String(opts.conflict || "ask")];
        if (opts.smartFolder) args.push("--smart-folder");
        if (sel.length > 0) {
            args.push("--entries-json", JSON.stringify(sel));
        }
        const env = {};
        if (opts.password && String(opts.password).length > 0) {
            args.push("--password-env", "PALE_FLINT_ARCHIVE_PASSWORD");
            env["PALE_FLINT_ARCHIVE_PASSWORD"] = String(opts.password);
        }
        _startStreamingJob("extract", "Extract " + arcName, "pale-flint-files-archive", root._archiveFallback, args, env, function(ok) {
            if (ok) {
                showToast(Strings.t("files.toast.extracted", Config.locale, { dir: String(opts.dest) }));
                refreshCurrent();
                if (opts.openAfter) navigateTo(String(opts.dest), true);
            }
        });
    }

    function startCreateArchive(opts) {
        const srcs = ListUtil.toArray(opts && opts.sources);
        if (!opts || !opts.output || srcs.length === 0) return;
        const outName = String(opts.output).split("/").pop() || "archive";
        if (root._useDaemon) {
            _startDaemonStreamingJob("compress", "Compress " + outName, "files.archive.create", {
                output: String(opts.output),
                format: String(opts.format || "zip"),
                level: String(opts.level || "normal"),
                excludeJunk: !!opts.excludeJunk,
                password: opts.password ? String(opts.password) : "",
                sources: srcs.map(function(s) { return String(s); })
            }, function(ok) {
                if (ok) {
                    showToast(Strings.t("files.toast.compressed", Config.locale, { name: outName }));
                    refreshCurrent();
                }
            });
            return;
        }
        const args = [
            "create",
            "--output", String(opts.output),
            "--format", String(opts.format || "zip"),
            "--level", String(opts.level || "normal")
        ];
        if (opts.excludeJunk) args.push("--exclude-junk");
        const env = {};
        if (opts.password && String(opts.password).length > 0) {
            args.push("--password-env", "PALE_FLINT_ARCHIVE_PASSWORD");
            env["PALE_FLINT_ARCHIVE_PASSWORD"] = String(opts.password);
        }
        for (let i = 0; i < srcs.length; i++) {
            args.push("--src", String(srcs[i]));
        }
        _startStreamingJob("compress", "Compress " + outName, "pale-flint-files-archive", root._archiveFallback, args, env, function(ok) {
            if (ok) {
                showToast(Strings.t("files.toast.compressed", Config.locale, { name: outName }));
                refreshCurrent();
            }
        });
    }
}
