.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Pure 45-degree chamfer geometry and telemetry math helpers (zero Quickshell imports).

var EPS = 1e-6;

function _num(v, fallback) {
    var n = Number(v);
    return (isNaN(n) || !isFinite(n)) ? fallback : n;
}

function clampChamfer(size, w, h) {
    var width = _num(w, 0);
    var height = _num(h, 0);
    if (width <= 0 || height <= 0) {
        return 0;
    }
    var raw = Math.max(0, _num(size, 0));
    var maxSize = Math.min(width, height) / 2;
    return Math.min(raw, maxSize);
}

function _resolveCorners(opts) {
    if (!opts || typeof opts !== "object") {
        return { tl: true, tr: true, bl: true, br: true };
    }
    var anyExplicit = (opts.chamferTL !== undefined)
        || (opts.chamferTR !== undefined)
        || (opts.chamferBL !== undefined)
        || (opts.chamferBR !== undefined);
    if (!anyExplicit) {
        return { tl: true, tr: true, bl: true, br: true };
    }
    return {
        tl: !!opts.chamferTL,
        tr: !!opts.chamferTR,
        bl: !!opts.chamferBL,
        br: !!opts.chamferBR
    };
}

function _resolveSizeOpt(opts) {
    if (!opts || typeof opts !== "object") {
        return 0;
    }
    if (opts.size !== undefined) {
        return _num(opts.size, 0);
    }
    if (opts.chamferSize !== undefined) {
        return _num(opts.chamferSize, 0);
    }
    return 0;
}

function _pushUnique(pts, x, y) {
    if (pts.length > 0) {
        var prev = pts[pts.length - 1];
        if (Math.abs(prev.x - x) <= EPS && Math.abs(prev.y - y) <= EPS) {
            return;
        }
    }
    pts.push({ x: x, y: y });
}

function _buildRectChamferPoints(ox, oy, w, h, size, corners) {
    var c = clampChamfer(size, w, h);
    var tlC = corners.tl ? c : 0;
    var trC = corners.tr ? c : 0;
    var brC = corners.br ? c : 0;
    var blC = corners.bl ? c : 0;

    var pts = [];

    // Top-left
    if (tlC > 0) {
        _pushUnique(pts, ox, oy + tlC);
        _pushUnique(pts, ox + tlC, oy);
    } else {
        _pushUnique(pts, ox, oy);
    }

    // Top-right
    if (trC > 0) {
        _pushUnique(pts, ox + w - trC, oy);
        _pushUnique(pts, ox + w, oy + trC);
    } else {
        _pushUnique(pts, ox + w, oy);
    }

    // Bottom-right
    if (brC > 0) {
        _pushUnique(pts, ox + w, oy + h - brC);
        _pushUnique(pts, ox + w - brC, oy + h);
    } else {
        _pushUnique(pts, ox + w, oy + h);
    }

    // Bottom-left
    if (blC > 0) {
        _pushUnique(pts, ox + blC, oy + h);
        _pushUnique(pts, ox, oy + h - blC);
    } else {
        _pushUnique(pts, ox, oy + h);
    }

    // Drop duplicate closing point if it coincides with the first vertex.
    if (pts.length > 1) {
        var first = pts[0];
        var last = pts[pts.length - 1];
        if (Math.abs(first.x - last.x) <= EPS && Math.abs(first.y - last.y) <= EPS) {
            pts.pop();
        }
    }

    return pts;
}

function chamferPoints(w, h, opts) {
    var width = _num(w, 0);
    var height = _num(h, 0);
    if (width <= 0 || height <= 0) {
        return [];
    }
    var corners = _resolveCorners(opts);
    var size = _resolveSizeOpt(opts);
    return _buildRectChamferPoints(0, 0, width, height, size, corners);
}

