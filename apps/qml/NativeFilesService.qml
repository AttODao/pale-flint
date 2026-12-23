// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import PaleFlint.Native 1.0
import core 1.0

// Native C++20/Qt6 Files service backed by out-of-process DaemonBridge (pale-flintd)
// and incremental C++ FilesEntryListModel (zero Quickshell imports, zero Go CGO).
QtObject {
    id: root

    property bool active: true
    property var daemonBridge: null
    property var stateIo: null

    readonly property bool _daemonConnected: !!(root.daemonBridge && root.daemonBridge.connected)
    readonly property string _homeDir: FilesAppModel.normalizeLocationUri(Config.homeDir || AppHost.env("HOME") || "/") || "/"

    // Incremental C++ QAbstractListModels consumed by FilesPane ListView & GridView.
    readonly property FilesEntryListModel entryListModel: FilesEntryListModel {}
    readonly property FilesEntryListModel secondaryEntryListModel: FilesEntryListModel {}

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
    property string activePane: "primary"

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
    property string activeOpencloudSpace: "personal"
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
    property var clipboard: null

    // View / Sort / Filter
    property string viewMode: "list"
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
    property var activeJobs: []
    property var recentJobs: []
    property string toastText: ""

    property var _pendingCallbacks: ({})
    property var _daemonJobCallbacks: ({})
    property bool _initialized: false
    property bool _hasEverConnected: false
    property int _nextTabId: 1
    property int _nextJobId: 1
    property int _primaryListReqId: 0
    property int _secondaryListReqId: 0

    property ProcessRunner _procRunner: ProcessRunner {}

    property Timer _toastTimer: Timer {
        interval: 3200
        repeat: false
        onTriggered: root.toastText = ""
    }

    property Connections _bridgeConn: Connections {
        target: root.daemonBridge
        enabled: root.daemonBridge !== null

        function onConnectedChanged() {
            if (root.daemonBridge && root.daemonBridge.connected) {
                root._hasEverConnected = true;
                if (root._initialized) {
                    root._refreshAllOnConnect();
                }
            }
        }

        function onLastErrorChanged() {
            if (root.daemonBridge && !root.daemonBridge.connected && root._initialized) {
                const err = String(root.daemonBridge.lastError || "");
                if (err.length > 0 && root.loading) {
                    root.loading = false;
                    root.secondaryLoading = false;
                    root.errorText = err;
                }
            }
        }

        function onResponseReceived(id, ok, data, error) {
            const key = String(id);
            const cb = root._pendingCallbacks[key];
            if (cb) {
                delete root._pendingCallbacks[key];
                cb(ok, data, error);
            }
        }

        function onEventReceived(event, data) {
            if (event === "files.job") {
                root._handleJobEvent(data);
            } else if (event === "files.sync_state") {
                root._applySyncState(data);
            }
        }
    }

    function _isInitialConnecting() {
        return !root._daemonConnected
            && !root._hasEverConnected
            && root.daemonBridge !== null
            && String(root.daemonBridge.lastError || "").length === 0;
    }

    function _callDaemon(method, params, cb) {
        if (!root._daemonConnected) {
            if (root._isInitialConnecting()) {
                return -1;
            }
            if (cb) cb(false, null, "pale-flintd not connected");
            return -1;
        }
        const id = root.daemonBridge.request(method, params || ({}));
        if (id > 0 && cb) {
            root._pendingCallbacks[String(id)] = cb;
        } else if (id <= 0 && cb) {
            cb(false, null, "pale-flintd request failed");
        }
        return id;
    }

    function showToast(msg) {
        root.toastText = String(msg || "");
        if (root.toastText.length > 0) {
            root._toastTimer.restart();
        } else {
            root._toastTimer.stop();
        }
    }

    function _showToast(msg) {
        root.showToast(msg);
    }

    function _makeTab(uri, archivePath, archiveInner) {
        const u = FilesAppModel.normalizeLocationUri(uri || root._homeDir || "/") || "/";
        const arc = String(archivePath || "");
        const inner = String(archiveInner || "");
        return {
            id: "tab_" + (root._nextTabId++),
            uri: u,
            title: FilesAppModel.tabTitle(u, root._homeDir, arc),
            archivePath: arc,
            archiveInner: inner,
            backStack: [],
            forwardStack: []
        };
    }

    function _refreshAllOnConnect() {
        root.refreshPlaces();
        root.refreshBookmarks();
        root.refreshSshHosts();
        root.refreshOpencloudStatus();
        root.refreshOpencloudSpaces();
        root.refreshCurrent();
        if (root.splitPaneEnabled && root.secondaryUri.length > 0) {
            root.refreshSecondary();
        }
    }

    function initializeDefault() {
        root._initialized = true;
        const startUri = root._homeDir || "/";
        if (ListUtil.toArray(root.tabs).length === 0) {
            root.tabs = [root._makeTab(startUri, "", "")];
            root.activeTabIndex = 0;
        }
        if (!root.secondaryUri) {
            root.secondaryUri = startUri;
        }
        if (root._daemonConnected) {
            root._refreshAllOnConnect();
        }
    }

    function initializeWithPath(uri) {
        root._initialized = true;
        const home = root._homeDir || "/";
        if (!root.secondaryUri) {
            root.secondaryUri = home;
        }
        const target = FilesAppModel.normalizeLocationUri(uri || home) || home;
        if (FilesAppModel.detectScheme(target) === "local" && FilesAppModel.isArchiveName(target)) {
            const up = FilesAppModel.parentLocation(target, null, "");
            const parentDir = (up && up.uri) ? up.uri : home;
            root.tabs = [root._makeTab(parentDir, target, "")];
            root.activeTabIndex = 0;
            root.inArchive = true;
            root.archiveInfo = {
                archive: target,
                path: target,
                name: FilesAppModel.tabTitle(parentDir, root._homeDir, target),
                format: FilesAppModel.archiveFormatFromName(target),
                packedBytes: 0,
                unpackedBytes: 0,
                ratioPercent: 0,
                entryCount: 0,
                encrypted: false,
                multiRoot: false
            };
            root.archiveInnerPath = "";
        } else {
            root.tabs = [root._makeTab(target, "", "")];
            root.activeTabIndex = 0;
            root.inArchive = false;
            root.archiveInfo = null;
            root.archiveInnerPath = "";
        }
        if (root._daemonConnected) {
            root._refreshAllOnConnect();
        }
    }

    function openNewTab(uri) {
        const list = ListUtil.toArray(root.tabs).slice();
        const target = FilesAppModel.normalizeLocationUri(uri || root.currentUri || root._homeDir || "/") || "/";
        list.push(root._makeTab(target, "", ""));
        root.tabs = list;
        root.activeTabIndex = list.length - 1;
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";
        root._loadDirectory(target, "primary");
    }

    function closeTab(idx) {
        const list = ListUtil.toArray(root.tabs).slice();
        if (list.length <= 1) return;
        const rawIdx = (idx === undefined || idx === null) ? root.activeTabIndex : Number(idx);
        const i = Math.max(0, Math.min(list.length - 1, rawIdx));
        list.splice(i, 1);
        root.tabs = list;
        const nextIdx = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
        root.switchTab(nextIdx);
    }

    function switchTab(idx) {
        const list = ListUtil.toArray(root.tabs);
        if (list.length === 0) return;
        const i = Math.max(0, Math.min(list.length - 1, Number(idx)));
        root.activeTabIndex = i;
        const tab = list[i];
        root.clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";
        if (tab && tab.archivePath && String(tab.archivePath).length > 0) {
            root.enterArchive(String(tab.archivePath), String(tab.archiveInner || ""));
        } else {
            root.inArchive = false;
            root.archiveInfo = null;
            root.archiveInnerPath = "";
            root._loadDirectory(tab ? tab.uri : "/", "primary");
        }
    }

    function navigateTo(uri, pushHistory) {
        const target = FilesAppModel.normalizeLocationUri(uri);
        if (target.length === 0) return;
        root._initialized = true;
        if (!root.secondaryUri) {
            root.secondaryUri = root._homeDir || "/";
        }

        if (root.activePane === "secondary" && root.splitPaneEnabled) {
            root.secondaryUri = target;
            root._loadDirectory(target, "secondary");
            return;
        }

        if (FilesAppModel.detectScheme(target) === "local" && FilesAppModel.isArchiveName(target)) {
            if (ListUtil.toArray(root.tabs).length === 0) {
                const up = FilesAppModel.parentLocation(target, null, "");
                root.tabs = [root._makeTab((up && up.uri) ? up.uri : root._homeDir, target, "")];
                root.activeTabIndex = 0;
            }
            root.enterArchive(target, "");
            return;
        }

        const list = ListUtil.toArray(root.tabs).slice();
        if (list.length === 0) {
            list.push(root._makeTab(target, "", ""));
            root.tabs = list;
            root.activeTabIndex = 0;
        } else {
            const idx = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
            const cur = Object.assign({}, list[idx]);
            if (pushHistory !== false && cur.uri && cur.uri !== target) {
                const bs = ListUtil.toArray(cur.backStack).slice();
                bs.push(cur.uri);
                cur.backStack = bs.slice(-30);
                cur.forwardStack = [];
            }
            cur.uri = target;
            cur.archivePath = "";
            cur.archiveInner = "";
            cur.title = FilesAppModel.tabTitle(target, root._homeDir, "");
            list[idx] = cur;
            root.tabs = list;
        }
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";
        root._loadDirectory(target, "primary");
    }

    function navigateBack() {
        const list = ListUtil.toArray(root.tabs).slice();
        if (list.length === 0) return;
        const idx = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
        const cur = Object.assign({}, list[idx]);
        const bs = ListUtil.toArray(cur.backStack).slice();
        if (bs.length === 0) return;
        const prev = bs.pop();
        const fs = ListUtil.toArray(cur.forwardStack).slice();
        fs.push(cur.uri);
        cur.backStack = bs;
        cur.forwardStack = fs;
        cur.uri = prev;
        cur.archivePath = "";
        cur.archiveInner = "";
        cur.title = FilesAppModel.tabTitle(prev, root._homeDir, "");
        list[idx] = cur;
        root.tabs = list;
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";
        root._loadDirectory(prev, "primary");
    }

    function navigateForward() {
        const list = ListUtil.toArray(root.tabs).slice();
        if (list.length === 0) return;
        const idx = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
        const cur = Object.assign({}, list[idx]);
        const fs = ListUtil.toArray(cur.forwardStack).slice();
        if (fs.length === 0) return;
        const next = fs.pop();
        const bs = ListUtil.toArray(cur.backStack).slice();
        bs.push(cur.uri);
        cur.backStack = bs;
        cur.forwardStack = fs;
        cur.uri = next;
        cur.archivePath = "";
        cur.archiveInner = "";
        cur.title = FilesAppModel.tabTitle(next, root._homeDir, "");
        list[idx] = cur;
        root.tabs = list;
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";
        root._loadDirectory(next, "primary");
    }

    function navigateUp() {
        if (root.activePane === "secondary" && root.splitPaneEnabled) {
            const upSec = FilesAppModel.parentLocation(root.secondaryUri, null, "");
            if (upSec && upSec.uri && upSec.uri !== root.secondaryUri) {
                root.navigateTo(upSec.uri, true);
            }
            return;
        }
        const up = FilesAppModel.parentLocation(
            root.currentUri,
            root.inArchive ? root.archiveInfo : null,
            root.archiveInnerPath
        );
        if (up && up.inArchive && root.archiveInfo && (root.archiveInfo.archive || root.archiveInfo.path)) {
            root.enterArchive(String(root.archiveInfo.archive || root.archiveInfo.path), up.innerPath);
        } else if (up && up.uri && (root.inArchive || up.uri !== root.currentUri)) {
            root.navigateTo(up.uri, true);
        }
    }

    function refreshPlaces() {
        root._callDaemon("files.places", {}, function(ok, data) {
            if (!ok || !data || data.ok === false) return;
            root.places = ListUtil.toArray(data.places);
            root.mounts = ListUtil.toArray(data.mounts);
            if (data.trash && typeof data.trash === "object") {
                root.trashSummary = data.trash;
            }
        });
    }

    function refreshBookmarks() {
        root._callDaemon("files.remote.bookmarks_list", {}, function(ok, data) {
            if (!ok || !data || data.ok === false) return;
            root.bookmarks = ListUtil.toArray(data.bookmarks);
        });
    }

    function refreshSshHosts() {
        root._callDaemon("files.ssh_hosts", {}, function(ok, data) {
            if (!ok || !data || data.ok === false) return;
            root.sshHosts = ListUtil.toArray(data.hosts);
        });
    }

    function refreshOpencloudStatus() {
        root._callDaemon("files.opencloud.status", {}, function(ok, data) {
            if (!ok || !data || data.ok === false) return;
            root._applySyncState(data);
        });
    }

    function refreshOpencloudSpaces() {
        root._callDaemon("files.opencloud.spaces", {}, function(ok, data) {
            if (!ok || !data || data.ok === false) return;
            root.opencloudSpaces = ListUtil.toArray(data.drives || data.spaces);
        });
    }

    function _applySyncState(data) {
        if (!data || typeof data !== "object") return;
        const st = (data.syncState && typeof data.syncState === "object") ? data.syncState : data;
        root.syncStatus = st;
        if (data.account && typeof data.account === "object") {
            root.opencloudAccount = data.account;
        } else if (st.account && typeof st.account === "object") {
            root.opencloudAccount = st.account;
        }
        if (data.drives !== undefined || data.spaces !== undefined) {
            root.opencloudSpaces = ListUtil.toArray(data.drives || data.spaces);
        } else if (st.drives !== undefined || st.spaces !== undefined) {
            root.opencloudSpaces = ListUtil.toArray(st.drives || st.spaces);
        }
        root.syncDaemonRunning = !!(st.daemonRunning !== undefined ? st.daemonRunning : st.running);
        root.syncDaemonPid = Number(st.pid || 0);
        if (ListUtil.isListLike(st.activeJobs)) {
            root.activeJobs = ListUtil.toArray(st.activeJobs);
        }
        if (ListUtil.isListLike(st.recentJobs)) {
            root.recentJobs = ListUtil.toArray(st.recentJobs);
        }
    }

    function _loadDirectory(uri, pane) {
        const target = FilesAppModel.normalizeLocationUri(uri || "/") || "/";
        const scheme = FilesAppModel.detectScheme(target);
        const isSec = (pane === "secondary");
        const reqToken = isSec ? (++root._secondaryListReqId) : (++root._primaryListReqId);

        if (isSec) {
            root.secondaryLoading = true;
        } else {
            root.loading = true;
            root.errorText = "";
        }

        let method = "files.list";
        let params = { path: target, showHidden: !!root.showHidden };
        if (scheme === "sftp" || scheme === "smb" || scheme === "webdav") {
            method = "files.remote.list";
            params = { uri: target, showHidden: !!root.showHidden };
        } else if (scheme === "opencloud") {
            const rest = target.replace(/^opencloud:\/\/[^/]*\/?/, "");
            const parts = rest.split("/");
            const driveId = parts.length > 0 ? parts[0] : "";
            const relPath = parts.length > 1 ? parts.slice(1).join("/") : "";
            method = "files.opencloud.list";
            params = {
                driveId: driveId || "personal",
                relPath: relPath,
                showHidden: !!root.showHidden
            };
        }

        root._callDaemon(method, params, function(ok, data, err) {
            if (isSec ? (reqToken !== root._secondaryListReqId) : (reqToken !== root._primaryListReqId)) {
                return;
            }
            if (isSec) {
                root.secondaryLoading = false;
            } else {
                root.loading = false;
            }
            if (!ok || !data || data.ok === false) {
                if (isSec) {
                    root.secondaryEntries = [];
                } else {
                    root.entries = [];
                    root.errorText = String((data && data.error) || err || "Failed to load directory");
                }
                return;
            }
            const ents = ListUtil.toArray(data.entries);
            if (isSec) {
                root.secondaryEntries = ents;
                root.secondaryFreeBytes = Number(data.freeBytes || 0);
                root.secondaryTotalBytes = Number(data.totalBytes || 0);
            } else {
                root.entries = ents;
                root.freeBytes = Number(data.freeBytes || 0);
                root.totalBytes = Number(data.totalBytes || 0);
                root.errorText = "";
            }
        });
    }

    function refreshCurrent() {
        if (root.inArchive && root.archiveInfo && (root.archiveInfo.archive || root.archiveInfo.path)) {
            root.enterArchive(String(root.archiveInfo.archive || root.archiveInfo.path), root.archiveInnerPath);
            return;
        }
        root._loadDirectory(root.currentUri, "primary");
    }

    function refreshSecondary() {
        if (!root.splitPaneEnabled || !root.secondaryUri) return;
        root._loadDirectory(root.secondaryUri, "secondary");
    }

    function toggleSplitPane() {
        root.splitPaneEnabled = !root.splitPaneEnabled;
        if (root.splitPaneEnabled) {
            if (!root.secondaryUri) root.secondaryUri = root.currentUri || root._homeDir;
            root.refreshSecondary();
        } else {
            root.activePane = "primary";
        }
    }

    function enterArchive(archivePath, innerPath) {
        const p = FilesAppModel.normalizeLocationUri(archivePath);
        if (p.length === 0) return;
        const inner = String(innerPath || "");
        const reqToken = ++root._primaryListReqId;
        root.loading = true;
        root.errorText = "";
        root.clearSelection();
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";

        root._callDaemon("files.archive.list", { archive: p, inner: inner }, function(ok, data, err) {
            if (reqToken !== root._primaryListReqId) return;
            root.loading = false;
            if (!ok || !data || data.ok === false) {
                root.entries = [];
                root.errorText = String((data && data.error) || err || "archive list failed");
                return;
            }
            const arcPath = String(data.archive || p);
            const arcName = String(arcPath.split("/").pop() || "archive");
            root.inArchive = true;
            root.archiveInfo = {
                archive: arcPath,
                path: arcPath,
                name: arcName,
                format: String(data.format || FilesAppModel.archiveFormatFromName(arcName) || ""),
                packedBytes: Number(data.packedBytes || 0),
                unpackedBytes: Number(data.unpackedBytes || 0),
                ratioPercent: Number(data.ratioPercent || 0),
                entryCount: Number(data.entryCount || 0),
                encrypted: !!data.encrypted,
                multiRoot: !!data.multiRoot
            };
            root.archiveInnerPath = String(data.inner !== undefined ? data.inner : inner);
            root.entries = ListUtil.toArray(data.entries);
            root.errorText = "";

            const list = ListUtil.toArray(root.tabs).slice();
            if (list.length > 0 && root.activeTabIndex >= 0 && root.activeTabIndex < list.length) {
                const cur = Object.assign({}, list[root.activeTabIndex]);
                cur.title = arcName;
                cur.archivePath = arcPath;
                cur.archiveInner = root.archiveInnerPath;
                list[root.activeTabIndex] = cur;
                root.tabs = list;
            }
        });
    }

    function exitArchive() {
        if (root.inArchive && root.archiveInfo && (root.archiveInfo.archive || root.archiveInfo.path)) {
            const up = FilesAppModel.parentLocation(root.currentUri, root.archiveInfo, "");
            const parentDir = (up && up.uri) ? up.uri : (root.currentUri || root._homeDir);
            root.navigateTo(parentDir, true);
            return;
        }
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.refreshCurrent();
    }

    function focusItem(item) {
        root.focusedItem = item || null;
        root.previewData = null;
        root.sha256Value = "";
        root.shareLinks = [];
        if (!item) return;
        const isDir = !!(item.isDir || String(item.kind || "").toLowerCase() === "folder");
        if (isDir) return;
        if (root.inArchive && root.archiveInfo && (root.archiveInfo.archive || root.archiveInfo.path)) {
            const arcPath = String(root.archiveInfo.archive || root.archiveInfo.path);
            const entryPath = String(item.innerPath || item.name || "");
            if (entryPath.length > 0) {
                root._callDaemon("files.archive.preview_entry", { archive: arcPath, entry: entryPath }, function(ok, data) {
                    if (ok && data && data.ok !== false) root.previewData = data;
                });
            }
            return;
        }
        const p = String(item.path || "");
        if (p.length > 0 && FilesAppModel.detectScheme(p) === "local") {
            root._callDaemon("files.preview", { path: p }, function(ok, data) {
                if (ok && data && data.ok !== false) root.previewData = data;
            });
        }
    }

    function computeSha256(path) {
        const p = String(path || "").trim();
        if (p.length === 0) return;
        root.sha256Loading = true;
        root.sha256Value = "";
        root._callDaemon("files.sha256", { path: p }, function(ok, data) {
            root.sha256Loading = false;
            if (ok && data && data.ok !== false && data.sha256) {
                root.sha256Value = String(data.sha256);
            }
        });
    }

    function toggleItemSelected(itemId) {
        const id = String(itemId || "");
        if (id.length === 0) return;
        const cur = ListUtil.toArray(root.selectedIds).slice();
        const idx = cur.indexOf(id);
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(id);
        root.selectedIds = cur;
        if (cur.length > 0) root.selectMode = true;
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

    function clearSelection() {
        root.selectedIds = [];
        root.selectMode = false;
    }

    function setClipboard(op, sources) {
        const arr = ListUtil.toArray(sources);
        if (arr.length === 0) {
            root.clipboard = null;
            return;
        }
        root.clipboard = { op: op === "cut" ? "cut" : "copy", sources: arr };
    }

    function copyTextToClipboard(text) {
        const s = String(text || "");
        if (!s) return;
        AppHost.copyToClipboard(s);
        root.showToast(Strings.t("files.toast.pathCopied", Config.locale));
    }

    function openItemExternal(path) {
        if (!path) return;
        root._callDaemon("files.open_xdg", { path: String(path) }, null);
    }

    function openInTerminal(path) {
        root._callDaemon("files.open_terminal", { path: String(path || root.currentUri || root._homeDir) }, null);
    }

    function createFolder(name) {
        const n = String(name || "").trim();
        if (!n) return;
        const base = String(root.currentUri || "").replace(/\/+$/, "");
        const target = base + "/" + n;
        root._callDaemon("files.mkdir", { path: target, parents: true }, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.showToast(Strings.t("files.toast.created", Config.locale, { name: n }));
                root.refreshCurrent();
            }
        });
    }

    function renameItem(srcPath, newName) {
        if (!srcPath || !newName) return;
        root._callDaemon("files.rename", { src: String(srcPath), name: String(newName) }, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.showToast(Strings.t("files.toast.renamed", Config.locale, { name: String(newName) }));
                root.refreshCurrent();
            }
        });
    }

    function trashPaths(paths) {
        const arr = ListUtil.toArray(paths);
        if (arr.length === 0) return;
        root._callDaemon("files.trash", { paths: arr.map(function(p) { return String(p); }) }, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.showToast(Strings.t("files.toast.trashed", Config.locale, { count: arr.length }));
                root.clearSelection();
                root.refreshCurrent();
                root.refreshPlaces();
            }
        });
    }

    function restoreTrashNames(names) {
        const arr = ListUtil.toArray(names);
        if (arr.length === 0) return;
        root._callDaemon("files.restore", { names: arr.map(function(n) { return String(n); }) }, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.showToast(Strings.t("files.toast.restored", Config.locale, { count: arr.length }));
                root.clearSelection();
                root.refreshCurrent();
                root.refreshPlaces();
            }
        });
    }

    function emptyTrash() {
        root._callDaemon("files.empty_trash", {}, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.clearSelection();
                root.refreshCurrent();
                root.refreshPlaces();
            }
        });
    }

    function ejectMount(deviceOrPath) {
        if (!deviceOrPath) return;
        const dev = String(deviceOrPath);
        root._callDaemon("files.eject", { device: dev }, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.showToast(Strings.t("files.storage.ejected", Config.locale, { device: dev }));
                root.refreshPlaces();
            }
        });
    }

    function removeBookmark(bookmarkId) {
        if (!bookmarkId) return;
        root._callDaemon("files.remote.bookmarks_remove", { id: String(bookmarkId) }, function() {
            root.refreshBookmarks();
        });
    }

    function connectRemote(proto, form, cb) {
        const valid = FilesAppModel.validateConnectInput(proto, form);
        if (!valid.ok) {
            if (typeof cb === "function") cb(false, valid.errorKey);
            return;
        }
        const f = (form && typeof form === "object") ? form : {};
        if (proto === "opencloud") {
            const serverUrl = String(f.serverUrl || f.url || "").trim();
            const syncMode = String(f.syncMode || "") === "selective" ? "selective" : "virtual";
            if (String(f.authMode || "") === "token" && String(f.password || "").length > 0) {
                root._callDaemon("files.opencloud.login_token", {
                    server: serverUrl,
                    username: String(f.user || "").trim() || "opencloud",
                    syncMode: syncMode,
                    secret: String(f.password)
                }, function(ok, parsed) {
                    const success = !!(ok && parsed && parsed.ok !== false);
                    if (success) {
                        root.refreshOpencloudStatus();
                        root.refreshOpencloudSpaces();
                        root.navigateTo(valid.uri, true);
                    }
                    if (typeof cb === "function") cb(success, "");
                });
                return;
            }
            root._callDaemon("files.opencloud.login", {
                server: serverUrl,
                syncMode: syncMode
            }, function(ok, parsed) {
                const success = !!(ok && parsed && parsed.ok !== false);
                if (success) {
                    root.refreshOpencloudStatus();
                    root.refreshOpencloudSpaces();
                    root.navigateTo(valid.uri, true);
                }
                if (typeof cb === "function") cb(success, "");
            });
            return;
        }

        const userStr = String(f.user || "").trim();
        let hostKey = String(f.host || "").trim();
        if (!hostKey) {
            const m = String(valid.uri || "").match(/^[a-zA-Z0-9+.-]+:\/\/(?:[^@\/]+@)?([^\/:?#]+)/);
            hostKey = m ? m[1] : String(valid.uri || "");
        }
        const accountKey = (userStr.length > 0 ? (userStr + "@") : "") + hostKey;
        const bmObj = {
            id: proto + "_" + Date.now(),
            name: String(f.host || hostKey || valid.uri),
            protocol: proto,
            uri: valid.uri,
            username: userStr,
            account: accountKey
        };

        function saveAndNavigate() {
            root._callDaemon("files.remote.bookmarks_save", bmObj, function(ok, parsed) {
                const success = !!(ok && parsed && parsed.ok !== false);
                root.refreshBookmarks();
                root.navigateTo(valid.uri, true);
                if (typeof cb === "function") cb(success, "");
            });
        }

        const secretVal = String(f.password || "");
        if (secretVal.length > 0 && f.saveToKeyring !== false) {
            root._callDaemon("files.remote.credential_store", {
                kind: proto,
                account: accountKey,
                secret: secretVal
            }, function(ok, parsed) {
                if (!ok || !parsed || parsed.ok === false) {
                    if (typeof cb === "function") cb(false, "files.error.generic");
                    return;
                }
                saveAndNavigate();
            });
            return;
        }
        saveAndNavigate();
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
        root.navigateTo("opencloud://" + host + "/" + (driveId || root.activeOpencloudSpace), true);
    }

    function triggerOpencloudSync() {
        root._callDaemon("files.opencloud.sync_now", {}, function(ok, data) {
            if (ok && data && data.syncState) {
                root._applySyncState(data.syncState);
            }
            if (ok) root.showToast("OpenCloud sync triggered");
        });
    }

    function toggleOpencloudPin(driveId, relPath, currentlyPinned, isDir) {
        root._callDaemon("files.opencloud.pin", {
            driveId: String(driveId || "personal"),
            relPath: String(relPath || ""),
            unpin: !!currentlyPinned,
            isDir: !!isDir
        }, function(ok, data) {
            if (ok && data && data.ok !== false) {
                root.refreshCurrent();
            }
        });
    }

    function createShareLink(driveId, itemId, shareType, password, expiresDays, cb) {
        root._callDaemon("files.opencloud.share_create", {
            driveId: String(driveId || "personal"),
            itemId: String(itemId || ""),
            type: String(shareType || "view"),
            password: password ? String(password) : "",
            generatePassword: !(password && String(password).length > 0),
            expiresDays: (expiresDays && Number(expiresDays) > 0) ? Math.round(Number(expiresDays)) : 0
        }, function(ok, parsed) {
            const success = !!(ok && parsed && parsed.ok !== false);
            if (success) {
                const links = ListUtil.toArray(root.shareLinks).slice();
                links.push(parsed);
                root.shareLinks = links;
                const urlStr = (parsed.link && parsed.link.webUrl) ? parsed.link.webUrl : (parsed.webUrl || "");
                if (urlStr) AppHost.copyToClipboard(String(urlStr));
                root.showToast(Strings.t("files.share.copied", Config.locale));
            }
            if (typeof cb === "function") cb(success, parsed);
        });
    }

    function _startDaemonStreamingJob(kind, title, method, params, onComplete) {
        const jobId = "job_" + (root._nextJobId++);
        const job = {
            id: jobId,
            jobId: jobId,
            kind: kind,
            title: title,
            percent: 0,
            status: "running",
            detail: "",
            rateBytesPerSec: 0
        };
        const active = ListUtil.toArray(root.activeJobs).slice();
        active.push(job);
        root.activeJobs = active;

        if (typeof onComplete === "function") {
            const nextCbs = Object.assign({}, root._daemonJobCallbacks);
            nextCbs[jobId] = onComplete;
            root._daemonJobCallbacks = nextCbs;
        }

        const reqParams = Object.assign({ jobId: jobId }, params || {});
        root._callDaemon(method, reqParams, function(ok, parsed) {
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

    function _updateJobFromEvent(jobId, ev) {
        if (!ev || typeof ev !== "object") return;
        const list = ListUtil.toArray(root.activeJobs).slice();
        let found = false;
        for (let i = 0; i < list.length; i++) {
            const cur = list[i];
            if (cur && String(cur.jobId || cur.id) === jobId) {
                const updated = Object.assign({}, cur);
                if (ev.percent !== undefined) updated.percent = Math.max(0, Math.min(100, Math.round(Number(ev.percent) || 0)));
                if (ev.currentFile) updated.detail = String(ev.currentFile);
                else if (ev.detail) updated.detail = String(ev.detail);
                if (ev.rateBytesPerSec !== undefined) updated.rateBytesPerSec = Number(ev.rateBytesPerSec) || 0;
                updated.status = "running";
                list[i] = updated;
                found = true;
                break;
            }
        }
        if (!found) {
            list.push({
                id: jobId,
                jobId: jobId,
                kind: String(ev.op || ev.kind || "job"),
                title: String(ev.title || ev.op || jobId),
                percent: Math.max(0, Math.min(100, Math.round(Number(ev.percent) || 0))),
                status: "running",
                detail: String(ev.currentFile || ev.detail || ""),
                rateBytesPerSec: Number(ev.rateBytesPerSec) || 0
            });
        }
        root.activeJobs = list;
    }

    function _finishJob(jobId, ok) {
        const active = ListUtil.toArray(root.activeJobs);
        let finished = null;
        const nextActive = [];
        for (let i = 0; i < active.length; i++) {
            const cur = active[i];
            if (cur && String(cur.jobId || cur.id) === jobId) {
                finished = Object.assign({}, cur, {
                    percent: ok ? 100 : cur.percent,
                    status: ok ? "done" : "error"
                });
            } else if (cur) {
                nextActive.push(cur);
            }
        }
        root.activeJobs = nextActive;
        if (finished) {
            const recent = ListUtil.toArray(root.recentJobs).filter(function(j) {
                return String((j && (j.jobId || j.id)) || "") !== jobId;
            });
            recent.unshift(finished);
            if (recent.length > 20) recent.length = 20;
            root.recentJobs = recent;
        }
    }

    function startCopyOrMove(op, sources, destDir, conflictPolicy) {
        const arr = ListUtil.toArray(sources);
        if (arr.length === 0 || !destDir) return;
        const cmd = op === "move" ? "move" : "copy";
        const title = (cmd === "move" ? "Move" : "Copy") + " (" + arr.length + ")";
        root._startDaemonStreamingJob(cmd, title, "files." + cmd, {
            sources: arr.map(function(s) { return String(s); }),
            dst: String(destDir),
            conflict: String(conflictPolicy || "rename")
        }, function(ok) {
            if (ok) root.refreshCurrent();
        });
    }

    function startExtractArchive(opts) {
        if (!opts || !opts.archive || !opts.dest) return;
        const sel = ListUtil.toArray(opts.entries);
        const arcPath = String(opts.archive);
        const arcName = arcPath.split("/").pop() || "archive";
        const destStr = String(opts.dest);
        root._startDaemonStreamingJob("extract", "Extract " + arcName, "files.archive.extract", {
            archive: arcPath,
            dest: destStr,
            conflict: String(opts.conflict || "ask"),
            smartFolder: !!opts.smartFolder,
            entries: sel.map(function(e) { return String(e); }),
            password: opts.password ? String(opts.password) : ""
        }, function(ok) {
            if (ok) {
                root.showToast(Strings.t("files.toast.extracted", Config.locale, { dir: destStr }));
                root.refreshCurrent();
                if (opts.openAfter) root.navigateTo(destStr, true);
            }
        });
    }

    function startCreateArchive(opts) {
        const srcs = ListUtil.toArray(opts && opts.sources);
        if (!opts || !opts.output || srcs.length === 0) return;
        const outPath = String(opts.output);
        const outName = outPath.split("/").pop() || "archive";
        root._startDaemonStreamingJob("compress", "Compress " + outName, "files.archive.create", {
            output: outPath,
            format: String(opts.format || "zip"),
            level: String(opts.level || "normal"),
            excludeJunk: !!opts.excludeJunk,
            password: opts.password ? String(opts.password) : "",
            sources: srcs.map(function(s) { return String(s); })
        }, function(ok) {
            if (ok) {
                root.showToast(Strings.t("files.toast.compressed", Config.locale, { name: outName }));
                root.refreshCurrent();
            }
        });
    }

    function cancelJob(jobId) {
        if (root._daemonConnected) {
            root.daemonBridge.cancel(String(jobId || ""));
        }
    }

    function clearRecentJobs() {
        root.recentJobs = [];
    }

    function _handleJobEvent(data) {
        if (!data || typeof data !== "object") return;
        const jobId = String(data.jobId || data.id || "");
        if (jobId.length === 0) return;
        const evName = String(data.event || "");
        if (evName === "start" || evName === "progress") {
            root._updateJobFromEvent(jobId, data);
            return;
        }
        if (evName === "done" || evName === "error") {
            const ok = evName === "done" && data.ok !== false;
            root._finishJob(jobId, ok);
            const cb = root._daemonJobCallbacks[jobId];
            if (typeof cb === "function") {
                const nextCbs = Object.assign({}, root._daemonJobCallbacks);
                delete nextCbs[jobId];
                root._daemonJobCallbacks = nextCbs;
                cb(ok, data);
            } else {
                root.refreshCurrent();
            }
            return;
        }
        // Fallback for status-based events
        const status = String(data.status || "running");
        if (status === "running" || status === "pending") {
            root._updateJobFromEvent(jobId, data);
        } else {
            root._finishJob(jobId, status === "done" || status === "ok");
            root.refreshCurrent();
        }
    }
}
