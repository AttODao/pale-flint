.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure gesture activation & drop-zone classifier for dragging tablet Dock icons
// directly into Split View or Slide Over.
// Zero Quickshell imports so qmltestrunner tests it directly.

var DRAG_ACTIVATE_UP_PX = 28;
var CANCEL_BAND_BUFFER_PX = 36;

var LANDSCAPE_SPLIT_LEFT_RATIO = 0.22;
var LANDSCAPE_SLIDEOVER_LEFT_RATIO = 0.35;
var LANDSCAPE_SLIDEOVER_RIGHT_RATIO = 0.65;
var LANDSCAPE_SPLIT_RIGHT_RATIO = 0.78;

var PORTRAIT_SPLIT_TOP_RATIO = 0.35;
var PORTRAIT_SPLIT_BOTTOM_RATIO = 0.65;
var PORTRAIT_SLIDEOVER_LEFT_RATIO = 0.30;
var PORTRAIT_SLIDEOVER_RIGHT_RATIO = 0.70;

function shouldActivateDrag(dx, dy) {
    void dx;
    var y = Number(dy);
    if (!isFinite(y)) {
        return false;
    }
    return (-y) >= DRAG_ACTIVATE_UP_PX;
}

function classifyDropZone(globalX, globalY, vpW, vpH, dockBandHeight, isPortrait) {
    var w = Math.max(1, Number(vpW) || 1600);
    var h = Math.max(1, Number(vpH) || 1068);
    var x = Number(globalX);
    var y = Number(globalY);
    var band = Math.max(0, Number(dockBandHeight) || 0);

    if (!isFinite(x) || !isFinite(y)) {
        return "cancel";
    }
    if (y >= h - band - CANCEL_BAND_BUFFER_PX) {
        return "cancel";
    }
    if (!isPortrait) {
        if (x < w * LANDSCAPE_SPLIT_LEFT_RATIO) return "split-left";
        if (x < w * LANDSCAPE_SLIDEOVER_LEFT_RATIO) return "slideover-left";
        if (x <= w * LANDSCAPE_SLIDEOVER_RIGHT_RATIO) return "maximize";
        if (x <= w * LANDSCAPE_SPLIT_RIGHT_RATIO) return "slideover-right";
        return "split-right";
    }
    if (y < h * PORTRAIT_SPLIT_TOP_RATIO) return "split-top";
    if (y > h * PORTRAIT_SPLIT_BOTTOM_RATIO) return "split-bottom";
    if (x < w * PORTRAIT_SLIDEOVER_LEFT_RATIO) return "slideover-left";
    if (x > w * PORTRAIT_SLIDEOVER_RIGHT_RATIO) return "slideover-right";
    return "maximize";
}

function computeDropZoneGuides(vpW, vpH, dockBandHeight, isPortrait, marginOpt) {
    var w = Math.max(120, Math.round(Number(vpW) || 1600));
    var h = Math.max(120, Math.round(Number(vpH) || 1068));
    var band = Math.max(0, Math.round(Number(dockBandHeight) || 0));
    var margin = Math.max(0, Math.round(marginOpt !== undefined ? Number(marginOpt) : 12));
    var areaH = Math.max(80, h - band - CANCEL_BAND_BUFFER_PX - margin);
    var topY = margin;
    var gap = 6;

    if (!isPortrait) {
        var x1 = Math.round(w * LANDSCAPE_SPLIT_LEFT_RATIO);
        var x2 = Math.round(w * LANDSCAPE_SLIDEOVER_LEFT_RATIO);
        var x3 = Math.round(w * LANDSCAPE_SLIDEOVER_RIGHT_RATIO);
        var x4 = Math.round(w * LANDSCAPE_SPLIT_RIGHT_RATIO);
        return [
            { zone: "split-left", label: "SPLIT LEFT", x: margin, y: topY, width: Math.max(40, x1 - margin - gap / 2), height: areaH },
            { zone: "slideover-left", label: "SLIDE OVER", x: Math.round(x1 + gap / 2), y: topY, width: Math.max(40, x2 - x1 - gap), height: areaH },
            { zone: "maximize", label: "FULL SCREEN", x: Math.round(x2 + gap / 2), y: topY, width: Math.max(40, x3 - x2 - gap), height: areaH },
            { zone: "slideover-right", label: "SLIDE OVER", x: Math.round(x3 + gap / 2), y: topY, width: Math.max(40, x4 - x3 - gap), height: areaH },
            { zone: "split-right", label: "SPLIT RIGHT", x: Math.round(x4 + gap / 2), y: topY, width: Math.max(40, w - margin - x4 - gap / 2), height: areaH }
        ];
    }

    var y1 = Math.round(h * PORTRAIT_SPLIT_TOP_RATIO);
    var y2 = Math.round(h * PORTRAIT_SPLIT_BOTTOM_RATIO);
    var midBottom = Math.min(topY + areaH, y2);
    var midH = Math.max(40, midBottom - y1 - gap);
    var px1 = Math.round(w * PORTRAIT_SLIDEOVER_LEFT_RATIO);
    var px2 = Math.round(w * PORTRAIT_SLIDEOVER_RIGHT_RATIO);
    var botH = Math.max(40, topY + areaH - midBottom - gap / 2);

    return [
        { zone: "split-top", label: "SPLIT TOP", x: margin, y: topY, width: Math.max(40, w - margin * 2), height: Math.max(40, y1 - topY - gap / 2) },
        { zone: "slideover-left", label: "SLIDE OVER", x: margin, y: Math.round(y1 + gap / 2), width: Math.max(40, px1 - margin - gap / 2), height: midH },
        { zone: "maximize", label: "FULL SCREEN", x: Math.round(px1 + gap / 2), y: Math.round(y1 + gap / 2), width: Math.max(40, px2 - px1 - gap), height: midH },
        { zone: "slideover-right", label: "SLIDE OVER", x: Math.round(px2 + gap / 2), y: Math.round(y1 + gap / 2), width: Math.max(40, w - margin - px2 - gap / 2), height: midH },
        { zone: "split-bottom", label: "SPLIT BOTTOM", x: margin, y: Math.round(midBottom + gap / 2), width: Math.max(40, w - margin * 2), height: botH }
    ];
}
