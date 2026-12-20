.pragma library

// Pure gesture activation & drop-zone classifier for dragging tablet Dock icons
// directly into Split View or Slide Over.
// Zero Quickshell imports so qmltestrunner tests it directly.

var DRAG_ACTIVATE_UP_PX = 28;
var CANCEL_BAND_BUFFER_PX = 36;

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
        if (x < w * 0.24) return "split-left";
        if (x > w * 0.76) return "split-right";
        if (x < w * 0.5) return "slideover-left";
        return "slideover-right";
    }
    if (y < h * 0.35) return "split-top";
    if (y > h * 0.65) return "split-bottom";
    return "slideover-right";
}
