import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/HomeDrawerModel.js" as HomeDrawerModel
import "../../shell/surfaces"

Item {
    id: root
    width: 1280
    height: 820

    HomeScreenContent {
        id: homeContent
        anchors.fill: parent
        isHomeVisible: true
    }

    QtObject {
        id: mockDroidloom
        property string lastUninstallError: "Droidloom control socket not found at /run/droidloom/control.sock"
        property var calls: []
        signal uninstallFinished(string appId, bool ok, string message)
        function uninstallApp(app) {
            calls.push(app.id);
            return false;
        }
        function clearUninstallError() {}
    }

    TestCase {
        name: "HomeDrawerTests"
        when: windowShown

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

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true }
            });
            homeContent.appRegistry = null;
            homeContent.dockController = null;
            homeContent.droidloomService = null;
            homeContent.isHomeVisible = true;
            homeContent.setActiveTab("ALL");
            homeContent.closeFolder();
            homeContent.closeQuickActions();
            homeContent.dismissUninstallError();
            wait(20);
            waitForItemPolished(homeContent);
        }

        function test_tabs_order_and_metrics() {
            compare(HomeDrawerModel.TAB_IDS, ["ALL", "DEV", "NET", "MEDIA", "GAMES", "ANDROID"]);
            compare(HomeDrawerModel.TABS.length, 6);

            const tablet = HomeDrawerModel.tabMetrics(true);
            compare(tablet.activeH, 50);
            compare(tablet.idleH, 44);
            compare(tablet.minW, 96);
            compare(tablet.padH, 22);
            compare(tablet.fontPx, 14);
            compare(tablet.countPx, 12);
            compare(tablet.gap, 6);

            const pc = HomeDrawerModel.tabMetrics(false);
            compare(pc.activeH, 34);
            compare(pc.idleH, 30);
            compare(pc.minW, 68);
            compare(pc.padH, 14);
            compare(pc.fontPx, 11);
            compare(pc.countPx, 10);
            compare(pc.gap, 4);
        }

        function test_classifyCategory_and_buckets() {
            compare(HomeDrawerModel.classifyCategory({ id: "zed", categories: ["Development", "IDE"] }), "DEV");
            compare(HomeDrawerModel.classifyCategory({ id: "foot", categories: ["System", "TerminalEmulator"] }), "DEV");
            compare(HomeDrawerModel.classifyCategory({ id: "prog", categories: ["programming"] }), "DEV");

            compare(HomeDrawerModel.classifyCategory({ id: "floorp", categories: ["Network", "WebBrowser"] }), "NET");
            compare(HomeDrawerModel.classifyCategory({ id: "mail", categories: "Email;InstantMessaging;" }), "NET");
            compare(HomeDrawerModel.classifyCategory({ id: "chat", categories: ["Chat"] }), "NET");
            compare(HomeDrawerModel.classifyCategory({ id: "ftp", categories: ["FileTransfer"] }), "NET");

            compare(HomeDrawerModel.classifyCategory({ id: "mpv", categories: ["AudioVideo", "Video", "Player"] }), "MEDIA");
            compare(HomeDrawerModel.classifyCategory({ id: "gimp", categories: ["Graphics"] }), "MEDIA");
            compare(HomeDrawerModel.classifyCategory({ id: "dt", categories: ["Photography"] }), "MEDIA");
            compare(HomeDrawerModel.classifyCategory({ id: "ncm", categories: ["Audio", "Music"] }), "MEDIA");

            compare(HomeDrawerModel.classifyCategory({ id: "retro", categories: ["Emulator"] }), "GAMES");
            compare(HomeDrawerModel.classifyCategory({ id: "doom", categories: ["Game"] }), "GAMES");

            // Fallback app stays in ALL and is never lost.
            compare(HomeDrawerModel.classifyCategory({ id: "notes", categories: ["Office"] }), "ALL");
            compare(HomeDrawerModel.classifyBuckets({ id: "notes", categories: ["Office"] }), ["ALL"]);

            // Android app -> ALL + ANDROID (not DEV/NET/MEDIA).
            const wa = { id: "droidloom-com.whatsapp", isAndroid: true, categories: ["X-Droidloom", "Network"] };
            compare(HomeDrawerModel.classifyCategory(wa), "ANDROID");
            compare(HomeDrawerModel.classifyBuckets(wa), ["ALL", "ANDROID"]);

            // Android Game -> ALL + GAMES + ANDROID.
            const arcaea = { id: "droidloom-moe.low.arc", isAndroid: true, categories: ["X-Droidloom", "Game"] };
            compare(HomeDrawerModel.classifyCategory(arcaea), "ANDROID");
            compare(HomeDrawerModel.classifyBuckets(arcaea), ["ALL", "GAMES", "ANDROID"]);

            // VariantList-like categories object.
            const variantCats = { length: 2, 0: "development", 1: "webbrowser" };
            verify(!Array.isArray(variantCats));
            compare(HomeDrawerModel.classifyBuckets({ id: "combo", categories: variantCats }), ["ALL", "DEV", "NET"]);
        }

        function test_filterAndSortApps_alpha_and_tabCounts() {
            const apps = {
                length: 6,
                0: { id: "z-term", name: "Zeta Term", categories: ["TerminalEmulator"], isAndroid: false },
                1: { id: "a-term", name: "Alpha Term", categories: ["Development"], isAndroid: false },
                2: { id: "floorp", name: "Floorp", categories: ["WebBrowser"], isAndroid: false },
                3: { id: "mpv", name: "mpv", categories: ["Video"], isAndroid: false },
                4: { id: "arcaea", name: "Arcaea", categories: ["X-Droidloom", "Game"], isAndroid: true },
                5: { id: "misc", name: "Boring", categories: ["Office"], isAndroid: false }
            };
            verify(!Array.isArray(apps));

            const allSorted = HomeDrawerModel.filterAndSortApps(apps, "ALL");
            compare(allSorted.length, 6);
            compare(allSorted[0].name, "Alpha Term");
            compare(allSorted[1].name, "Arcaea");
            compare(allSorted[2].name, "Boring");
            compare(allSorted[3].name, "Floorp");
            compare(allSorted[4].name, "mpv");
            compare(allSorted[5].name, "Zeta Term");

            const tieApps = [
                { id: "b.app", name: "Same", categories: [] },
                { id: "a.app", name: "same", categories: [] }
            ];
            const tieSorted = HomeDrawerModel.filterAndSortApps(tieApps, "ALL");
            compare(tieSorted[0].id, "a.app");
            compare(tieSorted[1].id, "b.app");

            const devSorted = HomeDrawerModel.filterAndSortApps(apps, "DEV");
            compare(devSorted.length, 2);
            compare(devSorted[0].id, "a-term");
            compare(devSorted[1].id, "z-term");

            const gamesSorted = HomeDrawerModel.filterAndSortApps(apps, "GAMES");
            compare(gamesSorted.length, 1);
            compare(gamesSorted[0].id, "arcaea");

            const androidSorted = HomeDrawerModel.filterAndSortApps(apps, "ANDROID");
            compare(androidSorted.length, 1);
            compare(androidSorted[0].id, "arcaea");

            const counts = HomeDrawerModel.computeTabCounts(apps);
            compare(counts.ALL, 6);
            compare(counts.DEV, 2);
            compare(counts.NET, 1);
            compare(counts.MEDIA, 1);
            compare(counts.GAMES, 1);
            compare(counts.ANDROID, 1);
        }

        function test_stepTabLoop_wraps_both_ends() {
            compare(HomeDrawerModel.stepTabLoop("ALL", -1), "ANDROID");
            compare(HomeDrawerModel.stepTabLoop("ANDROID", 1), "ALL");
            compare(HomeDrawerModel.stepTabLoop("ALL", 1), "DEV");
            compare(HomeDrawerModel.stepTabLoop("DEV", -1), "ALL");
            compare(HomeDrawerModel.stepTabLoop("ALL", -2), "GAMES");
            compare(HomeDrawerModel.stepTabLoop("ANDROID", 2), "DEV");
            compare(HomeDrawerModel.stepTabLoop("NET", 0), "NET");
            compare(HomeDrawerModel.stepTabLoop("UNKNOWN", -1), "ANDROID");

            const noAndroidIds = HomeDrawerModel.visibleTabIds(false, { ANDROID: 0 });
            compare(noAndroidIds, ["ALL", "DEV", "NET", "MEDIA", "GAMES"]);
            compare(HomeDrawerModel.visibleTabIds(true, { ANDROID: 0 }), ["ALL", "DEV", "NET", "MEDIA", "GAMES", "ANDROID"]);
            compare(HomeDrawerModel.visibleTabIds(false, { ANDROID: 2 }), ["ALL", "DEV", "NET", "MEDIA", "GAMES", "ANDROID"]);
            compare(HomeDrawerModel.stepTabLoop("ALL", -1, noAndroidIds), "GAMES");
            compare(HomeDrawerModel.stepTabLoop("GAMES", 1, noAndroidIds), "ALL");
        }

        function test_classifyDrawerSwipe_thresholds_and_vertical_rejection() {
            compare(HomeDrawerModel.classifyDrawerSwipe(-56, 0), 1);
            compare(HomeDrawerModel.classifyDrawerSwipe(56, 0), -1);
            compare(HomeDrawerModel.classifyDrawerSwipe(-55, 0), 0);
            compare(HomeDrawerModel.classifyDrawerSwipe(55, 0), 0);
            compare(HomeDrawerModel.classifyDrawerSwipe(0, 120), 0);
            compare(HomeDrawerModel.classifyDrawerSwipe(-10, 90), 0);
            // 50 * 1.35 = 67.5 -> 67 rejected, 68 accepted
            compare(HomeDrawerModel.classifyDrawerSwipe(-67, 50), 0);
            compare(HomeDrawerModel.classifyDrawerSwipe(-68, 50), 1);
            compare(HomeDrawerModel.classifyDrawerSwipe(68, -50), -1);
        }

        function test_drawerContextMenuItems_linux_android_pin_state() {
            const linuxUnpinnedEn = HomeDrawerModel.drawerContextMenuItems({ id: "foot", isAndroid: false }, false);
            compare(linuxUnpinnedEn.length, 4);
            compare(linuxUnpinnedEn[0].action, "split");
            compare(linuxUnpinnedEn[0].label, "Open in Split View");
            compare(linuxUnpinnedEn[1].action, "slideover");
            compare(linuxUnpinnedEn[1].label, "Open in Slide Over");
            compare(linuxUnpinnedEn[2].action, "freeform");
            compare(linuxUnpinnedEn[2].label, "Open Floating");
            compare(linuxUnpinnedEn[3].action, "toggle-pin");
            compare(linuxUnpinnedEn[3].label, "Pin to Dock");
            compare(linuxUnpinnedEn[3].danger, false);

            const linuxUnpinnedJa = HomeDrawerModel.drawerContextMenuItems({ id: "foot", isAndroid: false }, false, "ja");
            compare(linuxUnpinnedJa.length, 4);
            compare(linuxUnpinnedJa[0].label, "Split View で開く");
            compare(linuxUnpinnedJa[1].label, "Slide Over で開く");
            compare(linuxUnpinnedJa[2].label, "フローティングで開く");
            compare(linuxUnpinnedJa[3].label, "Dock に配置");

            const linuxPinned = HomeDrawerModel.drawerContextMenuItems({ id: "foot", isAndroid: false }, true, "ja");
            compare(linuxPinned.length, 4);
            compare(linuxPinned[3].label, "Dock から外す");

            const linuxPinnedEn = HomeDrawerModel.drawerContextMenuItems({ id: "foot", isAndroid: false }, true, "en");
            compare(linuxPinnedEn[3].label, "Unpin from Dock");

            const androidUnpinned = HomeDrawerModel.drawerContextMenuItems({ id: "droidloom-com.a", isAndroid: true }, false, "ja");
            compare(androidUnpinned.length, 5);
            compare(androidUnpinned[3].label, "Dock に配置");
            compare(androidUnpinned[4].action, "uninstall");
            compare(androidUnpinned[4].label, "アンインストール");
            compare(androidUnpinned[4].danger, true);

            const androidPinned = HomeDrawerModel.drawerContextMenuItems({ id: "droidloom-com.a", isAndroid: true }, true, "ja");
            compare(androidPinned.length, 5);
            compare(androidPinned[3].label, "Dock から外す");
            compare(androidPinned[4].action, "uninstall");

            const androidUnpinnedEn = HomeDrawerModel.drawerContextMenuItems({ id: "droidloom-com.a", isAndroid: true }, false, "en");
            compare(androidUnpinnedEn[4].label, "Uninstall");
        }

        function test_live_drawer_tabs_seamless_gap_and_looping_swipe() {
            homeContent.appRegistry = {
                apps: [
                    { id: "zed", name: "Zed", categories: ["Development"], isAndroid: false },
                    { id: "floorp", name: "Floorp", categories: ["WebBrowser"], isAndroid: false },
                    { id: "droidloom-moe.low.arc", name: "Arcaea", categories: ["X-Droidloom", "Game"], isAndroid: true, androidPackage: "moe.low.arc" }
                ]
            };
            wait(30);
            waitForItemPolished(homeContent);

            const tabStrip = _findByObjectName(homeContent, "homeDrawerTabStrip");
            const drawerBody = _findByObjectName(homeContent, "homeDrawerBody");
            const drawerFrame = _findByObjectName(homeContent, "homeDrawerFrame");
            const tabAll = _findByObjectName(homeContent, "homeDrawerTab_ALL");
            const tabDev = _findByObjectName(homeContent, "homeDrawerTab_DEV");
            verify(tabStrip !== null && drawerBody !== null && drawerFrame !== null);
            verify(tabAll !== null && tabDev !== null);

            compare(tabStrip.height, 50);
            compare(tabAll.height, 50);
            compare(tabDev.height, 44);
            verify(tabAll.width >= 96);
            compare(drawerBody.y, tabStrip.y + tabStrip.height);
            compare(drawerFrame.fillColor.toString(), Theme.drawerFill.toString());
            verify(drawerFrame.topGapStart >= 0 && drawerFrame.topGapEnd > drawerFrame.topGapStart);
            compare(drawerFrame.chamferTL, false);

            // Looping swipe backward from ALL wraps to ANDROID.
            verify(homeContent.handleDrawerSwipe(84, 5));
            wait(30);
            compare(homeContent.activeTab, "ANDROID");
            compare(homeContent.currentPage, 5);
            compare(homeContent.drawerApps.length, 1);
            compare(homeContent.drawerApps[0].id, "droidloom-moe.low.arc");
            // Subsequent call while _swipeFired is true is ignored.
            compare(homeContent.handleDrawerSwipe(84, 0), false);
            homeContent._swipeFired = false;

            // Looping swipe forward from ANDROID wraps back to ALL.
            verify(homeContent.handleDrawerSwipe(-84, 5));
            wait(30);
            compare(homeContent.activeTab, "ALL");
            compare(homeContent.currentPage, 0);
            compare(homeContent.drawerApps.length, 3);
            compare(homeContent.drawerApps[0].name, "Arcaea");
            compare(homeContent.drawerApps[1].name, "Floorp");
            compare(homeContent.drawerApps[2].name, "Zed");

            // Switching to DEV shifts the open top border gap and restores chamferTL.
            verify(homeContent.setActiveTab("DEV"));
            wait(30);
            waitForItemPolished(homeContent);
            compare(drawerFrame.chamferTL, true);
            verify(drawerFrame.topGapStart > Theme.chamferLg);
            verify(drawerFrame.topGapEnd > drawerFrame.topGapStart);
            compare(homeContent.drawerApps.length, 1);
            compare(homeContent.drawerApps[0].id, "zed");
        }

        function test_longpress_scrim_zorder_pin_and_two_step_uninstall() {
            const pinnedMap = {};
            const pinCalls = [];
            mockDroidloom.calls = [];

            homeContent.dockController = {
                pinnedApps: [],
                isPinned: function(appId) { return !!pinnedMap[appId]; },
                togglePinApp: function(appId) {
                    pinCalls.push(appId);
                    pinnedMap[appId] = !pinnedMap[appId];
                    return [];
                }
            };
            homeContent.droidloomService = mockDroidloom;

            const scrim = _findByObjectName(homeContent, "homeQuickActionScrim");
            const highlightTile = _findByObjectName(homeContent, "homeQuickActionHighlightTile");
            const popup = _findByObjectName(homeContent, "homeQuickActionPopup");
            const errBanner = _findByObjectName(homeContent, "homeUninstallErrorBanner");
            verify(scrim !== null && highlightTile !== null && popup !== null && errBanner !== null);

            verify(highlightTile.z > scrim.z, "Highlighted tile must render above scrim");
            verify(popup.z > highlightTile.z, "Context menu popup must render above highlighted tile");

            // Linux app: pin toggle works, uninstall action ignored.
            const linuxApp = { id: "footclient", name: "Foot", isAndroid: false };
            homeContent.openQuickActions(linuxApp, { x: 100, y: 300, width: 120, height: 112 });
            compare(homeContent.contextMenuItems.length, 4);
            homeContent._launchQuickAction("uninstall");
            compare(homeContent.confirmingUninstall, false);
            homeContent._launchQuickAction("toggle-pin");
            compare(pinCalls.length, 1);
            compare(pinCalls[0], "footclient");
            compare(homeContent.quickActionApp, null);

            // Android app: 2-step uninstall confirm -> cancel -> reopen -> confirm -> error banner shown.
            const androidApp = {
                id: "droidloom-moe.low.arc",
                name: "Arcaea",
                isAndroid: true,
                androidPackage: "moe.low.arc"
            };
            homeContent.openQuickActions(androidApp, { x: 240, y: 300, width: 120, height: 112 });
            compare(homeContent.contextMenuItems.length, 5);
            homeContent._launchQuickAction("uninstall");
            compare(homeContent.confirmingUninstall, true);
            compare(mockDroidloom.calls.length, 0);

            homeContent.confirmingUninstall = false;
            homeContent._launchQuickAction("uninstall");
            compare(homeContent.confirmingUninstall, true);
            compare(homeContent._executeUninstall(), false);
            compare(mockDroidloom.calls.length, 1);
            compare(mockDroidloom.calls[0], "droidloom-moe.low.arc");
            compare(homeContent.quickActionApp, null);
            compare(homeContent.confirmingUninstall, false);
            verify(homeContent.uninstallBannerText.indexOf("control.sock") >= 0);
            compare(errBanner.visible, true);

            homeContent.dismissUninstallError();
            compare(homeContent.uninstallBannerText, "");
            compare(errBanner.visible, false);

            // Async uninstallFinished signal updates and clears banner cleanly.
            mockDroidloom.uninstallFinished("droidloom-moe.low.arc", false, "Permission denied writing to /run/droidloom/control.sock");
            verify(homeContent.uninstallBannerText.indexOf("Permission denied") >= 0);
            compare(errBanner.visible, true);
            mockDroidloom.uninstallFinished("droidloom-moe.low.arc", true, "Uninstalled.");
            compare(homeContent.uninstallBannerText, "");
            compare(errBanner.visible, false);
        }

        function test_appRegistry_droidloom_helper_and_packaging_contracts() {
            const appRegSrc = _readRelativeFile("../../shell/services/AppRegistry.qml");
            verify(appRegSrc.indexOf("categories: cats") >= 0, "AppRegistry must preserve categories on DesktopEntries");
            verify(appRegSrc.indexOf("X-Droidloom-Package=") >= 0, "AppRegistry awk scan must extract X-Droidloom-Package=");
            verify(appRegSrc.indexOf("androidPackage:") >= 0, "AppRegistry must expose androidPackage");

            const dlSvcSrc = _readRelativeFile("../../shell/services/DroidloomService.qml");
            verify(dlSvcSrc.indexOf("signal uninstallFinished(") >= 0);
            verify(dlSvcSrc.indexOf("function uninstallApp(") >= 0);
            verify(dlSvcSrc.indexOf("pale-flint-droidloom-uninstall") >= 0);
            verify(dlSvcSrc.indexOf("Only Android container apps can be uninstalled.") >= 0);

            const helperSrc = _readRelativeFile("../../helpers/droidloom-uninstall");
            verify(helperSrc.length > 0, "helpers/droidloom-uninstall must exist");
            verify(helperSrc.indexOf("^[A-Za-z0-9._-]+$") >= 0, "helper must validate package name strictly");
            verify(helperSrc.indexOf("/run/droidloom/control.sock") >= 0, "helper must target /run/droidloom/control.sock");
            verify(helperSrc.indexOf("application_action") >= 0);
            verify(helperSrc.indexOf("\"uninstall\"") >= 0);

            const pkgSrc = _readRelativeFile("../../nix/package.nix");
            verify(pkgSrc.indexOf("pale-flint-droidloom-uninstall") >= 0);
            verify(pkgSrc.indexOf("helpers/droidloom-uninstall") >= 0);

            const drawerJs = _readRelativeFile("../../shell/core/HomeDrawerModel.js");
            verify(drawerJs.indexOf("import Quickshell") < 0);
            verify(drawerJs.indexOf("Array.isArray(") < 0);
        }
    }
}
