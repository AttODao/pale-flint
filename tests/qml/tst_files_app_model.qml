import QtQuick
import QtTest
import "../../shell/core/FilesAppModel.js" as FilesAppModel
import "../../shell/core/Strings.js" as Strings

TestCase {
    id: testCase
    name: "FilesAppModelTests"

    function test_paneModesAndSplit() {
        compare(FilesAppModel.resolvePaneMode(340), "drilldown");
        compare(FilesAppModel.resolvePaneMode(519), "drilldown");
        compare(FilesAppModel.resolvePaneMode(520), "rail");
        compare(FilesAppModel.resolvePaneMode(719), "rail");
        compare(FilesAppModel.resolvePaneMode(720), "sidebar");
        compare(FilesAppModel.resolvePaneMode(1080), "sidebar");
        compare(FilesAppModel.resolvePaneMode(NaN), "drilldown");

        verify(!FilesAppModel.canShowSplitPane(899));
        verify(FilesAppModel.canShowSplitPane(900));
        verify(FilesAppModel.canShowSplitPane(1280));
        verify(!FilesAppModel.canShowSplitPane(NaN));
    }

    function test_uiMetrics() {
        const d = FilesAppModel.uiMetrics(false);
        const t = FilesAppModel.uiMetrics(true);

        compare(d.captionPx, 10);
        compare(d.bodyPx, 12);
        compare(d.titlePx, 13);
        compare(d.headingPx, 16);
        compare(d.iconPx, 16);
        compare(d.monoSmallPx, 10);
        compare(d.titlebarH, 36);
        compare(d.tabbarH, 36);
        compare(d.toolbarH, 44);
        compare(d.sidebarW, 222);
        compare(d.railW, 54);
        compare(d.inspectorW, 274);
        compare(d.navRowH, 34);
        compare(d.controlH, 34);
        compare(d.toolBtnW, 34);
        compare(d.smallBtnSize, 28);
        compare(d.tapDragThreshold, 10);
        compare(d.rowH, 38);
        compare(d.gridCellMinW, 136);
        compare(d.checkboxSize, 18);
        compare(d.cardPad, 10);
        compare(d.badgePadH, 8);
        compare(d.badgePadV, 4);

        compare(t.captionPx, 12);
        compare(t.bodyPx, 14);
        compare(t.titlePx, 15);
        compare(t.headingPx, 20);
        compare(t.iconPx, 20);
        compare(t.monoSmallPx, 12);
        compare(t.titlebarH, 42);
        compare(t.tabbarH, 52);
        compare(t.toolbarH, 60);
        compare(t.sidebarW, 266);
        compare(t.railW, 68);
        compare(t.inspectorW, 310);
        compare(t.navRowH, 50);
        compare(t.controlH, 48);
        compare(t.toolBtnW, 48);
        compare(t.smallBtnSize, 40);
        compare(t.tapDragThreshold, 22);
        compare(t.rowH, 56);
        compare(t.gridCellMinW, 168);
        compare(t.checkboxSize, 24);
        compare(t.cardPad, 14);
        compare(t.badgePadH, 12);
        compare(t.badgePadV, 8);

        const keys = Object.keys(d);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            verify(t[k] > d[k], "tablet uiMetrics." + k + " must exceed desktop");
        }
        verify(t.navRowH >= 48);
        verify(t.controlH >= 48);
        verify(t.toolBtnW >= 48);
        verify(t.smallBtnSize >= 40);
        verify(t.rowH >= 48);
    }

    function test_imageAndPickerFilter() {
        verify(FilesAppModel.isImageName("wallpaper.png"));
        verify(FilesAppModel.isImageName("PHOTO.JPEG"));
        verify(FilesAppModel.isImageName("hero.webp"));
        verify(FilesAppModel.isImageName("vector.svg"));
        verify(FilesAppModel.isImageName("modern.avif"));
        verify(FilesAppModel.isImageName("anim.gif"));
        verify(FilesAppModel.isImageName("scan.bmp"));
        verify(!FilesAppModel.isImageName("notes.txt"));
        verify(!FilesAppModel.isImageName(".png"));
        verify(!FilesAppModel.isImageName(""));

        const folder = { name: "Wallpapers", kind: "folder", isDir: true };
        const imgByExt = { name: "bg.png", kind: "file", isDir: false };
        const imgByKind = { name: "noext", kind: "image", isDir: false };
        const doc = { name: "readme.md", kind: "doc", isDir: false };

        verify(FilesAppModel.matchesPickerFilter(folder, "image"));
        verify(FilesAppModel.matchesPickerFilter(imgByExt, "image"));
        verify(FilesAppModel.matchesPickerFilter(imgByKind, "image"));
        verify(!FilesAppModel.matchesPickerFilter(doc, "image"));

        verify(FilesAppModel.matchesPickerFilter(folder, ""));
        verify(FilesAppModel.matchesPickerFilter(doc, "all"));
        verify(FilesAppModel.matchesPickerFilter(doc, "doc"));
        verify(!FilesAppModel.matchesPickerFilter(null, "image"));
    }

    function test_schemeAndArchiveDetection() {
        compare(FilesAppModel.detectScheme("/home/attodao/Downloads"), "local");
        compare(FilesAppModel.detectScheme("trash:///"), "trash");
        compare(FilesAppModel.detectScheme("opencloud://cloud.attodao.cc/personal"), "opencloud");
        compare(FilesAppModel.detectScheme("sftp://attodao@attobox.attodao.cc/srv"), "sftp");
        compare(FilesAppModel.detectScheme("smb://nas/share"), "smb");
        compare(FilesAppModel.detectScheme("webdavs://dav.example.test/files"), "webdav");

        verify(FilesAppModel.isArchiveName("backup.tar.zst"));
        verify(FilesAppModel.isArchiveName("release.tgz"));
        verify(FilesAppModel.isArchiveName("pack.7z"));
        verify(FilesAppModel.isArchiveName("comic.cbz"));
        verify(!FilesAppModel.isArchiveName("notes.md"));
        compare(FilesAppModel.archiveFormatFromName("backup.tar.zst"), "tar.zst");
        compare(FilesAppModel.archiveFormatFromName("archive.tar.gz"), "tar.gz");
        compare(FilesAppModel.archiveFormatFromName("photo.png"), "");
    }

    function test_breadcrumbsAndParentLocation() {
        // SFTP short host alias in rail & drilldown modes
        const sftpSidebar = FilesAppModel.buildBreadcrumbs("sftp://attodao@attobox.attodao.cc/srv/media/anime", null, "", "sidebar");
        compare(sftpSidebar[0].label, "attobox");
        compare(sftpSidebar[sftpSidebar.length - 1].label, "anime");

        const sftpDrill = FilesAppModel.buildBreadcrumbs("sftp://attodao@attobox.attodao.cc/srv/media/anime", null, "", "drilldown");
        compare(sftpDrill.length, 2);
        compare(sftpDrill[0].label, "…");
        compare(sftpDrill[1].label, "anime");

        const sftpRail = FilesAppModel.buildBreadcrumbs("sftp://attodao@attobox.attodao.cc/srv/media/anime", null, "", "rail");
        compare(sftpRail.length, 3);
        compare(sftpRail[0].label, "attobox");
        compare(sftpRail[1].label, "…");
        compare(sftpRail[2].label, "anime");

        // Archive virtual breadcrumbs & parentLocation
        const arcInfo = { archive: "/home/alice/docs/pack.zip", name: "pack.zip" };
        const arcCrumbs = FilesAppModel.buildBreadcrumbs("/home/alice/docs", arcInfo, "a/b", "sidebar");
        compare(arcCrumbs[arcCrumbs.length - 1].label, "b");
        compare(arcCrumbs[arcCrumbs.length - 1].innerPath, "a/b");
        verify(arcCrumbs[arcCrumbs.length - 1].isArchive);

        const p1 = FilesAppModel.parentLocation("/home/alice/docs", arcInfo, "a/b");
        verify(p1.inArchive);
        compare(p1.innerPath, "a");

        const p2 = FilesAppModel.parentLocation("/home/alice/docs", arcInfo, "");
        verify(!p2.inArchive);
        compare(p2.uri, "/home/alice/docs");

        const p3 = FilesAppModel.parentLocation("/home/alice/docs", null, "");
        compare(p3.uri, "/home/alice");
        compare(FilesAppModel.parentUri("/home/alice/docs"), "/home/alice");
        compare(FilesAppModel.parentUri("/"), "/");
        compare(FilesAppModel.parentUri("trash:///"), "trash:///");
        compare(FilesAppModel.parentUri("sftp://attodao@attobox/srv/media"), "sftp://attodao@attobox/srv");
    }

    function test_normalizeLocationUriAndTabTitle() {
        compare(FilesAppModel.normalizeLocationUri("  /home/alice/docs/  "), "/home/alice/docs");
        compare(FilesAppModel.normalizeLocationUri("/"), "/");
        compare(FilesAppModel.normalizeLocationUri("file:///tmp/My%20Folder/"), "/tmp/My Folder");
        compare(FilesAppModel.normalizeLocationUri("file://localhost/tmp/Sub%20Dir"), "/tmp/Sub Dir");
        compare(FilesAppModel.normalizeLocationUri("file://localhost/"), "/");
        compare(FilesAppModel.normalizeLocationUri("file:///tmp/bad%ZZname"), "/tmp/bad%ZZname");
        compare(FilesAppModel.normalizeLocationUri("trash:///"), "trash:///");
        compare(FilesAppModel.normalizeLocationUri("opencloud://cloud.attodao.cc/personal/Docs"), "opencloud://cloud.attodao.cc/personal/Docs");
        compare(FilesAppModel.normalizeLocationUri("sftp://attodao@attobox/srv"), "sftp://attodao@attobox/srv");

        compare(FilesAppModel.tabTitle("/home/alice", "/home/alice", ""), "Home");
        compare(FilesAppModel.tabTitle("/home/alice/", "/home/alice", ""), "Home");
        compare(FilesAppModel.tabTitle("file:///home/alice", "/home/alice", ""), "Home");
        compare(FilesAppModel.tabTitle("/", "/home/alice", ""), "/");
        compare(FilesAppModel.tabTitle("/home/alice/Downloads", "/home/alice", ""), "Downloads");
        compare(FilesAppModel.tabTitle("file:///tmp/My%20Docs/", "/home/alice", ""), "My Docs");
        compare(FilesAppModel.tabTitle("trash:///", "/home/alice", ""), "Trash");
        compare(FilesAppModel.tabTitle("opencloud://cloud.attodao.cc/personal", "/home/alice", ""), "OpenCloud");
        compare(FilesAppModel.tabTitle("sftp://attodao@attobox.attodao.cc/srv/media", "/home/alice", ""), "media");
        compare(FilesAppModel.tabTitle("sftp://attodao@attobox.attodao.cc/", "/home/alice", ""), "attobox");
        compare(FilesAppModel.tabTitle("/home/alice/docs", "/home/alice", "/home/alice/docs/pack.zip"), "pack.zip");
    }

    function test_filterSortAndSelectionSummary() {
        // QVariantList-like object (not JS Array)
        const entries = {
            length: 5,
            0: { id: "1", name: ".env", kind: "file", ext: "", sizeBytes: 50, mtimeEpoch: 100, isHidden: true, isDir: false, isArchive: false },
            1: { id: "2", name: "zeta.txt", kind: "doc", ext: "txt", sizeBytes: 200, mtimeEpoch: 300, isHidden: false, isDir: false, isArchive: false },
            2: { id: "3", name: "alpha", kind: "folder", ext: "", sizeBytes: 0, mtimeEpoch: 200, isHidden: false, isDir: true, isArchive: false },
            3: { id: "4", name: "bundle.zip", kind: "archive", ext: "zip", sizeBytes: 1000, mtimeEpoch: 400, isHidden: false, isDir: false, isArchive: true },
            4: { id: "5", name: "beta.txt", kind: "doc", ext: "txt", sizeBytes: 500, mtimeEpoch: 150, isHidden: false, isDir: false, isArchive: false }
        };

        const def = FilesAppModel.filterAndSortEntries(entries, {});
        compare(def.length, 4);
        compare(def[0].name, "alpha"); // folders first
        compare(def[1].name, "beta.txt");
        compare(def[2].name, "bundle.zip");
        compare(def[3].name, "zeta.txt");

        const bySizeDesc = FilesAppModel.filterAndSortEntries(entries, { sortBy: "size", sortDir: "desc", foldersFirst: false, showHidden: true });
        compare(bySizeDesc.length, 5);
        compare(bySizeDesc[0].name, "bundle.zip");
        compare(bySizeDesc[1].name, "beta.txt");

        const onlyArc = FilesAppModel.filterAndSortEntries(entries, { kind: "archive" });
        compare(onlyArc.length, 1);
        compare(onlyArc[0].name, "bundle.zip");

        const sel = FilesAppModel.summarizeSelection(entries, { length: 2, 0: "2", 1: "4" });
        compare(sel.count, 2);
        compare(sel.totalBytes, 1200);
        verify(!sel.allDirs);
        verify(sel.hasArchive);
        compare(sel.firstItem.name, "zeta.txt");
    }

    function test_archiveHelpers() {
        compare(FilesAppModel.ARCHIVE_CREATE_FORMATS.length, 5);
        compare(FilesAppModel.ARCHIVE_LEVELS.length, 4);
        verify(FilesAppModel.formatSupportsEncryption("zip"));
        verify(FilesAppModel.formatSupportsEncryption("7z"));
        verify(!FilesAppModel.formatSupportsEncryption("tar.zst"));
        verify(!FilesAppModel.formatSupportsEncryption("tar.gz"));

        compare(FilesAppModel.archiveOutputFilename("backup", "tar.zst"), "backup.tar.zst");
        compare(FilesAppModel.archiveOutputFilename("backup.zip", "zip"), "backup.zip");
        compare(FilesAppModel.archiveOutputFilename("", "7z"), "archive.7z");

        compare(FilesAppModel.computeSmartExtractDir("/tmp/out", "pack.tar.zst", true, true), "/tmp/out/pack");
        compare(FilesAppModel.computeSmartExtractDir("/tmp/out", "pack.tar.zst", false, true), "/tmp/out");
        compare(FilesAppModel.computeSmartExtractDir("/tmp/out", "pack.tar.zst", true, false), "/tmp/out");
    }

    function test_openCloudAndConnectValidators() {
        compare(FilesAppModel.OPENCLOUD_SPACES.length, 4);
        compare(FilesAppModel.NETWORK_PROTOCOLS.length, 4);

        const sSync = FilesAppModel.formatSyncBadgeState("syncing", 64.4);
        compare(sSync.tone, "amber");
        compare(sSync.percent, 64);
        verify(sSync.active);

        const sOk = FilesAppModel.formatSyncBadgeState("synced", 0);
        compare(sOk.tone, "green");
        compare(sOk.percent, 100);

        const vOc = FilesAppModel.validateConnectInput("opencloud", { serverUrl: "https://cloud.attodao.cc/" });
        verify(vOc.ok);
        compare(vOc.uri, "opencloud://cloud.attodao.cc/");

        const vSftp = FilesAppModel.validateConnectInput("sftp", { host: "attobox.attodao.cc", user: "attodao", port: 2222, path: "/srv" });
        verify(vSftp.ok);
        compare(vSftp.uri, "sftp://attodao@attobox.attodao.cc:2222/srv");

        const vBadPort = FilesAppModel.validateConnectInput("sftp", { host: "attobox", port: 99999 });
        verify(!vBadPort.ok);
        compare(vBadPort.errorKey, "files.connect.error.port");

        const vSmbNoShare = FilesAppModel.validateConnectInput("smb", { host: "nas.local", share: "" });
        verify(!vSmbNoShare.ok);
        compare(vSmbNoShare.errorKey, "files.connect.error.share");

        const vSmb = FilesAppModel.validateConnectInput("smb", { host: "nas.local", user: "alice", share: "media", path: "/videos" });
        verify(vSmb.ok);
        compare(vSmb.uri, "smb://alice@nas.local/media/videos");

        const vShareFail = FilesAppModel.validateShareInput({ password: "123" }, true);
        verify(!vShareFail.ok);
        compare(vShareFail.errorKey, "files.share.error.passwordRequired");

        const vShareOk = FilesAppModel.validateShareInput({ password: "strong-password", expiresInDays: 7 }, true);
        verify(vShareOk.ok);
    }

    function test_formattersAndStringsParity() {
        compare(FilesAppModel.formatBytes(0), "0 B");
        compare(FilesAppModel.formatBytes(1536), "1.5 KiB");
        compare(FilesAppModel.formatCompactBytes(2097152), "2.0M");
        compare(FilesAppModel.formatRate(1048576), "1.0 MiB/s");
        compare(FilesAppModel.formatRatio(72.6), "73%");
        compare(FilesAppModel.formatRatio(150), "100%");

        // Ensure files.* localization keys exist in both en and ja
        const enKeys = Strings.keys("en").filter(function (k) { return k.indexOf("files.") === 0; });
        const jaKeys = Strings.keys("ja").filter(function (k) { return k.indexOf("files.") === 0; });
        verify(enKeys.length >= 100, "Expected complete files.* localization catalog");
        compare(enKeys.length, jaKeys.length);
        for (let i = 0; i < enKeys.length; i++) {
            compare(enKeys[i], jaKeys[i]);
        }
    }
}
