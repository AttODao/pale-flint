import QtQuick
import QtTest
import "../../shell/core/MonitorLayoutModel.js" as MonitorLayout

TestCase {
    name: "MonitorLayoutModel"

    function test_resolve_exact_wildcard_and_defaults() {
        const monitors = {
            "DP-1": { bar: true, dock: true, compactBar: false, workspaceFilter: "all" },
            "HDMI-A-1": { bar: true, dock: false, compactBar: true, workspaceFilter: "monitor" },
            "*": { bar: true, dock: false, compactBar: true, workspaceFilter: "monitor" }
        };

        const dp = MonitorLayout.resolveMonitorConfig("DP-1", monitors, {});
        compare(dp.showBar, true);
        compare(dp.showDock, true);
        compare(dp.compactBar, false);
        compare(dp.workspaceFilter, "all");

        const hdmi = MonitorLayout.resolveMonitorConfig("HDMI-A-1", monitors, {});
        compare(hdmi.showBar, true);
        compare(hdmi.showDock, false);
        compare(hdmi.compactBar, true);
        compare(hdmi.workspaceFilter, "monitor");

        const fallback = MonitorLayout.resolveMonitorConfig("eDP-1", monitors, {});
        compare(fallback.showBar, true);
        compare(fallback.showDock, false);
        compare(fallback.compactBar, true);
        compare(fallback.workspaceFilter, "monitor");

        const defOnly = MonitorLayout.resolveMonitorConfig("eDP-1", {}, { showBar: true, showDock: true, compactBar: false, workspaceFilter: "all" });
        compare(defOnly.showBar, true);
        compare(defOnly.showDock, true);
        compare(defOnly.compactBar, false);
        compare(defOnly.workspaceFilter, "all");
    }

    function test_filter_workspaces_for_monitor() {
        const wss = [
            { id: 1, monitorName: "DP-1" },
            { id: 2, monitor: { name: "HDMI-A-1" } },
            { id: 3, output: "DP-1" },
            { id: 4, monitor: "HDMI-A-1" }
        ];

        const all = MonitorLayout.filterWorkspacesForMonitor(wss, "DP-1", "all");
        compare(all.length, 4);

        const dpOnly = MonitorLayout.filterWorkspacesForMonitor(wss, "DP-1", "monitor");
        compare(dpOnly.length, 2);
        compare(dpOnly[0].id, 1);
        compare(dpOnly[1].id, 3);

        const hdmiOnly = MonitorLayout.filterWorkspacesForMonitor(wss, "HDMI-A-1", "monitor");
        compare(hdmiOnly.length, 2);
        compare(hdmiOnly[0].id, 2);
        compare(hdmiOnly[1].id, 4);
    }
}
