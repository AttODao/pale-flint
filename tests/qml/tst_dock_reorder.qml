import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/DockReorderModel.js" as DockReorder
import "../../shell/services"

TestCase {
    id: testCase
    name: "DockReorderTests"

    DockController {
        id: dockCtrl
    }

    function init() {
        Config.resetToDefaults();
        Profile.hardwareInputAttached = false;
    }

    function test_constants() {
        compare(DockReorder.REORDER_HOLD_MS, 260);
        compare(DockReorder.REORDER_MIN_DX_PX, 22);
        compare(DockReorder.REORDER_MAX_DY_PX, 18);
        compare(DockReorder.REORDER_PROMOTE_UP_PX, 36);
        compare(DockReorder.REORDER_CANCEL_UP_PX, 36);
    }

    function test_computeInsertIndex_and_variantList() {
        const centers = [100, 170, 240, 310];
        compare(DockReorder.computeInsertIndex(-50, centers, 0), 0);
        compare(DockReorder.computeInsertIndex(100, centers, 2), 0);
        compare(DockReorder.computeInsertIndex(170, centers, 0), 1);
        compare(DockReorder.computeInsertIndex(204, centers, 0), 1);
        compare(DockReorder.computeInsertIndex(206, centers, 0), 2);
        compare(DockReorder.computeInsertIndex(310, centers, 0), 3);
        compare(DockReorder.computeInsertIndex(999, centers, 0), 3);
        compare(DockReorder.computeInsertIndex(NaN, centers, 2), 2);
        compare(DockReorder.computeInsertIndex(150, [], 0), 0);

        const variantCenters = { length: 3, 0: 50, 1: 120, 2: 190 };
        verify(!Array.isArray(variantCenters));
        compare(DockReorder.computeInsertIndex(125, variantCenters, 0), 1);
        compare(DockReorder.computeInsertIndex(210, variantCenters, 0), 2);
    }

    function test_moveItem_immutability_and_bounds() {
        const orig = ["a", "b", "c", "d"];
        const fwd = DockReorder.moveItem(orig, 0, 2);
        compare(fwd, ["b", "c", "a", "d"]);
        compare(orig, ["a", "b", "c", "d"]);

        const bwd = DockReorder.moveItem(orig, 3, 1);
        compare(bwd, ["a", "d", "b", "c"]);
        compare(orig, ["a", "b", "c", "d"]);

        compare(DockReorder.moveItem(orig, 1, 1), ["a", "b", "c", "d"]);
        compare(DockReorder.moveItem(orig, -1, 2), ["a", "b", "c", "d"]);
        compare(DockReorder.moveItem(orig, 0, 9), ["a", "b", "c", "d"]);
        compare(DockReorder.moveItem([], 0, 0), []);

        const variantList = { length: 3, 0: "x", 1: "y", 2: "z" };
        verify(!Array.isArray(variantList));
        compare(DockReorder.moveItem(variantList, 2, 0), ["z", "x", "y"]);
    }

    function test_pinUnpinToggle_dedup_and_trim() {
        const seeded = ["  footclient ", "floorp", "footclient", ""];
        compare(DockReorder.pinApp(seeded, "  yazi  "), ["footclient", "floorp", "yazi"]);
        compare(DockReorder.pinApp(seeded, "floorp"), ["footclient", "floorp"]);
        compare(DockReorder.pinApp(seeded, "   "), ["footclient", "floorp"]);

        compare(DockReorder.unpinApp(seeded, " footclient "), ["floorp"]);
        compare(DockReorder.unpinApp(seeded, "missing"), ["footclient", "floorp"]);

        compare(DockReorder.togglePin(seeded, "yazi"), ["footclient", "floorp", "yazi"]);
        compare(DockReorder.togglePin(seeded, "floorp"), ["footclient"]);
    }

    function test_classifyDockGesture() {
        // Upward drag before reorder hold triggers split-drag immediately.
        compare(DockReorder.classifyDockGesture(0, -28, 40, false), "split-drag");
        compare(DockReorder.classifyDockGesture(15, -35, 120, false), "split-drag");

        // Small horizontal drag or vertical drift before hold elapses stays none.
        compare(DockReorder.classifyDockGesture(14, -4, 120, false), "none");
        compare(DockReorder.classifyDockGesture(24, -4, 259, false), "none");
        compare(DockReorder.classifyDockGesture(21, -4, 260, false), "none");
        compare(DockReorder.classifyDockGesture(24, 18, 300, false), "none");
        compare(DockReorder.classifyDockGesture(24, -18, 300, false), "none");

        // After hold elapses within dock band (|dy| < 18) with |dx| >= 22, enters reorder.
        compare(DockReorder.classifyDockGesture(22, -4, 260, false), "reorder");
        compare(DockReorder.classifyDockGesture(-22, 17, 400, false), "reorder");

        // Once reorder is active, stays reorder until dragged upward >= 36px, which promotes seamlessly to split-drag.
        compare(DockReorder.classifyDockGesture(0, 0, 260, true), "reorder");
        compare(DockReorder.classifyDockGesture(24, -35, 500, true), "reorder");
        compare(DockReorder.classifyDockGesture(24, -36, 500, true), "split-drag");
        compare(DockReorder.classifyDockGesture(0, -52, 500, true), "split-drag");

        compare(DockReorder.classifyDockGesture(NaN, 0, 400, false), "none");
        compare(DockReorder.classifyDockGesture(0, NaN, 400, true), "none");
    }

    function test_dockControllerRuntimeStatePersistenceAndEmptyList() {
        Config.loadConfigObject({
            profile: "tablet",
            dock: {
                pinned: ["footclient", "org.gnome.Nautilus", "floorp"]
            }
        });

        compare(dockCtrl.pinnedApps, ["footclient", "org.gnome.Nautilus", "floorp"]);
        verify(dockCtrl.isPinned("footclient"));
        verify(dockCtrl.isPinned("floorp.desktop"));
        verify(!dockCtrl.isPinned("yazi"));

        // Pin new app writes ONLY to stateData.dock.pinned, never configData.
        dockCtrl.pinApp("yazi");
        compare(Config.stateData.dock.pinned, ["footclient", "org.gnome.Nautilus", "floorp", "yazi"]);
        compare(Config.configData.dock.pinned, ["footclient", "org.gnome.Nautilus", "floorp"]);
        compare(dockCtrl.pinnedApps, ["footclient", "org.gnome.Nautilus", "floorp", "yazi"]);

        // Pinning duplicate (.desktop alias) is a clean no-op.
        dockCtrl.pinApp("floorp.desktop");
        compare(dockCtrl.pinnedApps, ["footclient", "org.gnome.Nautilus", "floorp", "yazi"]);

        // Reorder pinned apps updates stateData.dock.pinned cleanly.
        dockCtrl.reorderPinned(3, 0);
        compare(dockCtrl.pinnedApps, ["yazi", "footclient", "org.gnome.Nautilus", "floorp"]);
        compare(Config.stateData.dock.pinned, ["yazi", "footclient", "org.gnome.Nautilus", "floorp"]);

        // Toggle pin removes matching .desktop variant.
        dockCtrl.togglePinApp("floorp.desktop");
        compare(dockCtrl.pinnedApps, ["yazi", "footclient", "org.gnome.Nautilus"]);
        verify(!dockCtrl.isPinned("floorp"));

        // Deliberately unpinning everything must persist and preserve empty list [].
        dockCtrl.unpinApp("yazi");
        dockCtrl.unpinApp("footclient");
        dockCtrl.unpinApp("org.gnome.Nautilus");
        compare(Config.stateData.dock.pinned, []);
        compare(dockCtrl.pinnedApps, []);
        compare(dockCtrl.computeItems([], [
            { id: "footclient", name: "Foot", iconSource: "image://icon/foot" }
        ]).length, 0);

        // Toggle pin re-adds from empty list cleanly.
        dockCtrl.togglePinApp("yazi");
        compare(dockCtrl.pinnedApps, ["yazi"]);
    }
}
