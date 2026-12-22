pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "ThemePalettes.js" as ThemePalettes
import "MotionTokens.js" as MotionTokens
import "ThemeTokens.js" as ThemeTokens
import "FileIO.js" as FileIO

QtObject {
    id: root

    readonly property string preset: String((Config.theme && (Config.theme.preset || Config.theme.palette)) || "architectural-mineral")
    readonly property bool isDarkOnly: ThemePalettes.isDarkOnlyPreset(preset)
    readonly property bool isMineral: preset === "architectural-mineral"
    readonly property string mode: isDarkOnly ? "dark" : String((Config.theme && Config.theme.mode) || "dark")
    readonly property bool isDark: mode !== "light"
    readonly property bool isLight: mode === "light"
    readonly property var syncFutabaMode: {
        if (!Config.theme || Config.theme.syncFutaba === undefined || Config.theme.syncFutaba === null) {
            return "auto";
        }
        if (Config.theme.syncFutaba === "auto") {
            return "auto";
        }
        return Config.theme.syncFutaba !== false;
    }
    readonly property bool syncFutaba: syncFutabaMode !== false
    readonly property bool reducedMotion: !!(Config.theme && Config.theme.reducedMotion === true)
    readonly property var _motion: MotionTokens.resolveMotion(reducedMotion)
    readonly property int snapFastMs: _motion.snapFastMs
    readonly property int panelTransitionMs: _motion.panelTransitionMs
    readonly property int sliderJumpMs: _motion.sliderJumpMs
    readonly property int motionFast: _motion.fastMs
    readonly property int motionStandard: _motion.standardMs
    readonly property int motionEmphasized: _motion.emphasizeMs
    readonly property int elasticReboundMs: _motion.elasticReboundMs
    readonly property real flickDeceleration: _motion.flickDeceleration
    readonly property real flickMaxVelocity: _motion.flickMaxVelocity

    readonly property real fontScale: ThemeTokens.clampFontScale(
        (Config.theme && Config.theme.fontScale !== undefined) ? Config.theme.fontScale : 1.0
    )
    readonly property string radiusStyle: String((Config.theme && Config.theme.radiusStyle) || "rounded")
    readonly property var _radii: ThemeTokens.resolveRadii(radiusStyle)
    readonly property var _chamfers: ThemeTokens.resolveChamfers(radiusStyle)
    readonly property string density: String((Config.theme && Config.theme.density) || "comfortable")
    readonly property var _density: ThemeTokens.resolveDensity(density)
    readonly property real densityScale: _density.scale
    readonly property int densityPad: _density.pad
    readonly property int densityGap: _density.gap
    readonly property real surfaceOpacity: ThemeTokens.clampSurfaceOpacity(
        (Config.theme && Config.theme.surfaceOpacity !== undefined) ? Config.theme.surfaceOpacity : ThemeTokens.DEFAULT_SURFACE_OPACITY
    )
    readonly property string badgeStyle: (Config.theme && Config.theme.badgeStyle === "accent") ? "accent" : "alert"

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
        const parsed = FileIO.readJson(expanded);
        if (parsed && typeof parsed === "object") {
            _customPaletteData = parsed;
            return true;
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

    // Architectural Mineral raw tokens (safe fallbacks for legacy presets).
    readonly property color flintBase: palette.flintBase || palette.surfaceSolid
    readonly property color flintPlate: palette.flintPlate || palette.surfaceTonal
    readonly property color flintWell: palette.flintWell || palette.canvas
    readonly property color drawerFill: palette.drawerFill || palette.surface
    readonly property color tabIdleFill: palette.tabIdleFill || palette.surfaceTonal
    readonly property color chalkSurface: palette.chalkSurface || palette.trackFill
    readonly property color chalkText: palette.chalkText || palette.inkHi
    readonly property color flintTextMuted: palette.flintTextMuted || palette.inkMuted
    readonly property color inkOnChalk: palette.inkOnChalk || palette.trackFillFg
    readonly property color hairlineOuter: palette.hairlineOuter || palette.hairline
    readonly property color hairlineInner: palette.hairlineInner || palette.hairlineTop
    readonly property color controlBorder: palette.controlBorder || palette.hairlineOuter || palette.hairline
    readonly property color controlBorderOnPlate: palette.controlBorderOnPlate || palette.controlBorder || palette.hairlineOuter || palette.hairline
    readonly property color wellBorder: palette.wellBorder || palette.hairline
    readonly property color wellCatchlight: palette.wellCatchlight || palette.hairlineTop
    readonly property color sparkAmber: palette.sparkAmber || palette.accent
    readonly property color sparkDim: palette.sparkDim || palette.trackBg
    readonly property color dangerOxide: palette.dangerOxide || palette.danger
    readonly property color dangerFill: palette.dangerFill || palette.danger
    readonly property color dangerFg: palette.dangerFg || palette.inkHi

    // Semantic color tokens (matte primary surfaces for architectural-mineral).
    readonly property color canvas: palette.canvas
    readonly property color surface: isMineral
        ? palette.surfaceOpaque
        : ThemeTokens.applyOpacityToColor(
            Profile.blurEnabled ? palette.surface : palette.surfaceOpaque,
            surfaceOpacity
        )
    readonly property color surfaceSolid: palette.surfaceSolid
    readonly property color surfaceTonal: isMineral
        ? palette.surfaceTonal
        : ThemeTokens.applyOpacityToColor(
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
    readonly property int chamferSm: _chamfers.sm
    readonly property int chamferMd: _chamfers.md
    readonly property int chamferLg: _chamfers.lg
    readonly property int innerInset: _chamfers.innerInset
    readonly property int borderWidth: _chamfers.borderWidth
    readonly property int sparkLineWidth: _chamfers.sparkLineWidth
    readonly property int islandDrop: Profile.isTablet ? _chamfers.islandDropTablet : _chamfers.islandDropDesktop
    readonly property int touchTargetMin: Profile.isTablet ? ThemeTokens.TOUCH_TARGET_MIN_TABLET : ThemeTokens.TOUCH_TARGET_MIN_DESKTOP
    readonly property int radiusSm: isMineral ? _chamfers.sm : _radii.sm
    readonly property int radiusMd: isMineral ? _chamfers.md : _radii.md
    readonly property int radiusLg: isMineral ? _chamfers.lg : _radii.lg
    readonly property int radiusPill: isMineral ? _chamfers.pill : _radii.pill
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
        if (isDarkOnly) {
            return;
        }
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
        if (isMineral) {
            return;
        }
        Config.setStateValue("theme.surfaceOpacity", ThemeTokens.clampSurfaceOpacity(opacity));
    }

    function futabaColorsConf() {
        return ThemePalettes.formatFutabaColors(palette);
    }
}
