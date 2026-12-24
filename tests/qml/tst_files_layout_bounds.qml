import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/FilesAppModel.js" as FilesAppModel
import "../../shell/components"
import "../../shell/surfaces/files"

Item {
    id: root
    width: 1200
    height: 900

    QtObject {
        id: mockService

        property bool active: true
        property var tabs: [
            { id: "tab_1", title: "Downloads", uri: "/home/alice/Downloads", archivePath: "", archiveInner: "", history: ["/home/alice/Downloads"], historyIdx: 0 },
            { id: "tab_2", title: "OpenCloud", uri: "opencloud://cloud.attodao.cc/personal", archivePath: "", archiveInner: "", history: ["opencloud://cloud.attodao.cc/personal"], historyIdx: 0 }
        ]
        property int activeTabIndex: 0
        readonly property var currentTab: tabs[activeTabIndex] || tabs[0]
        property string currentUri: "/home/alice/Downloads"
        property bool loading: false
        property string errorText: ""
        property real freeBytes: 42.5 * 1024 * 1024 * 1024
        property real totalBytes: 256.0 * 1024 * 1024 * 1024

        property bool splitPaneEnabled: false
        property string secondaryUri: "/home/alice/Documents"
        property var secondaryEntries: [
            { id: "s1", name: "architecture-spec-long-filename-for-bounds.md", path: "/home/alice/Documents/architecture-spec-long-filename-for-bounds.md", kind: "doc", ext: "md", sizeBytes: 18432, mtimeText: "2026-12-23 10:00", isDir: false, isArchive: false },
            { id: "s2", name: "Notes", path: "/home/alice/Documents/Notes", kind: "folder", ext: "", sizeBytes: 0, mtimeText: "2026-12-22 18:40", isDir: true, isArchive: false }
        ]
        property real secondaryFreeBytes: 42.5 * 1024 * 1024 * 1024
        property real secondaryTotalBytes: 256.0 * 1024 * 1024 * 1024
        property string activePane: "primary"

        property var places: [
            { id: "home", name: "Home", path: "/home/alice", exists: true },
            { id: "downloads", name: "Downloads", path: "/home/alice/Downloads", exists: true },
            { id: "documents", name: "Documents", path: "/home/alice/Documents", exists: true },
            { id: "workspace", name: "Workspace", path: "/home/alice/workspace", exists: true },
            { id: "droidloom", name: "DroidLoom Share", path: "/home/alice/DroidLoom", exists: true }
        ]
        property var bookmarks: [
            { id: "bm1", name: "attodesk.attodao.cc", protocol: "sftp", uri: "sftp://alice@attodesk.attodao.cc/home/alice" },
            { id: "bm2", name: "nas-media", protocol: "smb", uri: "smb://alice@nas.local/media" }
        ]
        property var mounts: [
            { id: "m1", label: "System SSD", mountpoint: "/", device: "/dev/nvme0n1p2", fstype: "ext4", totalBytes: 256 * 1024 * 1024 * 1024, usedBytes: 180 * 1024 * 1024 * 1024, availableBytes: 76 * 1024 * 1024 * 1024, percent: 70, removable: false, ejectable: false },
            { id: "m2", label: "USB Backup", mountpoint: "/run/media/alice/BACKUP", device: "/dev/sda1", fstype: "exfat", totalBytes: 64 * 1024 * 1024 * 1024, usedBytes: 20 * 1024 * 1024 * 1024, availableBytes: 44 * 1024 * 1024 * 1024, percent: 31, removable: true, ejectable: true }
        ]
        property var trashSummary: ({ uri: "trash:///", path: "/home/alice/.local/share/Trash", count: 4, bytes: 128 * 1024 * 1024 })
        property var sshHosts: [
            { alias: "attodesk", hostName: "attodesk.attodao.cc", user: "alice", port: 22 },
            { alias: "attobox", hostName: "attobox.attodao.cc", user: "alice", port: 22 }
        ]
        property var opencloudAccount: ({
            configured: true,
            online: true,
            serverUrl: "https://cloud.attodao.cc",
            user: "alice",
            quotaUsedBytes: 18.4 * 1024 * 1024 * 1024,
            quotaTotalBytes: 100.0 * 1024 * 1024 * 1024,
            syncMode: "virtual",
            lastSyncAt: "2026-12-23T12:00:00Z",
            lastError: ""
        })
        property var opencloudSpaces: [
            { id: "personal", name: "Personal", category: "personal" },
            { id: "projects", name: "Projects", category: "projects" }
        ]
        property string activeOpencloudSpace: "personal"
        property bool syncDaemonRunning: true
        property var syncStatus: ({ daemonRunning: true })

        property bool inArchive: false
        property var archiveInfo: null
        property string archiveInnerPath: ""

        property var entries: [
            { id: "e1", name: "Projects", path: "/home/alice/Downloads/Projects", kind: "folder", ext: "", sizeBytes: 0, mtimeText: "2026-12-23 11:20", perms: "rwxr-xr-x", isDir: true, isArchive: false },
            { id: "e2", name: "pale-flint-release-2026-12-very-long-archive-filename.tar.zst", path: "/home/alice/Downloads/pale-flint-release-2026-12-very-long-archive-filename.tar.zst", kind: "archive", ext: "tar.zst", archiveFormat: "tar.zst", sizeBytes: 48 * 1024 * 1024, ratioPercent: 62, mtimeText: "2026-12-23 09:15", perms: "rw-r--r--", isDir: false, isArchive: true, isEncrypted: false },
            { id: "e3", name: "design-blueprint-mineral-v2.png", path: "/home/alice/Downloads/design-blueprint-mineral-v2.png", kind: "image", ext: "png", sizeBytes: 2.4 * 1024 * 1024, mtimeText: "2026-12-22 21:05", perms: "rw-r--r--", isDir: false, isArchive: false, sync: "synced", pinned: true },
            { id: "e4", name: "main.qml", path: "/home/alice/Downloads/main.qml", kind: "code", ext: "qml", sizeBytes: 12800, mtimeText: "2026-12-22 14:30", perms: "rw-r--r--", isDir: false, isArchive: false, sync: "syncing", pinned: false }
        ]

        property bool selectMode: false
        property var selectedIds: []
        property var focusedItem: entries[1]
        property var clipboard: null

        property string viewMode: "list"
        property bool showInspector: true
        property bool showFilter: false
        property string filterQuery: ""
        property string filterKind: "all"
        property bool showHidden: false
        property string sortBy: "name"
        property string sortDir: "asc"
        property bool foldersFirst: true

        property var previewData: ({ previewKind: "text", text: "import QtQuick\nItem { width: 100 }", truncated: false })
        property string sha256Value: "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90"
        property bool sha256Loading: false
        property var shareLinks: [
            { id: "lnk1", webUrl: "https://cloud.attodao.cc/s/9kL2xP4mR" }
        ]

        property var activeJobs: [
            { id: "j1", kind: "extract", title: "Extract pale-flint-release.tar.zst", percent: 64, status: "running", detail: "shell/surfaces/files/FilesAppView.qml", rateBytesPerSec: 42 * 1024 * 1024 }
        ]
        property var recentJobs: [
            { id: "j0", kind: "sync", title: "OpenCloud Sync (Personal)", percent: 100, status: "done", detail: "4 files" }
        ]
        property string toastText: ""

        function navigateTo(uri) { currentUri = String(uri); }
        function navigateBack() {}
        function navigateForward() {}
        function navigateUp() {}
        function refreshCurrent() {}
        function openNewTab(uri) {}
        function switchTab(idx) { activeTabIndex = idx; }
        function closeTab(idx) {}
        function enterArchive(arc, inner) { inArchive = true; }
        function exitArchive() { inArchive = false; archiveInfo = null; }
        function toggleSplitPane() { splitPaneEnabled = !splitPaneEnabled; }
        function selectOpencloudSpace(sp) { activeOpencloudSpace = String(sp); }
        function clearSelection() { selectedIds = []; selectMode = false; }
        function toggleItemSelected(id) {}
        function focusItem(it) { focusedItem = it; }
        function copyTextToClipboard(t) {}
        function computeSha256(p) {}
        function openInTerminal(d) {}
        function openItemExternal(p) {}
        function trashPaths(ps) {}
        function restoreTrashNames(ns) {}
        function emptyTrash() {}
        function ejectMount(d) {}
        function removeBookmark(id) {}
        function toggleOpencloudPin(d, r, p, isDir) {}
        function triggerOpencloudSync() {}
        function createShareLink() {}
        function connectRemote() {}
        function cancelJob(id) {}
        function clearRecentJobs() { recentJobs = []; }
        function startExtractArchive() {}
        function startCreateArchive() {}
    }

    FilesAppView {
        id: filesView
        width: 1080
        height: 740
        service: mockService
        mockMode: true
    }

    TestCase {
        name: "FilesLayoutBounds"
        when: windowShown

        function _typeTag(item) {
            if (!item) return "";
            return String(item.toString()).split("_")[0];
        }

        function _findByObjectName(node, targetName) {
            if (!node) return null;
            if (node.objectName === targetName) return node;
            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                const hit = _findByObjectName(kids[i], targetName);
                if (hit) return hit;
            }
            return null;
        }

        function _checkHorizontalWithin(violations, label, item, container, tol) {
            const p = item.mapToItem(container, 0, 0);
            if (p.x < -tol || p.x + item.width > container.width + tol) {
                violations.push(
                    label + " horizontal overflow: [" + Math.round(p.x) + ".." + Math.round(p.x + item.width)
                    + "] vs container width " + Math.round(container.width)
                );
            }
        }

        function _checkWithinBoth(violations, label, item, container, tol) {
            const p = item.mapToItem(container, 0, 0);
            if (p.x < -tol || p.x + item.width > container.width + tol
                    || p.y < -tol || p.y + item.height > container.height + tol) {
                violations.push(
                    label + " overflow: (" + Math.round(p.x) + "," + Math.round(p.y)
                    + " " + Math.round(item.width) + "x" + Math.round(item.height)
                    + ") vs container (" + Math.round(container.width) + "x" + Math.round(container.height) + ")"
                );
            }
        }

        function _auditNode(violations, ctxLabel, node, viewRoot, cardContainer, tol) {
            if (!node || !node.visible) return;
            const tag = _typeTag(node);
            if (tag === "QQuickRepeater" || tag === "QQuickShape" || node.objectName === "chamferSurfaceShape") {
                return;
            }

            if (tag === "QQuickText" && node.text !== undefined) {
                const t = String(node.text);
                if (t.indexOf("NaN") >= 0 || t.indexOf("undefined") >= 0) {
                    violations.push(ctxLabel + " bad text: \"" + t + "\"");
                }
            }

            const isChecked = (
                tag === "InlayBadge"
                || tag === "ChamferSurface"
                || tag === "QQuickText"
                || tag === "SegmentedChoiceRow"
                || node.objectName === "inlayBadgeText"
            );

            if (isChecked && node.width > 0 && node.height > 0 && node !== viewRoot) {
                _checkHorizontalWithin(violations, ctxLabel + " > " + (node.objectName || tag), node, viewRoot, tol);
                if (cardContainer && node !== cardContainer) {
                    _checkWithinBoth(violations, ctxLabel + " > " + (node.objectName || tag) + " (in card)", node, cardContainer, tol);
                }
            }

            const nextCard = (tag === "ChamferSurface" && node.width > 0 && node.height > 0) ? node : cardContainer;
            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                _auditNode(violations, ctxLabel, kids[i], viewRoot, nextCard, tol);
            }
        }

        function test_allWidthsProfilesViewsAndModalsZeroOverflow() {
            const widths = [340, 520, 600, 860, 1080];
            const profiles = [
                { label: "desktop", isTab: false, fontScale: 1.0 },
                { label: "tablet", isTab: true, fontScale: 1.0 },
                { label: "tablet-1.2x", isTab: true, fontScale: 1.2 }
            ];
            const scenarios = [
                "local-list",
                "local-grid-select",
                "picker-image",
                "archive-browse",
                "opencloud-spaces",
                "sftp",
                "split-pane",
                "split-pane-secondary",
                "modal-extract",
                "modal-compress",
                "modal-connect-opencloud",
                "modal-connect-sftp",
                "modal-connect-smb",
                "modal-connect-webdav",
                "modal-share",
                "popover-jobs"
            ];

            const violations = [];
            const measured = {};
            const origHardware = Profile.hardwareInputAttached;

            try {
                for (let pm = 0; pm < profiles.length; pm++) {
                    const prof = profiles[pm];
                    Config.loadConfigObject({
                        profile: prof.isTab ? "tablet" : "desktop",
                        theme: { fontScale: prof.fontScale }
                    });
                    Profile.hardwareInputAttached = !prof.isTab;
                    wait(10);
                    compare(Profile.isTablet, prof.isTab, "Profile.isTablet mismatch");

                    for (let wi = 0; wi < widths.length; wi++) {
                        const w = widths[wi];
                        filesView.width = w;
                        filesView.height = 740;
                        compare(filesView.paneMode, FilesAppModel.resolvePaneMode(w), "paneMode mismatch at width=" + w);

                        for (let si = 0; si < scenarios.length; si++) {
                            const sc = scenarios[si];
                            if ((sc === "split-pane" || sc === "split-pane-secondary") && w < 900) continue;

                            // Reset state before each scenario
                            filesView.pickerMode = false;
                            filesView.pickerFilter = "";
                            filesView.pickerTitle = "";
                            filesView.activeModal = "";
                            filesView.showJobsPopover = false;
                            filesView.showSortPopover = false;
                            filesView.showDrawer = false;
                            mockService.inArchive = false;
                            mockService.archiveInfo = null;
                            mockService.splitPaneEnabled = false;
                            mockService.activePane = "primary";
                            mockService.selectMode = false;
                            mockService.selectedIds = [];
                            mockService.viewMode = "list";
                            mockService.showFilter = false;
                            mockService.currentUri = "/home/alice/Downloads";

                            if (sc === "local-grid-select") {
                                mockService.viewMode = "grid";
                                mockService.selectMode = true;
                                mockService.selectedIds = ["e2", "e3"];
                                mockService.showFilter = true;
                            } else if (sc === "picker-image") {
                                filesView.pickerMode = true;
                                filesView.pickerFilter = "image";
                                filesView.pickerTitle = "壁紙画像を選択";
                                mockService.focusedItem = mockService.entries[2];
                            } else if (sc === "archive-browse") {
                                mockService.inArchive = true;
                                mockService.archiveInfo = {
                                    archive: "/home/alice/Downloads/pale-flint-release.tar.zst",
                                    name: "pale-flint-release.tar.zst",
                                    format: "tar.zst",
                                    entryCount: 42,
                                    ratioPercent: 62,
                                    encrypted: false,
                                    multiRoot: true
                                };
                            } else if (sc === "opencloud-spaces") {
                                mockService.currentUri = "opencloud://cloud.attodao.cc/personal";
                            } else if (sc === "sftp") {
                                mockService.currentUri = "sftp://alice@attodesk.attodao.cc/home/alice";
                            } else if (sc === "split-pane") {
                                mockService.splitPaneEnabled = true;
                                mockService.activePane = "primary";
                            } else if (sc === "split-pane-secondary") {
                                mockService.splitPaneEnabled = true;
                                mockService.activePane = "secondary";
                            } else if (sc === "modal-extract") {
                                filesView.openExtractModal({
                                    archive: "/home/alice/Downloads/secret.7z",
                                    name: "secret.7z",
                                    format: "7z",
                                    entryCount: 12,
                                    encrypted: true,
                                    multiRoot: true
                                });
                            } else if (sc === "modal-compress") {
                                filesView.openCompressModal(["/home/alice/Downloads/Projects"]);
                            } else if (sc === "modal-connect-opencloud") {
                                filesView.openConnectModal("opencloud");
                            } else if (sc === "modal-connect-sftp") {
                                filesView.openConnectModal("sftp");
                            } else if (sc === "modal-connect-smb") {
                                filesView.openConnectModal("smb");
                            } else if (sc === "modal-connect-webdav") {
                                filesView.openConnectModal("webdav");
                            } else if (sc === "modal-share") {
                                filesView.openShareModal(mockService.entries[2]);
                            } else if (sc === "popover-jobs") {
                                filesView.showJobsPopover = true;
                            }

                            wait(15);

                            const ctxLabel = prof.label + "@" + w + "px/" + sc;

                            if (w >= 520 && sc === "local-list") {
                                const crumbWell = _findByObjectName(filesView, "filesBreadcrumbWell");
                                verify(crumbWell !== null, ctxLabel + ": filesBreadcrumbWell must exist");
                                verify(crumbWell.width >= 120,
                                    ctxLabel + ": breadcrumbWell width (" + Math.round(crumbWell.width) + ") must stay >= 120");
                            }

                            if (w === 1080 && sc === "local-list") {
                                const toolbar = _findByObjectName(filesView, "filesNavToolbar");
                                const sidebar = _findByObjectName(filesView, "filesLeftSidebar");
                                const backBtn = _findByObjectName(filesView, "filesNavBackBtn");
                                const searchBtn = _findByObjectName(filesView, "filesSearchBtn");
                                const newTabBtn = _findByObjectName(filesView, "filesNewTabBtn");
                                const inspCloseBtn = _findByObjectName(filesView, "filesInspectorCloseBtn");
                                verify(toolbar !== null, ctxLabel + ": filesNavToolbar must exist");
                                verify(sidebar !== null, ctxLabel + ": filesLeftSidebar must exist");
                                verify(backBtn !== null && searchBtn !== null && newTabBtn !== null && inspCloseBtn !== null,
                                    ctxLabel + ": toolbar/tab/inspector buttons must exist");
                                const minBtn = prof.isTab ? 48 : 34;
                                verify(backBtn.width >= minBtn && backBtn.height >= minBtn,
                                    ctxLabel + ": backBtn must be >= " + minBtn + "px");
                                verify(searchBtn.width >= minBtn && searchBtn.height >= minBtn,
                                    ctxLabel + ": searchBtn must be >= " + minBtn + "px");
                                verify(newTabBtn.width >= minBtn,
                                    ctxLabel + ": newTabBtn width must be >= " + minBtn + "px");
                                verify(inspCloseBtn.width >= minBtn && inspCloseBtn.height >= minBtn,
                                    ctxLabel + ": inspCloseBtn must be >= " + minBtn + "px");
                                measured[prof.label] = {
                                    toolbarH: toolbar.height,
                                    sidebarW: sidebar.width,
                                    bodyPx: Theme.px(filesView.ui.bodyPx)
                                };
                            }

                            _auditNode(violations, ctxLabel, filesView, filesView, null, 2.0);
                        }
                    }
                }
            } finally {
                Profile.hardwareInputAttached = origHardware;
                Config.resetToDefaults();
            }

            verify(measured["tablet"].toolbarH > measured["desktop"].toolbarH,
                "tablet toolbar height must be strictly larger than desktop");
            verify(measured["tablet"].sidebarW > measured["desktop"].sidebarW,
                "tablet sidebar width must be strictly larger than desktop");
            verify(measured["tablet"].bodyPx > measured["desktop"].bodyPx,
                "tablet body font.pixelSize must be strictly larger than desktop");
            verify(measured["tablet-1.2x"].bodyPx > measured["tablet"].bodyPx,
                "tablet 1.2x body font.pixelSize must scale above 1.0x");

            if (violations.length > 0) {
                fail("Files layout bounds violations (" + violations.length + "):\n" + violations.slice(0, 15).join("\n"));
            }
        }

        function test_splitPaneEmptySpaceFocusAndVisualIndicators() {
            const origHardware = Profile.hardwareInputAttached;
            const origEntries = mockService.entries;
            const origSecondaryEntries = mockService.secondaryEntries;
            const origCurrentUri = mockService.currentUri;
            const origSecondaryUri = mockService.secondaryUri;
            const origFocused = mockService.focusedItem;

            try {
                Config.loadConfigObject({
                    profile: "desktop",
                    theme: { fontScale: 1.0 }
                });
                Profile.hardwareInputAttached = true;
                filesView.width = 1080;
                filesView.height = 740;
                filesView.pickerMode = false;
                filesView.activeModal = "";
                filesView.showJobsPopover = false;
                filesView.showSortPopover = false;
                filesView.showDrawer = false;
                mockService.inArchive = false;
                mockService.archiveInfo = null;
                mockService.selectMode = false;
                mockService.selectedIds = [];
                mockService.showFilter = false;
                mockService.viewMode = "list";
                mockService.currentUri = "/home/alice/Downloads";
                mockService.secondaryUri = "/home/alice/Documents";
                mockService.entries = origEntries;
                mockService.secondaryEntries = origSecondaryEntries;
                mockService.focusedItem = origEntries[1];
                mockService.activePane = "primary";
                mockService.splitPaneEnabled = true;
                wait(20);
                waitForItemPolished(filesView);

                const primaryPane = _findByObjectName(filesView, "filesPrimaryPane");
                const secondaryPane = _findByObjectName(filesView, "filesSecondaryPane");
                verify(primaryPane !== null && secondaryPane !== null, "Both split panes must exist");
                verify(secondaryPane.visible, "secondaryPane must be visible in split mode");

                const primaryFocusBar = _findByObjectName(primaryPane, "filesPaneFocusBar");
                const secondaryFocusBar = _findByObjectName(secondaryPane, "filesPaneFocusBar");
                const primaryFocusFrame = _findByObjectName(primaryPane, "filesPaneFocusFrame");
                const secondaryFocusFrame = _findByObjectName(secondaryPane, "filesPaneFocusFrame");
                const primaryBackdrop = _findByObjectName(primaryPane, "filesPaneBackdrop");
                const secondaryBackdrop = _findByObjectName(secondaryPane, "filesPaneBackdrop");
                const primaryHeader = _findByObjectName(primaryPane, "filesSplitPaneHeader");
                const secondaryHeader = _findByObjectName(secondaryPane, "filesSplitPaneHeader");
                const primaryBadge = _findByObjectName(primaryPane, "filesSplitPaneBadge");
                const secondaryBadge = _findByObjectName(secondaryPane, "filesSplitPaneBadge");
                const primaryList = _findByObjectName(primaryPane, "filesListView");
                const secondaryList = _findByObjectName(secondaryPane, "filesListView");
                const primaryGrid = _findByObjectName(primaryPane, "filesGridView");
                const secondaryGrid = _findByObjectName(secondaryPane, "filesGridView");

                verify(primaryFocusBar !== null && secondaryFocusBar !== null, "Focus bars must exist");
                verify(primaryFocusFrame !== null && secondaryFocusFrame !== null, "Focus frames must exist");
                verify(primaryBackdrop !== null && secondaryBackdrop !== null, "Backdrops must exist");
                verify(primaryHeader !== null && secondaryHeader !== null, "Split pane headers must exist");
                verify(primaryBadge !== null && secondaryBadge !== null, "Split pane badges must exist");
                verify(primaryList !== null && secondaryList !== null, "List views must exist");
                verify(primaryGrid !== null && secondaryGrid !== null, "Grid views must exist");

                // 1. Initial split-mode visual state (primary focused, secondary unfocused)
                compare(mockService.activePane, "primary");
                compare(primaryFocusBar.visible, true);
                compare(secondaryFocusBar.visible, true);
                compare(primaryFocusBar.color, Theme.sparkAmber);
                compare(secondaryFocusBar.color, Theme.hairlineInner);
                compare(primaryFocusFrame.visible, true);
                compare(secondaryFocusFrame.visible, false);
                compare(primaryFocusFrame.border.color, Theme.sparkAmber);
                compare(primaryBackdrop.color, Theme.flintBase);
                compare(secondaryBackdrop.color, Theme.flintWell);
                compare(primaryHeader.visible, true);
                compare(secondaryHeader.visible, true);
                compare(primaryHeader.color, Theme.flintPlate);
                compare(secondaryHeader.color, Theme.flintWell);
                compare(primaryBadge.active, true);
                compare(primaryBadge.text, "ACTIVE");
                compare(secondaryBadge.active, false);
                compare(secondaryBadge.text, "RIGHT");
                compare(filesView._crumbs[filesView._crumbs.length - 1].label, "Downloads");

                // 2. Mouse click on empty space below rows in secondaryPane (ListView)
                mouseClick(secondaryList, Math.floor(secondaryList.width / 2), secondaryList.height - 40);
                wait(20);
                compare(mockService.activePane, "secondary");
                compare(primaryFocusBar.color, Theme.hairlineInner);
                compare(secondaryFocusBar.color, Theme.sparkAmber);
                compare(primaryFocusFrame.visible, false);
                compare(secondaryFocusFrame.visible, true);
                compare(primaryBackdrop.color, Theme.flintWell);
                compare(secondaryBackdrop.color, Theme.flintBase);
                compare(primaryHeader.color, Theme.flintWell);
                compare(secondaryHeader.color, Theme.flintPlate);
                compare(primaryBadge.active, false);
                compare(primaryBadge.text, "LEFT");
                compare(secondaryBadge.active, true);
                compare(secondaryBadge.text, "ACTIVE");
                compare(filesView._crumbs[filesView._crumbs.length - 1].label, "Documents");

                // 3. Mouse click on empty space below rows in primaryPane (ListView)
                mouseClick(primaryList, Math.floor(primaryList.width / 2), primaryList.height - 40);
                wait(20);
                compare(mockService.activePane, "primary");
                compare(filesView._crumbs[filesView._crumbs.length - 1].label, "Downloads");

                // 4. Touch tap on empty space in secondaryPane
                const te = touchEvent(secondaryList);
                te.press(0, secondaryList, Math.floor(secondaryList.width / 2), secondaryList.height - 40);
                te.commit();
                wait(20);
                te.release(0, secondaryList, Math.floor(secondaryList.width / 2), secondaryList.height - 40);
                te.commit();
                wait(20);
                compare(mockService.activePane, "secondary");

                // 5. Grid view empty-space focus switching
                mockService.viewMode = "grid";
                wait(20);
                waitForItemPolished(filesView);
                verify(primaryGrid.visible && secondaryGrid.visible, "Grid views must be visible in grid mode");
                mouseClick(primaryGrid, Math.floor(primaryGrid.width / 2), primaryGrid.height - 30);
                wait(20);
                compare(mockService.activePane, "primary");
                mouseClick(secondaryGrid, Math.floor(secondaryGrid.width / 2), secondaryGrid.height - 30);
                wait(20);
                compare(mockService.activePane, "secondary");

                // 6. Empty folder focus switching
                mockService.viewMode = "list";
                mockService.activePane = "primary";
                mockService.secondaryEntries = [];
                wait(20);
                waitForItemPolished(filesView);
                mouseClick(secondaryPane, Math.floor(secondaryPane.width / 2), Math.floor(secondaryPane.height / 2));
                wait(20);
                compare(mockService.activePane, "secondary");
                mockService.secondaryEntries = origSecondaryEntries;
                wait(20);
                waitForItemPolished(filesView);

                // 7. Clicking split pane header focuses the pane
                mouseClick(primaryHeader, Math.floor(primaryHeader.width / 2), Math.floor(primaryHeader.height / 2));
                wait(20);
                compare(mockService.activePane, "primary");
                mouseClick(secondaryHeader, Math.floor(secondaryHeader.width / 2), Math.floor(secondaryHeader.height / 2));
                wait(20);
                compare(mockService.activePane, "secondary");

                // 8. Clicking a row in primaryPane switches focus and updates focusedItem;
                //    double-clicking a folder row switches focus and navigates primary, not secondary.
                //    With foldersFirst=true, sortBy="name", sortDir="asc":
                //    row 0 = Projects (e1), row 1 = design-blueprint-mineral-v2.png (e3)
                const findRowTap = function(item) {
                    if (!item || !item.resources) return null;
                    for (let i = 0; i < item.resources.length; i++) {
                        const obj = item.resources[i];
                        if (obj && String(obj).indexOf("QQuickTapHandler") === 0) return obj;
                    }
                    return null;
                };
                const rowH = filesView.ui.rowH;
                const row1Tap = findRowTap(primaryList.itemAtIndex(1));
                verify(row1Tap !== null, "row 1 TapHandler must exist");
                let mouseEventPoint = null;
                const captureMousePoint = function(ep) { mouseEventPoint = ep; };
                row1Tap.tapped.connect(captureMousePoint);
                mockService.focusedItem = origSecondaryEntries[0];
                wait(15);
                try {
                    mouseClick(primaryList, 80, Math.floor(rowH * 1.5));
                    wait(20);
                } finally {
                    row1Tap.tapped.disconnect(captureMousePoint);
                }
                compare(mockService.activePane, "primary");
                compare(mockService.focusedItem.id, "e3");
                verify(mouseEventPoint !== null, "mouse QEventPoint must be captured");

                mockService.activePane = "secondary";
                mockService.focusedItem = origSecondaryEntries[0];
                wait(15);
                // QtTest 6.12 advances synthetic mouse timestamps by +500ms (> 400ms
                // mouseDoubleClickInterval) on every press, so mouseDoubleClickSequence
                // always delivers tapCount=1 to TapHandler. Exercise folder double-tap
                // activation via rowTap.doubleTapped and verify real multi-tap delivery
                // through ListView + listEmptyTap via 2x touchEvent within 400ms.
                const row0 = primaryList.itemAtIndex(0);
                const row0Tap = findRowTap(row0);
                verify(row0Tap !== null, "row 0 TapHandler must exist");
                row0Tap.doubleTapped(mouseEventPoint, Qt.LeftButton);
                wait(20);
                compare(mockService.activePane, "primary");
                compare(mockService.currentUri, "/home/alice/Downloads/Projects");
                compare(mockService.secondaryUri, "/home/alice/Documents");

                mockService.activePane = "secondary";
                mockService.currentUri = "/home/alice/Downloads";
                mockService.focusedItem = origSecondaryEntries[0];
                wait(20);
                waitForItemPolished(filesView);
                const row2 = primaryList.itemAtIndex(2);
                const row2Tap = findRowTap(row2);
                verify(row2Tap !== null, "row 2 TapHandler must exist");
                let row2DoubleTaps = 0;
                const onRow2Dbl = function() { row2DoubleTaps++; };
                row2Tap.doubleTapped.connect(onRow2Dbl);
                try {
                    const row2Te = touchEvent(primaryList);
                    row2Te.press(0, primaryList, 80, Math.floor(rowH * 2.5));
                    row2Te.commit();
                    row2Te.release(0, primaryList, 80, Math.floor(rowH * 2.5));
                    row2Te.commit();
                    wait(50);
                    row2Te.press(0, primaryList, 80, Math.floor(rowH * 2.5));
                    row2Te.commit();
                    row2Te.release(0, primaryList, 80, Math.floor(rowH * 2.5));
                    row2Te.commit();
                    wait(20);
                } finally {
                    row2Tap.doubleTapped.disconnect(onRow2Dbl);
                }
                compare(row2DoubleTaps, 1);
                compare(mockService.activePane, "primary");

                // 9. Disabling split mode hides split pane headers and focus frames cleanly
                mockService.splitPaneEnabled = false;
                wait(20);
                compare(secondaryPane.visible, false);
                compare(primaryHeader.visible, false);
                compare(primaryFocusBar.visible, false);
                compare(primaryFocusFrame.visible, false);
                compare(primaryBackdrop.color, Theme.flintBase);
            } finally {
                mockService.entries = origEntries;
                mockService.secondaryEntries = origSecondaryEntries;
                mockService.currentUri = origCurrentUri;
                mockService.secondaryUri = origSecondaryUri;
                mockService.focusedItem = origFocused;
                mockService.activePane = "primary";
                mockService.splitPaneEnabled = false;
                mockService.viewMode = "list";
                Profile.hardwareInputAttached = origHardware;
                Config.resetToDefaults();
            }
        }
    }
}
