import QtQuick
import QtTest
import "../../shell/core/RecentsLayoutModel.js" as RecentsLayoutModel

TestCase {
    id: tc
    name: "RecentsLayoutTests"

    function test_landscape_grid_metrics() {
        // 0 windows: valid card dimensions, zero grid extent
        const m0 = RecentsLayoutModel.computeGridMetrics(1528, 884, 0, false);
        compare(m0.columns, 1);
        compare(m0.gridWidth, 0);
        compare(m0.gridHeight, 0);
        verify(m0.cardWidth > 0 && m0.cardHeight > 0);

        // 1 window: generous single card ~52% clamped 460..680
        const m1 = RecentsLayoutModel.computeGridMetrics(1528, 884, 1, false);
        compare(m1.columns, 1);
        verify(m1.cardWidth >= 460 && m1.cardWidth <= 680);
        compare(m1.gridWidth, m1.cardWidth);
        compare(m1.gridHeight, m1.cardHeight);
        verify(m1.cardHeight <= 884);
        verify(m1.cardHeight > RecentsLayoutModel.HEADER_OVERHEAD);

        // 2 windows: balanced 2-column layout clamped 360..540
        const m2 = RecentsLayoutModel.computeGridMetrics(1528, 884, 2, false);
        compare(m2.columns, 2);
        verify(m2.cardWidth >= 360 && m2.cardWidth <= 540);
        compare(m2.gridWidth, 2 * m2.cardWidth + m2.spacingX);
        compare(m2.gridHeight, m2.cardHeight);
        verify(m2.gridWidth <= 1528);

        // 3 windows: 3 columns on wide landscape
        const m3 = RecentsLayoutModel.computeGridMetrics(1528, 884, 3, false);
        compare(m3.columns, 3);
        compare(m3.gridWidth, 3 * m3.cardWidth + 2 * m3.spacingX);
        compare(m3.gridHeight, m3.cardHeight);
        verify(m3.gridWidth <= 1528);

        // 6 windows: 3x2 grid fits cleanly inside 884px height
        const m6 = RecentsLayoutModel.computeGridMetrics(1528, 884, 6, false);
        compare(m6.columns, 3);
        compare(m6.gridWidth, 3 * m6.cardWidth + 2 * m6.spacingX);
        compare(m6.gridHeight, 2 * m6.cardHeight + m6.spacingY);
        verify(m6.gridWidth <= 1528);
        verify(m6.gridHeight <= 884);

        // Narrow landscape (< 1040) with 3 windows falls back to 2 columns
        const mNarrow = RecentsLayoutModel.computeGridMetrics(960, 600, 3, false);
        compare(mNarrow.columns, 2);
        verify(mNarrow.gridWidth <= 960);
        compare(mNarrow.gridHeight, 2 * mNarrow.cardHeight + mNarrow.spacingY);
        verify(mNarrow.gridHeight <= 600);
    }

    function test_portrait_grid_metrics() {
        const p1 = RecentsLayoutModel.computeGridMetrics(1004, 1400, 1, true);
        compare(p1.columns, 1);
        verify(p1.cardWidth >= 320 && p1.cardWidth <= 620);
        verify(p1.cardWidth >= Math.floor(1004 * 0.6));
        compare(p1.gridWidth, p1.cardWidth);
        verify(p1.gridHeight <= 1400);

        const p2 = RecentsLayoutModel.computeGridMetrics(1004, 1400, 2, true);
        compare(p2.columns, 2);
        compare(p2.gridWidth, 2 * p2.cardWidth + p2.spacingX);
        compare(p2.gridHeight, p2.cardHeight);
        verify(p2.gridWidth <= 1004);

        const p3 = RecentsLayoutModel.computeGridMetrics(1004, 1400, 3, true);
        compare(p3.columns, 2);
        compare(p3.gridHeight, 2 * p3.cardHeight + p3.spacingY);
        verify(p3.gridHeight <= 1400);

        const p6 = RecentsLayoutModel.computeGridMetrics(1004, 1400, 6, true);
        compare(p6.columns, 2);
        compare(p6.gridHeight, 3 * p6.cardHeight + 2 * p6.spacingY);
        verify(p6.gridWidth <= 1004);
    }

    function test_filter_visible_windows() {
        const list = [
            { address: "5583a2b4c0", appId: "foot", title: "Foot" },
            { address: "0x5583a2b4c1", appId: "floorp", title: "Floorp" },
            { address: "0X5583a2b4c2", appId: "code", title: "Code" }
        ];

        // Null / empty dismissed map returns all entries in order
        compare(RecentsLayoutModel.filterVisibleWindows(list, null).length, 3);
        compare(RecentsLayoutModel.filterVisibleWindows(list, ({})).length, 3);

        // Address normalization across bare hex, 0x, and 0X
        const filtered1 = RecentsLayoutModel.filterVisibleWindows(list, { "0x5583a2b4c0": true });
        compare(filtered1.length, 2);
        compare(filtered1[0].appId, "floorp");
        compare(filtered1[1].appId, "code");

        const filtered2 = RecentsLayoutModel.filterVisibleWindows(list, {
            "5583a2b4c1": true,
            "0x5583a2b4c2": true
        });
        compare(filtered2.length, 1);
        compare(filtered2[0].appId, "foot");

        // False value in map does not dismiss
        const filtered3 = RecentsLayoutModel.filterVisibleWindows(list, { "0x5583a2b4c0": false });
        compare(filtered3.length, 3);

        // Filtering all windows returns empty array
        const filteredAll = RecentsLayoutModel.filterVisibleWindows(list, {
            "0x5583a2b4c0": true,
            "0x5583a2b4c1": true,
            "0x5583a2b4c2": true
        });
        compare(filteredAll.length, 0);

        // Empty / invalid list
        compare(RecentsLayoutModel.filterVisibleWindows([], { "0x1": true }).length, 0);
        compare(RecentsLayoutModel.filterVisibleWindows(null, { "0x1": true }).length, 0);
    }

    function test_extract_parked_windows() {
        const list = [
            { address: "0x1", appId: "foot", title: "Foot", workspaceName: "1" },
            { address: "abc123", appId: "obsidian", title: "Notes", workspaceName: "special:pf-stash" },
            { address: "0xso1", className: "chat", title: "Chat", workspace: { id: -98, name: "special:pf-slideover" } },
            { address: "0xother", appId: "scratch", title: "Scratch", workspaceName: "special:other" }
        ];
        const parked = RecentsLayoutModel.extractParkedWindows(list);
        compare(parked.length, 2);
        compare(parked[0].address, "0xabc123");
        compare(parked[0].kind, "stash");
        compare(parked[0].badge, "STASHED");
        compare(parked[1].address, "0xso1");
        compare(parked[1].kind, "slideover");
        compare(parked[1].badge, "SLIDE OVER");

        const variantList = {
            length: 2,
            0: { address: "0xs1", appId: "notes", title: "Notes", workspaceName: "special:pf-stash" },
            1: { address: "0xm1", appId: "main", title: "Main", workspaceName: "" }
        };
        verify(!Array.isArray(variantList));
        compare(RecentsLayoutModel.extractParkedWindows(variantList).length, 1);
        compare(RecentsLayoutModel.extractParkedWindows(null).length, 0);
    }
}
