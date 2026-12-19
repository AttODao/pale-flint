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

        // Built-in default pins do not match any of these installed apps -> falls back to installed apps.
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
}
