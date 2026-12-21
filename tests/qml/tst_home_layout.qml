import QtQuick
import QtTest
import "../../shell/core/HomeLayoutModel.js" as HomeLayoutModel
import "../../shell/core/Geometry.js" as Geometry

TestCase {
    id: tc
    name: "HomeLayout"

    function test_landscape_metrics_and_3col_widgets() {
        const navH = Geometry.navBarHeightFor(true, "buttons");
        compare(navH, 52);

        const m = HomeLayoutModel.layoutMetrics(1600, 1068, false, navH);
        compare(m.widgetColumns, 3);
        compare(m.appColumns, 6);
        compare(m.sideMargin, 44);
        compare(m.bottomMargin, 108 + 52);
        verify(m.bottomMargin >= 108 + navH);

        const plan = HomeLayoutModel.widgetLayout(["clock", "calendar", "mpris"], m.contentWidth, false);
        compare(plan.items.length, 3);
        compare(plan.items[0].y, 0);
        compare(plan.items[1].y, 0);
        compare(plan.items[2].y, 0);
        verify(plan.items[0].width > plan.items[1].width);
        compare(plan.items[2].compactHorizontal, false);
        compare(plan.items[2].columnSpan, 1);
    }

    function test_portrait_metrics_and_2plus1_fullwidth_media_widget() {
        const navH = Geometry.navBarHeightFor(true, "buttons");
        compare(navH, 52);

        const m = HomeLayoutModel.layoutMetrics(1068, 1600, true, navH);
        compare(m.widgetColumns, 2);
        compare(m.appColumns, 4);
        compare(m.sideMargin, 28);
        compare(m.bottomMargin, 114 + 52);
        verify(m.contentHeight + m.topMargin + m.bottomMargin === 1600);

        const plan = HomeLayoutModel.widgetLayout(["clock", "calendar", "mpris"], m.contentWidth, true);
        compare(plan.items.length, 3);
        // Top row: 2 columns side-by-side
        compare(plan.items[0].y, 0);
        compare(plan.items[1].y, 0);
        verify(plan.items[1].x > plan.items[0].width);
        // 3rd card (MPRIS): full-width horizontal compact spanning both columns
        compare(plan.items[2].id, "mpris");
        compare(plan.items[2].x, 0);
        compare(plan.items[2].width, m.contentWidth);
        compare(plan.items[2].columnSpan, 2);
        compare(plan.items[2].compactHorizontal, true);
        verify(plan.items[2].y > plan.items[0].height);
    }

    function test_gesture_nav_vs_3button_nav_clearance() {
        const gest = HomeLayoutModel.layoutMetrics(1600, 1068, false, Geometry.navBarHeightFor(true, "gestures"));
        const btns = HomeLayoutModel.layoutMetrics(1600, 1068, false, Geometry.navBarHeightFor(true, "buttons"));
        compare(gest.bottomMargin, 108);
        compare(btns.bottomMargin, 160);
        compare(btns.bottomMargin - gest.bottomMargin, 52);
    }

    function test_folders_and_android_app_pagination() {
        const apps = [
            { id: "firefox", name: "Firefox", isAndroid: false },
            { id: "zed", name: "Zed", isAndroid: false },
            { id: "droidloom-com.whatsapp", name: "WhatsApp", isAndroid: true },
            { id: "droidloom-com.game.a", name: "Game A", isAndroid: true },
            { id: "droidloom-com.game.b", name: "Game B", isAndroid: true }
        ];
        const folders = [
            { id: "games", name: "Games", appIds: ["droidloom-com.game.a", "droidloom-com.game.b"] }
        ];
        const entries = HomeLayoutModel.buildHomeEntries(apps, folders);
        // 3 standalone apps + 1 folder tile
        compare(entries.length, 4);
        compare(entries[2].id, "droidloom-com.whatsapp");
        compare(entries[2].isAndroid, true);
        compare(entries[3].isFolder, true);
        compare(entries[3].name, "Games");
        compare(entries[3].apps.length, 2);

        const expanded = HomeLayoutModel.expandFolder(entries[3]);
        compare(expanded.name, "Games");
        compare(expanded.apps.length, 2);
        compare(expanded.columns, 2);

        const pages = HomeLayoutModel.paginateEntries(entries, 2);
        compare(pages.length, 2);
        compare(pages[0].length, 2);
        compare(pages[1].length, 2);
    }

    function test_custom_home_grid_columns() {
        const land = HomeLayoutModel.layoutMetrics(1600, 1068, false, 0, { columnsLandscape: 8, columnsPortrait: 5 });
        compare(land.appColumns, 8);
        compare(land.appsPerPage, 24);

        const port = HomeLayoutModel.layoutMetrics(1068, 1600, true, 52, { columnsLandscape: 8, columnsPortrait: 5 });
        compare(port.appColumns, 5);
        compare(port.appsPerPage, 20);
    }

    function test_spotlight_pull_threshold_and_direction() {
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(0, 0), false);
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(0, -60), false);
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(0, 47), false);
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(0, 48), true);
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(20, 48), true);   // 48 > 25
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(40, 48), false);  // 48 <= 50
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(-40, 48), false); // 48 <= 50
        compare(HomeLayoutModel.shouldTriggerSpotlightPull(40, 51), true);   // 51 > 50
    }

    function test_entries_preserve_categories_and_android_package() {
        const apps = [
            {
                id: "droidloom-moe.low.arc",
                name: "Arcaea",
                isAndroid: true,
                categories: ["X-Droidloom", "Game"],
                androidPackage: "moe.low.arc"
            }
        ];
        const entries = HomeLayoutModel.buildHomeEntries(apps, []);
        compare(entries.length, 1);
        compare(entries[0].isAndroid, true);
        compare(entries[0].app.androidPackage, "moe.low.arc");
        compare(entries[0].app.categories, ["X-Droidloom", "Game"]);
    }
}
