.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Architectural Mineral (dark-only default) plus legacy monochrome & everforest presets.

var PRESETS = {
    "architectural-mineral": {
        dark: {
            // Raw Architectural Mineral tokens
            flintBase: "#1E2125",
            flintPlate: "#25292E",
            flintWell: "#141619",
            drawerFill: "#b81e2125",     // rgba(30, 33, 37, 0.72) — zero blur
            tabIdleFill: "#d6141619",    // rgba(20, 22, 25, 0.84) — zero blur
            chalkSurface: "#E6E5E0",
            chalkText: "#EAE9E4",
            flintTextMuted: "#9AA2AE",
            inkOnChalk: "#181A1D",
            hairlineOuter: "#383E47",
            hairlineInner: "#2D323A",
            controlBorder: "#6B7380",
            controlBorderOnPlate: "#78818F",
            wellBorder: "#0C0E10",
            wellCatchlight: "#2B3038",
            sparkAmber: "#E0A35C",
            sparkDim: "#5A462F",
            dangerOxide: "#E68373",
            dangerFill: "#9E3B2E",
            dangerFg: "#EAE9E4",

            // Semantic compatibility keys for all surfaces
            canvas: "#141619",
            surface: "#1E2125",
            surfaceOpaque: "#1E2125",
            surfaceSolid: "#1E2125",
            surfaceTonal: "#25292E",
            surfaceHigh: "#2D323A",
            surfacePress: "#383E47",
            hairline: "#383E47",
            hairlineTop: "#2D323A",
            accent: "#E0A35C",
            accentHover: "#E8B272",
            accentFg: "#181A1D",
            inkHi: "#EAE9E4",
            ink: "#EAE9E4",
            inkMuted: "#9AA2AE",
            inkFaint: "#9AA2AE",
            trackBg: "#141619",
            trackFill: "#E6E5E0",
            trackFillFg: "#181A1D",
            focusRing: "#E0A35C",
            calEventDot: "#E0A35C",
            danger: "#E68373",
            dangerBg: "#299E3B2E",
            ok: "#E6E5E0",
            scrim: "#7a0c0e10",          // rgba(12, 14, 16, 0.48) — solid dim, NO blur
            futaba: {
                background: "#1e2125",
                key: "#25292e",
                key_special: "#e6e5e0",
                text: "#eae9e4",
                text_special: "#181a1d",
                accent: "#e0a35c"
            }
        }
    },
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
            accent: "#A5AEFF",
            accentHover: "#BAC1FF",
            accentFg: "#141418",
            sparkAmber: "#B4B8F8",
            sparkDim: "#3E3B7A",
            hairlineOuter: "#3A3A42",
            hairlineInner: "#2C2C33",
            controlBorder: "#71717A",
            controlBorderOnPlate: "#7A7A84",
            inkHi: "#f4f4f6",
            ink: "#e4e4e8",
            inkMuted: "#9898a2",
            inkFaint: "#868690",
            trackBg: "#1affffff",        // rgba(255, 255, 255, 0.10)
            trackFill: "#e8e8ee",
            trackFillFg: "#141418",
            focusRing: "#b8f4f4f8",      // rgba(244, 244, 248, 0.72)
            calEventDot: "#a1a1ad",
            danger: "#d46a72",
            dangerFill: "#9E353E",
            dangerFg: "#F4F4F6",
            dangerBg: "#29d46a72",       // rgba(212, 106, 114, 0.16)
            ok: "#6ea88b",
            scrim: "#7a000000",          // rgba(0, 0, 0, 0.48)
            futaba: {
                background: "#18181b",
                key: "#222226",
                key_special: "#a5aeff",
                text: "#e4e4e8",
                text_special: "#141418",
                accent: "#a5aeff"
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
            hairlineInner: "#26121216",
            hairlineTop: "#d9ffffff",    // rgba(255, 255, 255, 0.85)
            controlBorder: "#767680",
            controlBorderOnPlate: "#6E6E78",
            accent: "#211E55",
            accentHover: "#2c2870",
            accentFg: "#f7f7fb",
            inkHi: "#121216",
            ink: "#1e1e24",
            inkMuted: "#64646f",
            inkFaint: "#64646f",
            trackBg: "#1714141a",        // rgba(20, 20, 26, 0.09)
            trackFill: "#211E55",
            trackFillFg: "#f7f7fb",
            focusRing: "#211E55",
            calEventDot: "#211E55",
            danger: "#b8424c",
            dangerFill: "#A6333D",
            dangerFg: "#FAFAFC",
            dangerBg: "#1fb8424c",       // rgba(184, 66, 76, 0.12)
            ok: "#367856",
            scrim: "#470e0e14",          // rgba(14, 14, 20, 0.28)
            futaba: {
                background: "#fafafc",
                key: "#ededf1",
                key_special: "#211e55",
                text: "#1e1e24",
                text_special: "#f7f7fb",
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
            controlBorder: "#7F8D86",
            controlBorderOnPlate: "#86948D",
            accent: "#a7c080",
            accentHover: "#b5cc91",
            accentFg: "#1e2326",
            inkHi: "#e6dec8",
            ink: "#d3c6aa",
            inkMuted: "#9da9a0",
            inkFaint: "#939f91",
            trackBg: "#1ad3c6aa",
            trackFill: "#a7c080",
            trackFillFg: "#1e2326",
            focusRing: "#b8a7c080",
            calEventDot: "#a7c080",
            danger: "#e67e80",
            dangerFill: "#9E3B3E",
            dangerFg: "#F4EFE2",
            dangerBg: "#29e67e80",
            ok: "#83c092",
            scrim: "#7a000000",
            futaba: {
                background: "#272e33",
                key: "#2e383c",
                key_special: "#a7c080",
                text: "#d3c6aa",
                text_special: "#1e2326",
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
            hairlineInner: "#265c6a72",
            hairlineTop: "#d9ffffff",
            controlBorder: "#7C8272",
            controlBorderOnPlate: "#737969",
            accent: "#556300",
            accentHover: "#465200",
            accentFg: "#fdf6e3",
            inkHi: "#3c474d",
            ink: "#5c6a72",
            inkMuted: "#596658",
            inkFaint: "#596658",
            trackBg: "#175c6a72",
            trackFill: "#556300",
            trackFillFg: "#fdf6e3",
            focusRing: "#556300",
            calEventDot: "#556300",
            danger: "#B8322F",
            dangerFill: "#B8322F",
            dangerFg: "#fdf6e3",
            dangerBg: "#1fB8322F",
            ok: "#226B4E",
            scrim: "#471e2326",
            futaba: {
                background: "#fdf6e3",
                key: "#f4f0d9",
                key_special: "#556300",
                text: "#3c474d",
                text_special: "#fdf6e3",
                accent: "#556300"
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

function isDarkOnlyPreset(presetName) {
    var preset = PRESETS[presetName] || PRESETS["architectural-mineral"];
    return !preset.light;
}

function resolvePalette(presetName, mode, overrides, customPaletteObj) {
    var preset = PRESETS[presetName] || PRESETS["architectural-mineral"];
    var variantKey = (preset.light && mode === "light") ? "light" : "dark";
    var variant = preset[variantKey] || preset.dark;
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
    var f = (palette && palette.futaba) ? palette.futaba : PRESETS["architectural-mineral"].dark.futaba;
    return [
        "background = " + f.background,
        "key = " + f.key,
        "key_special = " + f.key_special,
        "text = " + f.text,
        "text_special = " + f.text_special,
        "accent = " + f.accent
    ].join("\n") + "\n";
}
