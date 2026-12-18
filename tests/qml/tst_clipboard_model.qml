import QtQuick
import QtTest
import "../../shell/core/ClipboardModel.js" as ClipboardModel

TestCase {
    name: "ClipboardModelTests"

    function test_orderEntries_pins_first_and_preserves_order() {
        const entries = [
            { id: "c1", preview: "first" },
            { id: "c2", preview: "second" },
            { id: "c3", preview: "third" },
            { id: "c4", preview: "fourth" }
        ];

        const ordered = ClipboardModel.orderEntries(entries, ["c3", "c1"]);
        compare(ordered.length, 4);
        compare(ordered[0].id, "c1");
        verify(ordered[0].pinned);
        compare(ordered[1].id, "c3");
        verify(ordered[1].pinned);
        compare(ordered[2].id, "c2");
        verify(!ordered[2].pinned);
        compare(ordered[3].id, "c4");
        verify(!ordered[3].pinned);

        // Input objects must not be mutated in place
        verify(entries[0].pinned === undefined);
    }

    function test_togglePin_adds_removes_and_deduplicates() {
        const p1 = ClipboardModel.togglePin(["c1", "c1", "c2"], "c3");
        compare(p1.length, 3);
        compare(p1[0], "c1");
        compare(p1[1], "c2");
        compare(p1[2], "c3");

        const p2 = ClipboardModel.togglePin(p1, "c2");
        compare(p2.length, 2);
        compare(p2[0], "c1");
        compare(p2[1], "c3");

        const p3 = ClipboardModel.togglePin(p2, "");
        compare(p3.length, 2);
    }

    function test_filterUnpinnedForClear_preserves_pinned_by_default() {
        const entries = [
            { id: "c1", preview: "pinned-1" },
            { id: "c2", preview: "unpinned-1" },
            { id: "c3", preview: "pinned-2" },
            { id: "c4", preview: "unpinned-2" }
        ];

        const toDelete = ClipboardModel.filterUnpinnedForClear(entries, ["c1", "c3"], false);
        compare(toDelete.length, 2);
        compare(toDelete[0], "c2");
        compare(toDelete[1], "c4");

        const deleteAll = ClipboardModel.filterUnpinnedForClear(entries, ["c1", "c3"], true);
        compare(deleteAll.length, 4);
        compare(deleteAll[0], "c1");
        compare(deleteAll[3], "c4");
    }
}
