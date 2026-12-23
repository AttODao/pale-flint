// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import core
import "../../shell/core/DebugLayoutModel.js" as DebugLayoutModel

Item {
    id: root
    width: 300
    height: 200

    Item {
        id: dragOnlyContainer
        objectName: "dragOnlyZone"
        width: 200
        height: 40
        DragHandler {}
    }

    Item {
        id: tapAndDragContainer
        objectName: "tapAndDragBtn"
        width: 80
        height: 40
        DragHandler {}
        TapHandler {}
    }

    TestCase {
        id: tc
        name: "DebugIpc"

        IpcRouter {
            id: router
            socketEnabled: false
            debugStateProvider: function() {
                return { compositor: "mock", monitorCount: 1, homeVisible: true };
            }
            debugLayoutProvider: function() {
                return { surfaces: [], items: [{ id: 1, surface: "Test", truncated: false }] };
            }
        }

        function test_debug_ipc_disabled_by_default() {
            verify(!router.testIpcEnabled);
            const raw = router.handleSocketMessage(JSON.stringify({
                target: "debug",
                action: "state",
                args: []
            }));
            const parsed = JSON.parse(raw);
            compare(parsed.ok, false);
            verify(parsed.error.indexOf("disabled") >= 0);
        }

        function test_debug_layout_model_helpers() {
            compare(DebugLayoutModel.truncatePreview("hello world"), "hello world");
            compare(DebugLayoutModel.truncatePreview("a".repeat(60)).length, 40);
            compare(DebugLayoutModel.isInteractiveType("MouseArea"), true);
            compare(DebugLayoutModel.isInteractiveType("Button"), true);
            compare(DebugLayoutModel.isInteractiveType("Rectangle"), false);
            compare(DebugLayoutModel.round1(12.345), 12.3);
            compare(DebugLayoutModel.isDragOnlyContainer("Item", dragOnlyContainer), true);
            compare(DebugLayoutModel.isDragOnlyContainer("Item", tapAndDragContainer), false);

            const surfaces = [];
            const items = [];
            DebugLayoutModel.collectSurface("TestSurface", dragOnlyContainer, true, surfaces, items, { next: 1 });
            verify(items.length >= 1);
            compare(items[0].objectName, "dragOnlyZone");
            compare(items[0].interactive, true);
            compare(items[0].dragOnly, true);

            const items2 = [];
            DebugLayoutModel.collectSurface("TestSurface2", tapAndDragContainer, true, [], items2, { next: 1 });
            verify(items2.length >= 1);
            compare(items2[0].objectName, "tapAndDragBtn");
            compare(items2[0].interactive, true);
            compare(items2[0].dragOnly, false);
        }
    }
}
