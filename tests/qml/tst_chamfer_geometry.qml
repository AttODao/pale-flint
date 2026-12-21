import QtQuick
import QtTest
import "../../shell/core/ChamferGeometry.js" as ChamferGeometry

TestCase {
    name: "ChamferGeometryTests"

    function test_chamferPoints_cornersAndClamping() {
        // Default: all four corners chamfered
        const all = ChamferGeometry.chamferPoints(100, 40, { size: 6 });
        compare(all.length, 8);
        compare(all[0], { x: 0, y: 6 });
        compare(all[1], { x: 6, y: 0 });
        compare(all[2], { x: 94, y: 0 });
        compare(all[3], { x: 100, y: 6 });
        compare(all[4], { x: 100, y: 34 });
        compare(all[5], { x: 94, y: 40 });
        compare(all[6], { x: 6, y: 40 });
        compare(all[7], { x: 0, y: 34 });

        // Single corner flag (top-right only)
        const trOnly = ChamferGeometry.chamferPoints(80, 30, {
            size: 5,
            chamferTL: false,
            chamferTR: true,
            chamferBL: false,
            chamferBR: false
        });
        compare(trOnly.length, 5);
        compare(trOnly[0], { x: 0, y: 0 });
        compare(trOnly[1], { x: 75, y: 0 });
        compare(trOnly[2], { x: 80, y: 5 });
        compare(trOnly[3], { x: 80, y: 30 });
        compare(trOnly[4], { x: 0, y: 30 });

        // All false -> sharp rectangle
        const sharp = ChamferGeometry.chamferPoints(50, 20, {
            size: 8,
            chamferTL: false,
            chamferTR: false,
            chamferBL: false,
            chamferBR: false
        });
        compare(sharp.length, 4);

        // Clamp when size > min(w, h) / 2
        compare(ChamferGeometry.clampChamfer(40, 100, 30), 15);
        const clamped = ChamferGeometry.chamferPoints(30, 30, { size: 40 });
        compare(clamped.length, 4);
        compare(clamped[0], { x: 0, y: 15 });
        compare(clamped[1], { x: 15, y: 0 });
        compare(clamped[2], { x: 30, y: 15 });
        compare(clamped[3], { x: 15, y: 30 });

        // Degenerate dimensions
        compare(ChamferGeometry.chamferPoints(0, 20, { size: 6 }).length, 0);
        compare(ChamferGeometry.chamferPoints(20, -5, { size: 6 }).length, 0);
    }

    function test_insetPoints_parallelOffsetAndDegenerate() {
        const inner = ChamferGeometry.insetPoints(100, 40, 3, {
            size: 10,
            chamferTL: true,
            chamferTR: true,
            chamferBL: true,
            chamferBR: true
        });
        compare(inner.length, 8);
        fuzzyCompare(inner[0].x, 3, 0.001);
        fuzzyCompare(inner[1].y, 3, 0.001);
        const expectedInnerC = 10 - 3 * (Math.SQRT2 - 1);
        fuzzyCompare(inner[0].y, 3 + expectedInnerC, 0.001);
        fuzzyCompare(inner[1].x, 3 + expectedInnerC, 0.001);
        fuzzyCompare(inner[4].x, 97, 0.001);
        fuzzyCompare(inner[5].y, 37, 0.001);

        // Inset consuming entire box collapses cleanly
        compare(ChamferGeometry.insetPoints(10, 10, 5, { size: 4 }).length, 0);
        compare(ChamferGeometry.insetPoints(10, 10, 8, { size: 4 }).length, 0);
    }

    function test_cornerNotchPoints() {
        const defNotch = ChamferGeometry.cornerNotchPoints(100, 40, 6);
        compare(defNotch.length, 3);
        compare(defNotch[0], { x: 94, y: 0 });
        compare(defNotch[1], { x: 100, y: 0 });
        compare(defNotch[2], { x: 100, y: 6 });

        const small = ChamferGeometry.cornerNotchPoints(100, 40, 6, 4);
        compare(small[0], { x: 96, y: 0 });
        compare(small[2], { x: 100, y: 4 });

        // Clamped to chamferSize when larger
        const clamped = ChamferGeometry.cornerNotchPoints(100, 40, 6, 20);
        compare(clamped[0], { x: 94, y: 0 });
        compare(clamped[2], { x: 100, y: 6 });

        compare(ChamferGeometry.cornerNotchPoints(0, 40, 6, 4).length, 0);
        compare(ChamferGeometry.cornerNotchPoints(100, 40, 6, 0).length, 0);
    }

    function test_openBorderSegments_openBottomAndTopGaps() {
        // Active folder tab: openBottom = true, TL/TR chamfered
        const tabSegs = ChamferGeometry.openBorderSegments(120, 50, {
            size: 6,
            chamferTL: true,
            chamferTR: true,
            chamferBL: false,
            chamferBR: false,
            openBottom: true
        });
        compare(tabSegs.length, 1);
        compare(tabSegs[0][0], { x: 0, y: 50 });
        compare(tabSegs[0][1], { x: 0, y: 6 });
        compare(tabSegs[0][2], { x: 6, y: 0 });
        compare(tabSegs[0][3], { x: 114, y: 0 });
        compare(tabSegs[0][4], { x: 120, y: 6 });
        compare(tabSegs[0][5], { x: 120, y: 50 });

        // Drawer frame with left-aligned tab gap [0, 120]
        const leftGap = ChamferGeometry.openBorderSegments(600, 400, {
            size: 10,
            chamferTL: false,
            chamferTR: true,
            chamferBL: true,
            chamferBR: true,
            openBottom: false,
            topGapStart: 0,
            topGapEnd: 120
        });
        compare(leftGap.length, 2);
        compare(leftGap[0][0], { x: 0, y: 390 });
        compare(leftGap[0][1], { x: 0, y: 0 });
        compare(leftGap[1][0], { x: 120, y: 0 });
        compare(leftGap[1][1], { x: 590, y: 0 });
        compare(leftGap[1][leftGap[1].length - 1], { x: 0, y: 390 });

        // Drawer frame with middle tab gap [120, 240]
        const midGap = ChamferGeometry.openBorderSegments(600, 400, {
            size: 10,
            chamferTL: true,
            chamferTR: true,
            chamferBL: true,
            chamferBR: true,
            topGapStart: 120,
            topGapEnd: 240
        });
        compare(midGap.length, 2);
        compare(midGap[0][midGap[0].length - 1], { x: 120, y: 0 });
        compare(midGap[1][0], { x: 240, y: 0 });

        const svg = ChamferGeometry.segmentsToSvgPath(midGap);
        verify(svg.indexOf("M ") === 0);
        verify(svg.indexOf("M 240 0") > 0);

        // Disabled gap (-1) produces a single closed loop segment
        const closed = ChamferGeometry.openBorderSegments(100, 40, {
            size: 6,
            topGapStart: -1,
            topGapEnd: -1
        });
        compare(closed.length, 1);
        compare(closed[0][0], closed[0][closed[0].length - 1]);
    }

    function test_sparklinePoints_handlesVariantListSlicingAndFlat() {
        compare(ChamferGeometry.sparklinePoints([], 44, 16, 24).length, 0);
        compare(ChamferGeometry.sparklinePoints([NaN, Infinity], 44, 16, 24).length, 0);

        const single = ChamferGeometry.sparklinePoints([42], 44, 16, 24);
        compare(single.length, 1);
        compare(single[0].x, 0);
        compare(single[0].y, 8);

        const flat = ChamferGeometry.sparklinePoints([10, 10, 10], 40, 20, 24);
        compare(flat.length, 3);
        compare(flat[0].y, 10);
        compare(flat[2].x, 40);

        // QVariantList-like object
        const variantLike = { 0: 0, 1: 50, 2: 100, length: 3 };
        const pts = ChamferGeometry.sparklinePoints(variantLike, 40, 20, 24);
        compare(pts.length, 3);
        compare(pts[0], { x: 0, y: 20 });
        compare(pts[1], { x: 20, y: 10 });
        compare(pts[2], { x: 40, y: 0 });

        // Truncates to last maxSamples entries
        const many = [];
        for (let i = 0; i < 40; i++) many.push(i);
        const sliced = ChamferGeometry.sparklinePoints(many, 100, 20, 24);
        compare(sliced.length, 24);
        compare(sliced[0], { x: 0, y: 20 });
        compare(sliced[23], { x: 100, y: 0 });
    }

    function test_segmentRects_countsGapsAndClamping() {
        const empty = ChamferGeometry.segmentRects(5, -0.5, 58, 6, 2);
        compare(empty.length, 5);
        for (let i = 0; i < 5; i++) {
            compare(empty[i].filled, false);
            fuzzyCompare(empty[i].width, 10, 0.001);
        }

        const mid = ChamferGeometry.segmentRects(5, 0.6, 58, 6, 2);
        compare(mid[0].filled, true);
        compare(mid[1].filled, true);
        compare(mid[2].filled, true);
        compare(mid[3].filled, false);
        compare(mid[4].filled, false);
        fuzzyCompare(mid[1].x, 12, 0.001);
        fuzzyCompare(mid[4].x + mid[4].width, 58, 0.001);

        const full = ChamferGeometry.segmentRects(5, 1.5, 58, 6, 2);
        for (let j = 0; j < 5; j++) {
            compare(full[j].filled, true);
        }
    }
}
