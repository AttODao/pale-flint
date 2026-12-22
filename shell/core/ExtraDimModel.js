.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var MIN_INTENSITY = 0.10;
var MAX_INTENSITY = 0.75;
var DEFAULT_INTENSITY = 0.35;

// Strictly caps intensity at MAX_INTENSITY (0.75) so the user can never black out the display.
function clampIntensity(v) {
    var num = Number(v);
    if (isNaN(num)) return DEFAULT_INTENSITY;
    if (num < MIN_INTENSITY) return MIN_INTENSITY;
    if (num > MAX_INTENSITY) return MAX_INTENSITY;
    return Math.round(num * 100) / 100;
}

function overlayAlpha(enabled, intensity) {
    if (!enabled) return 0.0;
    return clampIntensity(intensity);
}

function formatIntensityPercent(intensity) {
    return Math.round(clampIntensity(intensity) * 100) + "%";
}
