.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure Android-style bottom-edge gesture state machine for NavBar.qml:
// - Quick swipe up -> "home"
// - Swipe up and hold inside stillness radius -> Recents (handled by Timer)
//   and release after hold trigger -> "none" (suppresses trailing Home)
// - Horizontal swipe -> "mru-prev" / "mru-next"
// - Small upward swipe -> "dock-peek"

var HOLD_MIN_UP_PX = 44;
var HOLD_STILL_RADIUS_PX = 22;
var HOLD_DURATION_MS = 260;
var HOME_MIN_UP_PX = 92;
var DOCK_PEEK_MIN_UP_PX = 18;
var FAST_FLICK_MIN_UP_PX = 32;
var FAST_FLICK_VELOCITY_PX_MS = 0.55;
var CORNER_SWIPE_MIN_PX = 28;
var DOCK_REVEAL_START_PX = 8;
var DOCK_REVEAL_END_PX = 84;
var VERTICAL_DOMINANCE_RATIO = 0.95;

var DEFAULT_HORIZONTAL_THRESHOLD_PX = 48;
var PILL_BASE_WIDTH = 120;
var PILL_MAX_DRAG_WIDTH = 156;
var PILL_HOLD_WIDTH = 168;
var PILL_MAX_LIFT_PX = 8;
var PILL_MAX_OFFSET_X = 28;

function isInRecentsHoldZone(dx, dy) {
    var h = Number(dx || 0);
    var up = Number(dy || 0);
    return up >= HOLD_MIN_UP_PX && up >= Math.abs(h) * VERTICAL_DOMINANCE_RATIO;
}

function movedBeyondHoldRadius(anchorX, anchorY, curX, curY) {
    var ddx = Number(curX || 0) - Number(anchorX || 0);
    var ddy = Number(curY || 0) - Number(anchorY || 0);
    return Math.sqrt(ddx * ddx + ddy * ddy) > HOLD_STILL_RADIUS_PX;
}

function computeDockRevealProgress(dx, dy) {
    var h = Number(dx || 0);
    var up = Number(dy || 0);
    if (up <= DOCK_REVEAL_START_PX || up < Math.abs(h) * 0.75) {
        return 0.0;
    }
    var progress = (up - DOCK_REVEAL_START_PX) / (DOCK_REVEAL_END_PX - DOCK_REVEAL_START_PX);
    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress;
}

function classifyCornerSwipe(corner, dx, dy) {
    var h = Number(dx || 0);
    var up = Number(dy || 0);
    if (corner === "bl") {
        return h >= CORNER_SWIPE_MIN_PX && up >= CORNER_SWIPE_MIN_PX;
    }
    if (corner === "br") {
        return h <= -CORNER_SWIPE_MIN_PX && up >= CORNER_SWIPE_MIN_PX;
    }
    return false;
}

function classifyRelease(dx, dy, quickSwitchEnabled, horizontalThresholdPx, holdAlreadyTriggered, velocityPxPerMs) {
    if (holdAlreadyTriggered) {
        return "none";
    }
    var h = Number(dx || 0);
    var up = Number(dy || 0);
    var vel = Number(velocityPxPerMs || 0);
    var threshold = (typeof horizontalThresholdPx === "number" && horizontalThresholdPx > 0)
        ? horizontalThresholdPx
        : DEFAULT_HORIZONTAL_THRESHOLD_PX;

    if (quickSwitchEnabled !== false && Math.abs(h) >= threshold && Math.abs(h) > Math.abs(up)) {
        return h > 0 ? "mru-prev" : "mru-next";
    }
    if ((up >= HOME_MIN_UP_PX && up >= Math.abs(h))
            || (vel >= FAST_FLICK_VELOCITY_PX_MS && up >= FAST_FLICK_MIN_UP_PX && up >= Math.abs(h))) {
        return "home";
    }
    if (up >= DOCK_PEEK_MIN_UP_PX && up >= Math.abs(h) * 0.75) {
        return "dock-peek";
    }
    return "none";
}

function computePillVisual(dx, dy, holdArmed, holdTriggered) {
    var h = Number(dx || 0);
    var up = Math.max(0, Number(dy || 0));
    var armed = !!holdArmed;
    var triggered = !!holdTriggered;

    var upProgress = Math.min(1, up / 64);
    var offsetX = Math.max(-PILL_MAX_OFFSET_X, Math.min(PILL_MAX_OFFSET_X, h * 0.35));
    var offsetY = triggered ? -PILL_MAX_LIFT_PX : -(upProgress * PILL_MAX_LIFT_PX);
    var dragWidth = PILL_BASE_WIDTH + upProgress * (PILL_MAX_DRAG_WIDTH - PILL_BASE_WIDTH);
    if (armed && !triggered) {
        dragWidth = Math.min(PILL_MAX_DRAG_WIDTH, Math.max(dragWidth, 148));
    }
    var width = triggered ? PILL_HOLD_WIDTH : dragWidth;

    return {
        offsetX: offsetX,
        offsetY: offsetY,
        width: width,
        highlighted: triggered
    };
}
