import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"

Item {
    id: root
    width: 400
    height: 200

    TabletWindowService {
        id: tabletWindowSvc
        slideOverService: slideOverSvc
    }

    SlideOverService {
        id: slideOverSvc
        tabletWindowService: tabletWindowSvc
    }

    AppRegistry {
        id: appRegistrySvc
        tabletWindowService: tabletWindowSvc
        slideOverService: slideOverSvc
    }

    TestCase {
        name: "WindowModeTransitions"

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _findWin(addr) {
            const wins = CompositorAdapter.toplevels;
            for (let i = 0; i < wins.length; i++) {
                if (wins[i] && wins[i].address === addr) return wins[i];
            }
            return null;
        }

        function _cmds(name) {
            const log = CompositorAdapter.impl.commandLog;
            const out = [];
            for (let i = 0; i < log.length; i++) {
                if (log[i].command === name) out.push(log[i]);
            }
            return out;
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                shell: { launchAppsAsSystemdServices: "off" },
                tablet: {
                    displayMode: "fullscreen",
                    defaultWindowMode: "maximized",
                    navBarMode: "buttons",
                    homeWorkspaceId: 1,
                    floatingClassPatterns: ["polkit", "pip", "picture-in-picture"],
                    slideOver: {
                        enable: true,
                        edge: "right",
                        widthRatio: 0.28,
                        minWidth: 340,
                        maxWidth: 440,
                        margin: 16
                    }
                },
                convergence: {
                    autoSwitch: true,
                    tabletTargetMode: "windowed",
                    override: "auto",
                    keepTabletGestures: true
                }
            });
            Profile.hardwareInputAttached = false;
            Profile.isPortrait = false;
            CompositorAdapter.selectBackend("mock");
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [
                    { id: 1, name: "Home", active: false },
                    { id: 2, name: "Apps", active: true },
                    { id: 3, name: "Term", active: false },
                    { id: 4, name: "Extra", active: false }
                ],
                toplevels: []
            });
            appRegistrySvc.hasUwsm = false;
            appRegistrySvc.hasSystemdRun = false;
            appRegistrySvc.extraApps = [];
            appRegistrySvc._pendingLaunchIntent = null;
            slideOverSvc.reset();
            tabletWindowSvc.reset();
        }

        function test_pendingLaunchIntentExecutesOnRunningApps() {
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [
                    { id: 1, name: "Home", active: false },
                    { id: 2, name: "Apps", active: true },
                    { id: 3, name: "Term", active: false }
                ],
                toplevels: [
                    { address: "0xweb1", className: "floorp", title: "Floorp", workspaceId: 2, maximized: true, fullscreen: true, focused: true },
                    { address: "0xfoot1", className: "foot", title: "Foot", workspaceId: 3, maximized: true, fullscreen: true, focused: false }
                ]
            });

            // Arming an unrelated intent must not be cleared by appResumed for another app.
            appRegistrySvc._pendingLaunchIntent = { action: "split", appId: "floorp", activeBefore: "0xfoot1" };
            appRegistrySvc.appResumed("footclient", "0xfoot1");
            verify(appRegistrySvc._pendingLaunchIntent !== null);
            appRegistrySvc._pendingLaunchIntent = null;

            // Running app launched with "split" pairs with activeBefore ("0xweb1").
            verify(appRegistrySvc.launchWithIntent("footclient", { action: "split", activeBefore: "0xweb1" }));
            compare(appRegistrySvc._pendingLaunchIntent, null);
            verify(tabletWindowSvc.isSplitActive);
            compare(tabletWindowSvc.splitPair.primary, "0xfoot1");
            compare(tabletWindowSvc.splitPair.secondary, "0xweb1");
            compare(_cmds("execApp").length, 0);

            // Running app launched with "slideover" attaches without switching workspaces.
            tabletWindowSvc.reset();
            slideOverSvc.reset();
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [
                    { id: 2, name: "Apps", active: true },
                    { id: 3, name: "Term", active: false }
                ],
                toplevels: [
                    { address: "0xweb1", className: "floorp", title: "Floorp", workspaceId: 2, maximized: true, fullscreen: true, focused: true },
                    { address: "0xfoot1", className: "foot", title: "Foot", workspaceId: 3, maximized: true, fullscreen: true, focused: false }
                ]
            });
            verify(appRegistrySvc.launchWithIntent("footclient", "slideover"));
            compare(appRegistrySvc._pendingLaunchIntent, null);
            verify(slideOverSvc.hasAddress("0xfoot1"));
            verify(slideOverSvc.visible);
            compare(CompositorAdapter.activeWorkspace.id, 2);

            // Running app launched with "freeform" while stashed unstashes and stays floating.
            slideOverSvc.reset();
            tabletWindowSvc.reset();
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [{ id: 2, name: "Apps", active: true }],
                toplevels: [
                    { address: "0xnote1", className: "obsidian", title: "Notes", workspaceId: 2, floating: true, width: 640, height: 480 }
                ]
            });
            verify(tabletWindowSvc.stashWindow("0xnote1"));
            verify(tabletWindowSvc.isStashed("0xnote1"));
            CompositorAdapter.impl.commandLog = [];
            verify(appRegistrySvc.launchWithIntent("md.obsidian.Obsidian", "freeform"));
            verify(!tabletWindowSvc.isStashed("0xnote1"));
            verify(_findWin("0xnote1").floating);
            compare(_cmds("setMaximized").length, 0);
        }

        function test_workspaceScopedSplitAndThirdPaneEviction() {
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [
                    { id: 1, name: "Home", active: false },
                    { id: 2, name: "Apps", active: true },
                    { id: 3, name: "Term", active: false },
                    { id: 4, name: "Other", active: false }
                ],
                toplevels: [
                    { address: "0xA", appId: "floorp", title: "A", workspaceId: 2, focused: true },
                    { address: "0xB", appId: "foot", title: "B", workspaceId: 2, focused: false },
                    { address: "0xC", appId: "zed", title: "C", workspaceId: 3, focused: false }
                ]
            });

            verify(tabletWindowSvc.enterSplit("0xA", "0xB"));
            verify(tabletWindowSvc.isSplitActive);
            verify(tabletWindowSvc.isSplitActiveOnCurrentWorkspace);
            verify(tabletWindowSvc.isWindowInSplit("0xA"));
            verify(tabletWindowSvc.isWindowInSplit("0xB"));
            verify(!tabletWindowSvc.isWindowInSplit("0xC"));

            // Viewing workspace 3 hides workspace-scoped split state.
            CompositorAdapter.focusWorkspace(3, true);
            verify(tabletWindowSvc.isSplitActive);
            verify(!tabletWindowSvc.isSplitActiveOnCurrentWorkspace);

            // Replacing 0xB with 0xC evicts 0xB to lowest free non-home workspace (4).
            CompositorAdapter.focusWorkspace(2, true);
            CompositorAdapter.impl.commandLog = [];
            verify(tabletWindowSvc.enterSplit("0xA", "0xC"));
            compare(_findWin("0xA").workspaceId, 2);
            compare(_findWin("0xC").workspaceId, 2);
            compare(_findWin("0xB").workspaceId, 4);
            verify(tabletWindowSvc.isSplitActiveOnCurrentWorkspace);
            verify(tabletWindowSvc.isWindowInSplit("0xA"));
            verify(tabletWindowSvc.isWindowInSplit("0xC"));
            verify(!tabletWindowSvc.isWindowInSplit("0xB"));
        }

        function test_slideOverSplitFreeformStashAtomicCleanup() {
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [{ id: 1, name: "Home", active: false }, { id: 2, name: "Apps", active: true }],
                toplevels: [
                    { address: "0xA", appId: "floorp", title: "A", workspaceId: 2, floating: false, focused: true },
                    { address: "0xB", appId: "foot", title: "B", workspaceId: 2, floating: false, focused: false },
                    { address: "0xS", appId: "obsidian", title: "S", workspaceId: 2, floating: true, width: 600, height: 420 }
                ]
            });

            // 1. Stash -> SlideOver clears stashState without stealing focus before drawer attach.
            verify(tabletWindowSvc.stashWindow("0xS"));
            verify(tabletWindowSvc.isStashed("0xS"));
            CompositorAdapter.impl.commandLog = [];
            verify(slideOverSvc.attach("0xS"));
            verify(!tabletWindowSvc.isStashed("0xS"));
            verify(slideOverSvc.hasAddress("0xS"));
            verify(_findWin("0xS").pinned);
            const unstashCmds = _cmds("stashFloating");
            compare(unstashCmds.length, 1);
            compare(unstashCmds[0].args.stash, false);
            compare(unstashCmds[0].args.skipFocus, true);

            // 2. SlideOver -> Freeform detaches cleanly, unpins, keeps floating (no toggleFloat race), and centers/resizes.
            CompositorAdapter.impl.commandLog = [];
            verify(tabletWindowSvc.toggleFreeform("0xS"));
            verify(!slideOverSvc.hasAddress("0xS"));
            verify(!_findWin("0xS").pinned);
            verify(_findWin("0xS").floating);
            compare(tabletWindowSvc.windowModeFor("0xS"), "freeform");
            compare(_cmds("toggleFloat").length, 0);
            verify(_cmds("moveResizeFloating").length >= 1);

            // 3. Split member -> SlideOver removes from split and auto-maximizes surviving pane.
            verify(tabletWindowSvc.enterSplit("0xA", "0xB"));
            verify(tabletWindowSvc.isSplitActive);
            CompositorAdapter.impl.commandLog = [];
            verify(slideOverSvc.attach("0xA"));
            verify(!tabletWindowSvc.isSplitActive);
            verify(slideOverSvc.hasAddress("0xA"));
            compare(tabletWindowSvc.windowModeFor("0xB"), "maximized");
            verify(_findWin("0xB").maximized);

            // 4. SlideOver -> Maximize detaches from SlideOver and unpins.
            verify(tabletWindowSvc.maximize("0xA"));
            verify(!slideOverSvc.hasAddress("0xA"));
            verify(!_findWin("0xA").pinned);
            compare(tabletWindowSvc.windowModeFor("0xA"), "maximized");

            // 5. SlideOver -> Stash detaches from SlideOver and unpins.
            verify(slideOverSvc.attach("0xA"));
            verify(slideOverSvc.hasAddress("0xA"));
            verify(_findWin("0xA").pinned);
            verify(tabletWindowSvc.stashWindow("0xA"));
            verify(!slideOverSvc.hasAddress("0xA"));
            verify(!_findWin("0xA").pinned);
            verify(tabletWindowSvc.isStashed("0xA"));

            // 6. Switching to "laptop" manually detaches remaining SlideOver windows cleanly.
            verify(tabletWindowSvc.unstashWindow("0xA"));
            verify(slideOverSvc.attach("0xA"));
            verify(slideOverSvc.stackCount === 1);
            Profile.setConvergenceOverride("laptop");
            compare(slideOverSvc.stackCount, 0);
            verify(!_findWin("0xA").pinned);
        }

        function test_bulkModeSwitchUnmaximizesAndRemaximizesInPlace() {
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
                workspaces: [
                    { id: 1, name: "Home", active: false },
                    { id: 2, name: "Apps", active: true },
                    { id: 3, name: "Code", active: false }
                ],
                toplevels: [
                    { address: "0x1", appId: "floorp", title: "Browser", workspaceId: 2, floating: false, fullscreen: 1, maximized: true, trueFullscreen: false, focused: true },
                    { address: "0x2", appId: "zed", title: "Editor", workspaceId: 3, floating: false, fullscreen: 1, maximized: true, trueFullscreen: false, focused: false },
                    { address: "0x3", appId: "mpv", title: "Video", workspaceId: 4, floating: false, fullscreen: 2, maximized: false, trueFullscreen: true, focused: false },
                    { address: "0x4", appId: "obsidian", title: "Float", workspaceId: 2, floating: true, initialFloating: true, width: 600, height: 400, focused: false }
                ]
            });

            // Fullscreen -> Windowed unmaximizes ALL non-special shell-maximized windows across workspaces, skipping trueFullscreen.
            Profile.setTabletDisplayMode("windowed");
            verify(!_findWin("0x1").maximized);
            verify(!_findWin("0x2").maximized);
            verify(_findWin("0x3").trueFullscreen);
            verify(!_findWin("0x4").maximized);

            // Windowed -> Fullscreen re-maximizes ALL non-exempt tiled windows in-place on their existing workspaces.
            CompositorAdapter.impl.commandLog = [];
            Profile.setTabletDisplayMode("fullscreen");
            verify(_findWin("0x1").maximized);
            compare(_findWin("0x1").workspaceId, 2);
            verify(_findWin("0x2").maximized);
            compare(_findWin("0x2").workspaceId, 3);
            verify(_findWin("0x3").trueFullscreen);
            verify(!_findWin("0x4").maximized);
            compare(CompositorAdapter.activeWorkspace.id, 2);
            compare(CompositorAdapter.activeToplevel.address, "0x1");
        }

        function test_surfaceWiringAndBadgeInvariants() {
            const shellSrc = _readRelativeFile("../../shell/shell.qml");
            verify(shellSrc.indexOf("slideOverService: slideOverSvc") >= 0);
            verify(shellSrc.indexOf("statusBarPeeking: root.anyStatusBarPeekActive") >= 0);
            verify(shellSrc.indexOf("onConvergenceChanged(") >= 0);
            verify(shellSrc.indexOf("onTabletDisplayModeChanged()") >= 0);
            verify(shellSrc.indexOf("osdOverlay.show(") >= 0);

            const statusBarSrc = _readRelativeFile("../../shell/surfaces/StatusBar.qml");
            verify(statusBarSrc.indexOf("BarLayoutModel.ensureTabletDeviceRightModules(") >= 0);
            verify(statusBarSrc.indexOf("Profile.isTabletDevice") >= 0);

            const badgeSrc = _readRelativeFile("../../shell/surfaces/bar/modules/WindowedBadgeModule.qml");
            verify(badgeSrc.indexOf('"HOME"') >= 0);
            verify(badgeSrc.indexOf('"FULL"') >= 0);
            verify(badgeSrc.indexOf('"CONVERGED"') >= 0);
            verify(badgeSrc.indexOf('"WINDOWED"') >= 0);
            verify(badgeSrc.indexOf('"LAPTOP"') >= 0);
            verify(badgeSrc.indexOf("Profile.setConvergenceOverride(\"tablet\")") >= 0);
            verify(badgeSrc.indexOf('Profile.setTabletDisplayMode("fullscreen")') >= 0);
            verify(badgeSrc.indexOf('Profile.setTabletDisplayMode("windowed")') >= 0);

            const bgAudioSrc = _readRelativeFile("../../shell/services/BackgroundAudioService.qml");
            verify(bgAudioSrc.indexOf("onStashChanged()") >= 0);
        }
    }
}
