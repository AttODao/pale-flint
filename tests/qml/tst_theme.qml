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
        atomicWriter: function(path, content) {
            testCase.capturedPath = path;
            testCase.capturedContent = content;
            return true;
        }
    }

    function init() {
        Config.resetToDefaults();
        Theme.loadCustomPaletteObject(null);
        capturedPath = "";
        capturedContent = "";
    }

    function test_darkMonochromeTokens() {
        compare(Theme.preset, "monochrome");
        compare(Theme.mode, "dark");
        verify(Theme.isDark);
        compare(Theme.canvas.toString(), "#0e0e10");
        compare(Theme.surfaceSolid.toString(), "#18181b");
        compare(Theme.surfaceTonal.toString(), "#eb222226");
        compare(Theme.surfaceHigh.toString(), "#2b2b30");
        compare(Theme.accent.toString(), "#211e55");
        compare(Theme.accentHover.toString(), "#2a266b");
        compare(Theme.accentFg.toString(), "#f4f4f8");
        compare(Theme.trackFill.toString(), "#e8e8ee");
        compare(Theme.trackFillFg.toString(), "#141418");
        compare(Theme.inkHi.toString(), "#f4f4f6");
        compare(Theme.ink.toString(), "#e4e4e8");
        compare(Theme.inkMuted.toString(), "#9898a2");
    }

    function test_lightMonochromeTokens() {
        Theme.setMode("light");
        verify(Theme.isLight);
        compare(Theme.canvas.toString(), "#ececf0");
        compare(Theme.surfaceSolid.toString(), "#fafafc");
        compare(Theme.surfaceTonal.toString(), "#ebededf1");
        compare(Theme.accent.toString(), "#211e55");
        compare(Theme.accentFg.toString(), "#f7f7fb");
        compare(Theme.trackFill.toString(), "#211e55");
        compare(Theme.inkHi.toString(), "#121216");
        compare(Theme.ink.toString(), "#1e1e24");
        compare(Theme.inkMuted.toString(), "#64646f");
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

    function test_futabaColorsConfFormat_darkAndLight() {
        var expectedDark =
            "background = #18181b\n" +
            "key = #f4f4f618\n" +
            "key_special = #211e55cc\n" +
            "text = #e4e4e8\n" +
            "text_special = #9898a2\n" +
            "accent = #211e55\n";
        compare(Theme.futabaColorsConf(), expectedDark);
        verify(futabaSync.syncNow());
        compare(capturedPath, "/tmp/test-futaba-colors.conf");
        compare(capturedContent, expectedDark);

        var expectedLight =
            "background = #fafafc\n" +
            "key = #12121612\n" +
            "key_special = #211e55\n" +
            "text = #1e1e24\n" +
            "text_special = #64646f\n" +
            "accent = #211e55\n";
        Theme.setMode("light");
        compare(Theme.futabaColorsConf(), expectedLight);
        compare(capturedContent, expectedLight);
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

        // colorOverrides takes precedence over customPaletteObj.
        Config.loadConfigObject({
            theme: {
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