function insetPoints(w, h, inset, opts) {
    var width = _num(w, 0);
    var height = _num(h, 0);
    if (width <= 0 || height <= 0) {
        return [];
    }
    var d = Math.max(0, _num(inset, 0));
    var iw = width - d * 2;
    var ih = height - d * 2;
    if (iw <= 0 || ih <= 0) {
        return [];
    }
    var corners = _resolveCorners(opts);
    var outerSize = clampChamfer(_resolveSizeOpt(opts), width, height);
    // Offset perpendicular to a 45-degree edge shrinks each axis leg by d * (sqrt(2) - 1).
    var innerSize = outerSize > 0
        ? Math.max(0, outerSize - d * (Math.SQRT2 - 1))
        : 0;
    return _buildRectChamferPoints(d, d, iw, ih, innerSize, corners);
}

function cornerNotchPoints(w, h, chamferSize, notchSize) {
    var width = _num(w, 0);
    var height = _num(h, 0);
    if (width <= 0 || height <= 0) {
        return [];
    }
    var c = clampChamfer(chamferSize, width, height);
    var maxNotch = c > 0 ? c : Math.min(width, height) / 2;
    var rawNotch = (notchSize === undefined || notchSize === null)
        ? maxNotch
        : Math.max(0, _num(notchSize, 0));
    var n = Math.min(rawNotch, maxNotch);
    if (n <= 0) {
        return [];
    }
    return [
        { x: width - n, y: 0 },
        { x: width, y: 0 },
        { x: width, y: n }
    ];
}

function openBorderSegments(w, h, opts) {
    var width = _num(w, 0);
    var height = _num(h, 0);
    if (width <= 0 || height <= 0) {
        return [];
    }
    var o = (opts && typeof opts === "object") ? opts : {};
    var d = Math.max(0, _num(o.inset, 0));
    var iw = width - d * 2;
    var ih = height - d * 2;
    if (iw <= 0 || ih <= 0) {
        return [];
    }
    var ox = d;
    var oy = d;

    var corners = _resolveCorners(o);
    var outerSize = clampChamfer(_resolveSizeOpt(o), width, height);
    var c = outerSize > 0
        ? clampChamfer(Math.max(0, outerSize - d * (Math.SQRT2 - 1)), iw, ih)
        : 0;

    var tlC = corners.tl ? c : 0;
    var trC = corners.tr ? c : 0;
    var brC = corners.br ? c : 0;
    var blC = corners.bl ? c : 0;

    var openBottom = !!o.openBottom;
    var gapStartRaw = (o.topGapStart !== undefined) ? _num(o.topGapStart, -1) : -1;
    var gapEndRaw = (o.topGapEnd !== undefined) ? _num(o.topGapEnd, -1) : -1;

    var topStartX = ox + tlC;
    var topEndX = ox + iw - trC;
    var hasGap = (gapStartRaw >= 0 && gapEndRaw > gapStartRaw);
    var gs = 0;
    var ge = 0;
    if (hasGap) {
        gs = Math.max(topStartX, gapStartRaw);
        ge = Math.min(topEndX, gapEndRaw);
        if (ge <= gs + EPS) {
            hasGap = false;
        }
    }

    var segments = [];
    var current = [];

    // Left edge (bottom-to-top). When openBottom, start at full bottom (oy + ih).
    var leftStartY = openBottom ? (oy + ih) : (oy + ih - blC);
    _pushUnique(current, ox, leftStartY);
    _pushUnique(current, ox, oy + tlC);
    if (tlC > 0) {
        _pushUnique(current, topStartX, oy);
    }

    // Top edge (left-to-right), optionally split by [gs, ge].
    if (hasGap) {
        if (gs > topStartX + EPS) {
            _pushUnique(current, gs, oy);
        }
        if (current.length >= 2) {
            segments.push(current);
        }
        current = [];
        _pushUnique(current, ge, oy);
        if (topEndX > ge + EPS) {
            _pushUnique(current, topEndX, oy);
        }
    } else {
        _pushUnique(current, topEndX, oy);
    }

    // Top-right chamfer + right edge (top-to-bottom).
    if (trC > 0) {
        _pushUnique(current, ox + iw, oy + trC);
    }
    var rightEndY = openBottom ? (oy + ih) : (oy + ih - brC);
    _pushUnique(current, ox + iw, rightEndY);

    // Bottom edge (right-to-left) unless openBottom.
    if (!openBottom) {
        if (brC > 0) {
            _pushUnique(current, ox + iw - brC, oy + ih);
        }
        _pushUnique(current, ox + blC, oy + ih);
        if (blC > 0) {
            _pushUnique(current, ox, oy + ih - blC);
        }
    }

    if (current.length >= 2) {
        segments.push(current);
    }

    return segments;
}

