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
        // Unmapped ghosts and special: workspaces must not occupy numeric workspaces.
        compare(HomeWorkspaceModel.findLowestFreeWorkspace([
            { address: "0xghost", workspaceId: 2, mapped: false },
            { address: "0xstash", workspaceId: 2, workspaceName: "special:pf-stash" },
            { address: "0xslide", workspaceId: 3, workspaceName: "special:pf-slideover" }
        ], [1]), 2);
    }

    function test_planHomeReturn_skipsUnmappedAndSpecial() {
        const plan = HomeWorkspaceModel.planHomeReturn(1, [
            { address: "0xghost1", workspaceId: 1, mapped: false },
            { address: "0xstash1", workspaceId: 1, workspaceName: "special:pf-stash" },
            { address: "0xslide1", workspaceId: 2, workspaceName: "special:pf-slideover" },
            { address: "0xghost2", workspaceId: 2, mapped: false },
            { address: "0xlive", workspaceId: 1, mapped: true }
        ]);
        compare(plan.focusWorkspace, 1);
        compare(plan.moveCommands.length, 1);
        compare(plan.moveCommands[0].address, "0xlive");
        compare(plan.moveCommands[0].workspaceId, 2);
    }

    function test_hasVisibleWindowOnWorkspace() {
        const wins = [
            { address: "0x1", workspaceId: 1, workspaceName: "1", mapped: true },
            { address: "0x2", workspaceId: 2, workspaceName: "2", mapped: false },
            { address: "0x3", workspaceId: 2, workspaceName: "special:pf-stash", mapped: true },
            { address: "0x4", workspaceId: 3, workspaceName: "special:pf-slideover" },
            { address: "0x5", workspaceId: 4 }
        ];
        verify(HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, 1));
        verify(!HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, 2));
        verify(!HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, 3));
        verify(HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, 4));
        verify(!HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, 5));
        verify(!HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, -1));
        verify(!HomeWorkspaceModel.hasVisibleWindowOnWorkspace(null, 1));
        verify(!HomeWorkspaceModel.hasVisibleWindowOnWorkspace("bad", 1));
    }

    function _baseAutoReturnCtx() {
        return {
            homeScreenEnabled: true,
            locked: false,
            overlayActive: false,
            appLaunching: false,
            splitPickerVisible: false,
            settingsActive: false,
            homeWorkspaceId: 1,
            activeWorkspaceId: 2,
            toplevels: []
        };
    }

    function test_shouldAutoReturnHome() {
        // Empty non-home WS with no other windows -> auto-return.
        verify(HomeWorkspaceModel.shouldAutoReturnHome(_baseAutoReturnCtx()));

        // Empty non-home WS with apps elsewhere (WS 1, WS 3, special:pf-stash) or unmapped ghost on WS 2 -> auto-return.
        const withOthers = _baseAutoReturnCtx();
        withOthers.toplevels = [
            { address: "0x1", workspaceId: 1, workspaceName: "1", mapped: true },
            { address: "0x3", workspaceId: 3, workspaceName: "3", mapped: true },
            { address: "0xst", workspaceId: 2, workspaceName: "special:pf-stash", mapped: true },
            { address: "0xgh", workspaceId: 2, workspaceName: "2", mapped: false }
        ];
        verify(HomeWorkspaceModel.shouldAutoReturnHome(withOthers));

        // Already on home WS -> false.
        const onHome = _baseAutoReturnCtx();
        onHome.activeWorkspaceId = 1;
        verify(!HomeWorkspaceModel.shouldAutoReturnHome(onHome));

        // Custom home WS id -> false when on it, true when on another empty WS.
        const customHome = _baseAutoReturnCtx();
        customHome.homeWorkspaceId = 2;
        customHome.activeWorkspaceId = 2;
        verify(!HomeWorkspaceModel.shouldAutoReturnHome(customHome));
        customHome.activeWorkspaceId = 1;
        verify(HomeWorkspaceModel.shouldAutoReturnHome(customHome));

        // Non-positive active WS -> false.
        const invalidWs = _baseAutoReturnCtx();
        invalidWs.activeWorkspaceId = -1;
        verify(!HomeWorkspaceModel.shouldAutoReturnHome(invalidWs));

        // Occupied non-home WS -> false.
        const occupied = _baseAutoReturnCtx();
        occupied.toplevels = [{ address: "0x2", workspaceId: 2, workspaceName: "2", mapped: true }];
        verify(!HomeWorkspaceModel.shouldAutoReturnHome(occupied));

        // Tablet Windowed / desktop (homeScreenEnabled: false) -> false.
        const windowed = _baseAutoReturnCtx();
        windowed.homeScreenEnabled = false;
        verify(!HomeWorkspaceModel.shouldAutoReturnHome(windowed));

        // Each suppression guard must prevent auto-return.
        const guards = ["locked", "overlayActive", "appLaunching", "splitPickerVisible", "settingsActive"];
        for (let i = 0; i < guards.length; i++) {
            const ctx = _baseAutoReturnCtx();
            ctx[guards[i]] = true;
            verify(!HomeWorkspaceModel.shouldAutoReturnHome(ctx), "Guard must suppress auto-return: " + guards[i]);
        }

        verify(!HomeWorkspaceModel.shouldAutoReturnHome(null));
    }
}
