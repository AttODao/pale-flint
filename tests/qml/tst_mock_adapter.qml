import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/components"

Item {
    id: root
    width: 400
    height: 400

    Surface {
        id: testSurface
        width: 200
        height: 100
    }

    IconButton {
        id: testIconButton
        iconText: "+"
    }

    PillSlider {
        id: testSlider
        value: 0.65
        iconText: "V"
    }

    ToggleTile {
        id: testTile
        title: "Wi-Fi"
        subtitle: "Home"
        iconText: "W"
        hasExpand: true
    }

    PopupScrim {
        id: testScrim
        anchors.fill: parent
    }

    AppIcon {
        id: testAppIcon
        appId: "dev.zed.Zed"
        label: "Zed"
        badgeCount: 3
        isAndroid: true
    }

    TestCase {
        id: testCase
        name: "MockAdapterAndComponentsTests"

        function init() {
            Config.resetToDefaults();
            var adapter = CompositorAdapter.selectBackend("mock");
            verify(adapter !== null);
            adapter.loadFixtureObject({
                monitors: [
                    { id: 0, name: "DP-1", width: 2560, height: 1440, transform: 0, focused: true, activeWorkspaceId: 1, dpmsStatus: true },
                    { id: 1, name: "DSI-1", width: 3200, height: 2136, transform: 1, focused: false, activeWorkspaceId: 2, dpmsStatus: true }
                ],
                workspaces: [
                    { id: 1, name: "1", monitor: "DP-1", active: true },
                    { id: 2, name: "2", monitor: "DSI-1", active: false }
                ],
                toplevels: [
                    { address: "0x1", title: "Zed", class: "dev.zed.Zed", workspaceId: 1, focused: true, floating: false, fullscreen: false },
                    { address: "0x2", title: "Foot", class: "footclient", workspaceId: 1, focused: false, floating: false, fullscreen: false }
                ]
            });
        }

        function test_fixtureInspectionAndPortrait() {
            compare(CompositorAdapter.monitors.length, 2);
            compare(CompositorAdapter.focusedMonitor.name, "DP-1");
            compare(CompositorAdapter.activeWorkspace.id, 1);
            compare(CompositorAdapter.activeToplevel.address, "0x1");
            verify(!CompositorAdapter.isPortrait(CompositorAdapter.monitors[0]));
            verify(CompositorAdapter.isPortrait(CompositorAdapter.monitors[1]));
        }

        function test_compositorActions() {
            CompositorAdapter.focusWorkspace(2);
            compare(CompositorAdapter.activeWorkspace.id, 2);

            CompositorAdapter.focusToplevel("0x2");
            compare(CompositorAdapter.activeToplevel.address, "0x2");

            CompositorAdapter.toggleFloat("0x2");
            verify(CompositorAdapter.activeToplevel.floating);

            CompositorAdapter.toggleFullscreen("0x2");
            verify(CompositorAdapter.activeToplevel.fullscreen);

            CompositorAdapter.closeToplevel("0x2");
            compare(CompositorAdapter.toplevels.length, 1);

            CompositorAdapter.oskCommand("split");
            var log = CompositorAdapter.impl.commandLog;
            compare(log[log.length - 1].command, "oskCommand");
            compare(log[log.length - 1].args.action, "toggle_split");

            CompositorAdapter.setMonitorPower("DP-1", false);
            verify(!CompositorAdapter.monitors[0].dpmsStatus);
        }

        function test_baseComponentsRenderContract() {
            compare(testSurface.color.toString(), Theme.surface.toString());
            compare(testIconButton.implicitWidth, 32);
            compare(testSlider.implicitHeight, 44);
            compare(testTile.implicitHeight, 56);
            compare(testTile.color.toString(), Theme.flintPlate.toString());
            testTile.checked = true;
            compare(testTile.color.toString(), Theme.chalkSurface.toString());
            compare(testAppIcon.monogram, "Z");
        }

        function test_workspaceSwitchingBlockedInTabletFullscreen() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "fullscreen" }
            });
            verify(Profile.isTabletFullscreen);
            verify(!Profile.workspaceSwitchingEnabled);
            compare(CompositorAdapter.activeWorkspace.id, 1);

            // Blocked in Tablet Fullscreen mode.
            CompositorAdapter.focusWorkspace(2);
            compare(CompositorAdapter.activeWorkspace.id, 1);
            CompositorAdapter.stepWorkspace(1);
            compare(CompositorAdapter.activeWorkspace.id, 1);
            CompositorAdapter.moveToplevelToWorkspace("0x1", 2);
            compare(CompositorAdapter.toplevels[0].workspaceId, 1);

            // Enabled in Tablet Windowed mode.
            Profile.setTabletDisplayMode("windowed");
            verify(Profile.isTabletWindowed);
            verify(Profile.workspaceSwitchingEnabled);

            CompositorAdapter.stepWorkspace(1);
            compare(CompositorAdapter.activeWorkspace.id, 2);
            CompositorAdapter.stepWorkspace(-1);
            compare(CompositorAdapter.activeWorkspace.id, 1);
            CompositorAdapter.focusWorkspace(2);
            compare(CompositorAdapter.activeWorkspace.id, 2);
        }
    }
}
