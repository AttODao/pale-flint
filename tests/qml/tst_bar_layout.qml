import QtQuick
import QtTest
import "../../shell/core/BarLayoutModel.js" as BarLayoutModel
import "../../shell/core/DateFormat.js" as DateFormat
import "../../shell/surfaces/bar"

Item {
    id: harness
    width: 400
    height: 40

    property bool dynamicFlag: false

    Component {
        id: dynamicModComp
        Rectangle {
            readonly property bool moduleVisible: harness.dynamicFlag
            implicitWidth: 64
            implicitHeight: 24
        }
    }

    Component {
        id: staticModComp
        Rectangle {
            implicitWidth: 40
            implicitHeight: 24
        }
    }

    BarModuleSlot {
        id: dynamicSlot
        moduleId: "attosJobs"
        moduleComponent: dynamicModComp
    }

    BarModuleSlot {
        id: staticSlot
        moduleId: "clock"
        moduleComponent: staticModComp
    }

    TestCase {
        name: "BarLayout"
        when: windowShown

        function test_known_modules_and_defaults() {
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("launcher") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("workspaces") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("clock") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("systemCluster") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("sysmon") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("clipboard") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("brightness") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("power") !== -1);
            compare(BarLayoutModel.KNOWN_MODULES.length, BarLayoutModel.KNOWN_BAR_MODULES.length);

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

        function test_bar_module_slot_visibility_no_deadlock() {
            // Static module without explicit moduleVisible property defaults to visible.
            compare(staticSlot.visible, true);
            compare(staticSlot.width, 40);

            // Dynamic module starting hidden (false) must recover cleanly to visible (true).
            harness.dynamicFlag = false;
            compare(dynamicSlot.visible, false);
            compare(dynamicSlot.width, 0);

            harness.dynamicFlag = true;
            compare(dynamicSlot.visible, true);
            compare(dynamicSlot.width, 64);

            // Toggle false -> true again to verify zero cyclic visible deadlock.
            harness.dynamicFlag = false;
            compare(dynamicSlot.visible, false);
            harness.dynamicFlag = true;
            compare(dynamicSlot.visible, true);
        }

        function test_custom_clock_format_pattern() {
            const sample = new Date(2026, 11, 19, 7, 5, 9); // 2026-12-19 07:05:09 (Sat)
            compare(DateFormat.formatWithPattern(sample, "yyyy/MM/dd HH:mm"), "2026/12/19 07:05");
            compare(DateFormat.formatWithPattern(sample, "%H:%M:%S"), "07:05:09");
        }
    }
}
