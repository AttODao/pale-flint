import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/core/HomeWorkspaceModel.js" as HomeWorkspaceModel

TestCase {
    name: "HomeWorkspaceModel"

    function init() {
        Config.resetToDefaults();
    }

    function test_empty_home_workspace_no_moves() {
        const plan = HomeWorkspaceModel.planHomeReturn(1, []);
        compare(plan.focusWorkspace, 1);
        compare(plan.moveCommands.length, 0);
    }

    function test_moves_home_windows_to_ws2() {
        const plan = HomeWorkspaceModel.planHomeReturn(1, [
            { address: "0x1", workspaceId: 1 },
            { address: "0x2", workspaceId: 1 }
        ]);
        compare(plan.focusWorkspace, 1);
        compare(plan.moveCommands.length, 2);
        compare(plan.moveCommands[0].address, "0x1");
        compare(plan.moveCommands[0].workspaceId, 2);
        compare(plan.moveCommands[1].address, "0x2");
        compare(plan.moveCommands[1].workspaceId, 2);
    }

    function test_occupied_ws2_moves_to_ws3() {
        const plan = HomeWorkspaceModel.planHomeReturn(1, [
            { address: "0x1", workspaceId: 1 },
            { address: "0x2", workspaceId: 2 }
        ]);
        compare(plan.focusWorkspace, 1);
        compare(plan.moveCommands.length, 1);
        compare(plan.moveCommands[0].address, "0x1");
        compare(plan.moveCommands[0].workspaceId, 3);
    }

    function test_non_home_windows_untouched() {
        const plan = HomeWorkspaceModel.planHomeReturn(1, [
            { address: "0x2", workspaceId: 2 },
            { address: "0x3", workspaceId: 3 }
        ]);
        compare(plan.focusWorkspace, 1);
        compare(plan.moveCommands.length, 0);
    }

    function test_ignores_special_workspace_and_supports_custom_home() {
        const planSpecial = HomeWorkspaceModel.planHomeReturn(1, [
            { address: "0x9", workspaceId: -99 },
            { address: "0x1", workspaceId: 1 }
        ]);
        compare(planSpecial.focusWorkspace, 1);
        compare(planSpecial.moveCommands.length, 1);
        compare(planSpecial.moveCommands[0].address, "0x1");
        compare(planSpecial.moveCommands[0].workspaceId, 2);

        const planCustom = HomeWorkspaceModel.planHomeReturn(2, [
            { address: "0x2", workspaceId: 2 }
        ]);
        compare(planCustom.focusWorkspace, 2);
        compare(planCustom.moveCommands.length, 1);
        compare(planCustom.moveCommands[0].address, "0x2");
        compare(planCustom.moveCommands[0].workspaceId, 1);
    }

    function test_home_evacuation_bypasses_guard_only_when_explicit() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "fullscreen" }
        });
        verify(Profile.isTabletFullscreen);
        verify(!Profile.workspaceSwitchingEnabled);

        const adapter = CompositorAdapter.selectBackend("mock");
        verify(adapter !== null);
        adapter.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 2560, height: 1600, focused: true, activeWorkspaceId: 1, dpmsStatus: true }],
            workspaces: [{ id: 1, name: "1", active: true }, { id: 2, name: "2", active: false }],
            toplevels: [{ address: "0x1", appId: "floorp", title: "Floorp", workspaceId: 1, focused: true }]
        });

        // Regular move remains blocked in Tablet Fullscreen.
        CompositorAdapter.moveToplevelToWorkspace("0x1", 2);
        compare(CompositorAdapter.toplevels[0].workspaceId, 1);

        // Home evacuation with bypassGuard = true moves app off home ws and focuses empty home ws.
        const plan = HomeWorkspaceModel.planHomeReturn(1, CompositorAdapter.toplevels);
        compare(plan.moveCommands.length, 1);
        compare(plan.moveCommands[0].workspaceId, 2);
        for (let i = 0; i < plan.moveCommands.length; i++) {
            const cmd = plan.moveCommands[i];
            CompositorAdapter.moveToplevelToWorkspace(cmd.address, cmd.workspaceId, true);
        }
        CompositorAdapter.focusHomeWorkspace(plan.focusWorkspace);

        compare(CompositorAdapter.activeWorkspace.id, 1);
        compare(CompositorAdapter.toplevels[0].workspaceId, 2);
    }

    function test_findLowestFreeWorkspace() {
        compare(HomeWorkspaceModel.findLowestFreeWorkspace([], [1]), 2);
        compare(HomeWorkspaceModel.findLowestFreeWorkspace([
            { address: "0x1", workspaceId: 2 },
            { address: "0x2", workspaceId: 3 },
            { address: "0x3", workspaceId: 5 }
        ], [1]), 4);
        compare(HomeWorkspaceModel.findLowestFreeWorkspace([
            { address: "0x1", workspaceId: 2 },
            { address: "0x2", workspaceId: -99 }
        ], [1, 2]), 3);
    }
}
