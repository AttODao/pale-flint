import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/FreeformStashModel.js" as Stash

TestCase {
    id: tc
    name: "FreeformStash"

    TabletWindowService {
        id: svc
    }

    QtObject {
        id: mockOsk
        property bool effectiveFocused: false
        property bool oskVisible: false
    }

    SignalSpy {
        id: previewSpy
        target: svc
        signalName: "snapPreviewRequested"
    }

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                displayMode: "windowed",
                navBarMode: "buttons",
                freeform: {
                    snapMargin: 16,
                    stashEdge: "right"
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
                { address: "0x701", appId: "footclient", title: "Foot", floating: true, fullscreen: false, workspaceId: 1, focused: true, width: 640, height: 420 }
            ]
        });
        svc.oskAutoService = null;
        mockOsk.effectiveFocused = false;
        svc.reset();
        previewSpy.clear();
    }

    function test_four_corner_rects_respect_top_bar_and_52px_navbar() {
        const vw = 1600;
        const vh = 1068;
        const topH = 40;
        const navH = 52;
        const margin = 16;

        const corners = Stash.CORNERS;
        compare(corners.length, 4);
        for (let i = 0; i < corners.length; i++) {
            const r = Stash.computeCornerRect(corners[i], vw, vh, topH, navH, 600, 400, margin);
            verify(r.x >= margin);
            verify(r.x + r.width <= vw - margin);
            verify(r.y >= topH + margin);
            verify(r.y + r.height <= vh - navH - margin);
        }

        const tr = Stash.computeCornerRect("tr", vw, vh, topH, navH, 600, 400, margin);
        compare(tr.x, vw - margin - 600);
        compare(tr.y, topH + margin);

        const br = Stash.computeCornerRect("br", vw, vh, topH, navH, 600, 400, margin);
        compare(br.x, vw - margin - 600);
        compare(br.y, vh - navH - margin - 400);

        const bl = Stash.computeCornerRect("bl", vw, vh, topH, navH, 600, 400, margin);
        compare(bl.x, margin);
        compare(bl.y, vh - navH - margin - 400);

        const tl = Stash.computeCornerRect("tl", vw, vh, topH, navH, 600, 400, margin);
        compare(tl.x, margin);
        compare(tl.y, topH + margin);
    }

    function test_corner_cycle_and_service_snap() {
        compare(Stash.nextCorner(""), "top-right");
        compare(Stash.nextCorner("top-right"), "bottom-right");
        compare(Stash.nextCorner("bottom-right"), "bottom-left");
        compare(Stash.nextCorner("bottom-left"), "top-left");
        compare(Stash.nextCorner("top-left"), "top-right");

        const r1 = svc.snapCorner("0x701", "next");
        compare(r1.corner, "top-right");
        verify(r1.y >= Profile.barHeight + 16);
        verify(r1.y + r1.height <= 1068 - Profile.navBarHeight - 16);

        const r2 = svc.snapCorner("0x701", "next");
        compare(r2.corner, "bottom-right");
        verify(r2.y + r2.height <= 1068 - 52 - 16);
    }

    function test_stash_and_unstash_floating_window() {
        compare(svc.stashedCount, 0);
        verify(svc.stashWindow("0x701"));
        compare(svc.stashedCount, 1);
        compare(svc.stashedWindows[0].address, "0x701");
        compare(svc.stashedWindows[0].edge, "right");

        const stashCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "stashFloating"; });
        compare(stashCmds.length, 1);
        compare(stashCmds[0].args.stash, true);

        verify(svc.unstashWindow(""));
        compare(svc.stashedCount, 0);
        const stashCmds2 = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "stashFloating"; });
        compare(stashCmds2.length, 2);
        compare(stashCmds2[1].args.stash, false);
        compare(stashCmds2[1].args.workspaceId, 1);
    }

    function test_freeformStashTabMineralSurface() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/FreeformStashTab.qml"), false);
        xhr.send();
        const src = String(xhr.responseText || "");
        verify(src.length > 0);
        verify(src.indexOf("ChamferSurface {") >= 0);
        verify(src.indexOf("Theme.sparkAmber") >= 0);
        verify(src.indexOf("width: Theme.sparkLineWidth") >= 0);
        verify(src.indexOf("radiusPill") < 0);
        verify(src.indexOf("DragHandler {") >= 0);
        verify(src.indexOf("Stash.isInwardUnstashSwipe(") >= 0);
    }

    function test_default_freeform_rect_and_auto_resize_on_toggle() {
        const topH = Profile.barHeight;
        compare(topH, 44);
        const rect = Stash.computeDefaultFreeformRect(1600, 1068, topH, 52, 16);
        const availW = 1600 - 32;
        const availH = 1068 - topH - 52 - 32;
        compare(rect.width, Math.round(availW * 0.62));
        compare(rect.height, Math.round(availH * 0.68));
        compare(rect.x, Math.round(16 + (availW - rect.width) / 2));
        compare(rect.y, Math.round(topH + 16 + (availH - rect.height) / 2));

        // >= 85% / maximized / unknown size trigger default Freeform rect; small floating does not.
        verify(Stash.shouldApplyDefaultFreeformRect(1560, 960, 1600, 1000, false));
        verify(Stash.shouldApplyDefaultFreeformRect(0, 0, 1600, 1000, false));
        verify(Stash.shouldApplyDefaultFreeformRect(640, 420, 1600, 1000, true));
        verify(!Stash.shouldApplyDefaultFreeformRect(640, 420, 1600, 1000, false));

        // Toggling Freeform from a >= 85% maximized window resizes to centered ~62% x 68% and flashes preview.
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 1 }],
            workspaces: [{ id: 1, name: "Main", active: true }],
            toplevels: [
                { address: "0x702", appId: "floorp", title: "Floorp", floating: false, maximized: true, fullscreen: true, workspaceId: 1, focused: true, width: 1580, height: 970 }
            ]
        });
        CompositorAdapter.impl.commandLog = [];
        previewSpy.clear();
        verify(svc.toggleFreeform("0x702"));
        compare(svc.windowModeFor("0x702"), "freeform");
        const resizeCmds = CompositorAdapter.impl.commandLog.filter(function(c) { return c.command === "moveResizeFloating"; });
        compare(resizeCmds.length, 1);
        compare(resizeCmds[0].args.address, "0x702");
        compare(resizeCmds[0].args.width, rect.width);
        compare(resizeCmds[0].args.height, rect.height);
        compare(resizeCmds[0].args.x, rect.x);
        compare(resizeCmds[0].args.y, rect.y);
        compare(previewSpy.count, 1);
        compare(previewSpy.signalArguments[0][0], "freeform");
    }

    function test_portrait_rotation_relayouts_corner_snapped_windows() {
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 1 }],
            workspaces: [{ id: 1, name: "Main", active: true }],
            toplevels: [
                { address: "0x703", appId: "footclient", title: "Foot", floating: true, fullscreen: false, workspaceId: 1, focused: true, width: 1200, height: 420 }
            ]
        });
        const landRect = svc.snapCorner("0x703", "top-right");
        compare(landRect.x, 1600 - 16 - 1200);

        CompositorAdapter.impl.commandLog = [];
        Profile.isPortrait = true;
        const moves = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "moveResizeFloating" && c.args.address === "0x703";
        });
        verify(moves.length >= 1);
        const portMove = moves[moves.length - 1].args;
        verify(portMove.x >= 16);
        verify(portMove.x + portMove.width <= 1068 - 16);
        verify(portMove.y >= Profile.barHeight + 16);
        verify(portMove.y + portMove.height <= 1600 - Profile.navBarHeight - 16);
    }

    function test_inward_swipe_unstash_and_drag_handle_invariants() {
        // Right edge: inward swipe is negative dx <= -28.
        verify(Stash.isInwardUnstashSwipe(-28, false));
        verify(Stash.isInwardUnstashSwipe(-45, false));
        verify(!Stash.isInwardUnstashSwipe(-27, false));
        verify(!Stash.isInwardUnstashSwipe(40, false));

        // Left edge: inward swipe is positive dx >= 28.
        verify(Stash.isInwardUnstashSwipe(28, true));
        verify(Stash.isInwardUnstashSwipe(45, true));
        verify(!Stash.isInwardUnstashSwipe(27, true));
        verify(!Stash.isInwardUnstashSwipe(-40, true));

        // Edge-drop stash threshold <= 40px from screen edge.
        compare(Stash.classifyEdgeStashDrop(30, 1600), "left");
        compare(Stash.classifyEdgeStashDrop(1560, 1600), "right");
        compare(Stash.classifyEdgeStashDrop(800, 1600), "");

        // Drag handle stays clamped inside usable viewport.
        const handleGeom = Stash.computeDragHandleGeometry(500, 12, 400, 1600, 1068, 40, 52);
        verify(handleGeom.y >= 48);
        verify(handleGeom.x >= 8 && handleGeom.x + handleGeom.width <= 1600 - 8);

        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/FreeformDragHandle.qml"), false);
        xhr.send();
        const handleSrc = String(xhr.responseText || "");
        verify(handleSrc.length > 0);
        verify(handleSrc.indexOf("pale-flint-freeform-drag-handle") >= 0);
        verify(handleSrc.indexOf("ChamferSurface {") >= 0);
        verify(handleSrc.indexOf("Theme.sparkAmber") >= 0);
        verify(handleSrc.indexOf("DragHandler {") >= 0);
        verify(handleSrc.indexOf("tabletWindowService.stashWindow(") >= 0);
        verify(handleSrc.indexOf("legacyFreeformHeader") >= 0);
        verify(handleSrc.indexOf("radiusPill") < 0);
        verify(handleSrc.indexOf("Array.isArray(") < 0);
        verify(!/font\.pixelSize:\s*[0-9]+\.[0-9]+/.test(handleSrc));
    }

    function test_osk_inset_lifts_bottom_corners_and_restores() {
        const blOpen = Stash.computeCornerRect("bottom-left", 1600, 1068, 40, 52, 600, 400, 16, 0);
        const brOsk = Stash.computeCornerRect("bottom-right", 1600, 1068, 40, 52, 600, 400, 16, 300);
        const blOsk = Stash.computeCornerRect("bottom-left", 1600, 1068, 40, 52, 600, 400, 16, 300);
        compare(blOpen.y + blOpen.height, 1068 - 52 - 16);
        verify(blOsk.y + blOsk.height <= 1068 - 300 - 16);
        verify(brOsk.y + brOsk.height <= 1068 - 300 - 16);
        verify(blOsk.y < blOpen.y);
        compare(blOsk.height, 400);

        // Tall corner window clamps above OSK and restores original height via service.
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 1 }],
            workspaces: [{ id: 1, name: "Main", active: true }],
            toplevels: [
                { address: "0x704", appId: "footclient", title: "Foot", floating: true, fullscreen: false, workspaceId: 1, focused: true, width: 600, height: 800 }
            ]
        });
        svc.oskAutoService = mockOsk;
        const initialRect = svc.snapCorner("0x704", "bottom-right");
        compare(initialRect.height, 800);
        const initialY = initialRect.y;

        CompositorAdapter.impl.commandLog = [];
        mockOsk.effectiveFocused = true;
        compare(svc.oskInsetPx, 300);
        const liftMoves = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "moveResizeFloating" && c.args.address === "0x704";
        });
        verify(liftMoves.length >= 1);
        const lifted = liftMoves[liftMoves.length - 1].args;
        verify(lifted.y + lifted.height <= 1068 - 300 - 16);
        verify(lifted.height < 800);

        // Hardware keyboard suppresses OSK avoidance immediately.
        CompositorAdapter.impl.commandLog = [];
        Profile.hardwareInputAttached = true;
        compare(svc.oskInsetPx, 0);
        const hwMoves = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "moveResizeFloating" && c.args.address === "0x704";
        });
        verify(hwMoves.length >= 1);
        compare(hwMoves[hwMoves.length - 1].args.height, 800);
        compare(hwMoves[hwMoves.length - 1].args.y, initialY);

        Profile.hardwareInputAttached = false;
        mockOsk.effectiveFocused = false;

        // Native futaba oskVisible drives inset even when effectiveFocused is false.
        mockOsk.oskVisible = true;
        compare(svc.oskInsetPx, 300);
        Profile.hardwareInputAttached = true;
        compare(svc.oskInsetPx, 0);
        Profile.hardwareInputAttached = false;
        compare(svc.oskInsetPx, 300);
        mockOsk.oskVisible = false;
        compare(svc.oskInsetPx, 0);
    }

    function test_configReloaded_resyncs_tablet_layout_style() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "fullscreen", navBarMode: "gestures" }
        });
        CompositorAdapter.impl.tabletGaplessStyle = false;
        CompositorAdapter.impl.commandLog = [];
        CompositorAdapter.impl.configReloaded();
        const styleCmds = CompositorAdapter.impl.commandLog.filter(function(c) {
            return c.command === "setTabletGaplessStyle";
        });
        compare(styleCmds.length, 1);
        compare(styleCmds[0].args.gapless, true);
    }
}
