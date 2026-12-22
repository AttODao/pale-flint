.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure model helpers for the iPadOS-style top-center multitasking menu pill & popover.
// Zero Quickshell imports so qmltestrunner tests it directly.

function resolveWindowMode(activeWin, isActiveWinInSplit, isSlideOverActive) {
    if (isSlideOverActive) {
        return "slideover";
    }
    if (activeWin && (
        activeWin.floating === true
        || (activeWin.lastIpcObject && activeWin.lastIpcObject.floating === true)
    )) {
        return "freeform";
    }
    if (isActiveWinInSplit) {
        return "split";
    }
    return "fullscreen";
}

function computePillTopMargin(isTabletFullscreen, barAlwaysVisible, barHeight, reserveSpace) {
    if (isTabletFullscreen && barAlwaysVisible && reserveSpace) {
        return 0;
    }
    if (isTabletFullscreen) {
        return 4;
    }
    var h = Number(barHeight);
    return (isFinite(h) && h > 0 ? Math.round(h) : 40) + 4;
}

function computePopoverTopMargin(isTabletFullscreen, barAlwaysVisible, barHeight, reserveSpace) {
    var bh = (Number(barHeight) > 0) ? Math.round(Number(barHeight)) : (isTabletFullscreen ? 28 : 40);
    if (isTabletFullscreen && barAlwaysVisible && reserveSpace) {
        return bh + 8;
    }
    if (isTabletFullscreen) {
        return 40;
    }
    return bh + 38;
}

function buildActions(mode, slideOverEnabled) {
    var m = String(mode || "fullscreen").trim().toLowerCase();
    var allowSlideOver = slideOverEnabled !== false;
    var actions = [
        {
            id: "fullscreen",
            label: "Full Screen",
            icon: "󰊓",
            variant: m === "fullscreen" ? "accent" : "tonal",
            active: m === "fullscreen"
        },
        {
            id: "split",
            label: "Split View",
            icon: "󰤼",
            variant: m === "split" ? "accent" : "tonal",
            active: m === "split"
        }
    ];

    if (allowSlideOver) {
        actions.push({
            id: "slideover",
            label: "Slide Over",
            icon: "󰯌",
            variant: m === "slideover" ? "accent" : "tonal",
            active: m === "slideover"
        });
    }

    actions.push({
        id: "freeform",
        label: "Freeform",
        icon: "󰖲",
        variant: m === "freeform" ? "accent" : "tonal",
        active: m === "freeform"
    });

    if (m === "split") {
        actions.push({
            id: "swap",
            label: "Swap",
            icon: "󰓡",
            variant: "tonal",
            active: false
        });
        actions.push({
            id: "ratio",
            label: "Ratio",
            icon: "󰹑",
            variant: "tonal",
            active: false
        });
    } else if (m === "freeform") {
        actions.push({
            id: "corner",
            label: "Snap Corner",
            icon: "󰹑",
            variant: "tonal",
            active: false
        });
        actions.push({
            id: "stash",
            label: "Stash",
            icon: "󰁍",
            variant: "tonal",
            active: false
        });
    }

    actions.push({
        id: "close",
        label: "Close",
        icon: "󰅖",
        variant: "danger",
        active: false
    });

    return actions;
}
