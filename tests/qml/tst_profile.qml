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
            tablet: {
                displayMode: "fullscreen"
            },
            convergence: {
                autoSwitch: true,
                override: "auto"
            }
        });
        compare(Profile.activeProfile, "tablet");
        compare(Profile.convergenceTargetMode, "windowed");
        verify(!Profile.isConverged);
        verify(Profile.isTabletFullscreen);

        // Default Owner #1A: attaching hardware keyboard/pointer switches to Tablet Windowed.
        Profile.hardwareInputAttached = true;
        compare(Profile.activeProfile, "tablet");
        verify(Profile.isTablet);
        verify(Profile.isConverged);
        verify(Profile.isTabletWindowed);
        verify(!Profile.isTabletFullscreen);
        verify(!Profile.blurEnabled); // Still a tablet device (Turnip GPU)

        // Manual display-mode toggle works while converged without mutating config/state displayMode.
        Profile.setTabletDisplayMode("toggle");
        compare(Profile.tabletDisplayMode, "fullscreen");
        verify(Profile.isTabletFullscreen);
        verify(Profile.isConverged);
        compare(Config.stateData.tablet ? Config.stateData.tablet.displayMode : undefined, undefined);

        Profile.setTabletDisplayMode("toggle");
        compare(Profile.tabletDisplayMode, "windowed");
        verify(Profile.isTabletWindowed);

        // Detaching restores declarative tablet.displayMode ("fullscreen").
        Profile.hardwareInputAttached = false;
        verify(!Profile.isConverged);
        compare(Profile.tabletDisplayMode, "fullscreen");
        verify(Profile.isTabletFullscreen);

        // Opt-in convergence.tabletTargetMode = "laptop" switches density to laptop.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "fullscreen" },
            convergence: {
                autoSwitch: true,
                tabletTargetMode: "laptop",
                override: "auto"
            }
        });
        Profile.hardwareInputAttached = true;
        compare(Profile.activeProfile, "laptop");
        verify(Profile.isLaptop);
        verify(Profile.isConverged);
        verify(!Profile.blurEnabled);

        // Manual override to tablet wins even while hardware input is attached.
        Profile.setConvergenceOverride("tablet");
        compare(Profile.activeProfile, "tablet");
        verify(Profile.isTablet);
        verify(!Profile.isConverged);

        // Manual laptop override + setTabletDisplayMode("toggle") toggles cleanly against effective mode.
        Profile.hardwareInputAttached = false;
        Profile.setConvergenceOverride("laptop");
        compare(Profile.activeProfile, "laptop");
        compare(Profile.tabletDisplayMode, "fullscreen");
        Profile.setTabletDisplayMode("toggle");
        compare(Profile.tabletDisplayMode, "windowed");
        Profile.setTabletDisplayMode("toggle");
        compare(Profile.tabletDisplayMode, "fullscreen");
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

    function test_autoRotateSingleSourceOfTruthAndSignals() {
        var fileReloadCount = 0;
        var lastStateKey = "";
        var onFileReload = function() { fileReloadCount++; };
        var onStateKey = function(k) { lastStateKey = k; };
        Config.configFileReloaded.connect(onFileReload);
        Config.stateKeyChanged.connect(onStateKey);

        try {
            compare(Config.tablet.autoRotate, true);
            compare(Profile.rotationLocked, false);

            // Legacy config.json with rotationLocked only
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { rotationLocked: true }
            });
            compare(Config.tablet.autoRotate, false);
            compare(Profile.rotationLocked, true);
            verify(fileReloadCount > 0);

            // Explicit autoRotate takes precedence over legacy rotationLocked
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { rotationLocked: true, autoRotate: true }
            });
            compare(Profile.rotationLocked, false);

            const beforeStateReloads = fileReloadCount;
            Config.setStateValue("tablet.rotationLocked", true);
            compare(fileReloadCount, beforeStateReloads);
            compare(lastStateKey, "tablet.autoRotate");
            compare(Config.stateData.tablet.autoRotate, false);
            compare(Config.stateData.tablet.rotationLocked, undefined);
            compare(Profile.rotationLocked, true);

            Config.setStateValue("tablet.autoRotate", true);
            compare(fileReloadCount, beforeStateReloads);
            compare(lastStateKey, "tablet.autoRotate");
            compare(Config.stateData.tablet.autoRotate, true);
            compare(Config.stateData.tablet.rotationLocked, undefined);
            compare(Profile.rotationLocked, false);
        } finally {
            Config.configFileReloaded.disconnect(onFileReload);
            Config.stateKeyChanged.disconnect(onStateKey);
        }
    }
}
