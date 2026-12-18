import QtQuick
import QtTest
import "../../shell/core/BarLayoutModel.js" as BarLayoutModel

TestCase {
    name: "BarLayout"

    function test_known_modules_and_defaults() {
        verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("launcher") !== -1);
        verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("workspaces") !== -1);
        verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("clock") !== -1);
        verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("systemCluster") !== -1);
        verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("power") !== -1);

        const fallback = BarLayoutModel.resolveSlotModules([], BarLayoutModel.DEFAULT_LEFT, [], {});
        compare(fallback.length, BarLayoutModel.DEFAULT_LEFT.length);
        compare(fallback[0], "launcher");
        compare(fallback[1], "workspaces");
        compare(fallback[2], "windowTitle");
    }

    function test_custom_order_aliases_and_unknown_filtering() {
        const res = BarLayoutModel.resolveSlotModules(
            ["active-window", "custom:weather", "unknownWidget", "clock", "custom:missing", "clock"],
            BarLayoutModel.DEFAULT_LEFT,
            { weather: { exec: "echo 22C" } },
            {}
        );
        compare(res.length, 3);
        compare(res[0], "windowTitle");
        compare(res[1], "custom:weather");
        compare(res[2], "clock");
    }

    function test_tablet_fullscreen_workspace_guard() {
        const res = BarLayoutModel.resolveSlotModules(
            ["launcher", "workspaces", "windowTitle", "custom:net"],
            BarLayoutModel.DEFAULT_LEFT,
            ["net"],
            { isTabletFullscreen: true }
        );
        compare(res.length, 3);
        compare(res[0], "launcher");
        compare(res[1], "windowTitle");
        compare(res[2], "custom:net");
        compare(res.indexOf("workspaces"), -1);
    }

    function test_format_custom_output() {
        compare(BarLayoutModel.formatCustomOutput("  23C\n\n", "{text}", 40), "23C");
        compare(BarLayoutModel.formatCustomOutput("42%\n", "CPU {text}", 40), "CPU 42%");
        compare(BarLayoutModel.formatCustomOutput("   ", "{text}", 40), "");

        const longOut = BarLayoutModel.formatCustomOutput("abcdefghijklmnopqrstuvwxyz", "{text}", 10);
        verify(longOut.length <= 10);
        verify(longOut.endsWith("…"));
    }
}
