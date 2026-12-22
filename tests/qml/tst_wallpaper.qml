// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/WallpaperModel.js" as WallpaperModel
import "../../shell/services"
import "../../shell/surfaces/settings"

Item {
    id: root
    width: 900
    height: 900

    WallpaperService {
        id: wallpaperSvc
    }

    property int mockPickCalls: 0
    property int mockScanCalls: 0

    QtObject {
        id: mockWpSvc
        property string mode: (Config.wallpaper && Config.wallpaper.mode === "builtin") ? "builtin" : "external"
        property string currentPath: WallpaperModel.normalizeLocalPath(
            (Config.wallpaper && Config.wallpaper.path) ? Config.wallpaper.path : "",
            Config.homeDir
        )
        property string currentSourceUrl: WallpaperModel.toImageSourceUrl(currentPath, Config.homeDir)
        property string nixDefaultPath: WallpaperModel.normalizeLocalPath(
            Config.nixBaseValue("wallpaper.path") || "",
            Config.homeDir
        )
        property bool scanning: false
        property bool picking: false
        property string lastError: ""
        property var galleryItems: WallpaperModel.mergeGalleryEntries(
            [
                "/home/alice/Pictures/Wallpapers/mountain.png",
                "/home/alice/Pictures/Wallpapers/壁紙 #1 100%.jpg"
            ],
            currentPath,
            nixDefaultPath,
            Config.homeDir,
            WallpaperModel.MAX_GALLERY_ITEMS
        )
        function scanGallery() { root.mockScanCalls++; }
        function pickFile() { root.mockPickCalls++; }
        function setWallpaper(p) {
            const norm = WallpaperModel.normalizeLocalPath(p, Config.homeDir);
            if (!norm) return false;
            Config.setStateValue("wallpaper.path", norm);
            if (Config.wallpaper && Config.wallpaper.mode !== "builtin") {
                Config.setStateValue("wallpaper.mode", "builtin");
            }
            lastError = "";
            return true;
        }
        function clearWallpaper() {
            Config.setStateValue("wallpaper.path", "");
            lastError = "";
        }
        function setMode(m) {
            if (m !== "builtin" && m !== "external") return false;
            Config.setStateValue("wallpaper.mode", m);
            return true;
        }
    }

    Flickable {
        id: pageHost
        width: 860
        height: 900
        contentHeight: appearancePage.implicitHeight

        AppearancePage {
            id: appearancePage
            width: 860
            ctx: ({ wallpaperService: mockWpSvc })
        }
    }

    TestCase {
        name: "WallpaperTests"
        when: windowShown

        function init() {
            Config.resetToDefaults();
            Config.homeDir = "/home/alice";
            Config.loadConfigObject({
                profile: "tablet",
                wallpaper: {
                    mode: "external",
                    path: "/nix/store/hash-attopad-wallpaper-everforest.png"
                }
            });
            Profile.hardwareInputAttached = false;
            root.mockPickCalls = 0;
            root.mockScanCalls = 0;
            mockWpSvc.picking = false;
            mockWpSvc.scanning = false;
            mockWpSvc.lastError = "";
            wallpaperSvc._lastScannedPaths = [];
            wallpaperSvc._rebuildGallery();
            wallpaperSvc.lastError = "";
            wallpaperSvc.picking = false;
            wallpaperSvc.scanning = false;
        }

        function _readRel(relPath) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(relPath), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _findByObjectName(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = _findByObjectName(kids[i], name);
                if (found) return found;
            }
            return null;
        }

        function test_model_extensions_and_path_normalization() {
            compare(WallpaperModel.MAX_GALLERY_ITEMS, 48);
            compare(WallpaperModel.SUPPORTED_EXTENSIONS.length, 7);

            verify(WallpaperModel.isSupportedImagePath("/tmp/a.png"));
            verify(WallpaperModel.isSupportedImagePath("/tmp/a.JPG"));
            verify(WallpaperModel.isSupportedImagePath("/tmp/a.jpeg"));
            verify(WallpaperModel.isSupportedImagePath("/tmp/a.webp"));
            verify(WallpaperModel.isSupportedImagePath("/tmp/a.svg"));
            verify(WallpaperModel.isSupportedImagePath("/tmp/a.avif"));
            verify(WallpaperModel.isSupportedImagePath("/tmp/a.bmp"));
            verify(WallpaperModel.isSupportedImagePath("file:///tmp/my%20wall.PNG"));

            verify(!WallpaperModel.isSupportedImagePath(""));
            verify(!WallpaperModel.isSupportedImagePath(null));
            verify(!WallpaperModel.isSupportedImagePath("   "));
            verify(!WallpaperModel.isSupportedImagePath("/tmp/folder/"));
            verify(!WallpaperModel.isSupportedImagePath("/tmp/readme.txt"));
            verify(!WallpaperModel.isSupportedImagePath("/tmp/.png"));

            compare(WallpaperModel.normalizeLocalPath("  ~/Pictures/wall.png  ", "/home/alice"), "/home/alice/Pictures/wall.png");
            compare(WallpaperModel.normalizeLocalPath("~/Pictures/wall.png", "/home/alice/"), "/home/alice/Pictures/wall.png");
            compare(WallpaperModel.normalizeLocalPath("~", "/home/alice"), "/home/alice");
            compare(WallpaperModel.normalizeLocalPath("file:///home/alice/my%20wall%20%231.png", "/home/alice"), "/home/alice/my wall #1.png");
            compare(WallpaperModel.normalizeLocalPath("file://localhost/tmp/test.webp", "/home/alice"), "/tmp/test.webp");
            // Malformed percent sequence does not throw and keeps raw string.
            compare(WallpaperModel.normalizeLocalPath("file:///tmp/100%.png", "/home/alice"), "/tmp/100%.png");
            compare(WallpaperModel.normalizeLocalPath("", "/home/alice"), "");
            compare(WallpaperModel.normalizeLocalPath(null, "/home/alice"), "");
        }

        function test_model_url_encoding_display_name_and_shorten_path() {
            const raw = "~/Pictures/壁紙 テスト #1 100%?.png";
            const expectedLocal = "/home/alice/Pictures/壁紙 テスト #1 100%?.png";
            const url = WallpaperModel.toImageSourceUrl(raw, "/home/alice");
            verify(url.indexOf("file:///home/alice/Pictures/") === 0);
            verify(url.indexOf("%20") >= 0);
            verify(url.indexOf("%231") >= 0);
            verify(url.indexOf("%25") >= 0);
            verify(url.indexOf("%3F") >= 0);
            verify(url.indexOf("%E5%A3%81%E7%B4%99") >= 0);
            compare(WallpaperModel.normalizeLocalPath(url, "/home/alice"), expectedLocal);
            compare(WallpaperModel.toImageSourceUrl("", "/home/alice"), "");

            compare(WallpaperModel.displayName(raw, "en"), "壁紙 テスト #1 100%?.png");
            compare(WallpaperModel.displayName("file:///tmp/my%20pic.png", "ja"), "my pic.png");
            compare(WallpaperModel.displayName("", "en"), "Default Gradient (No Image)");
            compare(WallpaperModel.displayName("", "ja"), "既定グラデーション (画像なし)");

            compare(WallpaperModel.shortenPath("/home/alice/Pictures/wall.png", "/home/alice"), "~/Pictures/wall.png");
            compare(WallpaperModel.shortenPath("/home/alice/Pictures/wall.png", "/home/alice/"), "~/Pictures/wall.png");
            compare(WallpaperModel.shortenPath("/home/alice", "/home/alice"), "~");
            compare(WallpaperModel.shortenPath("/nix/store/abc-wall.png", "/home/alice"), "/nix/store/abc-wall.png");
            compare(WallpaperModel.shortenPath("", "/home/alice"), "");
        }

        function test_model_merge_gallery_dedup_order_and_cap() {
            const nixPath = "/nix/store/hash-attopad-wallpaper-everforest.png";
            const curPath = "~/Pictures/custom-file-noext";
            const scanned = [
                "/home/alice/Pictures/custom-file-noext",
                "file:///nix/store/hash-attopad-wallpaper-everforest.png",
                "/home/alice/Pictures/alpha.png",
                "~/Pictures/alpha.png",
                "/home/alice/Pictures/notes.txt",
                "/home/alice/Pictures/beta.webp",
                "/home/alice/Pictures/gamma.jpg"
            ];
            const items = WallpaperModel.mergeGalleryEntries(scanned, curPath, nixPath, "/home/alice", 4);
            compare(items.length, 4);
            compare(items[0].path, nixPath);
            compare(items[0].isNixDefault, true);
            compare(items[0].isCurrent, false);
            compare(items[1].path, "/home/alice/Pictures/custom-file-noext");
            compare(items[1].isNixDefault, false);
            compare(items[1].isCurrent, true);
            compare(items[2].path, "/home/alice/Pictures/alpha.png");
            compare(items[2].shortPath, "~/Pictures/alpha.png");
            compare(items[3].path, "/home/alice/Pictures/beta.webp");

            // Same Nix & current produces a single entry flagged as both.
            const same = WallpaperModel.mergeGalleryEntries([], nixPath, nixPath, "/home/alice", 48);
            compare(same.length, 1);
            compare(same[0].isNixDefault, true);
            compare(same[0].isCurrent, true);

            // Default cap is MAX_GALLERY_ITEMS (48).
            const many = [];
            for (let i = 0; i < 70; i++) {
                many.push("/home/alice/Pictures/w" + i + ".png");
            }
            const capped = WallpaperModel.mergeGalleryEntries(many, "", "", "/home/alice");
            compare(capped.length, WallpaperModel.MAX_GALLERY_ITEMS);
        }

        function test_service_state_scan_and_picker_lifecycle() {
            compare(wallpaperSvc.mode, "external");
            compare(wallpaperSvc.nixDefaultPath, "/nix/store/hash-attopad-wallpaper-everforest.png");
            compare(wallpaperSvc.galleryItems.length, 1);
            compare(wallpaperSvc.galleryItems[0].isNixDefault, true);
            compare(wallpaperSvc.galleryItems[0].isCurrent, true);

            // setWallpaper normalizes path and auto-switches mode from external -> builtin.
            compare(wallpaperSvc.setWallpaper(""), false);
            compare(wallpaperSvc.setWallpaper("~/Pictures/壁紙 #1.png"), true);
            compare(Config.wallpaper.path, "/home/alice/Pictures/壁紙 #1.png");
            compare(Config.wallpaper.mode, "builtin");
            verify(wallpaperSvc.currentSourceUrl.indexOf("%E5%A3%81%E7%B4%99%20%231.png") >= 0);
            compare(wallpaperSvc.galleryItems.length, 2);
            compare(wallpaperSvc.galleryItems[0].isNixDefault, true);
            compare(wallpaperSvc.galleryItems[0].isCurrent, false);
            compare(wallpaperSvc.galleryItems[1].isCurrent, true);

            // clearWallpaper empties path.
            wallpaperSvc.clearWallpaper();
            compare(Config.wallpaper.path, "");

            // setMode validates allowed values.
            compare(wallpaperSvc.setMode("external"), true);
            compare(Config.wallpaper.mode, "external");
            compare(wallpaperSvc.setMode("invalid"), false);
            compare(Config.wallpaper.mode, "external");

            // scanGallery populates filtered gallery entries via scanProc.
            const scanProc = wallpaperSvc._scanProc;
            verify(scanProc !== null);
            compare(wallpaperSvc.scanGallery(), true);
            compare(wallpaperSvc.scanning, true);
            scanProc.stdout.text = "/home/alice/Pictures/a.png\n/home/alice/Pictures/ignore.txt\n/home/alice/Downloads/b.webp\n";
            scanProc.stdout.streamFinished();
            scanProc.running = false;
            scanProc.exited(0, 0);
            compare(wallpaperSvc.scanning, false);
            compare(wallpaperSvc.galleryItems.length, 3);
            compare(wallpaperSvc.galleryItems[1].path, "/home/alice/Pictures/a.png");
            compare(wallpaperSvc.galleryItems[2].path, "/home/alice/Downloads/b.webp");

            // pickFile success updates wallpaper & switches mode to builtin.
            const pickerProc = wallpaperSvc._pickerProc;
            verify(pickerProc !== null);
            compare(wallpaperSvc.pickFile(), true);
            compare(wallpaperSvc.picking, true);
            compare(pickerProc.command, ["pale-flint-pick-wallpaper"]);
            pickerProc.stdout.text = "/home/alice/Pictures/picked 100%.png\n";
            pickerProc.stdout.streamFinished();
            pickerProc.running = false;
            pickerProc.exited(0, 0);
            compare(wallpaperSvc.picking, false);
            compare(Config.wallpaper.path, "/home/alice/Pictures/picked 100%.png");
            compare(Config.wallpaper.mode, "builtin");
            compare(wallpaperSvc.lastError, "");

            // pickFile cancel (exit 1) keeps current wallpaper and clears error.
            compare(wallpaperSvc.pickFile(), true);
            pickerProc.stdout.text = "";
            pickerProc.stderr.text = "";
            pickerProc.stdout.streamFinished();
            pickerProc.stderr.streamFinished();
            pickerProc.running = false;
            pickerProc.exited(1, 0);
            compare(wallpaperSvc.picking, false);
            compare(Config.wallpaper.path, "/home/alice/Pictures/picked 100%.png");
            compare(wallpaperSvc.lastError, "");

            // pickFile failure (exit 127) surfaces stderr diagnostic.
            compare(wallpaperSvc.pickFile(), true);
            pickerProc.stderr.text = "no picker backend found\n";
            pickerProc.stderr.streamFinished();
            pickerProc.running = false;
            pickerProc.exited(127, 0);
            compare(wallpaperSvc.picking, false);
            compare(wallpaperSvc.lastError, "no picker backend found");
            compare(Config.wallpaper.path, "/home/alice/Pictures/picked 100%.png");
        }

        function test_appearance_page_controls_touch_targets_and_nix_reset() {
            wait(20);
            waitForItemPolished(appearancePage);

            const browseBtn = _findByObjectName(appearancePage, "wallpaperBrowseBtn");
            const clearBtn = _findByObjectName(appearancePage, "wallpaperClearBtn");
            const refreshBtn = _findByObjectName(appearancePage, "wallpaperRefreshBtn");
            const badge = _findByObjectName(appearancePage, "wallpaperPreviewBadge");
            const modeChoice = _findByObjectName(appearancePage, "wallpaperModeChoice");
            verify(browseBtn !== null && clearBtn !== null && refreshBtn !== null);
            verify(badge !== null && modeChoice !== null);

            // Tablet touch targets >= 48px and keyboard-focusable.
            verify(browseBtn.height >= 48);
            verify(clearBtn.height >= 48);
            verify(refreshBtn.height >= 48);
            verify(browseBtn.activeFocusOnTab);
            verify(clearBtn.activeFocusOnTab);
            verify(refreshBtn.activeFocusOnTab);
            compare(badge.text, "EXTERNAL");

            // Desktop heights shrink to 32px.
            Config.setStateValue("convergence.override", "desktop");
            Profile.hardwareInputAttached = true;
            wait(10);
            compare(Profile.isTablet, false);
            compare(browseBtn.height, 32);
            compare(clearBtn.height, 32);
            compare(refreshBtn.height, 32);
            Config.clearStateValue("convergence.override");
            Profile.hardwareInputAttached = false;
            wait(10);
            compare(Profile.isTablet, true);

            // Browse & Refresh invoke service methods.
            browseBtn.clicked();
            compare(root.mockPickCalls, 1);
            refreshBtn.clicked();
            compare(root.mockScanCalls, 1);

            // Gallery tile tap sets wallpaper.path and switches mode to builtin -> ACTIVE badge.
            const tile1 = _findByObjectName(appearancePage, "wallpaperGalleryTile_1");
            verify(tile1 !== null);
            compare(tile1.activeFocusOnTab, true);
            mouseClick(tile1);
            wait(20);
            compare(Config.wallpaper.path, "/home/alice/Pictures/Wallpapers/mountain.png");
            compare(Config.wallpaper.mode, "builtin");
            compare(badge.text, "ACTIVE");

            // Nix reset button restores wallpaper.path override back to Nix default.
            const resetBtn = _findByObjectName(appearancePage, "settingRowResetBtn");
            verify(resetBtn !== null && resetBtn.visible);
            mouseClick(resetBtn);
            wait(20);
            compare(Config.wallpaper.path, "/nix/store/hash-attopad-wallpaper-everforest.png");

            // Clear button sets empty path -> GRADIENT badge.
            clearBtn.clicked();
            wait(20);
            compare(Config.wallpaper.path, "");
            compare(badge.text, "GRADIENT");

            // Mode selector toggles back to external -> EXTERNAL badge.
            modeChoice.selected("external");
            wait(20);
            compare(Config.wallpaper.mode, "external");
            compare(badge.text, "EXTERNAL");

            // Error line shows service lastError.
            const errText = _findByObjectName(appearancePage, "wallpaperErrorText");
            verify(errText !== null);
            compare(errText.visible, false);
            mockWpSvc.lastError = "picker unavailable";
            wait(10);
            compare(errText.visible, true);
            compare(errText.text, "picker unavailable");
        }

        function test_consumers_and_wiring_invariants() {
            const modelSrc = _readRel("../../shell/core/WallpaperModel.js");
            verify(modelSrc.length > 0);
            verify(modelSrc.indexOf("import Quickshell") < 0);
            verify(modelSrc.indexOf("import QtQuick") < 0);
            verify(modelSrc.indexOf("Array.isArray(") < 0);

            const layerSrc = _readRel("../../shell/surfaces/WallpaperLayer.qml");
            verify(layerSrc.indexOf("WallpaperModel.toImageSourceUrl(") >= 0);

            const lockSrc = _readRel("../../shell/surfaces/LockScreen.qml");
            verify(lockSrc.indexOf("WallpaperModel.toImageSourceUrl(") >= 0);

            const shellSrc = _readRel("../../shell/shell.qml");
            verify(shellSrc.indexOf("WallpaperService {") >= 0);
            verify(shellSrc.indexOf("wallpaperService: wallpaperSvc") >= 0);

            const winSrc = _readRel("../../shell/surfaces/SettingsWindow.qml");
            verify(winSrc.indexOf("property var wallpaperService: null") >= 0);
            verify(winSrc.indexOf("wallpaperService: root.wallpaperService") >= 0);

            const coreQmldir = _readRel("../../shell/core/qmldir");
            verify(coreQmldir.indexOf("WallpaperModel 1.0 WallpaperModel.js") >= 0);

            const svcQmldir = _readRel("../../shell/services/qmldir");
            verify(svcQmldir.indexOf("WallpaperService 1.0 WallpaperService.qml") >= 0);
        }
    }
}
