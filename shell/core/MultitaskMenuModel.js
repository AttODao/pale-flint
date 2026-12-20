.pragma library

// Pure model helpers for the iPadOS-style top-center multitasking menu pill & popover.
// Zero Quickshell imports so qmltestrunner tests it directly.

function resolveWindowMode(activeWin, isSplitActive, isSlideOverActive) {
    if (isSlideOverActive) {
        return "slideover";
    }
    if (isSplitActive) {
        return "split";
    }
    if (activeWin && (
        activeWin.floating === true
        || (activeWin.lastIpcObject && activeWin.lastIpcObject.floating === true)
    )) {
        return "freeform";
    }
    return "fullscreen";
}

function computePillTopMargin(isTabletFullscreen, barAlwaysVisible, barHeight, reserveSpace) {
    if (barAlwaysVisible && reserveSpace) {
        var h = Number(barHeight);
        return (isFinite(h) && h > 0 ? Math.round(h) : 0) + 4;
    }
    return 6;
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
