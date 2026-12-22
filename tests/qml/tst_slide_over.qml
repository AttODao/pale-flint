import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/SlideOverModel.js" as SlideOver

TestCase {
    id: tc
    name: "SlideOver"

    SlideOverService {
        id: svc
    }

    QtObject {
        id: mockOsk
        property bool effectiveFocused: false
        property bool oskVisible: false
    }

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                displayMode: "windowed",
                navBarMode: "buttons",
                slideOver: {
                    enable: true,
                    edge: "right",
                    widthRatio: 0.28,
                    minWidth: 340,
                    maxWidth: 440,
                    margin: 16
                }
            }
        });
        Profile.hardwareInputAttached = false;
        Profile.isPortrait = false;
        CompositorAdapter.selectBackend("mock");
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 1 }],
            workspaces: [{ id: 1, name: "Main", active: true }],
            toplevels: [
                { address: "0x801", appId: "footclient", title: "Foot", floating: false, fullscreen: false, workspaceId: 1, focused: true, width: 1200, height: 900 },
                { address: "0x802", appId: "firefox", title: "Firefox", floating: false, fullscreen: false, workspaceId: 1, focused: false, width: 1200, height: 900 }
            ]
        });
        svc.topBarInsetOverride = undefined;
        svc.oskAutoService = null;
        mockOsk.effectiveFocused = false;
        mockOsk.oskVisible = false;
        svc.reset();
    }

    function test_drawer_rect_respects_40px_top_bar_and_52px_navbar() {
        const vw = 1600;
        const vh = 1068;
        const topH = 40;
        const navH = 52;
        const margin = 16;

        const rightRect = SlideOver.computeDrawerRect("right", vw, vh, topH, navH, {
            widthRatio: 0.28,
            minWidth: 340,
            maxWidth: 440,
            margin: margin
        });
        compare(rightRect.edge, "right");
        compare(rightRect.width, 440);
        compare(rightRect.x, vw - margin - 440);
        compare(rightRect.barY, topH + margin);
        verify(rightRect.y >= topH + margin + 48);
        verify(rightRect.y + rightRect.height <= vh - navH - margin);

        const leftRect = SlideOver.computeDrawerRect("left", vw, vh, topH, navH, {
            widthRatio: 0.28,
            minWidth: 340,
            maxWidth: 440,
            margin: margin
        });
        compare(leftRect.edge, "left");
        compare(leftRect.x, margin);
        verify(leftRect.y >= topH + margin + 48);
        verify(leftRect.y + leftRect.height <= vh - navH - margin);
    }

    function test_model_attach_detach_cycle_and_edge_flip() {
        let st = SlideOver.createState("right");
        compare(st.stack.length, 0);
        compare(st.visible, false);
        compare(SlideOver.activeAddress(st), "");

        st = SlideOver.attachWindow(st, "0x801");
        compare(st.stack.length, 1);
        compare(st.visible, true);
        compare(SlideOver.activeAddress(st), "0x801");
        verify(SlideOver.hasAddress(st, "0x801"));

        st = SlideOver.attachWindow(st, "0x802");
        compare(st.stack.length, 2);
        compare(SlideOver.activeAddress(st), "0x802");

        st = SlideOver.cycleStack(st, 1);
        compare(SlideOver.activeAddress(st), "0x801");

        st = SlideOver.cycleStack(st, -1);
        compare(SlideOver.activeAddress(st), "0x802");

        st = SlideOver.setEdge(st, "toggle");
        compare(st.edge, "left");
        st = SlideOver.setEdge(st, "right");
        compare(st.edge, "right");

        st = SlideOver.setVisible(st, false);
        compare(st.visible, false);
        st = SlideOver.setVisible(st, true);
        compare(st.visible, true);

        st = SlideOver.detachWindow(st, "0x802");
        compare(st.stack.length, 1);
        compare(SlideOver.activeAddress(st), "0x801");

        st = SlideOver.detachWindow(st, "0x801");
        compare(st.stack.length, 0);
        compare(st.visible, false);
        compare(SlideOver.activeAddress(st), "");
    }

    function test_service_attach_hide_show_and_detach() {
        verify(svc.attach("0x801"));
        compare(svc.stackCount, 1);
        compare(svc.visible, true);
        compare(svc.activeAddress, "0x801");

        const rect = svc.drawerRect;
        verify(rect.y >= Profile.barHeight + 16);
        verify(rect.y + rect.height <= 1068 - Profile.navBarHeight - 16);

        verify(svc.hide());
        compare(svc.visible, false);
        compare(svc.stackCount, 1);

        verify(svc.show());
        compare(svc.visible, true);

        verify(svc.toggleEdge());
        compare(svc.edge, "left");

        verify(svc.detach("0x801"));
        compare(svc.stackCount, 0);
        compare(svc.visible, false);
    }

    function test_slideOverBarMineralSurface() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/SlideOverBar.qml"), false);
        xhr.send();
        const src = String(xhr.responseText || "");
        verify(src.length > 0);
        verify(src.indexOf("ChamferSurface {") >= 0);
        verify(src.indexOf("Theme.sparkAmber") >= 0);
        verify(src.indexOf("radiusPill") < 0);
        verify(src.indexOf("_swipedInward") >= 0);
        verify(src.indexOf("readonly property int barHeightPx: 48") >= 0);
        verify(src.indexOf("implicitWidth: 44") >= 0);
        verify(src.indexOf("implicitHeight: 96") >= 0);
        verify(src.indexOf("buttonSize: 48") >= 0);
        verify(src.indexOf("slideOverSplitPromoteBtn") >= 0);
        verify(src.indexOf("function promoteToSplit()") >= 0);
        verify(src.indexOf('root.onLeftEdge ? "󰞓" : "󰞔"') >= 0);
        verify(src.indexOf("󰅖") < 0);
        verify(src.indexOf("effectiveTopInset") >= 0);
    }

    function test_effectiveTopInset_eliminates_44px_gap_in_autohide() {
        Config.loadConfigObject({
            profile: "tablet",
            bar: { tabletAlwaysVisible: false, tabletReserveSpace: true },
            tablet: {
                displayMode: "fullscreen",
                navBarMode: "gestures",
                slideOver: { enable: true, edge: "right", widthRatio: 0.28, minWidth: 340, maxWidth: 440, margin: 16 }
            }
        });
        compare(svc.effectiveTopInset, 0);
        const rect = svc.drawerRect;
        compare(rect.barY, 16);
        const barBottom = rect.barY + 48;
        const gap = rect.y - barBottom;
        verify(gap >= 0 && gap <= 6, "Expected flush SlideOverBar gap <= 6px, got " + gap);
        compare(rect.y, 64);

        // Always-visible tablet bar with reserved space uses unified barHeight (44px).
        Config.loadConfigObject({
            profile: "tablet",
            bar: { tabletAlwaysVisible: true, tabletSlimHeight: 28, tabletReserveSpace: true },
            tablet: {
                displayMode: "fullscreen",
                navBarMode: "gestures",
                slideOver: { enable: true, edge: "right", widthRatio: 0.28, minWidth: 340, maxWidth: 440, margin: 16 }
            }
        });
        compare(svc.effectiveTopInset, 44);
        compare(svc.drawerRect.y - (svc.drawerRect.barY + 48), 0);

        // Explicit topBarInsetOverride wins (e.g. StatusBar hidden in trueFullscreen).
        svc.topBarInsetOverride = 0;
        compare(svc.effectiveTopInset, 0);
        compare(svc.drawerRect.barY, 16);
        compare(svc.drawerRect.y, 64);
    }

    function test_portrait_rotation_relayouts_drawer_inside_1068px_width() {
        verify(svc.attach("0x801"));
        const landRect = svc.drawerRect;
        compare(landRect.x, 1600 - 16 - 440);
        verify(landRect.x > 1068);

        CompositorAdapter.impl.commandLog = [];
        Profile.isPortrait = true;
        const portRect = svc.drawerRect;
        verify(portRect.x >= 16);
        verify(portRect.x + portRect.width <= 1068 - 16);
        const moves = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "moveResizeFloating" && c.args.address === "0x801";
        });
        verify(moves.length >= 1);
        const applied = moves[moves.length - 1].args;
        compare(applied.x, portRect.x);
        compare(applied.width, portRect.width);
        verify(applied.x + applied.width <= 1068);

        // Monitor transform rotation updates drawer even if Profile.isPortrait wasn't toggled yet.
        Profile.isPortrait = false;
        CompositorAdapter.impl.commandLog = [];
        CompositorAdapter.setMonitorTransform("DSI-1", 1);
        const tMoves = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "moveResizeFloating" && c.args.address === "0x801";
        });
        verify(tMoves.length >= 1);
        verify(tMoves[tMoves.length - 1].args.x + tMoves[tMoves.length - 1].args.width <= 1068);
    }

    function test_show_to_toggle_debounce_and_edge_swipe() {
        // Empty stack is a silent no-op.
        verify(!svc.show(1000));
        verify(!svc.toggle(1000));
        verify(!svc.edgeSwipe("right", 1000));

        verify(svc.attach("0x801"));
        verify(svc.hide());
        compare(svc.visible, false);

        // show() followed by toggle() within 250ms ignores the redundant toggle.
        verify(svc.show(1000));
        compare(svc.visible, true);
        verify(!svc.toggle(1100));
        compare(svc.visible, true);
        verify(!svc.edgeSwipe("right", 1249));
        compare(svc.visible, true);

        // Once 250ms elapses, toggle() hides normally.
        verify(svc.toggle(1250));
        compare(svc.visible, false);

        // Edge swipe respects SlideOverService.edge (flipped to left).
        verify(!svc.edgeSwipe("left", 1500));
        compare(svc.visible, false);
        compare(svc.toggleEdge(), "left");
        verify(!svc.edgeSwipe("right", 1600));
        compare(svc.visible, false);
        verify(svc.edgeSwipe("left", 1700));
        compare(svc.visible, true);
    }

    function test_osk_inset_clamps_and_restores_drawer_rect() {
        const openRect = SlideOver.computeDrawerRect("right", 1600, 1068, 40, 52, { margin: 16 }, 0);
        const oskRect = SlideOver.computeDrawerRect("right", 1600, 1068, 40, 52, { margin: 16 }, 300);
        verify(oskRect.y + oskRect.height <= 1068 - 300 - 16);
        verify(oskRect.height < openRect.height);

        svc.oskAutoService = mockOsk;
        verify(svc.attach("0x801"));
        const fullH = svc.drawerRect.height;
        CompositorAdapter.impl.commandLog = [];

        mockOsk.effectiveFocused = true;
        compare(svc.oskInsetPx, 300);
        verify(svc.drawerRect.y + svc.drawerRect.height <= 1068 - 300 - 16);
        verify(svc.drawerRect.height < fullH);
        const oskMoves = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "moveResizeFloating" && c.args.address === "0x801";
        });
        verify(oskMoves.length >= 1);
        compare(oskMoves[oskMoves.length - 1].args.height, svc.drawerRect.height);

        // Hardware keyboard suppresses OSK inset.
        Profile.hardwareInputAttached = true;
        compare(svc.oskInsetPx, 0);
        Profile.hardwareInputAttached = false;
        compare(svc.oskInsetPx, 300);

        // Hiding OSK restores full drawer height smoothly.
        mockOsk.effectiveFocused = false;
        compare(svc.oskInsetPx, 0);
        compare(svc.drawerRect.height, fullH);

        // Native futaba oskVisible drives inset even when effectiveFocused is false.
        mockOsk.oskVisible = true;
        compare(svc.oskInsetPx, 300);
        verify(svc.drawerRect.height < fullH);
        Profile.hardwareInputAttached = true;
        compare(svc.oskInsetPx, 0);
        Profile.hardwareInputAttached = false;
        compare(svc.oskInsetPx, 300);
        mockOsk.oskVisible = false;
        compare(svc.oskInsetPx, 0);
        compare(svc.drawerRect.height, fullH);
    }
}
