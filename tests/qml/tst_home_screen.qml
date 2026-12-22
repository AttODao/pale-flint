import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/HomeLayoutModel.js" as HomeLayoutModel
import "../../shell/core/HomeDrawerModel.js" as HomeDrawerModel
import "../../shell/surfaces"

Item {
    id: root
    width: 1280
    height: 800

    HomeScreenContent {
        id: homeContent
        anchors.fill: parent
        isHomeVisible: true
    }

    SignalSpy {
        id: spotlightSpy
        target: homeContent
        signalName: "spotlightRequested"
    }

    SignalSpy {
        id: launchedSpy
        target: homeContent
        signalName: "appLaunched"
    }

    TestCase {
        name: "HomeScreenTests"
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
                theme: { reducedMotion: false }
            });
            homeContent.appRegistry = null;
            homeContent.isHomeVisible = true;
            homeContent.setActiveTab("ALL");
            homeContent.closeFolder();
            homeContent.closeQuickActions();
            spotlightSpy.clear();
            launchedSpy.clear();
            wait(200);
            waitForItemPolished(homeContent);
        }

        function cleanup() {
            root.width = 1280;
            root.height = 800;
        }

        function test_contentHidesBehindAppsWithFadeAndZoom() {
            const wrap = _findByObjectName(homeContent, "homeWrap");
            const drawerSection = _findByObjectName(homeContent, "homeDrawerSection");
            const folderPopup = _findByObjectName(homeContent, "homeFolderPopup");
            verify(wrap !== null);
            verify(drawerSection !== null);
            verify(folderPopup !== null);

            compare(wrap.opacity, 1.0);
            compare(wrap.scale, 1.0);
            compare(wrap.enabled, true);

            homeContent.openFolder({
                isFolder: true,
                id: "tools",
                name: "Tools",
                apps: [{ id: "footclient", name: "Foot" }]
            });
            wait(200);
            verify(homeContent.activeFolder !== null);
            compare(folderPopup.opacity, 1.0);

            // Animated hide (reducedMotion: false)
            homeContent.isHomeVisible = false;
            wait(220);
            waitForItemPolished(homeContent);
            compare(wrap.opacity, 0.0);
            compare(wrap.scale, 0.96);
            compare(wrap.enabled, false);
            compare(homeContent.activeFolder, null);
            compare(folderPopup.opacity, 0.0);

            // Show again and test instant hide with reducedMotion: true
            homeContent.isHomeVisible = true;
            wait(220);
            compare(wrap.opacity, 1.0);
            compare(wrap.scale, 1.0);

            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true }
            });
            homeContent.isHomeVisible = false;
            wait(30);
            compare(wrap.opacity, 0.0);
            compare(wrap.scale, 0.96);
            compare(wrap.enabled, false);
        }

        function test_homeLayoutModelAcceptsVariantListLikeInputs() {
            const variantWidgets = { length: 2, 0: "clock", 1: "calendar" };
            const variantApps = {
                length: 3,
                0: { id: "footclient", name: "Foot" },
                1: { id: "floorp", name: "Floorp" },
                2: { id: "yazi", name: "Yazi" }
            };
            const variantFolders = {
                length: 1,
                0: { id: "term", name: "Terminal", appIds: { length: 1, 0: "footclient" } }
            };

            verify(!Array.isArray(variantWidgets));
            verify(!Array.isArray(variantApps));
            verify(!Array.isArray(variantFolders));

            const plan = HomeLayoutModel.widgetLayout(variantWidgets, 1200, false);
            compare(plan.items.length, 2);
            compare(plan.items[0].id, "clock");
            compare(plan.items[1].id, "calendar");

            const entries = HomeLayoutModel.buildHomeEntries(variantApps, variantFolders);
            compare(entries.length, 3);
            compare(entries[2].isFolder, true);
            compare(entries[2].apps.length, 1);

            const pages = HomeLayoutModel.paginateEntries({ length: 3, 0: entries[0], 1: entries[1], 2: entries[2] }, 2);
            compare(pages.length, 2);
            compare(pages[0].length, 2);
            compare(pages[1].length, 1);

            const expanded = HomeLayoutModel.expandFolder({
                isFolder: true,
                id: "term",
                name: "Terminal",
                apps: { length: 1, 0: variantApps[0] }
            });
            compare(expanded.apps.length, 1);
            compare(expanded.columns, 2);
        }

        function test_homeScreenPanelWindowStaysMappedOnBottomLayer() {
            const src = _readRelativeFile("../../shell/surfaces/HomeScreen.qml");
            verify(src.length > 0);
            verify(src.indexOf("visible: Profile.homeScreenEnabled") >= 0);
            verify(src.indexOf("visible: Profile.homeScreenEnabled && isHomeVisible") === -1);
            verify(src.indexOf("WlrLayershell.layer: WlrLayer.Bottom") >= 0);
            verify(src.indexOf("signal spotlightRequested()") >= 0);
            verify(src.indexOf("onSpotlightRequested: root.spotlightRequested()") >= 0);
            verify(src.indexOf("WlrLayershell.keyboardFocus: root.isHomeVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None") >= 0);
            verify(src.indexOf("property var dockController: null") >= 0);
            verify(src.indexOf("property var droidloomService: null") >= 0);
        }

        function test_elasticVerticalDrawerGridAndTabSync() {
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true }
            });
            const apps = [];
            for (let i = 0; i < 24; i++) {
                const code = (i < 10 ? "0" : "") + i;
                apps.push({
                    id: "app." + code,
                    name: "App " + code,
                    categories: i % 2 === 0 ? ["Development"] : ["WebBrowser"],
                    isAndroid: false
                });
            }
            homeContent.appRegistry = { apps: apps };
            wait(30);
            waitForItemPolished(homeContent);

            const drawerGrid = _findByObjectName(homeContent, "homeDrawerGrid");
            verify(drawerGrid !== null);
            compare(drawerGrid.flickableDirection, Flickable.VerticalFlick);
            compare(drawerGrid.boundsBehavior, Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds);
            compare(drawerGrid.boundsMovement, Flickable.FollowBoundsBehavior);
            compare(drawerGrid.flickDeceleration, Theme.flickDeceleration);
            compare(drawerGrid.maximumFlickVelocity, Theme.flickMaxVelocity);
            compare(drawerGrid.count, 24);
            compare(homeContent.activeTab, "ALL");
            compare(homeContent.currentPage, 0);

            homeContent.nextPage();
            wait(30);
            compare(homeContent.activeTab, "DEV");
            compare(homeContent.currentPage, 1);
            compare(drawerGrid.count, 12);

            homeContent.prevPage();
            wait(30);
            compare(homeContent.activeTab, "ALL");
            compare(homeContent.currentPage, 0);

            // With droidloom disabled by default and 0 Android apps, ANDROID tab is hidden
            // so prevPage from ALL loops to GAMES.
            homeContent.prevPage();
            wait(30);
            compare(homeContent.activeTab, "GAMES");
            compare(homeContent.currentPage, 4);
            compare(drawerGrid.count, 0);

            // currentPage direct write syncs activeTab.
            homeContent.currentPage = 2;
            wait(30);
            compare(homeContent.activeTab, "NET");
            compare(drawerGrid.count, 12);
        }

        function test_spotlightPullOncePerDragAndQuickActionsPopover() {
            compare(homeContent._checkSpotlightPull(0, 30), false);
            compare(spotlightSpy.count, 0);

            compare(homeContent._checkSpotlightPull(45, 50), false);
            compare(spotlightSpy.count, 0);

            compare(homeContent._checkSpotlightPull(10, 56), true);
            compare(spotlightSpy.count, 1);

            // Must not fire twice within the same drag.
            compare(homeContent._checkSpotlightPull(0, 120), false);
            compare(spotlightSpy.count, 1);

            // Reset when Home hides.
            homeContent.isHomeVisible = false;
            homeContent.isHomeVisible = true;
            compare(homeContent._checkSpotlightPull(0, 64), true);
            compare(spotlightSpy.count, 2);

            const intentCalls = [];
            homeContent.appRegistry = {
                apps: [{ id: "footclient", name: "Foot", isAndroid: false }],
                launchWithIntent: function(app, action) {
                    intentCalls.push({ id: app.id, action: action });
                    return true;
                }
            };

            const qaPopup = _findByObjectName(homeContent, "homeQuickActionPopup");
            verify(qaPopup !== null);
            homeContent.openQuickActions({ id: "footclient", name: "Foot", isFolder: false });
            wait(200);
            verify(homeContent.quickActionApp !== null);
            compare(qaPopup.opacity, 1.0);

            homeContent._launchQuickAction("split");
            compare(intentCalls.length, 1);
            compare(intentCalls[0].id, "footclient");
            compare(intentCalls[0].action, "split");
            compare(homeContent.quickActionApp, null);
            compare(launchedSpy.count, 1);

            // Closing quick actions on folder open and Home hide.
            homeContent.openQuickActions({ id: "footclient", name: "Foot", isFolder: false });
            verify(homeContent.quickActionApp !== null);
            homeContent.openFolder({ isFolder: true, id: "f1", name: "Tools", apps: [] });
            compare(homeContent.quickActionApp, null);
            verify(homeContent.activeFolder !== null);
            homeContent.closeFolder();
            homeContent.openQuickActions({ id: "footclient", name: "Foot", isFolder: false });
            homeContent.isHomeVisible = false;
            compare(homeContent.quickActionApp, null);
        }

        function test_homeMineralDrawerTokensQuickActionIconsAndBadgeStyle() {
            const homeSrc = _readRelativeFile("../../shell/surfaces/HomeScreenContent.qml");
            verify(homeSrc.length > 0);
            verify(homeSrc.indexOf("Array.isArray(") < 0);
            verify(homeSrc.indexOf("xAxis.enabled: false") >= 0);
            verify(homeSrc.indexOf("yAxis.enabled: true") >= 0);
            verify(homeSrc.indexOf("pressAndHoldInterval: 420") >= 0);
            verify(homeSrc.indexOf("scale: tileMouse.pressed ? 0.90 : 1.0") >= 0);
            verify(homeSrc.indexOf("Theme.drawerFill") >= 0);
            verify(homeSrc.indexOf("Theme.tabIdleFill") >= 0);
            verify(homeSrc.indexOf("openBottom: true") >= 0);
            verify(homeSrc.indexOf("topGapStart: root._tabGapStart") >= 0);
            verify(homeSrc.indexOf("topGapEnd: root._tabGapEnd") >= 0);
            verify(homeSrc.indexOf("blur") < 0 || homeSrc.toLowerCase().indexOf("zero blur") >= 0);
            verify(homeSrc.indexOf("radius: 24") < 0 && homeSrc.indexOf("radius: 26") < 0);

            const menuItems = HomeDrawerModel.drawerContextMenuItems({ id: "foot", isAndroid: false }, false);
            compare(menuItems[0].icon, "󰤼");
            compare(menuItems[1].icon, "󰯌");
            compare(menuItems[2].icon, "󰖲");

            compare(Theme.badgeStyle, "alert");
            Config.loadConfigObject({ profile: "tablet", theme: { badgeStyle: "accent" } });
            compare(Theme.badgeStyle, "accent");

            const iconSrc = _readRelativeFile("../../shell/components/AppIcon.qml");
            verify(iconSrc.indexOf("Theme.badgeStyle === \"accent\" ? Theme.accent : Theme.dangerFill") >= 0);
            verify(iconSrc.indexOf("Theme.badgeStyle === \"accent\" ? Theme.inkOnChalk : Theme.dangerFg") >= 0);
        }

        function test_homeMediaCardControlsBottomClearance() {
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true }
            });

            // Tablet landscape 1600x1068
            root.width = 1600;
            root.height = 1068;
            wait(40);
            waitForItemPolished(homeContent);

            const mediaCard = _findByObjectName(homeContent, "homeMediaCard");
            const landControls = _findByObjectName(homeContent, "homeMediaControls");
            const compactControls = _findByObjectName(homeContent, "homeMediaCompactControls");
            verify(mediaCard !== null);
            verify(landControls !== null);
            verify(compactControls !== null);
            compare(mediaCard.visible, true);
            compare(landControls.visible, true);
            compare(mediaCard.height, 160);

            const bottom1600 = landControls.mapToItem(mediaCard, 0, landControls.height).y;
            verify(mediaCard.height - bottom1600 >= 20,
                   "1600x1068 media controls bottom clearance too small: " + (mediaCard.height - bottom1600));

            // Tablet landscape 1280x800 (Repeater recreates delegates when layout recomputes)
            root.width = 1280;
            root.height = 800;
            wait(40);
            waitForItemPolished(homeContent);
            const mediaCard1280 = _findByObjectName(homeContent, "homeMediaCard");
            const landControls1280 = _findByObjectName(homeContent, "homeMediaControls");
            verify(mediaCard1280 !== null);
            verify(landControls1280 !== null);
            compare(mediaCard1280.height, 160);
            compare(landControls1280.visible, true);

            const bottom1280 = landControls1280.mapToItem(mediaCard1280, 0, landControls1280.height).y;
            verify(mediaCard1280.height - bottom1280 >= 20,
                   "1280x800 media controls bottom clearance too small: " + (mediaCard1280.height - bottom1280));

            // Tablet portrait 1068x1600
            root.width = 1068;
            root.height = 1600;
            wait(40);
            waitForItemPolished(homeContent);
            const mediaCardPort = _findByObjectName(homeContent, "homeMediaCard");
            const compactControlsPort = _findByObjectName(homeContent, "homeMediaCompactControls");
            verify(mediaCardPort !== null);
            verify(compactControlsPort !== null);
            compare(mediaCardPort.height, 96);
            compare(compactControlsPort.visible, true);

            const bottomPort = compactControlsPort.mapToItem(mediaCardPort, 0, compactControlsPort.height).y;
            verify(mediaCardPort.height - bottomPort >= 20,
                   "1068x1600 compact media controls bottom clearance too small: " + (mediaCardPort.height - bottomPort));
        }
    }
}
