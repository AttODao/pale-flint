.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure geometry & snap classification helpers for the draggable tablet Split View divider.
// Zero Quickshell imports so qmltestrunner tests it directly.

var SNAP_PRESETS = [0.33, 0.5, 0.67];
var DISMISS_LOW = 0.16;
var DISMISS_HIGH = 0.84;
var DIVIDER_THICKNESS = 48;
var DIVIDER_VISUAL_THICKNESS = 12;
var DIVIDER_MASK_LENGTH = 140;

function _resolvePresets(presets) {
    var raw = ListUtil.toArray(presets);
    if (raw.length === 0) {
        return SNAP_PRESETS;
    }
    var out = [];
    for (var i = 0; i < raw.length; i++) {
        var n = Number(raw[i]);
        if (isFinite(n) && n > 0 && n < 1) {
            out.push(n);
        }
    }
    return out.length > 0 ? out : SNAP_PRESETS;
}

function nearestPreset(ratio, presets) {
    var list = _resolvePresets(presets);
    var r = Number(ratio);
    if (!isFinite(r)) {
        return list[0];
    }
    var best = list[0];
    var bestDist = Math.abs(r - best);
    for (var i = 1; i < list.length; i++) {
        var d = Math.abs(r - list[i]);
        if (d < bestDist) {
            best = list[i];
            bestDist = d;
        }
    }
    return best;
}

function classifyDividerDrag(positionPx, viewportSpanPx, presets) {
    var span = Math.max(1, Number(viewportSpanPx) || 1);
    var pos = Number(positionPx);
    if (!isFinite(pos)) {
        return {
            action: "snap",
            ratio: nearestPreset(0.5, presets),
            previewZone: "split-left"
        };
    }
    var raw = pos / span;
    if (raw <= DISMISS_LOW) {
        return {
            action: "dismiss-primary",
            ratio: 1.0,
            previewZone: "maximize-secondary"
        };
    }
    if (raw >= DISMISS_HIGH) {
        return {
            action: "dismiss-secondary",
            ratio: 1.0,
            previewZone: "maximize-primary"
        };
    }
    return {
        action: "snap",
        ratio: nearestPreset(raw, presets),
        previewZone: "split-left"
    };
}

function computeDividerGeometry(splitRatio, vpW, vpH, isPortrait, barHeight, navBarHeight) {
    var ratioNum = Number(splitRatio);
    var ratio = (isFinite(ratioNum) && ratioNum > 0) ? Math.max(0.0, Math.min(1.0, ratioNum)) : 0.5;
    var w = Math.max(DIVIDER_THICKNESS, Math.round(Number(vpW) || 1600));
    var h = Math.max(DIVIDER_THICKNESS, Math.round(Number(vpH) || 1068));
    var top = Math.max(0, Math.round(Number(barHeight) || 0));
    var bottom = Math.max(0, Math.round(Number(navBarHeight) || 0));
    var usableH = Math.max(DIVIDER_THICKNESS, h - top - bottom);
    var half = Math.round(DIVIDER_THICKNESS / 2);

    if (isPortrait) {
        var splitY = top + Math.round(usableH * ratio);
        var maxY = Math.max(top, top + usableH - DIVIDER_THICKNESS);
        var maskW = Math.min(w, DIVIDER_MASK_LENGTH);
        return {
            x: 0,
            y: Math.max(top, Math.min(maxY, splitY - half)),
            width: w,
            height: DIVIDER_THICKNESS,
            visualWidth: w,
            visualHeight: DIVIDER_VISUAL_THICKNESS,
            maskX: Math.round((w - maskW) / 2),
            maskY: 0,
            maskWidth: maskW,
            maskHeight: DIVIDER_THICKNESS,
            grabberWidth: 40,
            grabberHeight: 4
        };
    }

    var splitX = Math.round(w * ratio);
    var maxX = Math.max(0, w - DIVIDER_THICKNESS);
    var maskH = Math.min(usableH, DIVIDER_MASK_LENGTH);
    return {
        x: Math.max(0, Math.min(maxX, splitX - half)),
        y: top,
        width: DIVIDER_THICKNESS,
        height: usableH,
        visualWidth: DIVIDER_VISUAL_THICKNESS,
        visualHeight: usableH,
        maskX: 0,
        maskY: Math.round((usableH - maskH) / 2),
        maskWidth: DIVIDER_THICKNESS,
        maskHeight: maskH,
        grabberWidth: 4,
        grabberHeight: 40
    };
}
