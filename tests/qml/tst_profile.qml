import QtQuick
import QtTest
import "../../shell/core"

TestCase {
    id: testCase
    name: "ProfileAndConfigTests"

    function init() {
        Config.resetToDefaults();
        Profile.hardwareInputAttached = false;
    }

    function test_desktopDefaults() {
        compare(Profile.activeProfile, "desktop");
        verify(Profile.isDesktop);
        verify(!Profile.isTablet);
        compare(Profile.minTouchTarget, 32);
        compare(Profile.interactionMode, "pointer");
        verify(Profile.blurEnabled);
        verify(!Profile.homeScreenEnabled);
        compare(Profile.navBarHeight, 0);
        compare(Profile.defaultWindowMode, "tiled");
        verify(!Profile.isTabletFullscreen);
        verify(!Profile.isTabletWindowed);
        verify(Profile.workspaceSwitchingEnabled);
    }

    function test_tabletDefaultsAndNavBarButtons() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                defaultWindowMode: "maximized",
                navBarMode: "gestures"
            }
        });
        compare(Profile.activeProfile, "tablet");
        verify(Profile.isTablet);
        compare(Profile.minTouchTarget, 48);
        compare(Profile.interactionMode, "touch");
        verify(!Profile.blurEnabled);
        verify(Profile.homeScreenEnabled);
        compare(Profile.defaultWindowMode, "maximized");
        compare(Profile.navBarHeight, 0);

        Profile.setNavBarMode("buttons");
        compare(Profile.navBarMode, "buttons");
        compare(Profile.navBarHeight, 52);
        // Runtime state override must not mutate declarative configData.
        compare(Config.configData.tablet.navBarMode, "gestures");
        compare(Config.stateData.tablet.navBarMode, "buttons");
    }

    function test_tabletConvergenceAutoSwitchAndOverride() {
        Config.loadConfigObject({
            profile: "tablet",
            convergence: {
                autoSwitch: true,
                override: "auto"
            }
        });
        compare(Profile.activeProfile, "tablet");

        Profile.hardwareInputAttached = true;
        compare(Profile.activeProfile, "laptop");
        verify(Profile.isLaptop);
        verify(!Profile.blurEnabled); // Still a tablet device (Turnip GPU)

        Profile.setConvergenceOverride("tablet");
        compare(Profile.activeProfile, "tablet");
        verify(Profile.isTablet);
    }

    function test_tabletDisplayModeFullscreenVsWindowed() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                displayMode: "fullscreen",
                defaultWindowMode: "maximized"
            }
        });
        compare(Profile.tabletDisplayMode, "fullscreen");
        verify(Profile.isTabletFullscreen);
        verify(!Profile.isTabletWindowed);
        verify(!Profile.workspaceSwitchingEnabled);
        verify(Profile.homeScreenEnabled);
        compare(Profile.defaultWindowMode, "maximized");

        Profile.setTabletDisplayMode("windowed");
        compare(Profile.tabletDisplayMode, "windowed");
        verify(!Profile.isTabletFullscreen);
        verify(Profile.isTabletWindowed);
        verify(Profile.workspaceSwitchingEnabled);
        verify(!Profile.homeScreenEnabled);
        compare(Profile.defaultWindowMode, "tiled");
        compare(Config.configData.tablet.displayMode, "fullscreen");
        compare(Config.stateData.tablet.displayMode, "windowed");

        Profile.setTabletDisplayMode("toggle");
        compare(Profile.tabletDisplayMode, "fullscreen");
        verify(Profile.isTabletFullscreen);
        verify(!Profile.workspaceSwitchingEnabled);
    }
}
