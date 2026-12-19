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
            homeContent.isHomeVisible = true;
            homeContent.closeFolder();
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
        }
    }
}
