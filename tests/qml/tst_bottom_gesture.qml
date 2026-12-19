import QtQuick
import QtTest
import "../../shell/core/BottomGestureModel.js" as BottomGesture

TestCase {
    id: tc
    name: "BottomGesture"

    function test_constants() {
        compare(BottomGesture.HOLD_MIN_UP_PX, 36);
        compare(BottomGesture.HOLD_STILL_RADIUS_PX, 14);
        compare(BottomGesture.HOLD_DURATION_MS, 240);
        compare(BottomGesture.HOME_MIN_UP_PX, 18);
        compare(BottomGesture.DOCK_PEEK_MIN_UP_PX, 6);
        compare(BottomGesture.VERTICAL_DOMINANCE_RATIO, 1.15);
    }

    function test_quick_swipe_up_returns_home() {
        compare(BottomGesture.classifyRelease(0, 18, true, 48, false), "home");
        compare(BottomGesture.classifyRelease(12, 42, true, 48, false), "home");
        // Diagonal where vertical >= horizontal
        compare(BottomGesture.classifyRelease(50, 50, true, 48, false), "home");
        compare(BottomGesture.classifyRelease(-50, 70, true, 48, false), "home");
        // Still home when quickSwitch is disabled
        compare(BottomGesture.classifyRelease(60, 60, false, 48, false), "home");
        compare(BottomGesture.classifyRelease(0, 24, false, 48, false), "home");
    }

    function test_hold_zone_and_stillness_radius() {
        // Below HOLD_MIN_UP_PX (36)
        verify(!BottomGesture.isInRecentsHoldZone(0, 35));
        // At threshold straight up
        verify(BottomGesture.isInRecentsHoldZone(0, 36));
        // Vertical dominance ratio (1.15): |dx| = 40 requires dy >= 46
        verify(!BottomGesture.isInRecentsHoldZone(40, 45));
        verify(BottomGesture.isInRecentsHoldZone(40, 46));
        verify(BottomGesture.isInRecentsHoldZone(-40, 46));

        // Euclidean stillness radius (14px)
        verify(!BottomGesture.movedBeyondHoldRadius(0, 40, 0, 40));
        verify(!BottomGesture.movedBeyondHoldRadius(0, 40, 14, 40));
        verify(!BottomGesture.movedBeyondHoldRadius(0, 40, 9, 50)); // sqrt(81 + 100) = 13.45
        verify(BottomGesture.movedBeyondHoldRadius(0, 40, 15, 40));
        verify(BottomGesture.movedBeyondHoldRadius(0, 40, 10, 51));  // sqrt(100 + 121) = 14.87
    }

    function test_hold_recents_suppresses_home_on_release() {
        // Releasing after hold-Recents already triggered MUST return "none"
        compare(BottomGesture.classifyRelease(0, 80, true, 48, true), "none");
        compare(BottomGesture.classifyRelease(80, 10, true, 48, true), "none");
        compare(BottomGesture.classifyRelease(0, 12, true, 48, true), "none");
        compare(BottomGesture.classifyRelease(0, 80, false, 48, true), "none");
    }

    function test_continuous_fast_upward_swipe_stays_home() {
        // Simulate a fast upward swipe: each sample advances > HOLD_STILL_RADIUS_PX (14px),
        // restarting the hold timer so hold never triggers before release.
        const samples = [
            { dx: 0, dy: 40 },
            { dx: 2, dy: 60 },
            { dx: 4, dy: 82 },
            { dx: 5, dy: 108 }
        ];
        let anchorX = 0;
        let anchorY = 0;
        let timerRunning = false;
        let restartCount = 0;

        for (let i = 0; i < samples.length; i++) {
            const s = samples[i];
            verify(BottomGesture.isInRecentsHoldZone(s.dx, s.dy));
            if (!timerRunning) {
                anchorX = s.dx;
                anchorY = s.dy;
                timerRunning = true;
            } else if (BottomGesture.movedBeyondHoldRadius(anchorX, anchorY, s.dx, s.dy)) {
                anchorX = s.dx;
                anchorY = s.dy;
                restartCount++;
            }
        }

        compare(restartCount, 3);
        const finalSample = samples[samples.length - 1];
        compare(BottomGesture.classifyRelease(finalSample.dx, finalSample.dy, true, 48, false), "home");
    }

    function test_horizontal_mru_quick_switch() {
        compare(BottomGesture.classifyRelease(48, 0, true, 48, false), "mru-prev");
        compare(BottomGesture.classifyRelease(-48, 0, true, 48, false), "mru-next");
        compare(BottomGesture.classifyRelease(64, 10, true, 48, false), "mru-prev");
        compare(BottomGesture.classifyRelease(-64, 10, true, 48, false), "mru-next");

        // Custom threshold respected
        compare(BottomGesture.classifyRelease(60, 0, true, 72, false), "none");
        compare(BottomGesture.classifyRelease(72, 0, true, 72, false), "mru-prev");

        // Disabled quickSwitch ignores horizontal swipe
        compare(BottomGesture.classifyRelease(80, 0, false, 48, false), "none");
        compare(BottomGesture.classifyRelease(-80, 10, false, 48, false), "dock-peek");
    }

    function test_small_swipe_dock_peek_and_jitter_none() {
        compare(BottomGesture.classifyRelease(0, 0, true, 48, false), "none");
        compare(BottomGesture.classifyRelease(0, 5, true, 48, false), "none");
        compare(BottomGesture.classifyRelease(20, 4, true, 48, false), "none");
        compare(BottomGesture.classifyRelease(0, 6, true, 48, false), "dock-peek");
        compare(BottomGesture.classifyRelease(0, 17, true, 48, false), "dock-peek");
        compare(BottomGesture.classifyRelease(20, 12, true, 48, false), "dock-peek");
        // Diagonal below HOME_MIN_UP_PX with |dx| > dy
        compare(BottomGesture.classifyRelease(30, 18, true, 48, false), "dock-peek");
    }

    function test_compute_pill_visual() {
        // At rest
        const rest = BottomGesture.computePillVisual(0, 0, false, false);
        compare(rest.offsetX, 0);
        compare(rest.offsetY, 0);
        compare(rest.width, 120);
        compare(rest.highlighted, false);

        // Dragging halfway up
        const mid = BottomGesture.computePillVisual(0, 32, false, false);
        compare(mid.offsetX, 0);
        fuzzyCompare(mid.offsetY, -4, 0.01);
        fuzzyCompare(mid.width, 138, 0.01);
        compare(mid.highlighted, false);

        // Dragging full up (clamped to -8px lift and 156px width)
        const full = BottomGesture.computePillVisual(0, 120, false, false);
        compare(full.offsetY, -8);
        compare(full.width, 156);
        compare(full.highlighted, false);

        // Hold armed stretches slightly before trigger without highlighting
        const armed = BottomGesture.computePillVisual(0, 36, true, false);
        verify(armed.width >= 148 && armed.width <= 156);
        compare(armed.highlighted, false);

        // Hold triggered widens to 168px, lifts -8px, highlights
        const trig = BottomGesture.computePillVisual(0, 40, true, true);
        compare(trig.offsetY, -8);
        compare(trig.width, 168);
        compare(trig.highlighted, true);

        // Horizontal MRU swipe shifts and clamps offsetX to [-28, 28]
        const right = BottomGesture.computePillVisual(40, 0, false, false);
        fuzzyCompare(right.offsetX, 14, 0.01);
        compare(right.offsetY, 0);
        const clampedRight = BottomGesture.computePillVisual(200, 0, false, false);
        compare(clampedRight.offsetX, 28);
        const clampedLeft = BottomGesture.computePillVisual(-200, 0, false, false);
        compare(clampedLeft.offsetX, -28);
    }
}
