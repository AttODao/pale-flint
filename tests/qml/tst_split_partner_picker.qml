import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/TabletWindowPolicy.js" as Policy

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
        name: "SplitPartnerPickerTests"

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _cmds(name) {
            const log = CompositorAdapter.impl.commandLog;
            const out = [];
            for (let i = 0; i < log.length; i++) {
                if (log[i].command === name) out.push(log[i]);
            }
            return out;
        }

        function _findWin(addr) {
            const wins = CompositorAdapter.toplevels;
            for (let i = 0; i < wins.length; i++) {
                if (wins[i] && wins[i].address === addr) return wins[i];
            }
            return null;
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
                    homeWorkspaceId: 1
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
                    { id: 3, name: "Term", active: false }
                ],
                toplevels: [
                    { address: "0xA", appId: "floorp", className: "floorp", title: "Floorp", workspaceId: 2, maximized: true, fullscreen: true, focused: true },
                    { address: "0xB", appId: "foot", className: "foot", title: "Foot", workspaceId: 3, maximized: true, fullscreen: true, focused: false },
                    { address: "0xS", appId: "obsidian", className: "obsidian", title: "Stashed", workspaceId: -99, workspaceName: "special:pf-stash", floating: true }
                ]
            });
            appRegistrySvc.hasUwsm = false;
            appRegistrySvc.hasSystemdRun = false;
            appRegistrySvc.extraApps = [];
            appRegistrySvc._pendingLaunchIntent = null;
            slideOverSvc.reset();
            tabletWindowSvc.reset();
        }

        function test_awaiting_pair_and_cancel_states() {
            verify(!tabletWindowSvc.isAwaitingSplitPartner);
            verify(!tabletWindowSvc.isSplitPaired);
            verify(!tabletWindowSvc.cancelSplitPairing());

            // Enter split with empty secondary -> awaiting partner, not paired.
            verify(tabletWindowSvc.enterSplit("0xA", ""));
            verify(tabletWindowSvc.isSplitActive);
            verify(tabletWindowSvc.isAwaitingSplitPartner);
            verify(!tabletWindowSvc.isSplitPaired);

            // Reject invalid / self secondary.
            verify(!tabletWindowSvc.pairSplitSecondary(""));
            verify(!tabletWindowSvc.pairSplitSecondary("0xA"));
            verify(tabletWindowSvc.isAwaitingSplitPartner);

            // Cancel restores maximized primary in Tablet Fullscreen and clears splitPair.
            CompositorAdapter.impl.commandLog = [];
            verify(tabletWindowSvc.cancelSplitPairing());
            verify(!tabletWindowSvc.isSplitActive);
            verify(!tabletWindowSvc.isAwaitingSplitPartner);
            verify(!tabletWindowSvc.isSplitPaired);
            compare(tabletWindowSvc.windowModeFor("0xA"), "maximized");
            const maxCmds = _cmds("setMaximized").filter(function(c) {
                return c.args.address === "0xA" && c.args.maximized === true;
            });
            compare(maxCmds.length, 1);

            // Re-enter awaiting state and pair with running window on workspace 3.
            verify(tabletWindowSvc.enterSplit("0xA", ""));
            verify(tabletWindowSvc.isAwaitingSplitPartner);
            verify(tabletWindowSvc.pairSplitSecondary("0xB"));
            verify(!tabletWindowSvc.isAwaitingSplitPartner);
            verify(tabletWindowSvc.isSplitPaired);
            compare(tabletWindowSvc.splitPair.primary, "0xA");
            compare(tabletWindowSvc.splitPair.secondary, "0xB");
            compare(_findWin("0xB").workspaceId, 2);

            // cancelSplitPairing must be a no-op once already paired.
            verify(!tabletWindowSvc.cancelSplitPairing());
            verify(tabletWindowSvc.isSplitPaired);
        }

        function test_cancel_in_tablet_windowed_does_not_maximize() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "windowed", defaultWindowMode: "maximized" }
            });
            verify(tabletWindowSvc.enterSplit("0xA", ""));
            verify(tabletWindowSvc.isAwaitingSplitPartner);

            CompositorAdapter.impl.commandLog = [];
            verify(tabletWindowSvc.cancelSplitPairing());
            verify(!tabletWindowSvc.isSplitActive);
            compare(_cmds("setMaximized").filter(function(c) { return c.args.maximized === true; }).length, 0);
        }

        function test_pair_via_launchWithIntent_in_tablet_windowed_for_running_app() {
            Config.loadConfigObject({
                profile: "tablet",
                shell: { launchAppsAsSystemdServices: "off" },
                tablet: { displayMode: "windowed", defaultWindowMode: "maximized" }
            });
            verify(tabletWindowSvc.enterSplit("0xA", ""));
            verify(tabletWindowSvc.isAwaitingSplitPartner);

            CompositorAdapter.impl.commandLog = [];
            verify(appRegistrySvc.launchWithIntent("footclient", { action: "split-secondary", activeBefore: "0xA" }));
            verify(tabletWindowSvc.isSplitPaired);
            compare(tabletWindowSvc.splitPair.primary, "0xA");
            compare(tabletWindowSvc.splitPair.secondary, "0xB");
            compare(_cmds("execApp").length, 0);
        }

        function test_filter_running_and_installed_partner_candidates() {
            const running = Policy.filterRunningSplitPartners(CompositorAdapter.toplevels, "0xA");
            compare(running.length, 1);
            compare(running[0].address, "0xB");

            const apps = [
                { id: "footclient", name: "Foot", execString: "footclient" },
                { id: "floorp", name: "Floorp", execString: "floorp" },
                { id: "dev.zed.Zed", name: "Zed", execString: "zeditor" }
            ];
            const filteredFromFoot = Policy.filterInstalledSplitPartners(apps, { appId: "foot", className: "foot" });
            compare(filteredFromFoot.length, 2);
            compare(filteredFromFoot[0].id, "floorp");
            compare(filteredFromFoot[1].id, "dev.zed.Zed");

            const filteredFromFloorp = Policy.filterInstalledSplitPartners(apps, _findWin("0xA"));
            compare(filteredFromFloorp.length, 2);
            compare(filteredFromFloorp[0].id, "footclient");
            compare(filteredFromFloorp[1].id, "dev.zed.Zed");

            // QVariantList-like object safety (no Array.isArray assumptions).
            const qvApps = { length: 2, 0: apps[0], 1: apps[1] };
            const filteredQv = Policy.filterInstalledSplitPartners(qvApps, { appId: "floorp" });
            compare(filteredQv.length, 1);
            compare(filteredQv[0].id, "footclient");
        }

        function test_picker_surface_and_wiring_invariants() {
            const pickerSrc = _readRelativeFile("../../shell/surfaces/SplitPartnerPicker.qml");
            verify(pickerSrc.length > 0);
            verify(pickerSrc.indexOf("pale-flint-split-partner-picker") >= 0);
            verify(pickerSrc.indexOf("SPLIT VIEW // SELECT 2ND APP") >= 0);
            verify(pickerSrc.indexOf("—") < 0);
            verify(pickerSrc.indexOf("tabletWindowService.isAwaitingSplitPartner") >= 0);
            verify(pickerSrc.indexOf("tabletWindowService.pairSplitSecondary(") >= 0);
            verify(pickerSrc.indexOf("tabletWindowService.cancelSplitPairing()") >= 0);
            verify(pickerSrc.indexOf("appRegistry.launchWithIntent(") >= 0);
            verify(pickerSrc.indexOf("buttonSize: 48") >= 0);
            verify(pickerSrc.indexOf("ChamferSurface {") >= 0);
            verify(pickerSrc.indexOf("Theme.flintBase") >= 0);
            verify(pickerSrc.indexOf("Theme.flintPlate") >= 0);
            verify(pickerSrc.indexOf("Theme.sparkAmber") >= 0);
            verify(pickerSrc.indexOf("Flickable.DragAndOvershootBounds") >= 0);
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(pickerSrc));
            verify(pickerSrc.indexOf("MultiEffect") < 0);
            verify(pickerSrc.indexOf("radiusPill") < 0);
            verify(pickerSrc.indexOf("Array.isArray(") < 0);
            verify(!/font\.pixelSize:\s*[0-9]+\.[0-9]+/.test(pickerSrc));

            const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
            verify(dockSrc.indexOf("tabletWindowService.isAwaitingSplitPartner") >= 0);
            verify(dockSrc.indexOf("tabletWindowService.pairSplitSecondary(") >= 0);

            const recentsSrc = _readRelativeFile("../../shell/surfaces/RecentsOverviewContent.qml");
            verify(recentsSrc.indexOf("tabletWindowService.isAwaitingSplitPartner") >= 0);
            verify(recentsSrc.indexOf("tabletWindowService.pairSplitSecondary(") >= 0);

            const shellSrc = _readRelativeFile("../../shell/shell.qml");
            verify(shellSrc.indexOf("SplitPartnerPicker {") >= 0);
            verify(shellSrc.indexOf("FreeformDragHandle {") >= 0);
            verify(shellSrc.indexOf("topBarInsetOverride: root.effectiveTopBarInset") >= 0);
            verify(shellSrc.indexOf("onSnapPreviewRequested:") >= 0);
        }
    }
}
