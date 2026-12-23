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
    readonly property string _homeDir: Config.homeDir || AppHost.env("HOME") || "/"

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
    property bool _initialized: false

    property ProcessRunner _procRunner: ProcessRunner {}

    property Connections _bridgeConn: Connections {
        target: root.daemonBridge
        enabled: root.daemonBridge !== null

        function onConnectedChanged() {
            if (root.daemonBridge && root.daemonBridge.connected && root._initialized) {
                root.refreshPlaces();
                root.refreshSshHosts();
                root.refreshOpencloudStatus();
                root.refreshCurrent();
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

    function _callDaemon(method, params, cb) {
        if (!root._daemonConnected) {
            if (cb) cb(false, null, "pale-flintd not connected");
            return -1;
        }
        const id = root.daemonBridge.request(method, params || ({}));
        if (id > 0 && cb) {
            root._pendingCallbacks[String(id)] = cb;
        }
        return id;
    }

    function _showToast(msg) {
        root.toastText = String(msg || "");
    }

    function _makeTab(uri) {
        const u = String(uri || root._homeDir || "/");
        return {
            id: "tab_" + Date.now() + "_" + Math.floor(Math.random() * 10000),
            uri: u,
            title: FilesAppModel.tabTitle(u, root._homeDir),
            backStack: [],
            forwardStack: []
        };
    }

    function initializeDefault() {
        root._initialized = true;
        if (ListUtil.toArray(root.tabs).length === 0) {
            const startUri = root._homeDir || "/";
            root.tabs = [root._makeTab(startUri)];
            root.activeTabIndex = 0;
            root.secondaryUri = startUri;
        }
        root.refreshPlaces();
        root.refreshSshHosts();
        root.refreshOpencloudStatus();
        root.refreshCurrent();
    }

    function openNewTab(uri) {
        const list = ListUtil.toArray(root.tabs).slice();
        const target = String(uri || root.currentUri || root._homeDir || "/");
        list.push(root._makeTab(target));
        root.tabs = list;
        root.activeTabIndex = list.length - 1;
        root.refreshCurrent();
    }

    function closeTab(idx) {
        const list = ListUtil.toArray(root.tabs).slice();
        if (list.length <= 1) return;
        const i = Math.max(0, Math.min(list.length - 1, Number(idx)));
        list.splice(i, 1);
        root.tabs = list;
        root.activeTabIndex = Math.max(0, Math.min(list.length - 1, root.activeTabIndex));
        root.refreshCurrent();
    }

    function switchTab(idx) {
        const list = ListUtil.toArray(root.tabs);
        if (list.length === 0) return;
        root.activeTabIndex = Math.max(0, Math.min(list.length - 1, Number(idx)));
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.refreshCurrent();
    }

    function navigateTo(uri, pushHistory) {
        const target = String(uri || "").trim();
        if (target.length === 0) return;
        root._initialized = true;

        if (root.activePane === "secondary" && root.splitPaneEnabled) {
            root.secondaryUri = target;
            root.refreshSecondary();
            return;
        }

        const list = ListUtil.toArray(root.tabs).slice();
        if (list.length === 0) {
            list.push(root._makeTab(target));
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
            cur.title = FilesAppModel.tabTitle(target, root._homeDir);
            list[idx] = cur;
            root.tabs = list;
        }
        root.inArchive = false;
        root.archiveInfo = null;
        root.archiveInnerPath = "";
        root.selectedIds = [];
        root.focusedItem = null;
        root.previewData = null;
        root.sha256Value = "";
        root.refreshCurrent();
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
        cur.title = FilesAppModel.tabTitle(prev, root._homeDir);
        list[idx] = cur;
        root.tabs = list;
        root.refreshCurrent();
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
        cur.title = FilesAppModel.tabTitle(next, root._homeDir);
        list[idx] = cur;
        root.tabs = list;
        root.refreshCurrent();
    }

    function navigateUp() {
        if (root.inArchive) {
            if (root.archiveInnerPath.length === 0) {
                root.exitArchive();
                return;
            }
            const parts = root.archiveInnerPath.split("/").filter(function(p) { return p.length > 0; });
            parts.pop();
            root.enterArchive(root.archiveInfo ? root.archiveInfo.path : "", parts.join("/"));
            return;
        }
        const parent = FilesAppModel.parentUri(root.currentUri);
        if (parent && parent !== root.currentUri) {
            root.navigateTo(parent, true);
        }
    }

    function refreshPlaces() {
        root._callDaemon("files.places", {}, function(ok, data) {
            if (!ok || !data) return;
            root.places = ListUtil.toArray(data.places);
            root.mounts = ListUtil.toArray(data.mounts);
            if (data.trash && typeof data.trash === "object") {
                root.trashSummary = data.trash;
            }
        });
    }

    function refreshSshHosts() {
        root._callDaemon("files.ssh_hosts", {}, function(ok, data) {
            if (!ok || !data) return;
            root.sshHosts = ListUtil.toArray(data.hosts);
        });
    }

    function refreshOpencloudStatus() {
        root._callDaemon("files.opencloud.status", {}, function(ok, data) {
            if (!ok || !data) return;
            root._applySyncState(data);
        });
    }

    function _applySyncState(data) {
        if (!data || typeof data !== "object") return;
        root.syncStatus = data;
        if (data.account && typeof data.account === "object") {
            root.opencloudAccount = data.account;
        }
        if (data.spaces !== undefined) {
            root.opencloudSpaces = ListUtil.toArray(data.spaces);
        }
        root.syncDaemonRunning = !!data.running;
        root.syncDaemonPid = Number(data.pid || 0);
    }

    function refreshCurrent() {
        if (root.inArchive && root.archiveInfo && root.archiveInfo.path) {
            root.enterArchive(root.archiveInfo.path, root.archiveInnerPath);
            return;
        }
        const uri = root.currentUri;
        const scheme = FilesAppModel.detectScheme(uri);
        root.loading = true;
        root.errorText = "";

        let method = "files.list";
        let params = { path: uri, showHidden: root.showHidden };
        if (scheme === "sftp" || scheme === "smb" || scheme === "webdav") {
            method = "files.remote.list";
            params = { uri: uri };
        } else if (scheme === "opencloud") {
            method = "files.opencloud.list";
            params = { uri: uri, space: root.activeOpencloudSpace };
        }

        root._callDaemon(method, params, function(ok, data, err) {
            root.loading = false;
            if (!ok || !data) {
                root.errorText = String(err || "");
                return;
            }
            root.entries = ListUtil.toArray(data.entries);
            root.freeBytes = Number(data.freeBytes || 0);
            root.totalBytes = Number(data.totalBytes || 0);
        });
    }

    function refreshSecondary() {
        if (!root.splitPaneEnabled || !root.secondaryUri) return;
        root.secondaryLoading = true;
        root._callDaemon("files.list", { path: root.secondaryUri, showHidden: root.showHidden }, function(ok, data) {
            root.secondaryLoading = false;
            if (!ok || !data) return;
            root.secondaryEntries = ListUtil.toArray(data.entries);
            root.secondaryFreeBytes = Number(data.freeBytes || 0);
            root.secondaryTotalBytes = Number(data.totalBytes || 0);
        });
    }

    function toggleSplitPane() {
        root.splitPaneEnabled = !root.splitPaneEnabled;
        if (root.splitPaneEnabled) {
            if (!root.secondaryUri) root.secondaryUri = root.currentUri;
            root.refreshSecondary();
        } else {
            root.activePane = "primary";
        }
    }

    function enterArchive(archivePath, innerPath) {
        const p = String(archivePath || "").trim();
        if (p.length === 0) return;
        root.loading = true;
        root._callDaemon("files.archive.list", { archive: p, innerPath: String(innerPath || "") }, function(ok, data, err) {
            root.loading = false;
            if (!ok || !data) {
                root.errorText = String(err || "archive list failed");
                return;
            }
            root.inArchive = true;
            root.archiveInfo = { path: p, format: String(data.format || ""), encrypted: !!data.encrypted };
            root.archiveInnerPath = String(innerPath || "");
            root.entries = ListUtil.toArray(data.entries);
        });
    }

    function exitArchive() {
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
        const p = String(item.path || "");
        if (p.length > 0 && !item.isDir && FilesAppModel.detectScheme(p) === "file") {
            root._callDaemon("files.preview", { path: p }, function(ok, data) {
                if (ok && data) root.previewData = data;
            });
        }
    }

    function computeSha256(path) {
        const p = String(path || "").trim();
        if (p.length === 0) return;
        root.sha256Loading = true;
        root._callDaemon("files.sha256", { path: p }, function(ok, data) {
            root.sha256Loading = false;
            if (ok && data) root.sha256Value = String(data.sha256 || "");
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
    }

    function clearSelection() {
        root.selectedIds = [];
    }

    function copyTextToClipboard(text) {
        AppHost.copyToClipboard(String(text || ""));
        root._showToast("Copied");
    }

    function openItemExternal(path) {
        root._callDaemon("files.open_xdg", { path: String(path || "") }, null);
    }

    function openInTerminal(path) {
        root._callDaemon("files.open_terminal", { path: String(path || root.currentUri) }, null);
    }

    function trashPaths(paths) {
        root._callDaemon("files.trash", { paths: ListUtil.toArray(paths) }, function(ok) {
            if (ok) {
                root.clearSelection();
                root.refreshCurrent();
                root.refreshPlaces();
            }
        });
    }

    function restoreTrashNames(names) {
        root._callDaemon("files.restore", { names: ListUtil.toArray(names) }, function(ok) {
            if (ok) {
                root.refreshCurrent();
                root.refreshPlaces();
            }
        });
    }

    function emptyTrash() {
        root._callDaemon("files.empty_trash", {}, function(ok) {
            if (ok) {
                root.refreshCurrent();
                root.refreshPlaces();
            }
        });
    }

    function ejectMount(deviceOrPath) {
        root._callDaemon("files.eject", { target: String(deviceOrPath || "") }, function(ok) {
            if (ok) root.refreshPlaces();
        });
    }

    function removeBookmark(uri) {
        const list = ListUtil.toArray(root.bookmarks).filter(function(b) {
            return String(b && b.uri || "") !== String(uri || "");
        });
        root.bookmarks = list;
    }

    function connectRemote(params, cb) {
        root._callDaemon("files.remote.test", params || ({}), function(ok, data, err) {
            if (ok && params && params.uri) {
                root.navigateTo(String(params.uri), true);
            }
            if (cb) cb(ok, data, err);
        });
    }

    function selectOpencloudSpace(spaceId) {
        root.activeOpencloudSpace = String(spaceId || "personal");
        root.navigateTo("opencloud://" + root.activeOpencloudSpace + "/", true);
    }

    function triggerOpencloudSync() {
        root._callDaemon("files.opencloud.sync_now", {}, function(ok) {
            if (ok) root._showToast("OpenCloud sync triggered");
        });
    }

    function toggleOpencloudPin(path, pinned) {
        root._callDaemon("files.opencloud.pin", { path: String(path || ""), pinned: !!pinned }, function(ok) {
            if (ok) root.refreshCurrent();
        });
    }

    function createShareLink(params, cb) {
        root._callDaemon("files.opencloud.share_create", params || ({}), function(ok, data, err) {
            if (ok && data) {
                const links = ListUtil.toArray(root.shareLinks).slice();
                links.push(data);
                root.shareLinks = links;
            }
            if (cb) cb(ok, data, err);
        });
    }

    function startCreateArchive(params) {
        root._callDaemon("files.archive.create", params || ({}), function(ok) {
            if (ok) root.refreshCurrent();
        });
    }

    function startExtractArchive(params) {
        root._callDaemon("files.archive.extract", params || ({}), function(ok) {
            if (ok) root.refreshCurrent();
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
        const status = String(data.status || "running");
        const active = ListUtil.toArray(root.activeJobs).filter(function(j) { return String(j.jobId || j.id) !== jobId; });
        if (status === "running" || status === "pending") {
            active.push(data);
            root.activeJobs = active;
        } else {
            root.activeJobs = active;
            const recent = ListUtil.toArray(root.recentJobs).filter(function(j) { return String(j.jobId || j.id) !== jobId; });
            recent.unshift(data);
            root.recentJobs = recent.slice(0, 20);
            root.refreshCurrent();
        }
    }
}
