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
        compare(ThemeTokens.clampFontScale(1.75), 1.75);
        compare(ThemeTokens.clampFontScale(1.8), 1.75);
        compare(ThemeTokens.clampFontScale(2.5), 1.75);
        compare(ThemeTokens.clampFontScale(1.1), 1.1);
        compare(ThemeTokens.clampFontScale(NaN), 1.0);

        const scales = [0.85, 0.9, 1.0, 1.1, 1.15, 1.2, 1.3, 1.5, 1.75];
        const bases = [10, 11, 12, 13, 14, 16, 18];
        for (let i = 0; i < scales.length; i++) {
            for (let j = 0; j < bases.length; j++) {
                const px = ThemeTokens.scaledFontPx(bases[j], scales[i]);
                compare(Math.floor(px), px);
                verify(px >= 9);
            }
        }
    }

    function test_chamfers_radii_density_and_opacity_helpers() {
        compare(ThemeTokens.DEFAULT_SURFACE_OPACITY, 1.0);

        const chamfers = ThemeTokens.resolveChamfers("rounded");
        compare(chamfers.sm, 4);
        compare(chamfers.md, 6);
        compare(chamfers.lg, 10);
        compare(chamfers.innerInset, 3);
        compare(chamfers.borderWidth, 1);
        compare(chamfers.sparkLineWidth, 2);
        compare(chamfers.islandDropDesktop, 5);
        compare(chamfers.islandDropTablet, 6);
        compare(chamfers.pill, 0);

        const sharpChamfers = ThemeTokens.resolveChamfers("sharp");
        compare(sharpChamfers.sm, 2);
        compare(sharpChamfers.md, 3);
        compare(sharpChamfers.lg, 5);

        const pillChamfers = ThemeTokens.resolveChamfers("pill");
        compare(pillChamfers.sm, 6);
        compare(pillChamfers.md, 10);
        compare(pillChamfers.lg, 14);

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
        compare(ThemeTokens.clampSurfaceOpacity(NaN), 1.0);

        compare(ThemeTokens.applyOpacityToColor("#141417", 1.0), "#ff141417");
    }

    function test_theme_singleton_reacts_to_config_and_state() {
        // Default architectural-mineral exposes chamfer geometry on radiusSm/Md/Lg/Pill
        compare(Theme.preset, "architectural-mineral");
        compare(Theme.chamferSm, 4);
        compare(Theme.chamferMd, 6);
        compare(Theme.chamferLg, 10);
        compare(Theme.radiusSm, 4);
        compare(Theme.radiusMd, 6);
        compare(Theme.radiusLg, 10);
        compare(Theme.radiusPill, 0);
        compare(Theme.islandDrop, 5);
        compare(Theme.touchTargetMin, 26);

        Config.loadConfigObject({
            profile: "tablet",
            theme: {
                preset: "monochrome",
                fonts: { sans: "Noto Sans", mono: "JetBrains Mono" },
                fontScale: 1.1,
                radiusStyle: "sharp",
                density: "compact",
                surfaceOpacity: 0.80
            }
        });

        compare(Theme.islandDrop, 6);
        compare(Theme.touchTargetMin, 44);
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
