import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/TabletWindowPolicy.js" as Policy
import "../../shell/compositor/ToplevelModel.js" as ToplevelModel

TestCase {
    id: tc
    name: "TabletWindowPolicy"

    TabletWindowService {
        id: svc
    }

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                defaultWindowMode: "maximized",
                navBarMode: "buttons",
                floatingClassPatterns: ["polkit", "xdg-desktop-portal", "pip", "picture-in-picture"]
            }
        });
        Profile.hardwareInputAttached = false;
        Profile.isPortrait = false;
        CompositorAdapter.selectBackend("mock");
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
            workspaces: [{ id: 1, name: "Home", active: false }, { id: 2, name: "Apps", active: true }],
            toplevels: []
        });
        svc.reset();
    }

    function test_normal_app_auto_maximizes_on_tablet() {
        CompositorAdapter.impl.openToplevel({
            address: "0x101",
            appId: "firefox",
            title: "Firefox",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        compare(svc.windowModeFor("0x101"), "maximized");
        const log = CompositorAdapter.impl.commandLog;
        verify(log.length >= 1);
        compare(log[log.length - 1].command, "setMaximized");
        compare(log[log.length - 1].args.address, "0x101");
        compare(log[log.length - 1].args.maximized, true);
        compare(log[log.length - 1].args.trueFullscreen, false);
        compare(log[log.length - 1].args.internalMode, 1);
    }

    function test_dialog_and_pip_stay_floating() {
        CompositorAdapter.impl.openToplevel({
            address: "0x201",
            appId: "org.freedesktop.impl.portal.desktop.gtk",
            className: "xdg-desktop-portal",
            title: "Open File",
            isDialog: true,
            floating: true,
            initialFloating: true,
            workspaceId: 2
        });
        CompositorAdapter.impl.openToplevel({
            address: "0x202",
            appId: "firefox",
            title: "Picture-in-Picture",
            isPip: true,
            floating: true,
            workspaceId: 2
        });
        compare(svc.windowModeFor("0x201"), "freeform");
        compare(svc.windowModeFor("0x202"), "freeform");
        compare(CompositorAdapter.impl.commandLog.length, 0);
    }

    function test_split_pair_suppresses_auto_maximize_and_respects_orientation() {
        CompositorAdapter.impl.openToplevel({
            address: "0x301",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        CompositorAdapter.impl.openToplevel({
            address: "0x302",
            appId: "ghostty",
            title: "Ghostty",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });

        // Landscape split -> horizontal (left / right)
        Profile.isPortrait = false;
        verify(svc.enterSplit("0x301", "0x302"));
        verify(svc.isSplitActive);
        compare(svc.splitPair.orientation, "horizontal");
        compare(svc.windowModeFor("0x301"), "split-primary");
        compare(svc.windowModeFor("0x302"), "split-secondary");

        // Re-evaluating an in-split window must NOT re-maximize it
        const dec = Policy.evaluateOpened(svc.policyState, {
            address: "0x302",
            appId: "ghostty",
            floating: false,
            fullscreen: false
        }, { isTablet: true, defaultWindowMode: "maximized" });
        compare(dec.action, "none");
        compare(dec.reason, "in-split-pair");

        // Portrait split -> vertical (up / down)
        Profile.isPortrait = true;
        verify(svc.enterSplit("0x301", "0x302"));
        compare(svc.splitPair.orientation, "vertical");
        const snapCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "snapToplevel"; });
        verify(snapCmds.length >= 2);
        compare(snapCmds[snapCmds.length - 2].args.edge, "up");
        compare(snapCmds[snapCmds.length - 1].args.edge, "down");
    }

    function test_freeform_toggle_and_close_cleanup() {
        CompositorAdapter.impl.openToplevel({
            address: "0x401",
            appId: "kitty",
            title: "Kitty",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        compare(svc.windowModeFor("0x401"), "maximized");

        // Toggle to freeform
        verify(svc.toggleFreeform("0x401"));
        compare(svc.windowModeFor("0x401"), "freeform");

        // Toggle back to maximized
        verify(svc.toggleFreeform("0x401"));
        compare(svc.windowModeFor("0x401"), "maximized");

        // Enter split then close primary -> split cleared
        verify(svc.enterSplit("0x401", ""));
        verify(svc.isSplitActive);
        CompositorAdapter.closeToplevel("0x401");
        verify(!svc.isSplitActive);
    }

    function test_desktop_profile_never_auto_maximizes() {
        Config.loadConfigObject({ profile: "desktop" });
        const dec = Policy.evaluateOpened(Policy.createState(), {
            address: "0x501",
            appId: "firefox",
            floating: false,
            fullscreen: false
        }, { isTablet: Profile.isTablet, defaultWindowMode: Profile.defaultWindowMode });
        compare(dec.action, "none");
        compare(dec.reason, "policy-inactive");
    }

    function test_tablet_windowed_mode_does_not_auto_maximize() {
        Profile.setTabletDisplayMode("windowed");
        verify(Profile.isTabletWindowed);
        compare(Profile.defaultWindowMode, "tiled");
        verify(!svc.active);

        const styleCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setTabletGaplessStyle";
        });
        verify(styleCmds.length >= 1);
        compare(styleCmds[styleCmds.length - 1].args.gapless, false);

        const beforeOpen = CompositorAdapter.impl.commandLog.length;
        CompositorAdapter.impl.openToplevel({
            address: "0x601",
            appId: "firefox",
            title: "Firefox",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        const afterOpenMax = CompositorAdapter.impl.commandLog.slice(beforeOpen).filter(function(c) {
            return c.command === "setMaximized";
        });
        compare(afterOpenMax.length, 0);
    }

    function test_split_ratio_presets_and_swap() {
        CompositorAdapter.impl.openToplevel({
            address: "0x801",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        CompositorAdapter.impl.openToplevel({
            address: "0x802",
            appId: "footclient",
            title: "Foot",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });

        verify(svc.enterSplit("0x801", "0x802"));
        compare(svc.splitPresets, [0.33, 0.5, 0.67]);
        compare(Config.tablet.split.presets, [0.33, 0.5, 0.67]);
        compare(Policy.SPLIT_RATIOS, [0.33, 0.5, 0.67]);
        compare(svc.splitRatio, 0.5);
        compare(svc.splitRatioLabel, "50:50");

        verify(svc.cycleSplitRatio());
        compare(svc.splitRatio, 0.67);
        compare(svc.splitRatioLabel, "67:33");

        verify(svc.cycleSplitRatio());
        compare(svc.splitRatio, 0.33);
        compare(svc.splitRatioLabel, "33:67");

        verify(svc.cycleSplitRatio());
        compare(svc.splitRatio, 0.5);
        compare(svc.splitRatioLabel, "50:50");

        const ratioCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "setSplitRatio"; });
        compare(ratioCmds.length, 8);
        compare(ratioCmds[0].args.address, "0x801");
        compare(ratioCmds[0].args.ratio, 0.5);
        compare(ratioCmds[1].args.address, "0x802");
        compare(ratioCmds[1].args.ratio, 0.5);
        compare(ratioCmds[2].args.address, "0x801");
        compare(ratioCmds[2].args.ratio, 0.67);
        compare(ratioCmds[3].args.address, "0x802");
        compare(ratioCmds[3].args.ratio, 0.33);
        compare(ratioCmds[4].args.address, "0x801");
        compare(ratioCmds[4].args.ratio, 0.33);
        compare(ratioCmds[5].args.address, "0x802");
        compare(ratioCmds[5].args.ratio, 0.67);
        compare(ratioCmds[6].args.address, "0x801");
        compare(ratioCmds[6].args.ratio, 0.5);
        compare(ratioCmds[7].args.address, "0x802");
        compare(ratioCmds[7].args.ratio, 0.5);

        // Swap primary <-> secondary
        verify(svc.swapSplit());
        compare(svc.splitPair.primary, "0x802");
        compare(svc.splitPair.secondary, "0x801");
        compare(svc.windowModeFor("0x802"), "split-primary");
        compare(svc.windowModeFor("0x801"), "split-secondary");

        const swapCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "swapSplit"; });
        compare(swapCmds.length, 1);
        compare(swapCmds[0].args.primary, "0x801");
        compare(swapCmds[0].args.secondary, "0x802");
    }

    function test_unmaximize_and_non_fullscreen_profiles() {
        // Tablet Fullscreen unmaximize (via enterSplit) uses internalMode 0.
        CompositorAdapter.impl.openToplevel({
            address: "0x901",
            appId: "floorp",
            title: "Floorp",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        verify(svc.enterSplit("0x901", ""));
        const unmaxCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.maximized === false;
        });
        verify(unmaxCmds.length >= 1);
        compare(unmaxCmds[unmaxCmds.length - 1].args.trueFullscreen, false);
        compare(unmaxCmds[unmaxCmds.length - 1].args.internalMode, 0);

        // Tablet Windowed explicit setMaximized uses internalMode 1 (not true fullscreen).
        Profile.setTabletDisplayMode("windowed");
        CompositorAdapter.setMaximized("0x901", true);
        let last = CompositorAdapter.impl.commandLog[CompositorAdapter.impl.commandLog.length - 1];
        compare(last.command, "setMaximized");
        compare(last.args.trueFullscreen, false);
        compare(last.args.internalMode, 1);

        // Desktop profile explicit setMaximized uses internalMode 1.
        Config.loadConfigObject({ profile: "desktop" });
        CompositorAdapter.setMaximized("0x901", true);
        last = CompositorAdapter.impl.commandLog[CompositorAdapter.impl.commandLog.length - 1];
        compare(last.command, "setMaximized");
        compare(last.args.trueFullscreen, false);
        compare(last.args.internalMode, 1);
    }

    function test_tablet_gapless_style_and_pc_isolation() {
        CompositorAdapter.impl.openToplevel({
            address: "0x701",
            appId: "firefox",
            title: "Firefox",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        verify(CompositorAdapter.activeToplevel.fullscreen);

        // Switching Tablet Fullscreen -> Windowed applies gapped style and exits true fullscreen.
        const beforeWin = CompositorAdapter.impl.commandLog.length;
        Profile.setTabletDisplayMode("windowed");
        const winLog = CompositorAdapter.impl.commandLog.slice(beforeWin);
        const winStyle = winLog.filter(function(c) { return c.command === "setTabletGaplessStyle"; });
        verify(winStyle.length >= 1);
        compare(winStyle[winStyle.length - 1].args.gapless, false);
        const winUnmax = winLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0x701" && c.args.maximized === false;
        });
        verify(winUnmax.length >= 1);
        compare(winUnmax[winUnmax.length - 1].args.internalMode, 0);

        // Switching Tablet Windowed -> Fullscreen applies gapless style.
        const beforeFs = CompositorAdapter.impl.commandLog.length;
        Profile.setTabletDisplayMode("fullscreen");
        const fsStyle = CompositorAdapter.impl.commandLog.slice(beforeFs).filter(function(c) {
            return c.command === "setTabletGaplessStyle";
        });
        verify(fsStyle.length >= 1);
        compare(fsStyle[fsStyle.length - 1].args.gapless, true);

        // Desktop and laptop profiles must never emit setTabletGaplessStyle.
        const profiles = ["desktop", "laptop"];
        for (let i = 0; i < profiles.length; i++) {
            Config.loadConfigObject({ profile: profiles[i] });
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DP-1", width: 2560, height: 1440, transform: 0, focused: true, activeWorkspaceId: 1 }],
                workspaces: [{ id: 1, name: "1", active: true }],
                toplevels: []
            });
            const tempSvc = Qt.createQmlObject(
                'import "../../shell/services"; TabletWindowService {}',
                tc,
                "tempPcSvc"
            );
            CompositorAdapter.adapterReady("mock");
            tempSvc.destroy();
            const pcStyle = CompositorAdapter.impl.commandLog.filter(function(c) {
                return c.command === "setTabletGaplessStyle";
            });
            compare(pcStyle.length, 0);
        }
    }

    function test_enter_split_colocates_partner_workspace() {
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
            workspaces: [
                { id: 1, name: "Home", active: false },
                { id: 2, name: "Apps", active: true },
                { id: 3, name: "Other", active: false }
            ],
            toplevels: []
        });
        verify(!Profile.workspaceSwitchingEnabled);

        CompositorAdapter.impl.openToplevel({
            address: "0xa01",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xa02",
            appId: "footclient",
            title: "Foot",
            floating: false,
            fullscreen: false,
            workspaceId: 3,
            focused: false
        });

        const startIdx = CompositorAdapter.impl.commandLog.length;
        verify(svc.enterSplit("0xa01", "0xa02"));
        const splitLog = CompositorAdapter.impl.commandLog.slice(startIdx);

        let moveIdx = -1;
        let firstSnapIdx = -1;
        let firstRatioIdx = -1;
        for (let i = 0; i < splitLog.length; i++) {
            const c = splitLog[i];
            if (moveIdx === -1 && c.command === "moveToplevelToWorkspace"
                    && c.args.address === "0xa02" && c.args.workspaceId === 2) {
                moveIdx = i;
            }
            if (firstSnapIdx === -1 && c.command === "snapToplevel") {
                firstSnapIdx = i;
            }
            if (firstRatioIdx === -1 && c.command === "setSplitRatio") {
                firstRatioIdx = i;
            }
        }
        verify(moveIdx >= 0);
        verify(firstSnapIdx > moveIdx);
        verify(firstRatioIdx > moveIdx);

        let secWin = null;
        for (let j = 0; j < CompositorAdapter.toplevels.length; j++) {
            if (CompositorAdapter.toplevels[j].address === "0xa02") {
                secWin = CompositorAdapter.toplevels[j];
                break;
            }
        }
        verify(secWin !== null);
        compare(secWin.workspaceId, 2);

        const ratioCmds = splitLog.filter(function(c) { return c.command === "setSplitRatio"; });
        compare(ratioCmds.length, 2);
        compare(ratioCmds[0].args.address, "0xa01");
        compare(ratioCmds[0].args.ratio, 0.5);
        compare(ratioCmds[1].args.address, "0xa02");
        compare(ratioCmds[1].args.ratio, 0.5);
    }

    function test_joined_split_pair_applies_complementary_ratios() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                defaultWindowMode: "maximized",
                split: { defaultRatio: 0.65 }
            }
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xb01",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        verify(svc.enterSplit("0xb01", ""));
        compare(svc.splitRatio, 0.65);

        const beforeJoin = CompositorAdapter.impl.commandLog.length;
        CompositorAdapter.impl.openToplevel({
            address: "0xb02",
            appId: "footclient",
            title: "Foot",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });

        compare(svc.splitPair.secondary, "0xb02");
        compare(svc.splitRatio, 0.65);
        compare(svc.windowModeFor("0xb02"), "split-secondary");

        const joinRatioCmds = CompositorAdapter.impl.commandLog.slice(beforeJoin).filter(function(c) {
            return c.command === "setSplitRatio";
        });
        compare(joinRatioCmds.length, 2);
        compare(joinRatioCmds[0].args.address, "0xb01");
        compare(joinRatioCmds[0].args.ratio, 0.65);
        compare(joinRatioCmds[1].args.address, "0xb02");
        compare(joinRatioCmds[1].args.ratio, 0.35);
    }

    function test_closing_split_partner_auto_maximizes_survivor() {
        // Closing primary auto-maximizes secondary using shell maximize (internalMode 1).
        CompositorAdapter.impl.openToplevel({
            address: "0xc01",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xc02",
            appId: "footclient",
            title: "Foot",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        verify(svc.enterSplit("0xc01", "0xc02"));
        verify(svc.isSplitActive);

        let beforeClose = CompositorAdapter.impl.commandLog.length;
        CompositorAdapter.closeToplevel("0xc01");
        verify(!svc.isSplitActive);
        compare(svc.windowModeFor("0xc02"), "maximized");
        let maxCmds = CompositorAdapter.impl.commandLog.slice(beforeClose).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xc02" && c.args.maximized === true;
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.trueFullscreen, false);
        compare(maxCmds[0].args.internalMode, 1);

        // Closing secondary auto-maximizes primary using shell maximize (internalMode 1).
        CompositorAdapter.impl.openToplevel({
            address: "0xc03",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xc04",
            appId: "footclient",
            title: "Foot",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        verify(svc.enterSplit("0xc03", "0xc04"));
        verify(svc.isSplitActive);

        beforeClose = CompositorAdapter.impl.commandLog.length;
        CompositorAdapter.closeToplevel("0xc04");
        verify(!svc.isSplitActive);
        compare(svc.windowModeFor("0xc03"), "maximized");
        maxCmds = CompositorAdapter.impl.commandLog.slice(beforeClose).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xc03" && c.args.maximized === true;
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.trueFullscreen, false);
        compare(maxCmds[0].args.internalMode, 1);
    }

    function test_verifyPendingMaximizesRetriesUnfullscreenedAppWithoutFightingExemptions() {
        // Case 1: non-exempt app stays fullscreen=false after open (simulate Hyprland open race).
        CompositorAdapter.impl.openToplevel({
            address: "0xd01",
            appId: "moe.low.arc",
            title: "Arcaea",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        var wins = CompositorAdapter.impl.toplevels.slice();
        wins[0].fullscreen = false;
        wins[0].maximized = false;
        CompositorAdapter.impl.toplevels = wins;

        var beforeVerify = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        var retryCmds = CompositorAdapter.impl.commandLog.slice(beforeVerify).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xd01" && c.args.maximized === true;
        });
        compare(retryCmds.length, 1);

        // Case 2: app toggled to freeform before verify fires must NOT be re-maximized.
        CompositorAdapter.impl.openToplevel({
            address: "0xd02",
            appId: "floorp",
            title: "Floorp",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        verify(svc.toggleFreeform("0xd02"));
        beforeVerify = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        retryCmds = CompositorAdapter.impl.commandLog.slice(beforeVerify).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xd02" && c.args.maximized === true;
        });
        compare(retryCmds.length, 0);

        // Case 3: app entered split before verify fires must NOT be re-maximized.
        CompositorAdapter.impl.openToplevel({
            address: "0xd03",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        verify(svc.enterSplit("0xd03", ""));
        beforeVerify = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        retryCmds = CompositorAdapter.impl.commandLog.slice(beforeVerify).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xd03" && c.args.maximized === true;
        });
        compare(retryCmds.length, 0);
    }

    function test_slim_bar_mode_uses_maximized_not_true_fullscreen() {
        Config.loadConfigObject({
            profile: "tablet",
            bar: {
                tabletAlwaysVisible: true,
                tabletSlimHeight: 28,
                tabletReserveSpace: true
            },
            tablet: {
                defaultWindowMode: "maximized",
                navBarMode: "gestures",
                floatingClassPatterns: ["polkit", "xdg-desktop-portal", "pip", "picture-in-picture"]
            }
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xe01",
            appId: "floorp",
            title: "Floorp",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        compare(svc.windowModeFor("0xe01"), "maximized");
        const log = CompositorAdapter.impl.commandLog;
        verify(log.length >= 1);
        compare(log[log.length - 1].command, "setMaximized");
        compare(log[log.length - 1].args.address, "0xe01");
        compare(log[log.length - 1].args.maximized, true);
        compare(log[log.length - 1].args.trueFullscreen, false);
        compare(log[log.length - 1].args.internalMode, 1);
        compare(CompositorAdapter.impl.toplevels[0].trueFullscreen, false);

        // Even when tabletReserveSpace is false, shell maximize stays internal = 1 (never internal = 2).
        Config.loadConfigObject({
            profile: "tablet",
            bar: {
                tabletAlwaysVisible: true,
                tabletSlimHeight: 28,
                tabletReserveSpace: false
            },
            tablet: {
                defaultWindowMode: "maximized",
                navBarMode: "gestures",
                floatingClassPatterns: ["polkit", "xdg-desktop-portal", "pip", "picture-in-picture"]
            }
        });
        CompositorAdapter.setMaximized("0xe01", true);
        const logAfter = CompositorAdapter.impl.commandLog;
        compare(logAfter[logAfter.length - 1].args.trueFullscreen, false);
        compare(logAfter[logAfter.length - 1].args.internalMode, 1);
        compare(CompositorAdapter.impl.toplevels[0].trueFullscreen, false);
    }

    function test_portrait_split_stack_and_orientation_relayout() {
        CompositorAdapter.impl.openToplevel({
            address: "0xf01",
            appId: "zed",
            title: "Zed",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xf02",
            appId: "footclient",
            title: "Foot",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });

        verify(svc.enterSplit("0xf01", "0xf02"));
        compare(svc.splitPair.orientation, "horizontal");

        // Rotate landscape -> portrait: stacks vertically and resizes using portrait height.
        CompositorAdapter.impl.commandLog = [];
        Profile.isPortrait = true;
        compare(svc.splitPair.orientation, "vertical");

        const stackCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "stackSplit"; });
        compare(stackCmds.length, 1);
        compare(stackCmds[0].args.primary, "0xf01");
        compare(stackCmds[0].args.secondary, "0xf02");
        compare(stackCmds[0].args.orientation, "vertical");

        const portRatios = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "setSplitRatio"; });
        compare(portRatios.length, 2);
        compare(portRatios[0].args.orientation, "vertical");
        compare(portRatios[0].args.usableWidth, 1068);
        verify(portRatios[0].args.usableHeight > 1068);

        // Portrait swap dispatches vertical direction.
        CompositorAdapter.impl.commandLog = [];
        verify(svc.swapSplit());
        const swapCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "swapSplit"; });
        compare(swapCmds.length, 1);
        compare(swapCmds[0].args.orientation, "vertical");
        compare(swapCmds[0].args.direction, "down");

        // Rotate portrait -> landscape: unstacks back to horizontal columns.
        CompositorAdapter.impl.commandLog = [];
        Profile.isPortrait = false;
        compare(svc.splitPair.orientation, "horizontal");
        const unstackCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "stackSplit"; });
        compare(unstackCmds.length, 1);
        compare(unstackCmds[0].args.orientation, "horizontal");
    }

    function test_game_window_policy_wants_true_fullscreen() {
        verify(Policy.wantsTrueFullscreen({ contentType: "game" }));
        verify(Policy.wantsTrueFullscreen({ contentType: "GAME" }));
        verify(Policy.wantsTrueFullscreen({ contentType: 3 }));
        verify(Policy.wantsTrueFullscreen({ contentType: "3" }));
        verify(Policy.wantsTrueFullscreen({ lastIpcObject: { contentType: 3 } }));
        verify(Policy.wantsTrueFullscreen({ lastIpcObject: { contentType: "game" } }));

        verify(!Policy.wantsTrueFullscreen({ contentType: "none" }));
        verify(!Policy.wantsTrueFullscreen({ contentType: "video" }));
        verify(!Policy.wantsTrueFullscreen({ contentType: "photo" }));
        verify(!Policy.wantsTrueFullscreen({ appId: "moe.low.arc", title: "Arcaea" }));
        verify(!Policy.wantsTrueFullscreen(null));
        verify(!Policy.wantsTrueFullscreen({ contentType: "game" }, { gameModeEnabled: false }));
        verify(!Policy.wantsTrueFullscreen({ contentType: "game" }, { isTabletFullscreen: false }));

        const upgradeDec = Policy.evaluateOpened(Policy.createState(), {
            address: "0xg0",
            appId: "moe.low.arc",
            contentType: "game",
            fullscreen: true,
            maximized: true,
            trueFullscreen: false
        }, { isTablet: true, isTabletFullscreen: true, defaultWindowMode: "maximized", gameModeEnabled: true });
        compare(upgradeDec.action, "maximize");
        compare(upgradeDec.reason, "game-true-fullscreen");

        const alreadyTrueFsDec = Policy.evaluateOpened(Policy.createState(), {
            address: "0xg0",
            appId: "moe.low.arc",
            contentType: "game",
            fullscreen: true,
            maximized: false,
            trueFullscreen: true
        }, { isTablet: true, isTabletFullscreen: true, defaultWindowMode: "maximized", gameModeEnabled: true });
        compare(alreadyTrueFsDec.action, "none");
        compare(alreadyTrueFsDec.reason, "already-maximized");
    }

    function test_game_window_true_fullscreen_open_and_non_game_retention() {
        // contentType === "game" enters internal=2, client=2 (trueFullscreen).
        CompositorAdapter.impl.openToplevel({
            address: "0xg1",
            appId: "moe.low.arc",
            title: "Arcaea",
            contentType: "game",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        compare(svc.windowModeFor("0xg1"), "maximized");
        let maxCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xg1";
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.maximized, true);
        compare(maxCmds[0].args.trueFullscreen, true);
        compare(maxCmds[0].args.internalMode, 2);
        compare(maxCmds[0].args.clientMode, 2);
        compare(CompositorAdapter.impl.toplevels[0].fullscreen, true);
        compare(CompositorAdapter.impl.toplevels[0].maximized, false);
        compare(CompositorAdapter.impl.toplevels[0].trueFullscreen, true);
        compare(CompositorAdapter.impl.toplevels[0].fullscreenClient, 2);

        // Numeric Hyprland enum contentType: 3 also enters internal=2, client=2.
        CompositorAdapter.impl.openToplevel({
            address: "0xg2",
            appId: "com.SEGA.pjsekai",
            title: "Project SEKAI",
            lastIpcObject: { "class": "com.SEGA.pjsekai", contentType: 3 },
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        maxCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xg2";
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.trueFullscreen, true);
        compare(maxCmds[0].args.internalMode, 2);
        compare(maxCmds[0].args.clientMode, 2);

        // Game window opened already at internal=1 is upgraded to internal=2, client=2.
        CompositorAdapter.impl.openToplevel({
            address: "0xg3",
            appId: "com.PigeonGames.Phigros",
            title: "Phigros",
            contentType: "game",
            floating: false,
            fullscreen: 1,
            maximized: true,
            trueFullscreen: false,
            workspaceId: 2
        });
        maxCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xg3";
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.trueFullscreen, true);
        compare(maxCmds[0].args.internalMode, 2);
        compare(maxCmds[0].args.clientMode, 2);

        // Non-game window remains in FSMODE_MAXIMIZED (internal=1, client=0).
        CompositorAdapter.impl.openToplevel({
            address: "0xn1",
            appId: "floorp",
            title: "Floorp",
            contentType: "none",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        maxCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xn1";
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.trueFullscreen, false);
        compare(maxCmds[0].args.internalMode, 1);
        compare(maxCmds[0].args.clientMode, 0);

        // Disabling gameMode falls back to internal=1, client=0 for game windows.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                defaultWindowMode: "maximized",
                gameMode: { enable: false }
            }
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xg4",
            appId: "moe.low.arc",
            title: "Arcaea",
            contentType: "game",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        maxCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xg4";
        });
        compare(maxCmds.length, 1);
        compare(maxCmds[0].args.trueFullscreen, false);
        compare(maxCmds[0].args.internalMode, 1);
        compare(maxCmds[0].args.clientMode, 0);
    }

    function test_game_client_only_fullscreen_upgrade_to_2_2() {
        // Arcaea reproduces { fullscreen: 0, fullscreenClient: 2, contentType: "game" }.
        const rawClientOnly = {
            address: "0xarc1",
            appId: "moe.low.arc",
            title: "Arcaea",
            floating: false,
            workspaceId: 2,
            lastIpcObject: {
                "class": "moe.low.arc",
                fullscreen: 0,
                fullscreenClient: 2,
                contentType: "game",
                floating: false
            }
        };
        const normClientOnly = ToplevelModel.normalizeToplevel(rawClientOnly);
        compare(normClientOnly.fullscreen, true);
        compare(normClientOnly.maximized, false);
        compare(normClientOnly.trueFullscreen, false);
        compare(normClientOnly.contentType, "game");

        // Opening the client-only fullscreen game triggers upgrade to (internal=2, client=2).
        CompositorAdapter.impl.openToplevel(rawClientOnly);
        let cmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xarc1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, true);
        compare(cmds[0].args.trueFullscreen, true);
        compare(cmds[0].args.internalMode, 2);
        compare(cmds[0].args.clientMode, 2);
        compare(CompositorAdapter.impl.toplevels[0].trueFullscreen, true);
        compare(CompositorAdapter.impl.toplevels[0].fullscreenClient, 2);

        // Late contentType="game" arrival on a client-only fullscreen window also upgrades to (2, 2).
        CompositorAdapter.impl.openToplevel({
            address: "0xarc_late",
            appId: "moe.low.arc",
            title: "Arcaea Late",
            floating: false,
            workspaceId: 2,
            lastIpcObject: {
                "class": "moe.low.arc",
                fullscreen: 0,
                fullscreenClient: 2,
                contentType: "none",
                floating: false
            }
        });
        svc._verifyPendingMaximizes();
        const beforeLate = CompositorAdapter.impl.commandLog.length;
        const lateWins = CompositorAdapter.impl.toplevels.slice();
        lateWins[1] = ToplevelModel.normalizeToplevel({
            address: "0xarc_late",
            appId: "moe.low.arc",
            title: "Arcaea Late",
            floating: false,
            workspaceId: 2,
            lastIpcObject: {
                "class": "moe.low.arc",
                fullscreen: 0,
                fullscreenClient: 2,
                contentType: "game",
                floating: false
            }
        });
        CompositorAdapter.impl.toplevels = lateWins;
        cmds = CompositorAdapter.impl.commandLog.slice(beforeLate).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xarc_late";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, true);
        compare(cmds[0].args.trueFullscreen, true);
        compare(cmds[0].args.internalMode, 2);
        compare(cmds[0].args.clientMode, 2);

        // Stale refresh still reporting { fullscreen: 0, fullscreenClient: 2 } must not spam-dispatch.
        const beforeStale = CompositorAdapter.impl.commandLog.length;
        const staleWins = CompositorAdapter.impl.toplevels.slice();
        staleWins[1] = ToplevelModel.normalizeToplevel({
            address: "0xarc_late",
            appId: "moe.low.arc",
            title: "Arcaea Late",
            floating: false,
            workspaceId: 2,
            lastIpcObject: {
                "class": "moe.low.arc",
                fullscreen: 0,
                fullscreenClient: 2,
                contentType: "game",
                floating: false
            }
        });
        CompositorAdapter.impl.toplevels = staleWins;
        compare(CompositorAdapter.impl.commandLog.slice(beforeStale).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xarc_late";
        }).length, 0);

        // Already at { fullscreen: 2, fullscreenClient: 2, contentType: "game" } normalizes to trueFullscreen === true
        // and is not re-dispatched.
        const rawBothFs = {
            address: "0xarc2",
            appId: "moe.low.arc",
            title: "Arcaea Full",
            floating: false,
            workspaceId: 2,
            lastIpcObject: {
                "class": "moe.low.arc",
                fullscreen: 2,
                fullscreenClient: 2,
                contentType: "game",
                floating: false
            }
        };
        const normBothFs = ToplevelModel.normalizeToplevel(rawBothFs);
        compare(normBothFs.fullscreen, true);
        compare(normBothFs.maximized, false);
        compare(normBothFs.trueFullscreen, true);
        compare(normBothFs.contentType, "game");

        const beforeOpenBoth = CompositorAdapter.impl.commandLog.length;
        CompositorAdapter.impl.openToplevel(rawBothFs);
        compare(CompositorAdapter.impl.commandLog.slice(beforeOpenBoth).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xarc2";
        }).length, 0);
        const beforeVerifyBoth = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        compare(CompositorAdapter.impl.commandLog.slice(beforeVerifyBoth).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xarc2";
        }).length, 0);
    }

    function test_game_window_verify_and_late_contentType_upgrade_from_1_to_2() {
        // Case 1: window opens as contentType="none" (internal=1), then contentType="game"
        // arrives before _verifyPendingMaximizes() fires -> verify upgrades 1 -> 2.
        CompositorAdapter.impl.openToplevel({
            address: "0xu1",
            appId: "droidloom-moe.low.arc",
            title: "Arcaea",
            contentType: "none",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        let initCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xu1";
        });
        compare(initCmds.length, 1);
        compare(initCmds[0].args.internalMode, 1);

        let beforeMut = CompositorAdapter.impl.commandLog.length;
        let wins = CompositorAdapter.impl.toplevels.slice();
        wins[0] = Object.assign({}, wins[0], {
            contentType: "game",
            fullscreen: true,
            maximized: true,
            trueFullscreen: false
        });
        CompositorAdapter.impl.toplevels = wins;
        // Pending verify defers the upgrade to _verifyPendingMaximizes().
        compare(CompositorAdapter.impl.commandLog.slice(beforeMut).filter(function(c) {
            return c.command === "setMaximized";
        }).length, 0);

        let beforeVerify = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        let upgradeCmds = CompositorAdapter.impl.commandLog.slice(beforeVerify).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xu1";
        });
        compare(upgradeCmds.length, 1);
        compare(upgradeCmds[0].args.maximized, true);
        compare(upgradeCmds[0].args.trueFullscreen, true);
        compare(upgradeCmds[0].args.internalMode, 2);
        compare(upgradeCmds[0].args.clientMode, 2);

        // Once trueFullscreen === true, re-verifying does not re-dispatch.
        beforeVerify = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        compare(CompositorAdapter.impl.commandLog.slice(beforeVerify).filter(function(c) {
            return c.command === "setMaximized";
        }).length, 0);

        // Case 2: late contentType="game" arrives AFTER _verifyPendingMaximizes() already fired.
        CompositorAdapter.impl.openToplevel({
            address: "0xu2",
            appId: "droidloom-game",
            title: "Late Game",
            contentType: "none",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        svc._verifyPendingMaximizes();
        beforeMut = CompositorAdapter.impl.commandLog.length;
        wins = CompositorAdapter.impl.toplevels.slice();
        wins[1] = Object.assign({}, wins[1], {
            contentType: "game",
            fullscreen: true,
            maximized: true,
            trueFullscreen: false
        });
        CompositorAdapter.impl.toplevels = wins;
        upgradeCmds = CompositorAdapter.impl.commandLog.slice(beforeMut).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xu2";
        });
        compare(upgradeCmds.length, 1);
        compare(upgradeCmds[0].args.trueFullscreen, true);
        compare(upgradeCmds[0].args.internalMode, 2);
        compare(upgradeCmds[0].args.clientMode, 2);

        // Stale refresh still reporting internal=1 must not spam-dispatch repeatedly.
        beforeMut = CompositorAdapter.impl.commandLog.length;
        wins = CompositorAdapter.impl.toplevels.slice();
        wins[1] = Object.assign({}, wins[1], {
            contentType: "game",
            fullscreen: true,
            maximized: true,
            trueFullscreen: false
        });
        CompositorAdapter.impl.toplevels = wins;
        compare(CompositorAdapter.impl.commandLog.slice(beforeMut).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xu2";
        }).length, 0);

        // Case 3: non-game window in explicit client/manual internal=2 is NOT downgraded.
        CompositorAdapter.impl.openToplevel({
            address: "0xn2",
            appId: "mpv",
            title: "Movie",
            contentType: "video",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        wins = CompositorAdapter.impl.toplevels.slice();
        wins[2] = Object.assign({}, wins[2], {
            fullscreen: true,
            maximized: false,
            trueFullscreen: true
        });
        CompositorAdapter.impl.toplevels = wins;
        beforeVerify = CompositorAdapter.impl.commandLog.length;
        svc._verifyPendingMaximizes();
        compare(CompositorAdapter.impl.commandLog.slice(beforeVerify).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xn2";
        }).length, 0);
    }

    function test_game_window_clean_exit_transitions() {
        CompositorAdapter.impl.openToplevel({
            address: "0xe1",
            appId: "moe.low.arc",
            title: "Arcaea",
            contentType: "game",
            floating: false,
            fullscreen: false,
            workspaceId: 2,
            focused: true
        });
        CompositorAdapter.impl.openToplevel({
            address: "0xe2",
            appId: "com.PigeonGames.Phigros",
            title: "Phigros",
            contentType: "game",
            floating: false,
            fullscreen: false,
            workspaceId: 2
        });
        verify(CompositorAdapter.impl.toplevels[0].trueFullscreen);

        // Freeform cleanly exits internal=2 -> internal=0, and toggling back restores internal=2.
        let start = CompositorAdapter.impl.commandLog.length;
        verify(svc.toggleFreeform("0xe1"));
        let cmds = CompositorAdapter.impl.commandLog.slice(start).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xe1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, false);
        compare(cmds[0].args.trueFullscreen, false);
        compare(cmds[0].args.internalMode, 0);
        compare(cmds[0].args.clientMode, 0);
        compare(CompositorAdapter.impl.toplevels[0].trueFullscreen, false);
        compare(CompositorAdapter.impl.toplevels[0].fullscreen, false);

        start = CompositorAdapter.impl.commandLog.length;
        verify(svc.toggleFreeform("0xe1"));
        cmds = CompositorAdapter.impl.commandLog.slice(start).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xe1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, true);
        compare(cmds[0].args.trueFullscreen, true);
        compare(cmds[0].args.internalMode, 2);
        compare(cmds[0].args.clientMode, 2);

        // Split cleanly exits internal=2 -> internal=0; closing partner restores internal=2 on survivor.
        start = CompositorAdapter.impl.commandLog.length;
        verify(svc.enterSplit("0xe1", "0xe2"));
        cmds = CompositorAdapter.impl.commandLog.slice(start).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xe1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, false);
        compare(cmds[0].args.trueFullscreen, false);
        compare(cmds[0].args.internalMode, 0);
        compare(cmds[0].args.clientMode, 0);

        start = CompositorAdapter.impl.commandLog.length;
        CompositorAdapter.closeToplevel("0xe2");
        cmds = CompositorAdapter.impl.commandLog.slice(start).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xe1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, true);
        compare(cmds[0].args.trueFullscreen, true);
        compare(cmds[0].args.internalMode, 2);
        compare(cmds[0].args.clientMode, 2);

        // Stashing cleanly exits internal=2 -> internal=0.
        start = CompositorAdapter.impl.commandLog.length;
        verify(svc.stashWindow("0xe1"));
        cmds = CompositorAdapter.impl.commandLog.slice(start).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xe1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, false);
        compare(cmds[0].args.trueFullscreen, false);
        compare(cmds[0].args.internalMode, 0);
        compare(cmds[0].args.clientMode, 0);
        verify(svc.unstashWindow("0xe1"));
        verify(svc.maximize("0xe1"));
        verify(CompositorAdapter.impl.toplevels[0].trueFullscreen);

        // Tablet Fullscreen -> Windowed cleanly exits shell-managed game true fullscreen (internal=0).
        start = CompositorAdapter.impl.commandLog.length;
        Profile.setTabletDisplayMode("windowed");
        cmds = CompositorAdapter.impl.commandLog.slice(start).filter(function(c) {
            return c.command === "setMaximized" && c.args.address === "0xe1";
        });
        compare(cmds.length, 1);
        compare(cmds[0].args.maximized, false);
        compare(cmds[0].args.trueFullscreen, false);
        compare(cmds[0].args.internalMode, 0);
        compare(cmds[0].args.clientMode, 0);
        compare(CompositorAdapter.impl.toplevels[0].trueFullscreen, false);
    }
}
