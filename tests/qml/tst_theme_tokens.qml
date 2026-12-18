import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/ThemeTokens.js" as ThemeTokens

TestCase {
    name: "ThemeTokens"

    function init() {
        Config.resetToDefaults();
    }

    function test_font_scale_clamping_and_integer_px() {
        compare(ThemeTokens.clampFontScale(0.5), 0.85);
        compare(ThemeTokens.clampFontScale(1.8), 1.30);
        compare(ThemeTokens.clampFontScale(1.1), 1.1);
        compare(ThemeTokens.clampFontScale(NaN), 1.0);

        const scales = [0.85, 0.9, 1.0, 1.1, 1.15, 1.2, 1.3];
        const bases = [10, 11, 12, 13, 14, 16, 18];
        for (let i = 0; i < scales.length; i++) {
            for (let j = 0; j < bases.length; j++) {
                const px = ThemeTokens.scaledFontPx(bases[j], scales[i]);
                compare(Math.floor(px), px);
                verify(px >= 9);
            }
        }
    }

    function test_radii_density_and_opacity_helpers() {
        const sharp = ThemeTokens.resolveRadii("sharp");
        compare(sharp.sm, 4);
        compare(sharp.md, 8);
        compare(sharp.lg, 12);
        compare(sharp.pill, 999);

        const rounded = ThemeTokens.resolveRadii("rounded");
        compare(rounded.sm, 10);
        compare(rounded.md, 16);
        compare(rounded.lg, 24);

        const pill = ThemeTokens.resolveRadii("pill");
        compare(pill.sm, 14);
        compare(pill.md, 22);
        compare(pill.lg, 28);

        const compact = ThemeTokens.resolveDensity("compact");
        compare(compact.pad, 10);
        compare(compact.gap, 8);

        const spacious = ThemeTokens.resolveDensity("spacious");
        compare(spacious.pad, 18);
        compare(spacious.gap, 16);

        compare(ThemeTokens.clampSurfaceOpacity(0.2), 0.65);
        compare(ThemeTokens.clampSurfaceOpacity(1.5), 1.0);
        compare(ThemeTokens.clampSurfaceOpacity(0.88), 0.88);

        compare(ThemeTokens.applyOpacityToColor("#141417", 1.0), "#ff141417");
    }

    function test_theme_singleton_reacts_to_config_and_state() {
        Config.loadConfigObject({
            theme: {
                fonts: { sans: "Noto Sans", mono: "JetBrains Mono" },
                fontScale: 1.1,
                radiusStyle: "sharp",
                density: "compact",
                surfaceOpacity: 0.80
            }
        });

        compare(Theme.fontSans, "Noto Sans");
        compare(Theme.fontMono, "JetBrains Mono");
        compare(Theme.fontScale, 1.1);
        compare(Theme.px(12), 13);
        compare(Math.floor(Theme.px(13)), Theme.px(13));
        compare(Theme.radiusSm, 4);
        compare(Theme.radiusMd, 8);
        compare(Theme.radiusLg, 12);
        compare(Theme.densityPad, 10);
        compare(Theme.densityGap, 8);
        compare(Theme.surfaceOpacity, 0.80);

        Config.setStateValue("theme.radiusStyle", "pill");
        compare(Theme.radiusMd, 22);
        Config.setStateValue("theme.density", "spacious");
        compare(Theme.densityPad, 18);
        compare(Theme.densityGap, 16);
    }
}
