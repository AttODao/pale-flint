import QtQuick
import QtTest
import "../../shell/core/SettingsModel.js" as SettingsModel

TestCase {
    name: "SettingsModelTests"

    function test_resolvePaneModeBreakpoints() {
        compare(SettingsModel.resolvePaneMode(340), "drilldown");
        compare(SettingsModel.resolvePaneMode(519), "drilldown");
        compare(SettingsModel.resolvePaneMode(520), "rail");
        compare(SettingsModel.resolvePaneMode(719), "rail");
        compare(SettingsModel.resolvePaneMode(720), "sidebar");
        compare(SettingsModel.resolvePaneMode(860), "sidebar");
        compare(SettingsModel.resolvePaneMode(NaN), "drilldown");
    }

    function test_categoriesAndTabletVisibility() {
        compare(SettingsModel.CATEGORIES.length, 7);
        verify(SettingsModel.isValidCategory("display"));
        verify(SettingsModel.isValidCategory("audio"));
        verify(SettingsModel.isValidCategory("network"));
        verify(SettingsModel.isValidCategory("appearance"));
        verify(SettingsModel.isValidCategory("shell"));
        verify(SettingsModel.isValidCategory("tablet"));
        verify(SettingsModel.isValidCategory("system"));
        verify(!SettingsModel.isValidCategory("nonexistent"));

        const tabletCats = SettingsModel.visibleCategories(true);
        compare(tabletCats.length, 7);

        const desktopCats = SettingsModel.visibleCategories(false);
        compare(desktopCats.length, 6);
        for (let i = 0; i < desktopCats.length; i++) {
            verify(desktopCats[i].id !== "tablet", "tablet category should be hidden on desktop context");
        }

        compare(SettingsModel.getCategory("NETWORK").id, "network");
        compare(SettingsModel.getCategory("missing").id, "display");
    }

    function test_categoryPrefixMappingAndOverrideCounts() {
        verify(SettingsModel.keyBelongsToCategory("display.extraDim.enable", "display"));
        verify(SettingsModel.keyBelongsToCategory("nightlight.nightTemp", "display"));
        verify(!SettingsModel.keyBelongsToCategory("audio.overdrive", "display"));

        verify(SettingsModel.keyBelongsToCategory("audio.overdrive", "audio"));
        verify(SettingsModel.keyBelongsToCategory("notifications.dnd", "audio"));
        verify(SettingsModel.keyBelongsToCategory("lockScreen.showMedia", "audio"));

        verify(SettingsModel.keyBelongsToCategory("theme.fontScale", "appearance"));
        verify(SettingsModel.keyBelongsToCategory("wallpaper.path", "appearance"));
        verify(SettingsModel.keyBelongsToCategory("wallpaper.mode", "appearance"));
        verify(!SettingsModel.keyBelongsToCategory("wallpaper.path", "system"));
        verify(!SettingsModel.keyBelongsToCategory("wallpaper.mode", "system"));
        verify(SettingsModel.keyBelongsToCategory("bar.position", "shell"));
        verify(SettingsModel.keyBelongsToCategory("dock.enabled", "shell"));
        verify(SettingsModel.keyBelongsToCategory("quickSettings.tiles", "shell"));
        verify(SettingsModel.keyBelongsToCategory("tablet.osk.autoShow", "tablet"));
        verify(SettingsModel.keyBelongsToCategory("convergence.override", "tablet"));

        verify(SettingsModel.keyBelongsToCategory("profile", "system"));
        verify(!SettingsModel.keyBelongsToCategory("profileExtra", "system"));
        verify(SettingsModel.keyBelongsToCategory("idle.lockAfterSec", "system"));

        // Longest-prefix routing avoids double-counting tablet.display.* and tablet.power.* under tablet.
        verify(SettingsModel.keyBelongsToCategory("tablet.display.refreshRate", "display"));
        verify(!SettingsModel.keyBelongsToCategory("tablet.display.refreshRate", "tablet"));
        verify(SettingsModel.keyBelongsToCategory("tablet.display.battery60Hz", "display"));
        verify(!SettingsModel.keyBelongsToCategory("tablet.display.battery60Hz", "tablet"));
        verify(SettingsModel.keyBelongsToCategory("tablet.power.powerProfile", "system"));
        verify(!SettingsModel.keyBelongsToCategory("tablet.power.powerProfile", "tablet"));
        verify(SettingsModel.keyBelongsToCategory("tablet.power.chargeLimitPercent", "system"));
        verify(!SettingsModel.keyBelongsToCategory("tablet.power.chargeLimitPercent", "tablet"));
        verify(SettingsModel.keyBelongsToCategory("tablet.displayMode", "tablet"));
        verify(!SettingsModel.keyBelongsToCategory("tablet.displayMode", "display"));

        const overrides = [
            { key: "display.extraDim.enable", value: true, nixValue: false },
            { key: "nightlight.nightTemp", value: 3800, nixValue: 4500 },
            { key: "tablet.display.refreshRate", value: 120, nixValue: null },
            { key: "tablet.display.battery60Hz", value: true, nixValue: false },
            { key: "tablet.power.powerProfile", value: "saver", nixValue: null },
            { key: "tablet.power.chargeLimitPercent", value: 85, nixValue: 80 },
            { key: "tablet.osk.autoShow", value: false, nixValue: true },
            { key: "audio.overdrive", value: true, nixValue: false },
            { key: "theme.fontScale", value: 1.1, nixValue: 1.0 },
            { key: "wallpaper.mode", value: "builtin", nixValue: "external" }
        ];
        compare(SettingsModel.countCategoryOverrides(overrides, "display"), 4);
        compare(SettingsModel.countCategoryOverrides(overrides, "system"), 2);
        compare(SettingsModel.countCategoryOverrides(overrides, "tablet"), 1);
        compare(SettingsModel.countCategoryOverrides(overrides, "audio"), 1);
        compare(SettingsModel.countCategoryOverrides(overrides, "appearance"), 2);
        compare(SettingsModel.countCategoryOverrides(overrides, "network"), 0);

        const set = SettingsModel.buildOverrideKeySet(overrides);
        verify(!!set["display.extraDim.enable"]);
        verify(!!set["theme.fontScale"]);
        verify(!set["notifications.dnd"]);
    }

    function test_searchFilteringJapaneseEnglishOverriddenAndGating() {
        const allItems = SettingsModel.filterItems("", false, {}, true, { isMineral: false });
        verify(allItems.length > 20);

        // No dead density or light mode entries in catalog
        for (let i = 0; i < allItems.length; i++) {
            verify(allItems[i].configKey !== "theme.density", "Unwired theme.density must not appear in SettingsModel");
            verify(allItems[i].configKey !== "theme.mode", "Light/Dark theme.mode must not appear in SettingsModel");
        }

        // Japanese keyword search
        const jaHits = SettingsModel.filterItems("夜間", false, {}, true, { isMineral: true });
        verify(jaHits.length >= 2);
        verify(jaHits.some(function(item) { return item.id === "nightlight.enabled"; }));

        // English keyword search
        const enHits = SettingsModel.filterItems("overdrive", false, {}, false, { isMineral: true });
        compare(enHits.length, 1);
        compare(enHits[0].id, "audio.overdrive");

        // Multi-token search
        const multiHits = SettingsModel.filterItems("tailscale vpn", false, {}, false, { isMineral: true });
        compare(multiHits.length, 1);
        compare(multiHits[0].categoryId, "network");

        // onlyOverridden filter
        const ovSet = SettingsModel.buildOverrideKeySet([
            { key: "audio.overdrive" },
            { key: "theme.reducedMotion" }
        ]);
        const ovHits = SettingsModel.filterItems("", true, ovSet, true, { isMineral: true });
        compare(ovHits.length, 2);
        verify(ovHits[0].overridden && ovHits[1].overridden);

        const ovFiltered = SettingsModel.filterItems("モーション", true, ovSet, true, { isMineral: true });
        compare(ovFiltered.length, 1);
        compare(ovFiltered[0].id, "theme.reducedMotion");

        // tabletOnly gating (strictly hardware-tablet items hidden on PC)
        const tabletYes = SettingsModel.filterItems("osk", false, {}, true, { isMineral: true });
        verify(tabletYes.length >= 2);
        const tabletNo = SettingsModel.filterItems("osk", false, {}, false, { isMineral: true });
        compare(tabletNo.length, 0);

        // No Wave S4 placeholder descriptions left in any category
        for (let j = 0; j < allItems.length; j++) {
            verify(allItems[j].description.indexOf("Wave S4") === -1,
                   "No Wave S4 placeholder should remain: " + allItems[j].id);
        }

        // Every one of the 7 categories has indexed search items on tablet context
        const cats = SettingsModel.CATEGORIES;
        for (let c = 0; c < cats.length; c++) {
            const cid = cats[c].id;
            const inCat = allItems.filter(function(item) { return item.categoryId === cid; });
            verify(inCat.length >= 3, "Category " + cid + " should have >= 3 search items");
        }

        // Capture items are visible on both tablet and PC, routing to tablet on tablet and system on PC
        const recTablet = SettingsModel.filterItems("recorder", false, {}, true, { isMineral: true });
        compare(recTablet.length, 1);
        compare(recTablet[0].categoryId, "tablet");
        const recDesktop = SettingsModel.filterItems("recorder", false, {}, false, { isMineral: true });
        compare(recDesktop.length, 1);
        compare(recDesktop[0].categoryId, "system");

        // Categories 5-7 keyword checks
        const bgAudioHits = SettingsModel.filterItems("bgm", false, {}, true, { isMineral: true });
        compare(bgAudioHits.length, 1);
        compare(bgAudioHits[0].configKey, "tablet.muteHiddenApps");

        const caffeineHits = SettingsModel.filterItems("caffeine", false, {}, false, { isMineral: true });
        compare(caffeineHits.length, 1);
        compare(caffeineHits[0].categoryId, "system");

        const qsTileHits = SettingsModel.filterItems("並び替え", false, {}, false, { isMineral: true });
        compare(qsTileHits.length, 1);
        compare(qsTileHits[0].configKey, "quickSettings.tiles");

        const dockPinHits = SettingsModel.filterItems("ピン留め", false, {}, false, { isMineral: true });
        compare(dockPinHits.length, 1);
        compare(dockPinHits[0].configKey, "dock.pinned");

        // legacyOnly gating in Architectural Mineral
        const mineralLegacy = SettingsModel.filterItems("surfaceOpacity", false, {}, true, { isMineral: true });
        compare(mineralLegacy.length, 0);
        const nonMineralLegacy = SettingsModel.filterItems("surfaceOpacity", false, {}, true, { isMineral: false });
        compare(nonMineralLegacy.length, 1);

        // display.battery60Hz & display.refreshRate & system.powerProfile configKeys
        const bat60Hits = SettingsModel.filterItems("60hz", false, {}, true, { isMineral: true });
        verify(bat60Hits.some(function(item) { return item.id === "display.battery60Hz" && item.configKey === "tablet.display.battery60Hz"; }));
        const batRefreshHits = SettingsModel.filterItems("battery refresh", false, {}, true, { isMineral: true });
        verify(batRefreshHits.some(function(item) { return item.id === "display.battery60Hz"; }));
        const refreshHits = SettingsModel.filterItems("refreshRate", false, {}, true, { isMineral: true });
        verify(refreshHits.some(function(item) { return item.id === "display.refreshRate" && item.configKey === "tablet.display.refreshRate"; }));
        const powerHits = SettingsModel.filterItems("powerProfile", false, {}, false, { isMineral: true });
        verify(powerHits.some(function(item) { return item.id === "system.powerProfile" && item.configKey === "tablet.power.powerProfile"; }));

        // shell.locale is searchable in both EN and JA
        const locEnHits = SettingsModel.filterItems("language", false, {}, false, { isMineral: true, locale: "en" });
        verify(locEnHits.some(function(item) { return item.configKey === "shell.locale"; }));
        const locJaHits = SettingsModel.filterItems("言語", false, {}, false, { isMineral: true, locale: "ja" });
        verify(locJaHits.some(function(item) { return item.configKey === "shell.locale"; }));
        const forceJaHits = SettingsModel.filterItems("常時", false, {}, false, { isMineral: true, locale: "ja" });
        verify(forceJaHits.some(function(item) { return item.id === "nightlight.force" && item.configKey === "nightlight.force"; }));
        const forceEnHits = SettingsModel.filterItems("always on", false, {}, false, { isMineral: true, locale: "en" });
        verify(forceEnHits.some(function(item) { return item.id === "nightlight.force" && item.configKey === "nightlight.force"; }));

        // Wallpaper search resolves to appearance in both JA and EN
        const wpJaHits = SettingsModel.filterItems("壁紙", false, {}, true, { isMineral: true, locale: "ja" });
        verify(wpJaHits.length >= 2);
        verify(wpJaHits.some(function(item) { return item.id === "wallpaper.path" && item.categoryId === "appearance"; }));
        verify(wpJaHits.some(function(item) { return item.id === "wallpaper.mode" && item.categoryId === "appearance"; }));
        verify(wpJaHits.every(function(item) { return item.categoryId === "appearance"; }));

        const wpEnHits = SettingsModel.filterItems("wallpaper", false, {}, false, { isMineral: true, locale: "en" });
        verify(wpEnHits.length >= 2);
        verify(wpEnHits.some(function(item) { return item.id === "wallpaper.path" && item.categoryId === "appearance"; }));
        verify(wpEnHits.some(function(item) { return item.id === "wallpaper.mode" && item.categoryId === "appearance"; }));
        verify(wpEnHits.every(function(item) { return item.categoryId === "appearance"; }));

        // Localization updates titles and descriptions cleanly
        compare(SettingsModel.getCategory("display", "en").title, "Display & Nightlight");
        compare(SettingsModel.getCategory("display", "ja").title, "ディスプレイ・夜間照明");
        compare(SettingsModel.visibleCategories(false, "en")[0].shortTitle, "Display");
        compare(SettingsModel.visibleCategories(false, "ja")[0].shortTitle, "ディスプレイ");
    }

    function test_formatValue() {
        // Default locale is English
        compare(SettingsModel.formatValue(undefined), "Default");
        compare(SettingsModel.formatValue(null), "Default");
        compare(SettingsModel.formatValue(true), "ON");
        compare(SettingsModel.formatValue(false), "OFF");
        compare(SettingsModel.formatValue(1.1), "1.1");
        compare(SettingsModel.formatValue([]), "Default (empty)");
        compare(SettingsModel.formatValue(["a", "b"]), "2 items");
        compare(SettingsModel.formatValue("mineral"), "mineral");

        // Explicit Japanese locale
        compare(SettingsModel.formatValue(undefined, "ja"), "既定値");
        compare(SettingsModel.formatValue(null, "ja"), "既定値");
        compare(SettingsModel.formatValue([], "ja"), "既定 (空)");
        compare(SettingsModel.formatValue(["a", "b"], "ja"), "2 件");
    }
}
