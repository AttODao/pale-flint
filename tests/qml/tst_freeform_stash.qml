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
        svc.reset();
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
    }
}
