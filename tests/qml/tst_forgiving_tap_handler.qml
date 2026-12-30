import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 400
    height: 400

    property int btnACount: 0
    property int btnBCount: 0
    property int btnALongCount: 0
    property int instantCount: 0
    property int listBtnCount: 0
    property int dragZoneTapCount: 0
    property int dragZoneSwipeCount: 0
    property int siblingTapCount: 0
    property int siblingSwipeCount: 0

    Rectangle {
        id: btnA
        x: 20
        y: 20
        width: 80
        height: 60

        ForgivingTapHandler {
            id: tapA
            longPressThreshold: 0.12
            onActivated: root.btnACount += 1
            onLongPressed: root.btnALongCount += 1
        }
    }

    Rectangle {
        id: btnB
        x: 110
        y: 20
        width: 80
        height: 60

        ForgivingTapHandler {
            id: tapB
            onActivated: root.btnBCount += 1
        }
    }

    Rectangle {
        id: instantBtn
        x: 210
        y: 20
        width: 80
        height: 60

        ForgivingTapHandler {
            id: instantTap
            triggerOnPress: true
            onActivated: root.instantCount += 1
        }
    }

    Flickable {
        id: scroller
        x: 20
        y: 120
        width: 300
        height: 200
        contentWidth: 300
        contentHeight: 800
        clip: true

        Rectangle {
            id: listBtn
            x: 10
            y: 10
            width: 200
            height: 48

            ForgivingTapHandler {
                id: listTap
                insideFlickable: true
                onActivated: root.listBtnCount += 1
            }
        }
    }

    Item {
        id: dragHost
        x: 20
        y: 340
        width: 200
        height: 36

        DragHandler {
            id: hostDrag
            target: null
            dragThreshold: 4
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: {
                if (active) {
                    root.dragZoneSwipeCount += 1;
                }
            }
        }

        Rectangle {
            id: pillOverlay
            x: 20
            y: 8
            width: 160
            height: 28

            ForgivingTapHandler {
                id: pillOverlayTap
                yieldToDrag: true
                customDragThreshold: 6
                onActivated: {
                    if (!hostDrag.active) {
                        root.dragZoneTapCount += 1;
                    }
                }
            }
        }
    }

    Rectangle {
        id: siblingDragBox
        x: 240
        y: 340
        width: 120
        height: 40

        ForgivingTapHandler {
            id: siblingTap
            yieldToDrag: true
            customDragThreshold: 8
            onActivated: {
                if (!siblingDrag.active) {
                    root.siblingTapCount += 1;
                }
            }
        }

        DragHandler {
            id: siblingDrag
            target: null
            dragThreshold: 8
            onActiveChanged: {
                if (active) {
                    root.siblingSwipeCount += 1;
                }
            }
        }
    }

    TestCase {
        name: "ForgivingTapHandlerTests"
        when: windowShown

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "tablet" });
            root.btnACount = 0;
            root.btnBCount = 0;
            root.btnALongCount = 0;
            root.instantCount = 0;
            root.listBtnCount = 0;
            root.dragZoneTapCount = 0;
            root.dragZoneSwipeCount = 0;
            root.siblingTapCount = 0;
            root.siblingSwipeCount = 0;
            scroller.contentY = 0;
            wait(10);
        }

        function test_stationary_slip_commits_initial_button() {
            // Normal click
            mouseClick(btnA, 40, 30);
            compare(root.btnACount, 1);
            compare(root.btnBCount, 0);

            // Press on btnA, slip far over btnB and outside, release -> still commits btnA, not btnB
            mousePress(btnA, 40, 30);
            mouseMove(btnB, 40, 30);
            mouseMove(root, 350, 350);
            mouseRelease(root, 350, 350);
            compare(root.btnACount, 2);
            compare(root.btnBCount, 0);
        }

        function test_long_press_suppresses_release_activation() {
            mousePress(btnA, 40, 30);
            tryVerify(function() { return root.btnALongCount === 1; }, 600);
            mouseRelease(btnA, 40, 30);
            compare(root.btnALongCount, 1);
            compare(root.btnACount, 0);
        }

        function test_trigger_on_press_fires_immediately_once() {
            mousePress(instantBtn, 40, 30);
            compare(root.instantCount, 1);
            mouseMove(btnB, 40, 30);
            mouseMove(instantBtn, 40, 30);
            mouseRelease(btnB, 40, 30);
            compare(root.instantCount, 1);
            compare(root.btnBCount, 0);
        }

        function test_inside_flickable_micro_slip_taps_and_scroll_does_not() {
            // Micro-slip (12px < 20px tablet threshold) still activates listBtn
            mousePress(listBtn, 50, 24);
            mouseMove(listBtn, 50, 36);
            mouseRelease(listBtn, 50, 36);
            compare(root.listBtnCount, 1);

            // Large vertical drag scrolls Flickable without firing listBtn
            mousePress(listBtn, 50, 24);
            for (let dy = 10; dy <= 100; dy += 10) {
                mouseMove(listBtn, 50, 24 - dy);
            }
            mouseRelease(listBtn, 50, -76);
            compare(root.listBtnCount, 1);
            verify(scroller.contentY > 0, "Expected Flickable to scroll, contentY=" + scroller.contentY);
        }

        function test_yields_to_parent_drag_handler_while_preserving_tap() {
            // Stationary tap on child overlay commits tap without triggering parent drag
            mouseClick(pillOverlay, 80, 14);
            compare(root.dragZoneTapCount, 1);
            compare(root.dragZoneSwipeCount, 0);

            // Upward swipe starting on child overlay yields cleanly to parent DragHandler (NavBar pattern)
            mousePress(pillOverlay, 80, 14);
            for (let dy = 6; dy <= 60; dy += 6) {
                mouseMove(pillOverlay, 80, 14 - dy);
            }
            mouseRelease(pillOverlay, 80, -46);
            compare(root.dragZoneSwipeCount, 1);
            compare(root.dragZoneTapCount, 1);
        }

        function test_yields_to_sibling_drag_handler_while_preserving_tap() {
            // Stationary tap triggers tap without triggering sibling DragHandler
            mouseClick(siblingDragBox, 60, 20);
            compare(root.siblingTapCount, 1);
            compare(root.siblingSwipeCount, 0);

            // Horizontal drag yields cleanly to sibling DragHandler (FreeformStashTab/MultitaskMenu pattern)
            mousePress(siblingDragBox, 60, 20);
            for (let dx = 6; dx <= 60; dx += 6) {
                mouseMove(siblingDragBox, 60 - dx, 20);
            }
            mouseRelease(siblingDragBox, 0, 20);
            compare(root.siblingSwipeCount, 1);
            compare(root.siblingTapCount, 1);
        }
    }
}
