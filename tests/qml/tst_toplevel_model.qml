import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/compositor/ToplevelModel.js" as ToplevelModel

TestCase {
    id: testCase
    name: "ToplevelModelTests"

    function init() {
        Config.resetToDefaults();
        CompositorAdapter.selectBackend("mock");
    }

    function test_normalizeLiveHyprlandShape() {
        var fakeWayland = { appId: "org.mozilla.firefox", title: "Firefox" };
        var rawHypr = {
            address: "0xdeadbeef",
            title: "Firefox - Pale Flint",
            activated: true,
            wayland: fakeWayland,
            workspace: { id: 3, name: "3" },
            monitor: { name: "DP-1" },
            lastIpcObject: {
                "class": "firefox",
                floating: false,
                fullscreen: 1,
                pinned: false,
                at: [100, 50],
                size: [1400, 900]
            }
        };

        var norm = ToplevelModel.normalizeToplevel(rawHypr);
        verify(norm !== null);
        compare(norm.address, "0xdeadbeef");
        compare(norm.className, "firefox");
        compare(norm.appId, "firefox");
        compare(norm.title, "Firefox - Pale Flint");
        compare(norm.floating, false);
        compare(norm.initialFloating, false);
        compare(norm.fullscreen, true);
        compare(norm.maximized, true);
        compare(norm.pinned, false);
        compare(norm.focused, true);
        compare(norm.workspaceId, 3);
        compare(norm.workspaceName, "3");
        compare(norm.monitorName, "DP-1");
        compare(norm.x, 100);
        compare(norm.y, 50);
        compare(norm.width, 1400);
        compare(norm.height, 900);
        compare(norm.raw, rawHypr);
        compare(norm.raw.wayland, fakeWayland);
    }

    function test_fullscreenVsMaximizedSemantics() {
        var trueFs = ToplevelModel.normalizeToplevel({
            address: "0xfs",
            lastIpcObject: { "class": "gamescope", fullscreen: 2, floating: false, pinned: false }
        });
        compare(trueFs.fullscreen, true);
        compare(trueFs.maximized, false);

        var normalWin = ToplevelModel.normalizeToplevel({
            address: "0xnorm",
            lastIpcObject: { "class": "foot", fullscreen: 0, floating: true, pinned: true }
        });
        compare(normalWin.fullscreen, false);
        compare(normalWin.maximized, false);
        compare(normalWin.floating, true);
        compare(normalWin.pinned, true);
    }

    function test_normalizeMockAdapterShape() {
        var mockWin = {
            address: "0x1234",
            appId: "footclient",
            className: "foot",
            title: "Terminal",
            floating: true,
            initialFloating: false,
            fullscreen: false,
            maximized: true,
            pinned: false,
            focused: true,
            workspaceId: 2,
            workspaceName: "2",
            monitorName: "eDP-1",
            x: 16,
            y: 44,
            width: 800,
            height: 600
        };

        var norm = ToplevelModel.normalizeToplevel(mockWin);
        verify(norm !== null);
        compare(norm.address, "0x1234");
        compare(norm.appId, "footclient");
        compare(norm.className, "foot");
        compare(norm.title, "Terminal");
        compare(norm.floating, true);
        compare(norm.initialFloating, false);
        compare(norm.fullscreen, false);
        compare(norm.maximized, true);
        compare(norm.pinned, false);
        compare(norm.focused, true);
        compare(norm.workspaceId, 2);
        compare(norm.workspaceName, "2");
        compare(norm.monitorName, "eDP-1");
        compare(norm.x, 16);
        compare(norm.y, 44);
        compare(norm.width, 800);
        compare(norm.height, 600);
        compare(norm.raw, null);
    }

    function test_normalizeToplevelListAndSpecialWorkspace() {
        var list = ToplevelModel.normalizeToplevelList([
            null,
            { address: "0x1", workspace: { id: -99, name: "special:pf-stash" }, lastIpcObject: { "class": "foot" } },
            { address: "0x2", workspaceId: -98, workspaceName: "special:pf-slideover", appId: "notes" },
            { address: "0x3", workspaceId: 1, workspaceName: "1", appId: "firefox" }
        ]);
        compare(list.length, 3);
        verify(ToplevelModel.isSpecialWorkspace(list[0]));
        verify(ToplevelModel.isSpecialWorkspace(list[0], "pf-stash"));
        verify(ToplevelModel.isSpecialWorkspace(list[0], "special:pf-stash"));
        verify(!ToplevelModel.isSpecialWorkspace(list[0], "pf-slideover"));

        verify(ToplevelModel.isSpecialWorkspace(list[1]));
        verify(ToplevelModel.isSpecialWorkspace(list[1], "pf-slideover"));

        verify(!ToplevelModel.isSpecialWorkspace(list[2]));
    }

    function test_focusHomeWorkspaceAndNewAdapterMethods() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "fullscreen" }
        });
        verify(!Profile.workspaceSwitchingEnabled);

        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 2560, height: 1600, focused: true, activeWorkspaceId: 2, dpmsStatus: true }],
            workspaces: [{ id: 1, name: "1", active: false }, { id: 2, name: "2", active: true }],
            toplevels: [{ address: "0x1", appId: "foot", title: "Foot", workspaceId: 2, focused: true }]
        });

        // Regular focusWorkspace is blocked in Tablet Fullscreen.
        CompositorAdapter.focusWorkspace(1);
        compare(CompositorAdapter.activeWorkspace.id, 2);

        // focusHomeWorkspace bypasses the Tablet Fullscreen workspace guard.
        CompositorAdapter.focusHomeWorkspace(1);
        compare(CompositorAdapter.activeWorkspace.id, 1);

        // toggleMonitorsPower & sendBack are forwarded cleanly.
        CompositorAdapter.toggleMonitorsPower();
        compare(CompositorAdapter.monitors[0].dpmsStatus, false);
        CompositorAdapter.sendBack();

        var log = CompositorAdapter.impl.commandLog;
        compare(log[log.length - 2].command, "toggleMonitorsPower");
        compare(log[log.length - 1].command, "sendBack");
    }
}