function pointsToSvgPath(pts, closed) {
    var arr = ListUtil.isListLike(pts) ? ListUtil.toArray(pts) : [];
    if (arr.length === 0) {
        return "";
    }
    var parts = ["M " + _fmt(arr[0].x) + " " + _fmt(arr[0].y)];
    for (var i = 1; i < arr.length; i++) {
        parts.push("L " + _fmt(arr[i].x) + " " + _fmt(arr[i].y));
    }
    if (closed) {
        parts.push("Z");
    }
    return parts.join(" ");
}

function segmentsToSvgPath(segments) {
    var list = ListUtil.isListLike(segments) ? ListUtil.toArray(segments) : [];
    var parts = [];
    for (var i = 0; i < list.length; i++) {
        var seg = list[i];
        var d = pointsToSvgPath(seg, false);
        if (d.length > 0) {
            parts.push(d);
        }
    }
    return parts.join(" ");
}

function _fmt(v) {
    var n = _num(v, 0);
    return String(Math.round(n * 100) / 100);
}

function sparklinePoints(values, w, h, maxSamples) {
    var width = _num(w, 0);
    var height = _num(h, 0);
    if (width <= 0 || height <= 0) {
        return [];
    }
    var raw = ListUtil.isListLike(values) ? ListUtil.toArray(values) : [];
    var clean = [];
    for (var i = 0; i < raw.length; i++) {
        var v = Number(raw[i]);
        if (!isNaN(v) && isFinite(v)) {
            clean.push(v);
        }
    }
    if (clean.length === 0) {
        return [];
    }
    var limit = Math.max(1, Math.floor(_num(maxSamples, 24)));
    var slice = clean.length > limit ? clean.slice(clean.length - limit) : clean;
    if (slice.length === 1) {
        return [{ x: 0, y: height / 2 }];
    }

    var minVal = slice[0];
    var maxVal = slice[0];
    for (var j = 1; j < slice.length; j++) {
        if (slice[j] < minVal) minVal = slice[j];
        if (slice[j] > maxVal) maxVal = slice[j];
    }
    var span = maxVal - minVal;
    var stepX = width / (slice.length - 1);
    var pts = [];
    for (var k = 0; k < slice.length; k++) {
        var norm = span > EPS ? (slice[k] - minVal) / span : 0.5;
        pts.push({
            x: k * stepX,
            y: height - norm * height
        });
    }
    return pts;
}

function segmentRects(count, value, w, h, gap) {
    var width = _num(w, 0);
    var height = Math.max(0, _num(h, 0));
    var n = Math.max(1, Math.floor(_num(count, 5)));
    var v = Math.max(0, Math.min(1, _num(value, 0)));
    var g = (gap === undefined || gap === null) ? 2 : Math.max(0, _num(gap, 0));
    var totalGap = g * (n - 1);
    var segW = (width > 0 && width > totalGap) ? (width - totalGap) / n : 0;
    var filledCount = Math.round(v * n);
    var rects = [];
    for (var i = 0; i < n; i++) {
        rects.push({
            index: i,
            x: i * (segW + g),
            y: 0,
            width: segW,
            height: height,
            filled: i < filledCount
        });
    }
    return rects;
}
