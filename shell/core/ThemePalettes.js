.pragma library

// Exact color palettes matching docs/mock/pale-flint-v2.html & docs/design.md.
// Pure Neutral Monochrome + Deep Indigo #211E55 (no lavender glow borders).

var PRESETS = {
    monochrome: {
        dark: {
            canvas: "#0e0e10",
            surface: "#db18181b",        // rgba(24, 24, 27, 0.86)
            surfaceOpaque: "#f218181b",  // rgba(24, 24, 27, 0.95) for blur=false (tablet)
            surfaceSolid: "#18181b",
            surfaceTonal: "#222226",
            surfaceHigh: "#2b2b30",
            surfacePress: "#34343b",
            hairline: "#14ffffff",       // rgba(255, 255, 255, 0.08)
            hairlineTop: "#1fffffff",    // rgba(255, 255, 255, 0.12)
            accent: "#211E55",
            accentHover: "#2a266b",
            accentFg: "#f4f4f8",
            inkHi: "#f4f4f6",
            ink: "#e4e4e8",
            inkMuted: "#9898a2",
            inkFaint: "#5c5c66",
            trackBg: "#1affffff",        // rgba(255, 255, 255, 0.10)
            trackFill: "#e8e8ee",
            trackFillFg: "#141418",
            focusRing: "#b8f4f4f8",      // rgba(244, 244, 248, 0.72)
            calEventDot: "#a1a1ad",
            danger: "#d46a72",
            dangerBg: "#29d46a72",       // rgba(212, 106, 114, 0.16)
            ok: "#6ea88b",
            scrim: "#7a000000",          // rgba(0, 0, 0, 0.48)
            futaba: {
                background: "#18181b",
                key: "#f4f4f618",
                key_special: "#211e55cc",
                text: "#e4e4e8",
                text_special: "#9898a2",
                accent: "#211e55"
            }
        },
        light: {
            canvas: "#ececf0",
            surface: "#dbfafafc",        // rgba(250, 250, 252, 0.86)
            surfaceOpaque: "#f5fafafc",  // rgba(250, 250, 252, 0.96) for blur=false (tablet)
            surfaceSolid: "#fafafc",
            surfaceTonal: "#ededf1",
            surfaceHigh: "#e2e2e8",
            surfacePress: "#d5d5de",
            hairline: "#14121216",       // rgba(18, 18, 22, 0.08)
            hairlineTop: "#d9ffffff",    // rgba(255, 255, 255, 0.85)
            accent: "#211E55",
            accentHover: "#2c2870",
            accentFg: "#f7f7fb",
            inkHi: "#121216",
            ink: "#1e1e24",
            inkMuted: "#64646f",
            inkFaint: "#9e9ea9",
            trackBg: "#1714141a",        // rgba(20, 20, 26, 0.09)
            trackFill: "#211E55",
            trackFillFg: "#f7f7fb",
            focusRing: "#73211e55",      // rgba(33, 30, 85, 0.45)
            calEventDot: "#211E55",
            danger: "#b8424c",
            dangerBg: "#1fb8424c",       // rgba(184, 66, 76, 0.12)
            ok: "#367856",
            scrim: "#470e0e14",          // rgba(14, 14, 20, 0.28)
            futaba: {
                background: "#fafafc",
                key: "#12121612",
                key_special: "#211e55",
                text: "#1e1e24",
                text_special: "#64646f",
                accent: "#211e55"
            }
        }
    },
    everforest: {
        dark: {
            canvas: "#1e2326",
            surface: "#db272e33",
            surfaceOpaque: "#f2272e33",
            surfaceSolid: "#272e33",
            surfaceTonal: "#2e383c",
            surfaceHigh: "#374145",
            surfacePress: "#414b50",
            hairline: "#14d3c6aa",
            hairlineTop: "#1fd3c6aa",
            accent: "#a7c080",
            accentHover: "#b5cc91",
            accentFg: "#1e2326",
            inkHi: "#e6dec8",
            ink: "#d3c6aa",
            inkMuted: "#9da9a0",
            inkFaint: "#7a8478",
            trackBg: "#1ad3c6aa",
            trackFill: "#a7c080",
            trackFillFg: "#1e2326",
            focusRing: "#b8a7c080",
            calEventDot: "#a7c080",
            danger: "#e67e80",
            dangerBg: "#29e67e80",
            ok: "#83c092",
            scrim: "#7a000000",
            futaba: {
                background: "#272e33",
                key: "#d3c6aa18",
                key_special: "#a7c080cc",
                text: "#d3c6aa",
                text_special: "#9da9a0",
                accent: "#a7c080"
            }
        },
        light: {
            canvas: "#f3ead3",
            surface: "#dbfdf6e3",
            surfaceOpaque: "#f5fdf6e3",
            surfaceSolid: "#fdf6e3",
            surfaceTonal: "#f4f0d9",
            surfaceHigh: "#efebd4",
            surfacePress: "#e6e2cc",
            hairline: "#145c6a72",
            hairlineTop: "#d9ffffff",
            accent: "#8da101",
            accentHover: "#7a8c00",
            accentFg: "#fdf6e3",
            inkHi: "#3c474d",
            ink: "#5c6a72",
            inkMuted: "#829181",
            inkFaint: "#a6b0a0",
            trackBg: "#175c6a72",
            trackFill: "#8da101",
            trackFillFg: "#fdf6e3",
            focusRing: "#738da101",
            calEventDot: "#8da101",
            danger: "#f85552",
            dangerBg: "#1ff85552",
            ok: "#35a77c",
            scrim: "#471e2326",
            futaba: {
                background: "#fdf6e3",
                key: "#5c6a7214",
                key_special: "#8da101",
                text: "#5c6a72",
                text_special: "#829181",
                accent: "#8da101"
            }
        }
    }
};

