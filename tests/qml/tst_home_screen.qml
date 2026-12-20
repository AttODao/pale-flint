import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/HomeLayoutModel.js" as HomeLayoutModel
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
            homeContent.currentPage = 0;
            homeContent.closeFolder();
            homeContent.closeQuickActions();
            spotlightSpy.clear();
            launchedSpy.clear();
            wait(260);
            waitForItemPolished(homeContent);
        }

        function test_contentHidesBehindAppsWithFadeAndZoom() {
            const wrap = _findByObjectName(homeContent, "homeWrap");
            const dots = _findByObjectName(homeContent, "homePageDots");
            const folderPopup = _findByObjectName(homeContent, "homeFolderPopup");
            verify(wrap !== null);
            verify(dots !== null);
            verify(folderPopup !== null);

            compare(wrap.opacity, 1.0);
            compare(wrap.scale, 1.0);
            compare(wrap.enabled, true);
            compare(dots.opacity, 1.0);
            compare(dots.enabled, true);

            homeContent.openFolder({
                isFolder: true,
                id: "tools",
                name: "Tools",
                apps: [{ id: "footclient", name: "Foot" }]
            });
            wait(240);
            verify(homeContent.activeFolder !== null);
            compare(folderPopup.opacity, 1.0);

            // Animated hide (reducedMotion: false)
            homeContent.isHomeVisible = false;
            wait(260);
            waitForItemPolished(homeContent);
            compare(wrap.opacity, 0.0);
            compare(wrap.scale, 0.96);
            compare(wrap.enabled, false);
            compare(dots.opacity, 0.0);
            compare(dots.enabled, false);
            compare(homeContent.activeFolder, null);
            compare(folderPopup.opacity, 0.0);

            // Show again and test instant hide with reducedMotion: true
            homeContent.isHomeVisible = true;
            wait(260);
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
            compare(dots.opacity, 0.0);
            compare(dots.enabled, false);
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
            verify(src.indexOf("content.quickActionApp !== null") >= 0);
        }

        function test_elasticHorizontalListViewPagingSyncAndClamping() {
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true }
            });
            const apps = [];
            for (let i = 0; i < 20; i++) {
                apps.push({ id: "app." + i, name: "App " + i, isAndroid: false });
            }
            homeContent.appRegistry = { apps: apps };
            wait(30);
            waitForItemPolished(homeContent);

            const pageView = _findByObjectName(homeContent, "homePageListView");
            verify(pageView !== null);
            compare(pageView.orientation, ListView.Horizontal);
            compare(pageView.snapMode, ListView.SnapOneItem);
            compare(pageView.highlightRangeMode, ListView.StrictlyEnforceRange);
            compare(pageView.boundsBehavior, Flickable.DragAndOvershootBounds);
            compare(pageView.boundsMovement, Flickable.FollowBoundsBehavior);
            compare(pageView.flickDeceleration, Theme.flickDeceleration);
            compare(pageView.maximumFlickVelocity, Theme.flickMaxVelocity);
            verify(pageView.count >= 2);
            compare(homeContent.currentPage, 0);
            compare(pageView.currentIndex, 0);

            homeContent.nextPage();
            wait(30);
            compare(homeContent.currentPage, 1);
            compare(pageView.currentIndex, 1);

            // Reverse sync: ListView swipe updates currentPage.
            pageView.currentIndex = 0;
            wait(30);
            compare(homeContent.currentPage, 0);

            // Shrinking pages clamps currentPage cleanly.
            homeContent.nextPage();
            compare(homeContent.currentPage, 1);
            homeContent.appRegistry = { apps: [{ id: "solo", name: "Solo", isAndroid: false }] };
            wait(30);
            compare(homeContent.currentPage, 0);
            compare(pageView.currentIndex, 0);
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
            wait(220);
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

        function test_homeFolderRealMiniAppIconsQuickActionIconsAndBadgeStyle() {
            const homeSrc = _readRelativeFile("../../shell/surfaces/HomeScreenContent.qml");
            verify(homeSrc.length > 0);
            verify(homeSrc.indexOf("Array.isArray(") < 0);
            verify(homeSrc.indexOf("xAxis.enabled: false") >= 0);
            verify(homeSrc.indexOf("yAxis.enabled: true") >= 0);
            verify(homeSrc.indexOf("pressAndHoldInterval: 420") >= 0);
            verify(homeSrc.indexOf("scale: tileMouse.pressed ? 0.90 : 1.0") >= 0);
            verify(homeSrc.indexOf("root._toList(tile.modelData.apps).slice(0, 4)") >= 0);
            verify(homeSrc.indexOf("iconSize: 20") >= 0);
            verify(homeSrc.indexOf("badgeCount: 0") >= 0);
            verify(homeSrc.indexOf("icon: \"󰤼\"") >= 0);
            verify(homeSrc.indexOf("icon: \"󰯌\"") >= 0);
            verify(homeSrc.indexOf("icon: \"󰖲\"") >= 0);

            compare(Theme.badgeStyle, "alert");
            Config.loadConfigObject({ profile: "tablet", theme: { badgeStyle: "accent" } });
            compare(Theme.badgeStyle, "accent");

            const iconSrc = _readRelativeFile("../../shell/components/AppIcon.qml");
            verify(iconSrc.indexOf("Theme.badgeStyle === \"accent\" ? Theme.accent : Theme.danger") >= 0);
        }
    }
}
