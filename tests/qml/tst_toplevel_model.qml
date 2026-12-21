import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/compositor/ToplevelModel.js" as ToplevelModel
import "../../shell/core/AppLaunchModel.js" as AppLaunchModel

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
        compare(norm.appId, "org.mozilla.firefox");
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
        compare(trueFs.trueFullscreen, true);

        var maxWin = ToplevelModel.normalizeToplevel({
            address: "0xmax",
            lastIpcObject: { "class": "floorp", fullscreen: 1, fullscreenClient: 0, floating: false, pinned: false }
        });
        compare(maxWin.fullscreen, true);
        compare(maxWin.maximized, true);
        compare(maxWin.trueFullscreen, false);

        var clientFsWin = ToplevelModel.normalizeToplevel({
            address: "0xclientfs",
            lastIpcObject: { "class": "mpv", fullscreen: 1, fullscreenClient: 2, floating: false, pinned: false }
        });
        compare(clientFsWin.fullscreen, true);
        compare(clientFsWin.maximized, true);
        compare(clientFsWin.trueFullscreen, true);

        var clientOnlyFsWin = ToplevelModel.normalizeToplevel({
            address: "0xclientonly",
            lastIpcObject: { "class": "mpv", fullscreen: 0, fullscreenClient: 2, floating: false, pinned: false }
        });
        compare(clientOnlyFsWin.fullscreen, true);
        compare(clientOnlyFsWin.maximized, false);
        compare(clientOnlyFsWin.trueFullscreen, true);

        var normalWin = ToplevelModel.normalizeToplevel({
            address: "0xnorm",
            lastIpcObject: { "class": "foot", fullscreen: 0, floating: true, pinned: true }
        });
        compare(normalWin.fullscreen, false);
        compare(normalWin.maximized, false);
        compare(normalWin.trueFullscreen, false);
        compare(normalWin.floating, true);
        compare(normalWin.pinned, true);

        // Raw numeric fallbacks
        var rawMax = ToplevelModel.normalizeToplevel({ address: "0xrmax", fullscreen: 1 });
        compare(rawMax.fullscreen, true);
        compare(rawMax.maximized, true);
        compare(rawMax.trueFullscreen, false);

        var rawFs = ToplevelModel.normalizeToplevel({ address: "0xrfs", fullscreen: 2 });
        compare(rawFs.fullscreen, true);
        compare(rawFs.maximized, false);
        compare(rawFs.trueFullscreen, true);

        // Hyprland bitmask fullscreen === 3 (maximized | trueFullscreen)
        var ipcBitmask3 = ToplevelModel.normalizeToplevel({
            address: "0xbit3",
            lastIpcObject: { "class": "floorp", fullscreen: 3, floating: false, pinned: false }
        });
        compare(ipcBitmask3.fullscreen, true);
        compare(ipcBitmask3.maximized, true);
        compare(ipcBitmask3.trueFullscreen, true);

        var rawBitmask3 = ToplevelModel.normalizeToplevel({ address: "0xrbit3", fullscreen: 3 });
        compare(rawBitmask3.fullscreen, true);
        compare(rawBitmask3.maximized, true);
        compare(rawBitmask3.trueFullscreen, true);

        // Boolean fallbacks (ipc.fullscreen boolean + raw.fullscreen boolean)
        var ipcBoolFs = ToplevelModel.normalizeToplevel({
            address: "0xibfs",
            maximized: false,
            lastIpcObject: { fullscreen: true }
        });
        compare(ipcBoolFs.trueFullscreen, true);

        var ipcBoolMax = ToplevelModel.normalizeToplevel({
            address: "0xibmax",
            maximized: true,
            lastIpcObject: { fullscreen: true }
        });
        compare(ipcBoolMax.trueFullscreen, false);

        var ipcExplicitOverride = ToplevelModel.normalizeToplevel({
            address: "0xibov",
            maximized: true,
            trueFullscreen: true,
            lastIpcObject: { fullscreen: true }
        });
        compare(ipcExplicitOverride.trueFullscreen, true);

        var rawBoolFs = ToplevelModel.normalizeToplevel({
            address: "0xrbfs",
            fullscreen: true,
            maximized: false
        });
        compare(rawBoolFs.trueFullscreen, true);

        var rawBoolMax = ToplevelModel.normalizeToplevel({
            address: "0xrbmax",
            fullscreen: true,
            maximized: true
        });
        compare(rawBoolMax.trueFullscreen, false);

        var rawBoolExplicit = ToplevelModel.normalizeToplevel({
            address: "0xrbov",
            fullscreen: true,
            maximized: true,
            trueFullscreen: true
        });
        compare(rawBoolExplicit.trueFullscreen, true);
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

    function test_normalizeAddressAndBareHex() {
        compare(ToplevelModel.normalizeAddress("5583a2b4c0"), "0x5583a2b4c0");
        compare(ToplevelModel.normalizeAddress("0x5583a2b4c0"), "0x5583a2b4c0");
        compare(ToplevelModel.normalizeAddress("0XABC"), "0xABC");
        compare(ToplevelModel.normalizeAddress("0xfs"), "0xfs");
        compare(ToplevelModel.normalizeAddress(""), "");
        compare(ToplevelModel.normalizeAddress(null), "");
        compare(ToplevelModel.normalizeAddress("  deadbeef  "), "0xdeadbeef");

        // Bare hex raw.address without ipc -> prefixed with 0x
        var bareOnly = ToplevelModel.normalizeToplevel({
            address: "5583a2b4c0",
            title: "Bare"
        });
        compare(bareOnly.address, "0x5583a2b4c0");

        // Bare hex raw.address with ipc.address starting with 0x -> prefers ipc.address
        var withIpc = ToplevelModel.normalizeToplevel({
            address: "5583a2b4c0",
            lastIpcObject: { address: "0x5583a2b4c0", "class": "foot" }
        });
        compare(withIpc.address, "0x5583a2b4c0");

        var deadBeefIpc = ToplevelModel.normalizeToplevel({
            address: "deadbeef",
            lastIpcObject: { address: "0xdeadbeef", "class": "firefox" }
        });
        compare(deadBeefIpc.address, "0xdeadbeef");

        // Empty raw.address with ipc.address -> uses ipc.address
        var emptyRaw = ToplevelModel.normalizeToplevel({
            address: "",
            lastIpcObject: { address: "0x99aabb", "class": "kitty" }
        });
        compare(emptyRaw.address, "0x99aabb");

        // Uppercase 0X prefix normalized to lowercase 0x
        var upperPrefix = ToplevelModel.normalizeToplevel({
            address: "0XABC"
        });
        compare(upperPrefix.address, "0xABC");

        // Existing non-hex mock address with 0x prefix preserved
        var mockAddr = ToplevelModel.normalizeToplevel({
            address: "0xfs"
        });
        compare(mockAddr.address, "0xfs");
    }

    function test_normalizeLiveHyprlandEmptyIpcAndAppMatching() {
        var variantRawList = {
            length: 5,
            0: {
                address: "0x101",
                title: "",
                activated: false,
                wayland: { appId: "foot", title: "foot" },
                workspace: { id: 2, name: "2" },
                lastIpcObject: {}
            },
            1: {
                address: "0x102",
                title: "",
                activated: false,
                wayland: { appId: "org.gnome.Nautilus", title: "Home" },
                workspace: { id: 2, name: "2" },
                lastIpcObject: {}
            },
            2: {
                address: "0x103",
                title: "",
                activated: false,
                wayland: { appId: "floorp", title: "Floorp" },
                workspace: { id: 3, name: "3" },
                lastIpcObject: {}
            },
            3: {
                address: "0x104",
                title: "",
                activated: false,
                wayland: { appId: "com.nousresearch.hermes", title: "Hermes" },
                workspace: { id: 4, name: "4" },
                lastIpcObject: {}
            },
            4: {
                address: "0x105",
                title: "",
                activated: false,
                wayland: { appId: "yazi", title: "yazi" },
                workspace: { id: 5, name: "5" },
                lastIpcObject: {}
            }
        };

        verify(!Array.isArray(variantRawList));
        var normalized = ToplevelModel.normalizeToplevelList(variantRawList);
        compare(normalized.length, 5);

        compare(normalized[0].className, "foot");
        compare(normalized[0].appId, "foot");
        compare(normalized[0].title, "foot");
        compare(normalized[0].initialClass, "");

        compare(normalized[1].className, "org.gnome.Nautilus");
        compare(normalized[1].appId, "org.gnome.Nautilus");
        compare(normalized[1].title, "Home");

        // Verify initialClass from both ipc.initialClass and raw.initialClass
        var withIpcInit = ToplevelModel.normalizeToplevel({
            address: "0x201",
            initialClass: "raw-fallback",
            lastIpcObject: { initialClass: "ipc-init-class" }
        });
        compare(withIpcInit.initialClass, "ipc-init-class");

        var withRawInit = ToplevelModel.normalizeToplevel({
            address: "0x202",
            initialClass: "raw-init-class",
            lastIpcObject: {}
        });
        compare(withRawInit.initialClass, "raw-init-class");

        // Verify AppLaunchModel.findMatchingToplevel matches all 5 pinned app IDs
        var matchFoot = AppLaunchModel.findMatchingToplevel("footclient", normalized);
        verify(matchFoot !== null);
        compare(matchFoot.address, "0x101");

        var matchNautilus = AppLaunchModel.findMatchingToplevel("org.gnome.Nautilus", normalized);
        verify(matchNautilus !== null);
        compare(matchNautilus.address, "0x102");

        var matchFloorp = AppLaunchModel.findMatchingToplevel("floorp", normalized);
        verify(matchFloorp !== null);
        compare(matchFloorp.address, "0x103");

        var matchHermes = AppLaunchModel.findMatchingToplevel("com.nousresearch.hermes", normalized);
        verify(matchHermes !== null);
        compare(matchHermes.address, "0x104");

        var matchYazi = AppLaunchModel.findMatchingToplevel("yazi", normalized);
        verify(matchYazi !== null);
        compare(matchYazi.address, "0x105");
    }

    function test_normalizePidExtraction() {
        var fromIpc = ToplevelModel.normalizeToplevel({
            address: "0x301",
            pid: 999,
            lastIpcObject: { "class": "floorp", pid: 4242 }
        });
        compare(fromIpc.pid, 4242);

        var fromRaw = ToplevelModel.normalizeToplevel({
            address: "0x302",
            pid: 1337,
            lastIpcObject: {}
        });
        compare(fromRaw.pid, 1337);

        var missingPid = ToplevelModel.normalizeToplevel({
            address: "0x303",
            lastIpcObject: {}
        });
        compare(missingPid.pid, 0);
    }
}
