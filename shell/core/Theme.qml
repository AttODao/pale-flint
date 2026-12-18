pragma Singleton

import QtQuick
import "ThemePalettes.js" as ThemePalettes
import "MotionTokens.js" as MotionTokens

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

    readonly property var palette: ThemePalettes.resolvePalette(
        preset,
        mode,
        (Config.theme && Config.theme.colorOverrides) ? Config.theme.colorOverrides : null
    )

    // Color tokens matching pale-flint-v2.html & docs/design.md
    readonly property color canvas: palette.canvas
    readonly property color surface: Profile.blurEnabled ? palette.surface : palette.surfaceOpaque
    readonly property color surfaceSolid: palette.surfaceSolid
    readonly property color surfaceTonal: palette.surfaceTonal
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
    readonly property int radiusSm: 8
    readonly property int radiusMd: 14
    readonly property int radiusLg: 20
    readonly property int radiusPill: 9999
    readonly property string fontSans: "Noto Sans CJK JP"
    readonly property string fontMono: "Inconsolata Nerd Font Mono"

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

    function futabaColorsConf() {
        return ThemePalettes.formatFutabaColors(palette);
    }
}
