.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var DEFAULT_FAST_MS = 80;
var DEFAULT_STANDARD_MS = 130;
var DEFAULT_EMPHASIZE_MS = 180;
var DEFAULT_SLIDER_JUMP_MS = 90;
var DEFAULT_ELASTIC_REBOUND_MS = 320;
var FLICK_DECELERATION = 1800;
var FLICK_MAX_VELOCITY = 3600;

function resolveMotion(reduced) {
    var isReduced = !!reduced;
    return {
        reduced: isReduced,
        fastMs: isReduced ? 0 : DEFAULT_FAST_MS,
        standardMs: isReduced ? 0 : DEFAULT_STANDARD_MS,
        emphasizeMs: isReduced ? 0 : DEFAULT_EMPHASIZE_MS,
        snapFastMs: isReduced ? 0 : DEFAULT_FAST_MS,
        panelTransitionMs: isReduced ? 0 : DEFAULT_STANDARD_MS,
        sliderJumpMs: isReduced ? 0 : DEFAULT_SLIDER_JUMP_MS,
        elasticReboundMs: isReduced ? 0 : DEFAULT_ELASTIC_REBOUND_MS,
        flickDeceleration: FLICK_DECELERATION,
        flickMaxVelocity: FLICK_MAX_VELOCITY
    };
}
