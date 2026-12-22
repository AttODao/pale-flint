import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/services"

TestCase {
    id: testCase
    name: "DockSmartAutoHideTests"

    DockController {
        id: dockCtrl
    }

    function init() {
        Config.resetToDefaults();
        Profile.hardwareInputAttached = false;
        dockCtrl.isHomeVisible = false;
        dockCtrl.hasCoveringWindow = false;
        dockCtrl.gameModeSuppressTouch = false;
        dockCtrl.hide();
        dockCtrl.pointerHovered = false;
    }

    function test_dockDisabledDeactivatesVisibilityAndExclusiveZone() {
        Config.loadConfigObject({
            profile: "desktop",
            dock: { enabled: false, reserveSpace: true, smartAutoHide: false }
        });

        verify(!dockCtrl.enabled);
        verify(!dockCtrl.isVisible);
        compare(dockCtrl.exclusiveZone, 0);
        verify(!dockCtrl.pointerAutoHideActive);
    }

    function test_reserveSpaceOnPersistentDesktopDockOnly() {
        Config.loadConfigObject({
            profile: "desktop",
            dock: { enabled: true, reserveSpace: true, autoHide: false, smartAutoHide: false }
        });

        verify(dockCtrl.isVisible);
        compare(dockCtrl.exclusiveZone, dockCtrl.dockHeight + dockCtrl.bottomMargin);

        // Enabling smartAutoHide or autoHide drops exclusiveZone back to 0.
        Config.loadConfigObject({
            profile: "desktop",
            dock: { enabled: true, reserveSpace: true, autoHide: false, smartAutoHide: true }
        });
        compare(dockCtrl.exclusiveZone, 0);

        // Tablet never reserves dock exclusiveZone even when reserveSpace is true.
        Config.loadConfigObject({
            profile: "tablet",
            dock: { enabled: true, reserveSpace: true, autoHide: false, smartAutoHide: false }
        });
        compare(dockCtrl.exclusiveZone, 0);
    }

    function test_smartAutoHideDesktopEmptyVsOverlappingVsNonOverlapping() {
        Config.loadConfigObject({
            profile: "desktop",
            dock: { enabled: true, autoHide: false, smartAutoHide: true }
        });

        const screen = { name: "DP-1", x: 0, y: 0, width: 1920, height: 1080 };
        const bandH = dockCtrl.dockHeight + dockCtrl.bottomMargin; // 70px -> bandTop = 1010

        // Empty workspace -> not covered -> dock visible automatically.
        compare(dockCtrl.computeHasCoveringWindow([], 1, screen, bandH), false);
        dockCtrl.hasCoveringWindow = false;
        verify(dockCtrl.isVisible);

        // Floating window well above dock band -> not covered -> dock stays visible.
        const nonOverlapping = [
            { address: "0x1", workspaceId: 1, workspaceName: "1", monitorName: "DP-1", x: 100, y: 100, width: 800, height: 600, fullscreen: false, maximized: false }
        ];
        compare(dockCtrl.computeHasCoveringWindow(nonOverlapping, 1, screen, bandH), false);

        // Special workspace window -> ignored -> not covered.
        const specialOnly = [
            { address: "0x2", workspaceId: -98, workspaceName: "special:pf-stash", monitorName: "DP-1", x: 0, y: 0, width: 1920, height: 1080, fullscreen: true, maximized: true }
        ];
        compare(dockCtrl.computeHasCoveringWindow(specialOnly, 1, screen, bandH), false);

        // Window on different workspace -> ignored.
        const otherWs = [
            { address: "0x3", workspaceId: 2, workspaceName: "2", monitorName: "DP-1", x: 0, y: 0, width: 1920, height: 1080, fullscreen: false, maximized: true }
        ];
        compare(dockCtrl.computeHasCoveringWindow(otherWs, 1, screen, bandH), false);

        // Window overlapping dock bottom band -> covered -> dock auto-hides, pointer reveals it.
        const overlapping = [
            { address: "0x4", workspaceId: 1, workspaceName: "1", monitorName: "DP-1", x: 100, y: 200, width: 1200, height: 860, fullscreen: false, maximized: false }
        ];
        compare(dockCtrl.computeHasCoveringWindow(overlapping, 1, screen, bandH), true);
        dockCtrl.hasCoveringWindow = true;
        verify(!dockCtrl.isVisible);
        verify(dockCtrl.pointerAutoHideActive);

        dockCtrl.onPointerEnter();
        verify(dockCtrl.isVisible);
        dockCtrl.onPointerLeave();
        verify(!dockCtrl.isVisible);

        // Window with no geometry info on active workspace -> treated as covering.
        const noGeom = [
            { address: "0x5", workspaceId: 1, workspaceName: "1", monitorName: "DP-1", width: 0, height: 0 }
        ];
        compare(dockCtrl.computeHasCoveringWindow(noGeom, 1, screen, bandH), true);
    }

    function test_smartAutoHideTouchPointerLeaveImmunity() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "windowed", navBarMode: "gestures" },
            dock: { enabled: true, smartAutoHide: true }
        });

        compare(Profile.interactionMode, "touch");
        dockCtrl.hasCoveringWindow = true;
        verify(!dockCtrl.isVisible);
        verify(!dockCtrl.pointerAutoHideActive);

        dockCtrl.peek();
        verify(dockCtrl.isVisible);
        verify(dockCtrl.isOverlayPeek);

        // Touch pointer-leave MUST NEVER hide the dock!
        dockCtrl.onPointerEnter();
        dockCtrl.onPointerLeave();
        verify(dockCtrl.peeking);
        verify(dockCtrl.isVisible);

        dockCtrl.dismissOutside();
        verify(!dockCtrl.isVisible);
    }

    function test_gameModeSuppressTouchForceHidesDockOffHome() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "fullscreen", navBarMode: "gestures" },
            dock: { enabled: true, smartAutoHide: true }
        });

        // Stale hasCoveringWindow=false or active peeking must still be hidden in game mode off Home.
        dockCtrl.isHomeVisible = false;
        dockCtrl.hasCoveringWindow = false;
        verify(dockCtrl.isVisible);

        dockCtrl.gameModeSuppressTouch = true;
        verify(!dockCtrl.isVisible);
        verify(!dockCtrl.isOverlayPeek);

        dockCtrl.peek();
        verify(dockCtrl.peeking);
        verify(!dockCtrl.isVisible);
        verify(!dockCtrl.isOverlayPeek);

        // Tablet windowed mode also stays hidden when gameModeSuppressTouch is true off Home.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "windowed", navBarMode: "gestures" },
            dock: { enabled: true, smartAutoHide: true }
        });
        dockCtrl.hasCoveringWindow = false;
        verify(!dockCtrl.isVisible);
        dockCtrl.hasCoveringWindow = true;
        verify(!dockCtrl.isVisible);
        verify(!dockCtrl.isOverlayPeek);

        // Returning to Home allows the Dock to show again.
        dockCtrl.isHomeVisible = true;
        verify(dockCtrl.isVisible);
    }
}
