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
        id: tabletWindowService
    }

    AppRegistry {
        id: appRegistry
        tabletWindowService: tabletWindowService
    }

    SignalSpy {
        id: resumedSpy
        target: appRegistry
        signalName: "appResumed"
    }

    SignalSpy {
        id: launchedSpy
        target: appRegistry
        signalName: "appLaunched"
    }

    SignalSpy {
        id: launchStartedSpy
        target: appRegistry
        signalName: "appLaunchStarted"
    }

    TestCase {
        name: "AppResumeTests"

        function _countCommands(cmdName) {
            const log = CompositorAdapter.impl.commandLog;
            let count = 0;
            for (let i = 0; i < log.length; i++) {
                if (log[i].command === cmdName) count++;
            }
            return count;
        }

        function _lastCommand(cmdName) {
            const log = CompositorAdapter.impl.commandLog;
            for (let i = log.length - 1; i >= 0; i--) {
                if (log[i].command === cmdName) return log[i];
            }
            return null;
        }

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            CompositorAdapter.selectBackend("mock");
            tabletWindowService.reset();
            appRegistry.hasUwsm = false;
            appRegistry.hasSystemdRun = false;
            appRegistry.extraApps = [];
            resumedSpy.clear();
            launchedSpy.clear();
            launchStartedSpy.clear();
        }

        function test_tabletFullscreenResumesRunningWindowViaAlias() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "fullscreen" },
                shell: { launchAppsAsSystemdServices: "off" }
            });
            verify(Profile.isTabletFullscreen);

            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, focused: true, activeWorkspaceId: 2 }],
                workspaces: [
                    { id: 1, name: "1", active: false },
                    { id: 2, name: "2", active: true }
                ],
                toplevels: [
                    { address: "0xfoot1", className: "foot", title: "Foot", workspaceId: 2, fullscreen: true, focused: false }
                ]
            });

            const ok = appRegistry.launchApp("footclient");
            verify(ok);
            compare(resumedSpy.count, 1);
            compare(resumedSpy.signalArguments[0][0], "footclient");
            compare(resumedSpy.signalArguments[0][1], "0xfoot1");
            compare(launchedSpy.count, 1);
            compare(launchStartedSpy.count, 0);
            compare(_countCommands("execApp"), 0);
            compare(_countCommands("focusToplevel"), 1);
            compare(_lastCommand("focusToplevel").args.address, "0xfoot1");
        }

        function test_tabletFullscreenUnstashesAndResumesStashedWindow() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "fullscreen" },
                shell: { launchAppsAsSystemdServices: "off" }
            });
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, focused: true, activeWorkspaceId: 2 }],
                workspaces: [{ id: 2, name: "2", active: true }],
                toplevels: [
                    { address: "0xnote1", className: "obsidian", title: "Notes", workspaceId: 2, floating: true, width: 600, height: 400 }
                ]
            });

            verify(tabletWindowService.stashWindow("0xnote1"));
            verify(tabletWindowService.stashedAddressMap()["0xnote1"]);
            CompositorAdapter.impl.commandLog = [];
            resumedSpy.clear();
            launchedSpy.clear();
            launchStartedSpy.clear();

            const ok = appRegistry.launchApp("md.obsidian.Obsidian");
            verify(ok);
            compare(resumedSpy.count, 1);
            compare(resumedSpy.signalArguments[0][1], "0xnote1");
            compare(launchedSpy.count, 1);
            compare(launchStartedSpy.count, 0);
            compare(_countCommands("execApp"), 0);
            verify(!tabletWindowService.stashedAddressMap()["0xnote1"]);
            verify(_countCommands("stashFloating") >= 1);
            compare(_lastCommand("stashFloating").args.stash, false);
            verify(_countCommands("focusToplevel") >= 1);
        }

        function test_tabletFullscreenPreservesActiveSplitWhenResuming() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "fullscreen" },
                shell: { launchAppsAsSystemdServices: "off" }
            });
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, focused: true, activeWorkspaceId: 2 }],
                workspaces: [{ id: 2, name: "2", active: true }],
                toplevels: [
                    { address: "0xleft", className: "floorp", title: "Browser", workspaceId: 2, focused: false },
                    { address: "0xright", className: "foot", title: "Terminal", workspaceId: 2, focused: true }
                ]
            });

            verify(tabletWindowService.enterSplit("0xleft", "0xright"));
            verify(tabletWindowService.isSplitActive);
            CompositorAdapter.impl.commandLog = [];
            resumedSpy.clear();
            launchedSpy.clear();
            launchStartedSpy.clear();

            const ok = appRegistry.launchApp("floorp");
            verify(ok);
            compare(resumedSpy.count, 1);
            compare(resumedSpy.signalArguments[0][1], "0xleft");
            compare(launchStartedSpy.count, 0);
            compare(_countCommands("execApp"), 0);
            compare(_countCommands("focusToplevel"), 1);
            compare(_lastCommand("focusToplevel").args.address, "0xleft");
            compare(_countCommands("setMaximized"), 0);
            verify(tabletWindowService.isSplitActive);
        }

        function test_forceNewWindowSpawnsEvenInTabletFullscreen() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "fullscreen" },
                shell: { launchAppsAsSystemdServices: "off" }
            });
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, focused: true, activeWorkspaceId: 2 }],
                workspaces: [{ id: 2, name: "2", active: true }],
                toplevels: [
                    { address: "0xfoot1", className: "foot", title: "Foot", workspaceId: 2, fullscreen: true }
                ]
            });

            const ok = appRegistry.launchApp("footclient", { forceNewWindow: true });
            verify(ok);
            compare(resumedSpy.count, 0);
            compare(launchStartedSpy.count, 1);
            compare(launchedSpy.count, 1);
            compare(_countCommands("execApp"), 1);
        }

        function test_desktopAndTabletWindowedAlwaysSpawnNewWindow() {
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DP-1", width: 1920, height: 1080, focused: true, activeWorkspaceId: 1 }],
                workspaces: [{ id: 1, name: "1", active: true }],
                toplevels: [
                    { address: "0xfoot1", className: "foot", title: "Foot", workspaceId: 1 }
                ]
            });

            // Desktop mode
            Config.loadConfigObject({
                profile: "desktop",
                shell: { launchAppsAsSystemdServices: "off" }
            });
            verify(!Profile.isTabletFullscreen);
            verify(appRegistry.launchApp("footclient"));
            compare(resumedSpy.count, 0);
            compare(launchStartedSpy.count, 1);
            compare(_countCommands("execApp"), 1);

            // Tablet Windowed mode
            resumedSpy.clear();
            launchStartedSpy.clear();
            launchedSpy.clear();
            CompositorAdapter.impl.commandLog = [];
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "windowed" },
                shell: { launchAppsAsSystemdServices: "off" }
            });
            verify(!Profile.isTabletFullscreen);
            verify(appRegistry.launchApp("footclient"));
            compare(resumedSpy.count, 0);
            compare(launchStartedSpy.count, 1);
            compare(_countCommands("execApp"), 1);
        }
    }
}
