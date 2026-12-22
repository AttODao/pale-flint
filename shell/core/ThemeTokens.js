.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var MIN_FONT_SCALE = 0.85;
var MAX_FONT_SCALE = 1.75;
var DEFAULT_FONT_SCALE = 1.0;

var MIN_SURFACE_OPACITY = 0.65;
var MAX_SURFACE_OPACITY = 1.0;
var DEFAULT_SURFACE_OPACITY = 1.0;

var CHAMFER_SM = 4;
var CHAMFER_MD = 6;
var CHAMFER_LG = 10;
var INNER_INSET = 3;
var BORDER_WIDTH = 1;
var SPARK_LINE_WIDTH = 2;
var ISLAND_DROP_DESKTOP = 5;
var ISLAND_DROP_TABLET = 6;
var BAR_HEIGHT_DESKTOP = 34;
var BAR_HEIGHT_TABLET = 44;
var TOUCH_TARGET_MIN_DESKTOP = 26;
var TOUCH_TARGET_MIN_TABLET = 44;

function clampFontScale(v) {
    var n = Number(v);
    if (isNaN(n) || n <= 0) return DEFAULT_FONT_SCALE;
    if (n < MIN_FONT_SCALE) return MIN_FONT_SCALE;
    if (n > MAX_FONT_SCALE) return MAX_FONT_SCALE;
    return Math.round(n * 100) / 100;
}

function scaledFontPx(basePx, scale) {
    var base = Number(basePx);
    if (isNaN(base) || base <= 0) base = 12;
    return Math.max(9, Math.round(base * clampFontScale(scale)));
}

function resolveRadii(style) {
    var s = String(style || "rounded").toLowerCase();
    if (s === "sharp") {
        return { sm: 4, md: 8, lg: 12, pill: 999 };
    }
    if (s === "pill") {
        return { sm: 14, md: 22, lg: 28, pill: 999 };
    }
    return { sm: 10, md: 16, lg: 24, pill: 999 };
}

function resolveChamfers(style) {
    var s = String(style || "rounded").toLowerCase();
    var sm = CHAMFER_SM;
    var md = CHAMFER_MD;
    var lg = CHAMFER_LG;
    if (s === "sharp") {
        sm = 2;
        md = 3;
        lg = 5;
    } else if (s === "pill") {
        sm = 6;
        md = 10;
        lg = 14;
    }
    return {
        sm: sm,
        md: md,
        lg: lg,
        innerInset: INNER_INSET,
        borderWidth: BORDER_WIDTH,
        sparkLineWidth: SPARK_LINE_WIDTH,
        islandDropDesktop: ISLAND_DROP_DESKTOP,
        islandDropTablet: ISLAND_DROP_TABLET,
        pill: 0
    };
}

function resolveDensity(density) {
    var d = String(density || "comfortable").toLowerCase();
    if (d === "compact") {
        return { scale: 0.88, pad: 10, gap: 8 };
    }
    if (d === "spacious") {
        return { scale: 1.14, pad: 18, gap: 16 };
    }
    return { scale: 1.0, pad: 14, gap: 12 };
}

function clampSurfaceOpacity(v) {
    var n = Number(v);
    if (isNaN(n)) return DEFAULT_SURFACE_OPACITY;
    if (n < MIN_SURFACE_OPACITY) return MIN_SURFACE_OPACITY;
    if (n > MAX_SURFACE_OPACITY) return MAX_SURFACE_OPACITY;
    return Math.round(n * 100) / 100;
}

function applyOpacityToColor(hexColor, opacity) {
    var raw = String(hexColor || "").trim();
    if (raw.length === 0 || raw.charAt(0) !== "#") return raw;
    var rgb = "";
    if (raw.length === 7) {
        rgb = raw.slice(1);
    } else if (raw.length === 9) {
        rgb = raw.slice(3);
    } else {
        return raw;
    }
    var alphaInt = Math.max(0, Math.min(255, Math.round(clampSurfaceOpacity(opacity) * 255)));
    var alphaHex = alphaInt.toString(16);
    if (alphaHex.length < 2) alphaHex = "0" + alphaHex;
    return "#" + alphaHex + rgb;
}
