import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/DockDragModel.js" as DockDrag
import "../../shell/compositor"
import "../../shell/services"

TestCase {
    id: testCase
    name: "DockDragTests"

    TabletWindowService {
        id: tabletWinSvc
    }

    SlideOverService {
        id: slideOverSvc
        tabletWindowService: tabletWinSvc
    }

    AppRegistry {
        id: appReg
        tabletWindowService: tabletWinSvc
        slideOverService: slideOverSvc
    }

    function _readRelativeFile(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function init() {
        Config.resetToDefaults();
        CompositorAdapter.selectBackend("mock");
        tabletWinSvc.reset();
        slideOverSvc.reset();
    }

    function test_activationThreshold() {
        compare(DockDrag.DRAG_ACTIVATE_UP_PX, 28);
        compare(DockDrag.shouldActivateDrag(0, -27), false);
        compare(DockDrag.shouldActivateDrag(0, -28), true);
        compare(DockDrag.shouldActivateDrag(40, -32), true);
        compare(DockDrag.shouldActivateDrag(0, 20), false);
        compare(DockDrag.shouldActivateDrag(0, NaN), false);
    }

    function test_classifyDropZoneLandscape() {
        const w = 1600;
        const h = 1068;
        const band = 102;
        // Near dock band + 36px buffer cancels.
        compare(DockDrag.classifyDropZone(100, h - band - 36, w, h, band, false), "cancel");
        compare(DockDrag.classifyDropZone(800, h - 10, w, h, band, false), "cancel");

        compare(DockDrag.classifyDropZone(100, 400, w, h, band, false), "split-left");
        compare(DockDrag.classifyDropZone(351, 400, w, h, band, false), "split-left");
        compare(DockDrag.classifyDropZone(352, 400, w, h, band, false), "slideover-left");
        compare(DockDrag.classifyDropZone(559, 400, w, h, band, false), "slideover-left");
        compare(DockDrag.classifyDropZone(560, 400, w, h, band, false), "maximize");
        compare(DockDrag.classifyDropZone(800, 400, w, h, band, false), "maximize");
        compare(DockDrag.classifyDropZone(1040, 400, w, h, band, false), "maximize");
        compare(DockDrag.classifyDropZone(1041, 400, w, h, band, false), "slideover-right");
        compare(DockDrag.classifyDropZone(1248, 400, w, h, band, false), "slideover-right");
        compare(DockDrag.classifyDropZone(1249, 400, w, h, band, false), "split-right");
    }

    function test_classifyDropZonePortrait() {
        const w = 1068;
        const h = 1600;
        const band = 102;
        compare(DockDrag.classifyDropZone(500, h - band - 36, w, h, band, true), "cancel");
        compare(DockDrag.classifyDropZone(500, 200, w, h, band, true), "split-top");
        compare(DockDrag.classifyDropZone(500, 559, w, h, band, true), "split-top");
        compare(DockDrag.classifyDropZone(200, 750, w, h, band, true), "slideover-left");
        compare(DockDrag.classifyDropZone(534, 750, w, h, band, true), "maximize");
        compare(DockDrag.classifyDropZone(900, 750, w, h, band, true), "slideover-right");
        compare(DockDrag.classifyDropZone(500, 1041, w, h, band, true), "split-bottom");
    }

    function test_computeDropZoneGuides() {
        const landGuides = DockDrag.computeDropZoneGuides(1600, 1068, 102, false, 12);
        compare(landGuides.length, 5);
        compare(landGuides.map(function(g) { return g.zone; }), ["split-left", "slideover-left", "maximize", "slideover-right", "split-right"]);
        compare(landGuides.map(function(g) { return g.label; }), ["SPLIT LEFT", "SLIDE OVER", "FULL SCREEN", "SLIDE OVER", "SPLIT RIGHT"]);
        for (let i = 0; i < landGuides.length; i++) {
            verify(landGuides[i].width >= 40);
            verify(landGuides[i].height >= 80);
            verify(landGuides[i].y + landGuides[i].height <= 1068 - 102 - 36);
        }

        const portGuides = DockDrag.computeDropZoneGuides(1068, 1600, 102, true, 12);
        compare(portGuides.length, 5);
        compare(portGuides.map(function(g) { return g.zone; }), ["split-top", "slideover-left", "maximize", "slideover-right", "split-bottom"]);
        compare(portGuides[2].label, "FULL SCREEN");
        for (let j = 0; j < portGuides.length; j++) {
            verify(portGuides[j].width >= 40);
            verify(portGuides[j].height >= 40);
            verify(portGuides[j].x + portGuides[j].width <= 1068 - 12);
        }
    }

    function test_appRegistrySecondarySplitAndSlideOverEdgeIntents() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { displayMode: "fullscreen" }
        });
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, focused: true, activeWorkspaceId: 1 }],
            workspaces: [{ id: 1, name: "1", active: true }],
            toplevels: [
                { address: "0xpri", className: "floorp", title: "Floorp", workspaceId: 1, focused: true },
                { address: "0xsec", className: "foot", title: "Foot", workspaceId: 1, focused: false }
            ]
        });

        appReg._applyWindowIntent("split-secondary", "0xsec", "0xpri");
        verify(tabletWinSvc.isSplitActive);
        compare(tabletWinSvc.splitPair.primary, "0xpri");
        compare(tabletWinSvc.splitPair.secondary, "0xsec");

        appReg._applyWindowIntent("slideover-left", "0xsec", "0xpri");
        compare(slideOverSvc.edge, "left");
        compare(slideOverSvc.activeAddress, "0xsec");

        appReg._applyWindowIntent("slideover-right", "0xsec", "0xpri");
        compare(slideOverSvc.edge, "right");
        compare(slideOverSvc.activeAddress, "0xsec");
    }

    function test_dockQmlDragInvariants() {
        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        verify(dockSrc.length > 0);
        verify(dockSrc.indexOf("DockDragModel.js") >= 0);
        verify(dockSrc.indexOf("signal dockDragZoneChanged(string zone)") >= 0);
        verify(dockSrc.indexOf("signal dockDragEnded()") >= 0);
        verify(dockSrc.indexOf("pale-flint-dock-drag-ghost") >= 0);
        verify(dockSrc.indexOf("mask: Region {}") >= 0);
        verify(dockSrc.indexOf("dragThreshold: 12") >= 0);
        verify(dockSrc.indexOf("pressAndHoldInterval: 350") >= 0);
        verify(dockSrc.indexOf('zone === "maximize"') >= 0);
        verify(dockSrc.indexOf("root._resetReorderState();") >= 0);
        verify(dockSrc.indexOf("DockDragModel.shouldActivateDrag(") >= 0);
        verify(dockSrc.indexOf("DockDragModel.classifyDropZone(") >= 0);
        verify(dockSrc.indexOf("slideOverService.setEdge(targetEdge)") >= 0);
        verify(dockSrc.indexOf("DockReorderModel.js") >= 0);
        verify(dockSrc.indexOf("DockReorderModel.REORDER_HOLD_MS") >= 0);
        verify(dockSrc.indexOf("DockReorderModel.classifyDockGesture(") >= 0);
        verify(dockSrc.indexOf("ctrl.reorderPinned(") >= 0);
        verify(dockSrc.indexOf("dockReorderDropBar") >= 0);
        verify(dockSrc.indexOf("dockReorderLiftedTile") >= 0);
        verify(dockSrc.indexOf("Array.isArray(") < 0);

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("snapPreviewOverlay.showZone(zone, 0.5, true, true)") >= 0);
    }
}
