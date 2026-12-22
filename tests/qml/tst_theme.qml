import QtQuick
import QtTest
import "../../shell/core"

TestCase {
    id: testCase
    name: "ThemeAndFutabaTests"

    property string capturedPath: ""
    property string capturedContent: ""

    FutabaSync {
        id: futabaSync
        outputPath: "/tmp/test-futaba-colors.conf"
        futabaDetected: false
        futabaConfigured: false
        configDirExists: false
        explicitOutputOverride: false
        atomicWriter: function(path, content) {
            testCase.capturedPath = path;
            testCase.capturedContent = content;
            return true;
        }
    }

    function init() {
        Config.resetToDefaults();
        Theme.loadCustomPaletteObject(null);
        futabaSync.futabaDetected = false;
        futabaSync.futabaConfigured = false;
        futabaSync.configDirExists = false;
        futabaSync.explicitOutputOverride = false;
        capturedPath = "";
        capturedContent = "";
    }

    function test_defaultArchitecturalMineralTokens_darkOnly() {
        compare(Theme.preset, "architectural-mineral");
        compare(Theme.isMineral, true);
        compare(Theme.isDarkOnly, true);
        compare(Theme.mode, "dark");
        verify(Theme.isDark);
        verify(!Theme.isLight);
        compare(Theme.surfaceOpacity, 1.0);

        // Raw mineral palette tokens
        compare(Theme.flintBase.toString(), "#1e2125");
        compare(Theme.flintPlate.toString(), "#25292e");
        compare(Theme.flintWell.toString(), "#141619");
        compare(Theme.drawerFill.toString(), "#b81e2125");
        compare(Theme.tabIdleFill.toString(), "#d6141619");
        compare(Theme.chalkSurface.toString(), "#e6e5e0");
        compare(Theme.chalkText.toString(), "#eae9e4");
        compare(Theme.flintTextMuted.toString(), "#9aa2ae");
        compare(Theme.inkOnChalk.toString(), "#181a1d");
        compare(Theme.hairlineOuter.toString(), "#383e47");
        compare(Theme.hairlineInner.toString(), "#2d323a");
        compare(Theme.controlBorder.toString(), "#6b7380");
        compare(Theme.controlBorderOnPlate.toString(), "#78818f");
        compare(Theme.wellBorder.toString(), "#0c0e10");
        compare(Theme.wellCatchlight.toString(), "#2b3038");
        compare(Theme.sparkAmber.toString(), "#e0a35c");
        compare(Theme.sparkDim.toString(), "#5a462f");
        compare(Theme.dangerOxide.toString(), "#e68373");
        compare(Theme.dangerFill.toString(), "#9e3b2e");
        compare(Theme.dangerFg.toString(), "#eae9e4");
        compare(Theme.inkFaint.toString(), "#9aa2ae");
        compare(Theme.scrim.toString(), "#7a0c0e10");

        // Matte primary surface (no opacity translucency even if config requests it)
        compare(Theme.surface.toString(), "#1e2125");
        compare(Theme.surfaceSolid.toString(), "#1e2125");
        compare(Theme.surfaceTonal.toString(), "#25292e");
        compare(Theme.surfaceHigh.toString(), "#2d323a");
        compare(Theme.surfacePress.toString(), "#383e47");
        compare(Theme.canvas.toString(), "#141619");
        compare(Theme.accent.toString(), "#e0a35c");
        compare(Theme.accentHover.toString(), "#e8b272");
        compare(Theme.accentFg.toString(), "#181a1d");
        compare(Theme.trackBg.toString(), "#141619");
        compare(Theme.trackFill.toString(), "#e6e5e0");
        compare(Theme.trackFillFg.toString(), "#181a1d");
        compare(Theme.danger.toString(), "#e68373");
        compare(Theme.ok.toString(), "#e6e5e0");

        // Geometry tokens mapped cleanly for mineral
        compare(Theme.chamferSm, 4);
        compare(Theme.chamferMd, 6);
        compare(Theme.chamferLg, 10);
        compare(Theme.innerInset, 3);
        compare(Theme.borderWidth, 1);
        compare(Theme.sparkLineWidth, 2);
        compare(Theme.radiusSm, 4);
        compare(Theme.radiusMd, 6);
        compare(Theme.radiusLg, 10);
        compare(Theme.radiusPill, 0);

        // Dark-only enforcement: setMode("light"), toggleMode(), and config mode:"light" keep dark
        Theme.setMode("light");
        compare(Theme.mode, "dark");
        verify(Theme.isDark);
        verify(!Theme.isLight);

        Theme.toggleMode();
        compare(Theme.mode, "dark");
        verify(!Theme.isLight);

        Config.loadConfigObject({
            theme: {
                preset: "architectural-mineral",
                mode: "light",
                surfaceOpacity: 0.8
            }
        });
        compare(Theme.mode, "dark");
        verify(Theme.isDark);
        compare(Theme.canvas.toString(), "#141619");
        compare(Theme.surface.toString(), "#1e2125");
    }

    function test_futabaColorsConfFormat_architecturalMineral() {
        var expectedMineral =
            "background = #1e2125\n" +
            "key = #25292e\n" +
            "key_special = #e6e5e0\n" +
            "text = #eae9e4\n" +
            "text_special = #181a1d\n" +
            "accent = #e0a35c\n";
        compare(Theme.syncFutabaMode, "auto");
        verify(Theme.syncFutaba);
        compare(Theme.futabaColorsConf(), expectedMineral);
        compare(futabaSync.formattedContent, expectedMineral);

        // In default "auto" mode without futaba detected/configured/dir present, do not write.
        verify(!futabaSync.shouldSync);
        verify(!futabaSync.syncNow());
        compare(capturedPath, "");

        // Once futaba is detected, "auto" writes immediately.
        futabaSync.futabaDetected = true;
        verify(futabaSync.shouldSync);
        verify(futabaSync.syncNow());
        compare(capturedPath, "/tmp/test-futaba-colors.conf");
        compare(capturedContent, expectedMineral);

        // configDirExists or futabaConfigured also enables "auto".
        futabaSync.futabaDetected = false;
        verify(!futabaSync.shouldSync);
        futabaSync.configDirExists = true;
        verify(futabaSync.shouldSync);
        futabaSync.configDirExists = false;
        futabaSync.futabaConfigured = true;
        verify(futabaSync.shouldSync);

        // Explicit mode false suppresses sync even when futaba is detected.
        Config.loadConfigObject({ theme: { syncFutaba: false } });
        compare(Theme.syncFutabaMode, false);
        verify(!Theme.syncFutaba);
        verify(!futabaSync.shouldSync);
        verify(!futabaSync.syncNow());

        // Explicit mode true always syncs.
        futabaSync.futabaConfigured = false;
        Config.loadConfigObject({ theme: { syncFutaba: true } });
        compare(Theme.syncFutabaMode, true);
        verify(futabaSync.shouldSync);
        verify(futabaSync.syncNow());

        // Still emits mineral dark colors even if light mode is requested
        Theme.setMode("light");
        compare(Theme.futabaColorsConf(), expectedMineral);
        compare(capturedContent, expectedMineral);
    }

    function test_legacyMonochromeDarkAndLightTokens() {
        Config.loadConfigObject({
            theme: {
                preset: "monochrome",
                mode: "dark",
                surfaceOpacity: 0.92
            }
        });
        compare(Theme.preset, "monochrome");
        compare(Theme.isDarkOnly, false);
        compare(Theme.mode, "dark");
        verify(Theme.isDark);
        compare(Theme.canvas.toString(), "#0e0e10");
        compare(Theme.surfaceSolid.toString(), "#18181b");
        compare(Theme.surfaceTonal.toString(), "#eb222226");
        compare(Theme.accent.toString(), "#a5aeff");

        var expectedDark =
            "background = #18181b\n" +
            "key = #222226\n" +
            "key_special = #a5aeff\n" +
            "text = #e4e4e8\n" +
            "text_special = #141418\n" +
            "accent = #a5aeff\n";
        compare(Theme.futabaColorsConf(), expectedDark);

        Theme.setMode("light");
        verify(Theme.isLight);
        compare(Theme.canvas.toString(), "#ececf0");
        compare(Theme.surfaceSolid.toString(), "#fafafc");
        compare(Theme.surfaceTonal.toString(), "#ebededf1");
        compare(Theme.accent.toString(), "#211e55");
    }

    function test_everforestAndColorOverrides() {
        Config.loadConfigObject({
            theme: {
                preset: "everforest",
                mode: "dark",
                colorOverrides: {
                    accent: "#334455"
                }
            }
        });
        compare(Theme.preset, "everforest");
        compare(Theme.canvas.toString(), "#1e2326");
        compare(Theme.accent.toString(), "#334455");
    }

    function test_customPaletteFlatAndOverridesPrecedence() {
        Theme.loadCustomPaletteObject({
            canvas: "#111214",
            accent: "#445566",
            futaba: {
                accent: "#445566"
            }
        });
        compare(Theme.canvas.toString(), "#111214");
        compare(Theme.accent.toString(), "#445566");
        verify(Theme.futabaColorsConf().indexOf("accent = #445566\n") >= 0);

        Config.loadConfigObject({
            theme: {
                preset: "architectural-mineral",
                mode: "dark",
                colorOverrides: {
                    accent: "#778899"
                }
            }
        });
        compare(Theme.canvas.toString(), "#111214");
        compare(Theme.accent.toString(), "#778899");
    }

    function test_customPaletteModeBuckets() {
        Config.loadConfigObject({
            theme: {
                preset: "monochrome",
                mode: "dark"
            }
        });
        Theme.loadCustomPaletteObject({
            dark: {
                canvas: "#0a0b0d",
                accent: "#112233"
            },
            light: {
                canvas: "#f5f6f8",
                accent: "#332211"
            }
        });

        Theme.setMode("dark");
        compare(Theme.canvas.toString(), "#0a0b0d");
        compare(Theme.accent.toString(), "#112233");

        Theme.setMode("light");
        compare(Theme.canvas.toString(), "#f5f6f8");
        compare(Theme.accent.toString(), "#332211");

        Theme.loadCustomPaletteObject(null);
        compare(Theme.canvas.toString(), "#ececf0");
        compare(Theme.accent.toString(), "#211e55");
    }
}
