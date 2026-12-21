pragma Singleton

import QtQuick
import "Geometry.js" as Geometry

QtObject {
    id: root

    // Set by hardware input watcher (Wave 4) or tests when a physical keyboard/pointer
    // is attached to a tablet.
    property bool hardwareInputAttached: false
    property string _convergedDisplayModeOverride: ""

    onHardwareInputAttachedChanged: {
        _convergedDisplayModeOverride = "";
    }

    // Set by SensorService or compositor monitor orientation updates.
    property bool isPortrait: false

    readonly property string configuredProfile: Config.profile
    readonly property string convergenceOverride: String((Config.convergence && Config.convergence.override) || "auto")
    readonly property string convergenceTargetMode: (Config.convergence && Config.convergence.tabletTargetMode === "laptop") ? "laptop" : "windowed"
    readonly property bool autoSwitchEnabled: !Config.convergence || Config.convergence.autoSwitch !== false
    readonly property bool isConverged: isTabletDevice && autoSwitchEnabled && hardwareInputAttached && convergenceOverride === "auto"
    readonly property bool keepTabletGestures: isTabletDevice && (!Config.convergence || Config.convergence.keepTabletGestures !== false)
    readonly property bool rotationLocked: {
        const t = Config.tablet;
        if (!t) return false;
        if (t.autoRotate !== undefined) {
            return t.autoRotate === false;
        }
        return t.rotationLocked === true;
    }

    readonly property string activeProfile: {
        if (convergenceOverride === "tablet" || convergenceOverride === "desktop" || convergenceOverride === "laptop") {
            return convergenceOverride;
        }
        if (configuredProfile === "tablet" && autoSwitchEnabled && hardwareInputAttached) {
            return (convergenceTargetMode === "laptop") ? "laptop" : "tablet";
        }
        return configuredProfile;
    }

    readonly property bool isTablet: activeProfile === "tablet"
    readonly property bool isDesktop: activeProfile === "desktop"
    readonly property bool isLaptop: activeProfile === "laptop"

    // True when the underlying device is a tablet (even if converged to laptop density).
    readonly property bool isTabletDevice: configuredProfile === "tablet"

    readonly property string tabletDisplayMode: {
        if (!isTabletDevice) return "fullscreen";
        if (isConverged) {
            if (_convergedDisplayModeOverride === "fullscreen" || _convergedDisplayModeOverride === "windowed") {
                return _convergedDisplayModeOverride;
            }
            return "windowed";
        }
        return (Config.tablet && Config.tablet.displayMode === "windowed") ? "windowed" : "fullscreen";
    }
    readonly property bool isTabletFullscreen: isTablet && tabletDisplayMode === "fullscreen"
    readonly property bool isTabletWindowed: isTablet && tabletDisplayMode === "windowed"
    readonly property bool workspaceSwitchingEnabled: !isTabletFullscreen

    readonly property string density: isTablet ? "touch" : (isLaptop ? "comfortable" : "compact")
    readonly property int minTouchTarget: isTablet ? 48 : 32
    readonly property string interactionMode: isTablet ? "touch" : "pointer"

    // Disable backdrop blur by default on tablet for Turnip GPU smoothness; enable on desktop/laptop.
    readonly property bool blurEnabled: {
        if (Config.theme && Config.theme.blur !== null && Config.theme.blur !== undefined) {
            return !!Config.theme.blur;
        }
        return !isTablet && !isTabletDevice;
    }

    readonly property bool homeScreenEnabled: isTabletFullscreen && (!Config.tablet || Config.tablet.homeScreenEnabled !== false)

    readonly property string navBarMode: String((Config.tablet && Config.tablet.navBarMode) || "gestures")
    readonly property int navBarHeight: Geometry.navBarHeightFor(isTablet, navBarMode)
    readonly property int barHeight: isTablet
        ? ((isTabletFullscreen && Config.bar && Config.bar.tabletAlwaysVisible === true)
            ? ((typeof Config.bar.tabletSlimHeight === "number" && Config.bar.tabletSlimHeight > 0)
                ? Config.bar.tabletSlimHeight
                : 28)
            : 40)
        : ((Config.bar && typeof Config.bar.height === "number" && Config.bar.height > 0) ? Config.bar.height : 36)

    readonly property string defaultWindowMode: isTabletFullscreen
        ? String((Config.tablet && Config.tablet.defaultWindowMode) || "maximized")
        : "tiled"

    function setConvergenceOverride(mode) {
        if (mode === "tablet" || mode === "desktop" || mode === "laptop" || mode === "auto") {
            Config.setStateValue("convergence.override", mode);
        }
    }

    function setNavBarMode(mode) {
        if (mode === "gestures" || mode === "buttons") {
            Config.setStateValue("tablet.navBarMode", mode);
        }
    }

    function setTabletDisplayMode(mode) {
        const next = (mode === "toggle")
            ? (tabletDisplayMode === "windowed" ? "fullscreen" : "windowed")
            : ((mode === "fullscreen" || mode === "windowed") ? mode : "");
        if (!next) return;
        if (isConverged) {
            _convergedDisplayModeOverride = next;
        } else {
            Config.setStateValue("tablet.displayMode", next);
        }
    }
}