function _mergeTokens(target, src) {
    if (!src || typeof src !== "object") return;
    for (var key in src) {
        if (!Object.prototype.hasOwnProperty.call(src, key)) continue;
        if (key === "futaba" && src.futaba && typeof src.futaba === "object") {
            if (!target.futaba || typeof target.futaba !== "object") {
                target.futaba = {};
            }
            for (var fk in src.futaba) {
                if (Object.prototype.hasOwnProperty.call(src.futaba, fk)) {
                    target.futaba[fk] = src.futaba[fk];
                }
            }
        } else {
            target[key] = src[key];
        }
    }
}

function resolvePalette(presetName, mode, overrides, customPaletteObj) {
    var preset = PRESETS[presetName] || PRESETS.monochrome;
    var variantKey = (mode === "light") ? "light" : "dark";
    var variant = preset[variantKey];
    var result = {};
    var key;
    for (key in variant) {
        if (Object.prototype.hasOwnProperty.call(variant, key)) {
            if (key === "futaba") {
                result.futaba = {};
                for (var fk in variant.futaba) {
                    if (Object.prototype.hasOwnProperty.call(variant.futaba, fk)) {
                        result.futaba[fk] = variant.futaba[fk];
                    }
                }
            } else {
                result[key] = variant[key];
            }
        }
    }

    if (customPaletteObj && typeof customPaletteObj === "object") {
        var hasModeBuckets = (customPaletteObj.dark && typeof customPaletteObj.dark === "object")
            || (customPaletteObj.light && typeof customPaletteObj.light === "object");
        if (hasModeBuckets) {
            if (customPaletteObj[variantKey] && typeof customPaletteObj[variantKey] === "object") {
                _mergeTokens(result, customPaletteObj[variantKey]);
            }
        } else {
            _mergeTokens(result, customPaletteObj);
        }
    }

    _mergeTokens(result, overrides);
    return result;
}

function formatFutabaColors(palette) {
    var f = (palette && palette.futaba) ? palette.futaba : PRESETS.monochrome.dark.futaba;
    return [
        "background = " + f.background,
        "key = " + f.key,
        "key_special = " + f.key_special,
        "text = " + f.text,
        "text_special = " + f.text_special,
        "accent = " + f.accent
    ].join("\n") + "\n";
}
