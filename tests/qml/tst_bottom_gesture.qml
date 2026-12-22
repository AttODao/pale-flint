import QtQuick
import QtTest
import "../../shell/core/BottomGestureModel.js" as BottomGesture

TestCase {
    id: tc
    name: "BottomGesture"

    function test_constants() {
        compare(BottomGesture.HOLD_MIN_UP_PX, 44);
        compare(BottomGesture.HOLD_STILL_RADIUS_PX, 22);
        compare(BottomGesture.HOLD_DURATION_MS, 260);
        compare(BottomGesture.HOME_MIN_UP_PX, 92);
        compare(BottomGesture.DOCK_PEEK_MIN_UP_PX, 18);
        compare(BottomGesture.FAST_FLICK_MIN_UP_PX, 32);
        compare(BottomGesture.FAST_FLICK_VELOCITY_PX_MS, 0.55);
        compare(BottomGesture.CORNER_SWIPE_MIN_PX, 28);
        compare(BottomGesture.VERTICAL_DOMINANCE_RATIO, 0.95);
    }

    function test_quick_swipe_up_returns_home() {
        // Long upward drag (>= HOME_MIN_UP_PX = 92) returns home even with 5-arg legacy call
        compare(BottomGesture.classifyRelease(0, 92, true, 48, false), "home");
        compare(BottomGesture.classifyRelease(12, 110, true, 48, false), "home");
        // Diagonal where vertical >= horizontal
        compare(BottomGesture.classifyRelease(92, 92, true, 48, false), "home");
        compare(BottomGesture.classifyRelease(-92, 100, true, 48, false), "home");
        // Still home when quickSwitch is disabled
        compare(BottomGesture.classifyRelease(100, 100, false, 48, false), "home");
        // Fast flick (>= 0.55 px/ms and dy >= 32 and dy >= |dx|) returns home
        compare(BottomGesture.classifyRelease(0, 32, true, 48, false, 0.55), "home");
        compare(BottomGesture.classifyRelease(18, 48, true, 48, false, 0.9), "home");
        compare(BottomGesture.classifyRelease(-32, 32, false, 48, false, 0.7), "home");
        // Fast flick below FAST_FLICK_MIN_UP_PX stays dock-peek (>= 18) or none (< 18)
        compare(BottomGesture.classifyRelease(0, 31, true, 48, false, 1.2), "dock-peek");
        compare(BottomGesture.classifyRelease(0, 17, true, 48, false, 1.2), "none");
        // Slow drag between 18 and 91 stays dock-peek
        compare(BottomGesture.classifyRelease(0, 48, true, 48, false, 0.35), "dock-peek");
        compare(BottomGesture.classifyRelease(0, 91, true, 48, false, 0.54), "dock-peek");
    }

    function test_hold_zone_and_stillness_radius() {
        // Below HOLD_MIN_UP_PX (44)
        verify(!BottomGesture.isInRecentsHoldZone(0, 43));
        // At threshold straight up
        verify(BottomGesture.isInRecentsHoldZone(0, 44));
        // Vertical dominance ratio (0.95): |dx| = 50 requires dy >= 47.5
        verify(!BottomGesture.isInRecentsHoldZone(50, 47));
        verify(BottomGesture.isInRecentsHoldZone(50, 48));
        verify(BottomGesture.isInRecentsHoldZone(-50, 48));
        // Slight thumb angle (|dx| = 40, dy = 44) is accepted with relaxed 0.95 dominance ratio
        verify(BottomGesture.isInRecentsHoldZone(40, 44));
        verify(BottomGesture.isInRecentsHoldZone(-40, 44));

        // Euclidean stillness radius (22px)
        verify(!BottomGesture.movedBeyondHoldRadius(0, 44, 0, 44));
        verify(!BottomGesture.movedBeyondHoldRadius(0, 44, 22, 44));
        verify(!BottomGesture.movedBeyondHoldRadius(0, 44, 15, 60)); // sqrt(225 + 256) = 21.93
        verify(BottomGesture.movedBeyondHoldRadius(0, 44, 23, 44));
        verify(BottomGesture.movedBeyondHoldRadius(0, 44, 16, 60));  // sqrt(256 + 256) = 22.63
    }

    function test_hold_recents_suppresses_home_on_release() {
        // Releasing after hold-Recents already triggered MUST return "none"
        compare(BottomGesture.classifyRelease(0, 120, true, 48, true, 1.5), "none");
        compare(BottomGesture.classifyRelease(80, 10, true, 48, true), "none");
        compare(BottomGesture.classifyRelease(0, 24, true, 48, true), "none");
        compare(BottomGesture.classifyRelease(0, 120, false, 48, true), "none");
    }

    function test_continuous_fast_upward_swipe_stays_home() {
        // Simulate a fast upward swipe: each sample advances > HOLD_STILL_RADIUS_PX (22px),
        // restarting the hold timer so hold never triggers before release.
        const samples = [
            { dx: 0, dy: 46 },
            { dx: 2, dy: 70 },
            { dx: 4, dy: 96 },
            { dx: 5, dy: 122 }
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

        // Disabled quickSwitch ignores horizontal swipe and avoids dock-peek on horizontal drag
        compare(BottomGesture.classifyRelease(80, 0, false, 48, false), "none");
        compare(BottomGesture.classifyRelease(-80, 10, false, 48, false), "none");
        compare(BottomGesture.classifyRelease(-20, 20, false, 48, false), "dock-peek");
    }

    function test_small_swipe_dock_peek_and_jitter_none() {
        compare(BottomGesture.classifyRelease(0, 0, true, 48, false), "none");
        compare(BottomGesture.classifyRelease(0, 17, true, 48, false), "none");
        compare(BottomGesture.classifyRelease(20, 12, true, 48, false), "none");
        compare(BottomGesture.classifyRelease(0, 18, true, 48, false), "dock-peek");
        compare(BottomGesture.classifyRelease(0, 91, true, 48, false), "dock-peek");
        compare(BottomGesture.classifyRelease(24, 18, true, 48, false), "dock-peek");
        // Diagonal below HOME_MIN_UP_PX with vertical >= |dx| * 0.75
        compare(BottomGesture.classifyRelease(30, 23, true, 48, false), "dock-peek");
        compare(BottomGesture.classifyRelease(30, 22, true, 48, false), "none");
    }

    function test_compute_dock_reveal_progress() {
        compare(BottomGesture.computeDockRevealProgress(0, 0), 0.0);
        compare(BottomGesture.computeDockRevealProgress(0, 8), 0.0);
        fuzzyCompare(BottomGesture.computeDockRevealProgress(0, 46), 0.5, 0.001);
        fuzzyCompare(BottomGesture.computeDockRevealProgress(0, 84), 1.0, 0.001);
        compare(BottomGesture.computeDockRevealProgress(0, 140), 1.0);
        // Horizontal-dominant drag yields 0
        compare(BottomGesture.computeDockRevealProgress(40, 29), 0.0);
        fuzzyCompare(BottomGesture.computeDockRevealProgress(40, 30), (30 - 8) / (84 - 8), 0.001);
        fuzzyCompare(BottomGesture.computeDockRevealProgress(-40, 46), 0.5, 0.001);
    }

    function test_classify_corner_swipe() {
        verify(BottomGesture.classifyCornerSwipe("bl", 28, 28));
        verify(BottomGesture.classifyCornerSwipe("bl", 50, 42));
        verify(!BottomGesture.classifyCornerSwipe("bl", 27, 28));
        verify(!BottomGesture.classifyCornerSwipe("bl", 28, 27));
        verify(!BottomGesture.classifyCornerSwipe("bl", -40, 40));

        verify(BottomGesture.classifyCornerSwipe("br", -28, 28));
        verify(BottomGesture.classifyCornerSwipe("br", -50, 42));
        verify(!BottomGesture.classifyCornerSwipe("br", -27, 28));
        verify(!BottomGesture.classifyCornerSwipe("br", -28, 27));
        verify(!BottomGesture.classifyCornerSwipe("br", 40, 40));

        verify(!BottomGesture.classifyCornerSwipe("tl", 40, 40));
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
