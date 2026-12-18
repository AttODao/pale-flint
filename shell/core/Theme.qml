pragma Singleton

import QtQuick
import "ThemePalettes.js" as ThemePalettes
import "MotionTokens.js" as MotionTokens
import "ThemeTokens.js" as ThemeTokens

QtObject {
    id: root

    readonly property string preset: String((Config.theme && Config.theme.preset) || "monochrome")
    readonly property string mode: String((Config.theme && Config.theme.mode) || "dark")
    readonly property bool isDark: mode !== "light"
    readonly property bool isLight: mode === "light"
    readonly property bool syncFutaba: !Config.theme || Config.theme.syncFutaba !== false
    readonly property bool reducedMotion: !!(Config.theme && Config.theme.reducedMotion === true)
    readonly property var _motion: MotionTokens.resolveMotion(reducedMotion)
    readonly property int motionFast: _motion.fastMs
    readonly property int motionStandard: _motion.standardMs
    readonly property int motionEmphasized: _motion.emphasizeMs

    readonly property real fontScale: ThemeTokens.clampFontScale(
        (Config.theme && Config.theme.fontScale !== undefined) ? Config.theme.fontScale : 1.0
    )
    readonly property string radiusStyle: String((Config.theme && Config.theme.radiusStyle) || "rounded")
    readonly property var _radii: ThemeTokens.resolveRadii(radiusStyle)
    readonly property string density: String((Config.theme && Config.theme.density) || "comfortable")
    readonly property var _density: ThemeTokens.resolveDensity(density)
    readonly property real densityScale: _density.scale
    readonly property int densityPad: _density.pad
    readonly property int densityGap: _density.gap
    readonly property real surfaceOpacity: ThemeTokens.clampSurfaceOpacity(
        (Config.theme && Config.theme.surfaceOpacity !== undefined) ? Config.theme.surfaceOpacity : 0.92
    )

    readonly property string customPalettePath: String((Config.theme && Config.theme.customPalettePath) || "")
    property var _customPaletteData: null

    onCustomPalettePathChanged: _loadCustomPaletteFromPath(customPalettePath)
    Component.onCompleted: _loadCustomPaletteFromPath(customPalettePath)

    function _loadCustomPaletteFromPath(rawPath) {
        const trimmed = String(rawPath || "").trim();
        if (!trimmed) {
            _customPaletteData = null;
            return false;
        }
        const expanded = Config.expandHome(trimmed);
        if (!expanded) {
            _customPaletteData = null;
            return false;
        }
        try {
            const xhr = new XMLHttpRequest();
            const url = expanded.indexOf("file://") === 0 ? expanded : ("file://" + expanded);
            xhr.open("GET", url, false);
            xhr.send();
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText && xhr.responseText.trim().length > 0) {
                const parsed = JSON.parse(xhr.responseText);
                if (parsed && typeof parsed === "object") {
                    _customPaletteData = parsed;
                    return true;
                }
            }
        } catch (e) {
            // Missing or malformed custom palette JSON falls back to built-in preset.
        }
        _customPaletteData = null;
        return false;
    }

    function loadCustomPaletteObject(obj) {
        _customPaletteData = (obj && typeof obj === "object") ? obj : null;
    }

    readonly property var palette: ThemePalettes.resolvePalette(
        preset,
        mode,
        (Config.theme && Config.theme.colorOverrides) ? Config.theme.colorOverrides : null,
        _customPaletteData
    )

    // Color tokens matching pale-flint-v2.html & docs/design.md
    readonly property color canvas: palette.canvas
    readonly property color surface: ThemeTokens.applyOpacityToColor(
        Profile.blurEnabled ? palette.surface : palette.surfaceOpaque,
        surfaceOpacity
    )
    readonly property color surfaceSolid: palette.surfaceSolid
    readonly property color surfaceTonal: ThemeTokens.applyOpacityToColor(
        palette.surfaceTonal,
        surfaceOpacity
    )
    readonly property color surfaceHigh: palette.surfaceHigh
    readonly property color surfacePress: palette.surfacePress
    readonly property color hairline: palette.hairline
    readonly property color hairlineTop: palette.hairlineTop

    readonly property color accent: palette.accent
    readonly property color accentHover: palette.accentHover
    readonly property color accentFg: palette.accentFg

    readonly property color inkHi: palette.inkHi
    readonly property color ink: palette.ink
    readonly property color inkMuted: palette.inkMuted
    readonly property color inkFaint: palette.inkFaint

    readonly property color trackBg: palette.trackBg
    readonly property color trackFill: palette.trackFill
    readonly property color trackFillFg: palette.trackFillFg
    readonly property color focusRing: palette.focusRing
    readonly property color calEventDot: palette.calEventDot

    readonly property color danger: palette.danger
    readonly property color dangerBg: palette.dangerBg
    readonly property color ok: palette.ok
    readonly property color scrim: palette.scrim

    // Shared geometry/typography tokens
    readonly property int radiusSm: _radii.sm
    readonly property int radiusMd: _radii.md
    readonly property int radiusLg: _radii.lg
    readonly property int radiusPill: _radii.pill
    readonly property string fontSans: (Config.theme && Config.theme.fonts && Config.theme.fonts.sans)
        ? String(Config.theme.fonts.sans)
        : "Noto Sans CJK JP"
    readonly property string fontMono: (Config.theme && Config.theme.fonts && Config.theme.fonts.mono)
        ? String(Config.theme.fonts.mono)
        : "Inconsolata Nerd Font Mono"

    function px(basePx) {
        return ThemeTokens.scaledFontPx(basePx, fontScale);
    }

    function setMode(nextMode) {
        if (nextMode === "dark" || nextMode === "light") {
            Config.setStateValue("theme.mode", nextMode);
        }
    }

    function toggleMode() {
        setMode(isDark ? "light" : "dark");
    }

    function setReducedMotion(enabled) {
        Config.setStateValue("theme.reducedMotion", !!enabled);
    }

    function setFontScale(scale) {
        Config.setStateValue("theme.fontScale", ThemeTokens.clampFontScale(scale));
    }

    function setRadiusStyle(style) {
        if (style === "sharp" || style === "rounded" || style === "pill") {
            Config.setStateValue("theme.radiusStyle", style);
        }
    }

    function setDensity(nextDensity) {
        if (nextDensity === "compact" || nextDensity === "comfortable" || nextDensity === "spacious") {
            Config.setStateValue("theme.density", nextDensity);
        }
    }

    function setSurfaceOpacity(opacity) {
        Config.setStateValue("theme.surfaceOpacity", ThemeTokens.clampSurfaceOpacity(opacity));
    }

    function futabaColorsConf() {
        return ThemePalettes.formatFutabaColors(palette);
    }
}
