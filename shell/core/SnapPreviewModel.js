.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var DEFAULT_SPLIT_RATIO = 0.5;
var DEFAULT_MARGIN = 12;
var DEFAULT_SLIDEOVER_RATIO = 0.28;
var DEFAULT_SLIDEOVER_MIN_W = 340;
var DEFAULT_SLIDEOVER_MAX_W = 440;

var VALID_ZONES = [
    "left",
    "right",
    "top",
    "bottom",
    "top-left",
    "top-right",
    "bottom-left",
    "bottom-right",
    "maximize",
    "freeform",
    "slideover-left",
    "slideover-right"
];

function _clamp(val, minVal, maxVal) {
    if (val < minVal) return minVal;
    if (val > maxVal) return maxVal;
    return val;
}

function normalizeZone(zone) {
    var z = String(zone || "").trim().toLowerCase();
    if (z === "tl") return "top-left";
    if (z === "tr") return "top-right";
    if (z === "bl") return "bottom-left";
    if (z === "br") return "bottom-right";
    if (z === "split-left") return "left";
    if (z === "split-right") return "right";
    if (z === "split-top") return "top";
    if (z === "split-bottom") return "bottom";
    if (z === "max" || z === "full" || z === "fullscreen" || z === "maximize-primary" || z === "maximize-secondary") return "maximize";
    for (var i = 0; i < VALID_ZONES.length; i++) {
        if (VALID_ZONES[i] === z) return z;
    }
    return "";
}

function zoneLabel(zone) {
    var z = normalizeZone(zone);
    if (z === "left") return "Split Left";
    if (z === "right") return "Split Right";
    if (z === "top") return "Split Top";
    if (z === "bottom") return "Split Bottom";
    if (z === "top-left") return "Top Left";
    if (z === "top-right") return "Top Right";
    if (z === "bottom-left") return "Bottom Left";
    if (z === "bottom-right") return "Bottom Right";
    if (z === "maximize") return "Maximize";
    if (z === "freeform") return "Freeform";
    if (z === "slideover-left") return "Slide Over Left";
    if (z === "slideover-right") return "Slide Over Right";
    return "";
}

// Computes landing preview geometry strictly inside:
//   x in [margin, viewportW - margin]
//   y in [topBarH + margin, viewportH - navBarH - margin]
function computeZoneRect(zone, viewportW, viewportH, topBarH, navBarH, opts) {
    var z = normalizeZone(zone);
    if (!z) return null;

    var o = opts || {};
    var vpW = Math.max(320, Math.round(Number(viewportW) || 1600));
    var vpH = Math.max(240, Math.round(Number(viewportH) || 1068));
    var topH = Math.max(0, Math.round(Number(topBarH) || 0));
    var navH = Math.max(0, Math.round(Number(navBarH) || 0));
    var margin = Math.max(0, Math.round(o.margin !== undefined ? Number(o.margin) : DEFAULT_MARGIN));
    var gap = Math.max(0, Math.round(o.gap !== undefined ? Number(o.gap) : Math.max(8, Math.round(margin * 0.75))));
    var ratio = _clamp(
        o.splitRatio !== undefined ? Number(o.splitRatio) : DEFAULT_SPLIT_RATIO,
        0.2,
        0.8
    );

    var minX = margin;
    var minY = topH + margin;
    var usableW = Math.max(120, vpW - margin * 2);
    var usableH = Math.max(120, vpH - topH - navH - margin * 2);

    var x = minX;
    var y = minY;
    var w = usableW;
    var h = usableH;

    var halfW = Math.max(60, Math.round((usableW - gap) * ratio));
    var remW = Math.max(60, usableW - gap - halfW);
    var halfH = Math.max(60, Math.round((usableH - gap) * 0.5));
    var remH = Math.max(60, usableH - gap - halfH);
    var splitHalfH = Math.max(60, Math.round((usableH - gap) * ratio));
    var splitRemH = Math.max(60, usableH - gap - splitHalfH);

    if (z === "maximize") {
        x = minX;
        y = minY;
        w = usableW;
        h = usableH;
    } else if (z === "freeform") {
        w = Math.max(Math.min(usableW, 360), Math.round(usableW * 0.62));
        h = Math.max(Math.min(usableH, 280), Math.round(usableH * 0.68));
        x = Math.round(minX + Math.max(0, (usableW - w) / 2));
        y = Math.round(minY + Math.max(0, (usableH - h) / 2));
    } else if (z === "left") {
        x = minX;
        y = minY;
        w = halfW;
        h = usableH;
    } else if (z === "right") {
        x = minX + halfW + gap;
        y = minY;
        w = remW;
        h = usableH;
    } else if (z === "top") {
        x = minX;
        y = minY;
        w = usableW;
        h = splitHalfH;
    } else if (z === "bottom") {
        x = minX;
        y = minY + splitHalfH + gap;
        w = usableW;
        h = splitRemH;
    } else if (z === "top-left") {
        x = minX;
        y = minY;
        w = halfW;
        h = halfH;
    } else if (z === "top-right") {
        x = minX + halfW + gap;
        y = minY;
        w = remW;
        h = halfH;
    } else if (z === "bottom-left") {
        x = minX;
        y = minY + halfH + gap;
        w = halfW;
        h = remH;
    } else if (z === "bottom-right") {
        x = minX + halfW + gap;
        y = minY + halfH + gap;
        w = remW;
        h = remH;
    } else if (z === "slideover-left" || z === "slideover-right") {
        var soRatio = o.slideOverRatio !== undefined ? Number(o.slideOverRatio) : DEFAULT_SLIDEOVER_RATIO;
        var soMinW = o.slideOverMinWidth !== undefined ? Number(o.slideOverMinWidth) : DEFAULT_SLIDEOVER_MIN_W;
        var soMaxW = o.slideOverMaxWidth !== undefined ? Number(o.slideOverMaxWidth) : DEFAULT_SLIDEOVER_MAX_W;
        var soW = _clamp(Math.round(vpW * soRatio), soMinW, soMaxW);
        soW = Math.min(soW, usableW);
        w = Math.max(120, soW);
        h = usableH;
        y = minY;
        x = (z === "slideover-left") ? minX : (minX + usableW - w);
    }

    // Strict clamping inside usable viewport bounds.
    var maxX = minX + usableW;
    var maxY = minY + usableH;
    x = _clamp(Math.round(x), minX, Math.max(minX, maxX - 60));
    y = _clamp(Math.round(y), minY, Math.max(minY, maxY - 60));
    w = _clamp(Math.round(w), 60, maxX - x);
    h = _clamp(Math.round(h), 60, maxY - y);

    return {
        zone: z,
        label: zoneLabel(z),
        x: x,
        y: y,
        width: w,
        height: h
    };
}
