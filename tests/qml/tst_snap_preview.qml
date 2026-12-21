import QtQuick
import QtTest
import "../../shell/core/SnapPreviewModel.js" as SnapPreview

TestCase {
    name: "SnapPreview"

    function test_normalize_and_labels() {
        compare(SnapPreview.normalizeZone("left"), "left");
        compare(SnapPreview.normalizeZone("TL"), "top-left");
        compare(SnapPreview.normalizeZone("tr"), "top-right");
        compare(SnapPreview.normalizeZone("bl"), "bottom-left");
        compare(SnapPreview.normalizeZone("br"), "bottom-right");
        compare(SnapPreview.normalizeZone("max"), "maximize");
        compare(SnapPreview.normalizeZone("fullscreen"), "maximize");
        compare(SnapPreview.normalizeZone("slideover-right"), "slideover-right");
        compare(SnapPreview.normalizeZone("invalid-zone"), "");
        compare(SnapPreview.zoneLabel("left"), "Split Left");
        compare(SnapPreview.zoneLabel("slideover-left"), "Slide Over Left");
        compare(SnapPreview.zoneLabel("unknown"), "");
        compare(SnapPreview.computeZoneRect("unknown", 1600, 1068, 40, 52, {}), null);
    }

    function test_all_zones_strictly_bounded_by_40px_topbar_and_52px_navbar() {
        const vw = 1600;
        const vh = 1068;
        const topH = 40;
        const navH = 52;
        const margin = 12;

        const zones = SnapPreview.VALID_ZONES;
        verify(zones.length >= 11);

        for (let i = 0; i < zones.length; i++) {
            const r = SnapPreview.computeZoneRect(zones[i], vw, vh, topH, navH, {
                margin: margin,
                splitRatio: 0.5
            });
            verify(r !== null);
            compare(r.zone, zones[i]);
            verify(r.label.length > 0);
            verify(r.x >= margin);
            verify(r.y >= topH + margin);
            verify(r.x + r.width <= vw - margin);
            verify(r.y + r.height <= vh - navH - margin);
            verify(r.width >= 60);
            verify(r.height >= 60);
        }
    }

    function test_split_ratios_and_clamping() {
        const left50 = SnapPreview.computeZoneRect("left", 1600, 1068, 40, 52, { splitRatio: 0.5, margin: 12 });
        const right50 = SnapPreview.computeZoneRect("right", 1600, 1068, 40, 52, { splitRatio: 0.5, margin: 12 });
        verify(left50.x + left50.width < right50.x);

        const left70 = SnapPreview.computeZoneRect("left", 1600, 1068, 40, 52, { splitRatio: 0.7, margin: 12 });
        const right70 = SnapPreview.computeZoneRect("right", 1600, 1068, 40, 52, { splitRatio: 0.7, margin: 12 });
        verify(left70.width > left50.width);
        verify(right70.width < right50.width);
        verify(left70.x + left70.width < right70.x);

        // Extreme ratios should clamp cleanly inside [0.2, 0.8]
        const leftExtreme = SnapPreview.computeZoneRect("left", 1600, 1068, 40, 52, { splitRatio: 0.05, margin: 12 });
        const leftMin = SnapPreview.computeZoneRect("left", 1600, 1068, 40, 52, { splitRatio: 0.2, margin: 12 });
        compare(leftExtreme.width, leftMin.width);
    }

    function test_slideover_zones() {
        const soL = SnapPreview.computeZoneRect("slideover-left", 1600, 1068, 40, 52, { margin: 12 });
        const soR = SnapPreview.computeZoneRect("slideover-right", 1600, 1068, 40, 52, { margin: 12 });
        compare(soL.x, 12);
        compare(soL.width, 440);
        compare(soR.x, 1600 - 12 - 440);
        compare(soR.width, 440);
        compare(soL.y, 40 + 12);
        compare(soL.y + soL.height, 1068 - 52 - 12);
    }

    function test_splitAliasesAndPortraitRatios() {
        compare(SnapPreview.normalizeZone("split-left"), "left");
        compare(SnapPreview.normalizeZone("split-right"), "right");
        compare(SnapPreview.normalizeZone("split-top"), "top");
        compare(SnapPreview.normalizeZone("split-bottom"), "bottom");
        compare(SnapPreview.normalizeZone("maximize-primary"), "maximize");
        compare(SnapPreview.normalizeZone("maximize-secondary"), "maximize");

        const top33 = SnapPreview.computeZoneRect("split-top", 1068, 1600, 28, 0, { splitRatio: 0.33, margin: 12 });
        const bot33 = SnapPreview.computeZoneRect("split-bottom", 1068, 1600, 28, 0, { splitRatio: 0.33, margin: 12 });
        const top67 = SnapPreview.computeZoneRect("split-top", 1068, 1600, 28, 0, { splitRatio: 0.67, margin: 12 });
        compare(top33.zone, "top");
        compare(bot33.zone, "bottom");
        verify(top33.height < top67.height);
        verify(top33.y + top33.height < bot33.y);

        const maxPri = SnapPreview.computeZoneRect("maximize-primary", 1600, 1068, 28, 0, { margin: 12 });
        compare(maxPri.zone, "maximize");
        compare(maxPri.label, "Maximize");

        const ff = SnapPreview.computeZoneRect("freeform", 1600, 1068, 40, 52, { margin: 16 });
        compare(ff.zone, "freeform");
        compare(ff.label, "Freeform");
        compare(ff.width, Math.round((1600 - 32) * 0.62));
        compare(ff.height, Math.round((1068 - 40 - 52 - 32) * 0.68));
    }

    function test_snapPreviewOverlayMineralSurface() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/SnapPreviewOverlay.qml"), false);
        xhr.send();
        const src = String(xhr.responseText || "");
        verify(src.length > 0);
        verify(src.indexOf("ChamferSurface {") >= 0);
        verify(src.indexOf("borderColor: Theme.sparkAmber") >= 0);
        verify(src.indexOf("borderWidth: Theme.borderWidth") >= 0);
        verify(src.indexOf("InlayBadge {") >= 0);
        verify(src.indexOf("DockDragModel.computeDropZoneGuides(") >= 0);
        verify(src.indexOf("showDropGuides") >= 0);
        verify(src.indexOf("snapGuide_") >= 0);
        verify(src.indexOf("function showZone(zone, ratio, persistent, showGuides)") >= 0);
        verify(src.indexOf("property int topBarInset: 0") >= 0);
        verify(src.indexOf("property int navBarInset: 0") >= 0);
        verify(src.indexOf("root.topBarInset,") >= 0);
        verify(src.indexOf("root.navBarInset,") >= 0);
        verify(src.indexOf("radiusPill") < 0);
    }
}
