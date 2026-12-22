import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/services"

TestCase {
    id: testCase
    name: "DockStateTests"

    DockController {
        id: dockCtrl
    }

    AppRegistry {
        id: appReg
    }

    function _readRelativeFile(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function init() {
        Config.resetToDefaults();
        Profile.hardwareInputAttached = false;
        dockCtrl.isHomeVisible = false;
        dockCtrl.hide();
        dockCtrl.pointerHovered = false;
    }

    function test_tabletTouchNeverHidesOnPointerLeave() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { navBarMode: "gestures" },
            dock: { autoHide: true, peekTimeoutSec: 5 }
        });

        verify(Profile.isTablet);
        compare(Profile.interactionMode, "touch");
        verify(!dockCtrl.isVisible);

        dockCtrl.peek();
        verify(dockCtrl.peeking);
        verify(dockCtrl.isVisible);
        verify(dockCtrl.isOverlayPeek);
        compare(dockCtrl.exclusiveZone, 0);

        // Touch emits Enter -> Press -> Release -> Leave on finger lift.
        // Pointer enter/leave MUST NEVER hide the tablet dock.
        dockCtrl.onPointerEnter();
        dockCtrl.onPointerLeave();
        verify(dockCtrl.peeking);
        verify(dockCtrl.isVisible);

        // Dismisses cleanly on outside tap.
        dockCtrl.dismissOutside();
        verify(!dockCtrl.peeking);
        verify(!dockCtrl.isVisible);
    }

    function test_peekTimerGenerationTokenInvalidation() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { navBarMode: "gestures" },
            dock: { peekTimeoutMs: 3000 }
        });

        const gen1 = dockCtrl.peek();
        verify(dockCtrl.peeking);

        // A second peek() advances the generation token.
        const gen2 = dockCtrl.peek();
        verify(gen2 > gen1);

        // Stale timer callback for gen1 MUST be ignored.
        compare(dockCtrl.onPeekTimeout(gen1), false);
        verify(dockCtrl.peeking);
        verify(dockCtrl.isVisible);

        // Matching timer callback for gen2 closes the peek.
        compare(dockCtrl.onPeekTimeout(gen2), true);
        verify(!dockCtrl.peeking);
        verify(!dockCtrl.isVisible);
    }

    function test_navBarHeightOffsetMath() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { navBarMode: "gestures" }
        });
        compare(Profile.navBarHeight, 0);
        compare(dockCtrl.dockHeight, 86);
        compare(dockCtrl.bottomMargin, 16);
        compare(dockCtrl.longPressBottomMargin, 112);
        compare(dockCtrl.exclusiveZone, 0);

        // Switching to 3-button nav bar shifts dock & long-press pill up by exactly 52px.
        Profile.setNavBarMode("buttons");
        compare(Profile.navBarHeight, 52);
        compare(dockCtrl.bottomMargin, 68);
        compare(dockCtrl.longPressBottomMargin, 164);
        compare(dockCtrl.exclusiveZone, 0);

        // Desktop profile always has navBarHeight = 0.
        Config.loadConfigObject({
            profile: "desktop",
            tablet: { navBarMode: "buttons" }
        });
        compare(Profile.navBarHeight, 0);
        compare(dockCtrl.dockHeight, 58);
        compare(dockCtrl.bottomMargin, 12);
        compare(dockCtrl.longPressBottomMargin, 96);
    }

    function test_tabletHomeVisibleAndAppLaunchDismiss() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { navBarMode: "buttons" }
        });

        dockCtrl.isHomeVisible = true;
        verify(dockCtrl.isVisible);
        verify(!dockCtrl.isOverlayPeek);
        compare(dockCtrl.bottomMargin, 68);

        // Over apps: hidden until peeked, closes on app launch.
        dockCtrl.isHomeVisible = false;
        verify(!dockCtrl.isVisible);
        dockCtrl.peek();
        verify(dockCtrl.isVisible);
        dockCtrl.onAppLaunched();
        verify(!dockCtrl.peeking);
        verify(!dockCtrl.isVisible);
    }

    function test_longPressMenuPausesTimeoutAndComputesItems() {
        Config.loadConfigObject({
            profile: "tablet",
            dock: { pinnedApps: ["footclient", "floorp"] }
        });

        const gen = dockCtrl.peek();
        dockCtrl.openLongPressMenu("floorp", "0xabc");
        verify(dockCtrl.longPressVisible);
        compare(dockCtrl.longPressAppId, "floorp");
        compare(dockCtrl.longPressAddress, "0xabc");

        // Old peek token cannot close while long-press menu is open.
        compare(dockCtrl.onPeekTimeout(gen), false);
        verify(dockCtrl.peeking);

        const items = dockCtrl.computeItems([
            { address: "0xabc", className: "floorp", title: "Floorp" },
            { address: "0xdef", className: "com.droidloom.app", title: "Android App" }
        ]);
        compare(items.length, 3);
        compare(items[0].appId, "footclient");
        verify(!items[0].running);
        compare(items[1].appId, "floorp");
        verify(items[1].running);
        compare(items[2].appId, "com.droidloom.app");
        verify(items[2].isAndroid);
    }

    function test_desktopPointerAutoHideWorks() {
        Config.loadConfigObject({
            profile: "desktop",
            dock: { autoHide: true }
        });
        verify(!Profile.isTablet);
        compare(Profile.interactionMode, "pointer");
        verify(!dockCtrl.isVisible);

        dockCtrl.onPointerEnter();
        verify(dockCtrl.isVisible);

        dockCtrl.onPointerLeave();
        verify(!dockCtrl.isVisible);
    }

    function test_tabletWindowedPersistentTaskbar() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "windowed", navBarMode: "buttons" }
        });

        dockCtrl.isHomeVisible = false;
        verify(Profile.isTabletWindowed);
        verify(dockCtrl.isVisible);
        verify(!dockCtrl.isOverlayPeek);
        compare(dockCtrl.bottomMargin, 68);

        dockCtrl.onAppLaunched();
        verify(dockCtrl.isVisible);

        // Switching back to fullscreen hides the dock over apps again.
        Profile.setTabletDisplayMode("fullscreen");
        verify(Profile.isTabletFullscreen);
        verify(!dockCtrl.isVisible);
    }

    function test_dockMatchesInstalledIconsAndFallsBackWhenDefaultPinsMissing() {
        const installed = [
            { id: "org.gnome.Files.desktop", name: "Files", iconSource: "image://icon/system-file-manager", execString: "nautilus", startupWMClass: "org.gnome.Nautilus" },
            { id: "firefox.desktop", name: "Firefox", iconSource: "image://icon/firefox", execString: "/usr/bin/firefox %u", startupWMClass: "firefox" },
            { id: "org.codeberg.dnkl.foot.desktop", name: "Foot", iconSource: "image://icon/foot", execString: "foot", startupWMClass: "foot" }
        ];

        // Built-in defaults are decoupled: empty pins auto-seed installed apps and hideMissingPinned defaults true.
        compare(Config.dock.pinnedApps, []);
        compare(Config.dock.hideMissingPinned, true);
        const fallbackItems = dockCtrl.computeItems([], installed);
        compare(fallbackItems.length, 3);
        compare(fallbackItems[0].appId, "org.gnome.Files.desktop");
        compare(fallbackItems[0].iconSource, "image://icon/system-file-manager");

        // Explicit user pins resolve by .desktop-stripped ID, startupWMClass, and exec basename.
        Config.loadConfigObject({
            profile: "desktop",
            dock: { pinnedApps: ["firefox", "org.gnome.Nautilus", "foot", "nonexistent"], hideMissingPinned: true }
        });
        const resolved = dockCtrl.computeItems([], installed);
        compare(resolved.length, 3);
        compare(resolved[0].iconSource, "image://icon/firefox");
        compare(resolved[1].iconSource, "image://icon/system-file-manager");
        compare(resolved[2].iconSource, "image://icon/foot");
    }

    function test_qt6VariantListLikeInputsAndFootclientAlias() {
        // Non-Array.isArray array-like objects mimic Qt 6.12 QVariantList passed across QML boundaries.
        const variantPins = { length: 3, 0: "footclient", 1: "org.gnome.Nautilus", 2: "com.nousresearch.hermes" };
        const variantInstalled = {
            length: 3,
            0: { id: "footclient", name: "Foot Client", iconSource: "image://icon/foot", execString: "footclient", startupWMClass: "footclient" },
            1: { id: "org.gnome.Nautilus", name: "Files", iconSource: "image://icon/system-file-manager", execString: "nautilus", startupWMClass: "org.gnome.Nautilus" },
            2: { id: "com.nousresearch.hermes", name: "Hermes", iconSource: "image://icon/hermes", execString: "hermes", startupWMClass: "hermes" }
        };
        const variantToplevels = {
            length: 1,
            0: { address: "0xfoot1", className: "foot", title: "zsh", workspaceId: 2, fullscreen: true }
        };

        verify(!Array.isArray(variantPins));
        verify(!Array.isArray(variantInstalled));
        verify(!Array.isArray(variantToplevels));

        Config.loadConfigObject({
            profile: "tablet",
            dock: { pinnedApps: variantPins }
        });

        // computeItems must resolve graphical icons and merge running `foot` into pinned `footclient` without duplicates.
        const items = dockCtrl.computeItems(variantToplevels, variantInstalled);
        compare(items.length, 3);
        compare(items[0].appId, "footclient");
        compare(items[0].iconSource, "image://icon/foot");
        compare(items[0].running, true);
        compare(items[0].windowCount, 1);
        compare(items[0].address, "0xfoot1");
        compare(items[0].workspaceId, 2);
        compare(items[0].workspaceName, "");
        compare(items[1].appId, "org.gnome.Nautilus");
        compare(items[1].iconSource, "image://icon/system-file-manager");
        compare(items[1].running, false);
        compare(items[1].workspaceId, -1);
        compare(items[2].appId, "com.nousresearch.hermes");
        compare(items[2].iconSource, "image://icon/hermes");
        compare(items[2].running, false);

        // computeHasCoveringWindow must also handle array-like QVariantList toplevels.
        verify(dockCtrl.computeHasCoveringWindow(variantToplevels, 2, { name: "DSI-1", x: 0, y: 0, width: 1600, height: 1068 }, 102));
        verify(!dockCtrl.computeHasCoveringWindow(variantToplevels, 1, { name: "DSI-1", x: 0, y: 0, width: 1600, height: 1068 }, 102));
    }

    function test_sectionsDividerAndRecentAppsMergingAndCap() {
        const installed = [
            { id: "footclient", name: "Foot", iconSource: "image://icon/foot", execString: "footclient", startupWMClass: "footclient" },
            { id: "floorp", name: "Floorp", iconSource: "image://icon/floorp", execString: "floorp", startupWMClass: "floorp" },
            { id: "org.gnome.Nautilus", name: "Files", iconSource: "image://icon/files", execString: "nautilus", startupWMClass: "org.gnome.Nautilus" },
            { id: "mpv", name: "MPV", iconSource: "image://icon/mpv", execString: "mpv", startupWMClass: "mpv" },
            { id: "gimp", name: "GIMP", iconSource: "image://icon/gimp", execString: "gimp", startupWMClass: "gimp" },
            { id: "inkscape", name: "Inkscape", iconSource: "image://icon/inkscape", execString: "inkscape", startupWMClass: "inkscape" },
            { id: "blender", name: "Blender", iconSource: "image://icon/blender", execString: "blender", startupWMClass: "blender" }
        ];
        const variantRecents = {
            length: 7,
            0: "footclient",          // pinned -> excluded
            1: "org.gnome.Nautilus",  // running via wmclass -> excluded
            2: "missing.desktop",     // uninstalled -> excluded
            3: "mpv",
            4: "gimp",
            5: "inkscape",
            6: "blender"
        };
        verify(!Array.isArray(variantRecents));

        Config.loadConfigObject({
            profile: "tablet",
            dock: {
                pinnedApps: ["footclient", "floorp"],
                showRecentsDivider: true,
                maxRecentApps: 3,
                showAppLibraryButton: true
            }
        });
        compare(dockCtrl.showRecentsDivider, true);
        compare(dockCtrl.maxRecentApps, 3);
        compare(dockCtrl.showAppLibraryButton, true);

        Config.setStateValue("dock.maxRecentApps", 0);
        compare(dockCtrl.maxRecentApps, 0);
        Config.clearStateValue("dock.maxRecentApps");
        compare(dockCtrl.maxRecentApps, 3);

        // 1 unpinned running window (Files) + 2 non-running recents (mpv, gimp) = 3 total in recent section.
        const running = [
            { address: "0xfiles", className: "org.gnome.Nautilus", title: "Files", workspaceId: 1 }
        ];
        const items = dockCtrl.computeItems(running, installed, variantRecents);
        compare(items.length, 5);
        compare(items[0].section, "pinned");
        compare(items[0].showDividerBefore, false);
        compare(items[1].section, "pinned");
        compare(items[1].showDividerBefore, false);
        compare(items[2].appId, "org.gnome.Nautilus");
        compare(items[2].section, "recent");
        compare(items[2].showDividerBefore, true);
        compare(items[2].running, true);
        compare(items[3].appId, "mpv");
        compare(items[3].section, "recent");
        compare(items[3].showDividerBefore, false);
        compare(items[3].running, false);
        compare(items[4].appId, "gimp");
        compare(items[4].section, "recent");
        compare(items[4].showDividerBefore, false);
        compare(items[4].running, false);

        // Running unpinned windows exceeding maxRecentApps are never hidden; 0 non-running recents added.
        const manyRunning = [
            { address: "0x1", className: "org.gnome.Nautilus", title: "Files" },
            { address: "0x2", className: "mpv", title: "MPV" },
            { address: "0x3", className: "gimp", title: "GIMP" },
            { address: "0x4", className: "inkscape", title: "Inkscape" }
        ];
        const crowded = dockCtrl.computeItems(manyRunning, installed, ["blender"]);
        compare(crowded.length, 6);
        compare(crowded[2].showDividerBefore, true);
        compare(crowded[5].appId, "inkscape");
        compare(crowded[5].running, true);

        // No divider when pinnedCount === 0 (explicit empty runtime state suppresses auto-seeding).
        Config.loadConfigObject({
            profile: "tablet",
            dock: { pinnedApps: [], maxRecentApps: 2 }
        });
        Config.setStateValue("dock.pinned", []);
        const noPins = dockCtrl.computeItems(running, installed, ["mpv", "gimp"]);
        compare(noPins.length, 2);
        compare(noPins[0].section, "recent");
        compare(noPins[0].showDividerBefore, false);

        // Desktop keeps pinned + running only (zero closed-app regressions on PC dock).
        Config.clearStateValue("dock.pinned");
        Config.loadConfigObject({
            profile: "desktop",
            dock: { pinnedApps: ["footclient"], maxRecentApps: 3 }
        });
        const desktopItems = dockCtrl.computeItems(running, installed, ["mpv", "gimp"]);
        compare(desktopItems.length, 2);
        compare(desktopItems[1].appId, "org.gnome.Nautilus");
        compare(desktopItems[1].showDividerBefore, true);
    }

    function test_appRegistryRecentAppsMruDedupAndBound() {
        appReg.recordRecent("app.one");
        appReg.recordRecent("app.two");
        appReg.recordRecent("app.one");
        compare(appReg.recentAppIds.length, 2);
        compare(appReg.recentAppIds[0], "app.one");
        compare(appReg.recentAppIds[1], "app.two");

        for (let i = 3; i <= 12; i++) {
            appReg.recordRecent("app." + i);
        }
        compare(appReg.recentAppIds.length, 8);
        compare(appReg.recentAppIds[0], "app.12");
        compare(appReg.recentAppIds[7], "app.5");
    }

    function test_dockQmlIconsAppLibraryAndSpringSlide() {
        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        verify(dockSrc.length > 0);
        verify(dockSrc.indexOf("root.appRegistry ? root.appRegistry.recentAppIds : []") >= 0);
        verify(dockSrc.indexOf("root.appRegistry.recordRecent(item.appId)") >= 0);
        verify(dockSrc.indexOf("dockAppLibraryButton") >= 0);
        verify(dockSrc.indexOf("Profile.isTablet && !Profile.isTabletWindowed && ctrl.showAppLibraryButton") >= 0);
        verify(dockSrc.indexOf("easing.type: Easing.OutQuint") >= 0);
        verify(dockSrc.indexOf("duration: Theme.reducedMotion ? 0 : 280") >= 0);
        verify(dockSrc.indexOf("dockWindow.hiddenOffsetY") >= 0);

        // Verify Split and Slide Over buttons in longPressWindow use distinct icons.
        const splitIdx = dockSrc.indexOf("accessibleLabel: \"Split\"");
        const slideIdx = dockSrc.indexOf("accessibleLabel: \"Slide Over\"");
        verify(splitIdx > 0 && slideIdx > splitIdx);
        const splitSlice = dockSrc.slice(Math.max(0, splitIdx - 200), splitIdx);
        const slideSlice = dockSrc.slice(Math.max(0, slideIdx - 220), slideIdx);
        verify(splitSlice.indexOf("iconText: \"󰤼\"") >= 0);
        verify(slideSlice.indexOf("iconText: \"󰯌\"") >= 0);
        verify(splitSlice.indexOf("iconText: \"󰯌\"") < 0);

        // Wave M2 mineral tray, recessed wells, non-clipping sparkAmber pips, diagonal divider.
        verify(dockSrc.indexOf("ChamferSurface {") >= 0);
        verify(dockSrc.indexOf("RecessedWell {") >= 0);
        verify(dockSrc.indexOf("dockRunningPip") >= 0);
        verify(dockSrc.indexOf("Theme.sparkAmber") >= 0);
        verify(dockSrc.indexOf("Profile.isTablet ? 14 : 12") >= 0);
        verify(dockSrc.indexOf("rotation: 20") >= 0);
        verify(dockSrc.indexOf("radiusPill") < 0);
        verify(dockSrc.indexOf("ColorOverlay") < 0);
    }
}
