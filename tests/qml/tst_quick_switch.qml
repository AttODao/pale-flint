import QtQuick
import QtTest
import "../../shell/core/QuickSwitchModel.js" as QuickSwitch

TestCase {
    id: tc
    name: "QuickSwitch"

    function test_mru_step_wraps_and_ignores_minimized_and_stashed() {
        const toplevels = [
            { address: "0x1", appId: "firefox", minimized: false, workspaceId: 1 },
            { address: "0x2", appId: "zed", minimized: false, workspaceId: 1 },
            { address: "0x3", appId: "foot", minimized: true, workspaceId: 1 },
            { address: "0x4", appId: "obsidian", minimized: false, workspaceId: 1 },
            { address: "0x5", appId: "notes", minimized: false, workspaceId: -99, workspaceName: "special:pf-stash" },
            { address: "0x6", appId: "chat", minimized: false, workspaceId: 0, workspaceName: "special:pf-slideover" }
        ];
        const mru = ["0x2", "0x1", "0x4"];

        // Eligible ordered list: ["0x2", "0x1", "0x4"] (0x3 minimized, 0x5 stashed)
        compare(QuickSwitch.stepMru(mru, toplevels, "0x2", "next"), "0x1");
        compare(QuickSwitch.stepMru(mru, toplevels, "0x1", "next"), "0x4");
        // Wrap around
        compare(QuickSwitch.stepMru(mru, toplevels, "0x4", "next"), "0x2");
        compare(QuickSwitch.stepMru(mru, toplevels, "0x2", "prev"), "0x4");
        compare(QuickSwitch.stepMru(mru, toplevels, "0x4", "prev"), "0x1");

        // Explicit stashedAddresses map also excludes 0x4
        compare(QuickSwitch.stepMru(mru, toplevels, "0x1", "next", { "0x4": true }), "0x2");
    }

    function test_record_focus_moves_to_front_deduped() {
        const order1 = QuickSwitch.recordFocus(["0x1", "0x2", "0x3"], "0x2");
        compare(order1.length, 3);
        compare(order1[0], "0x2");
        compare(order1[1], "0x1");
        compare(order1[2], "0x3");

        const order2 = QuickSwitch.recordFocus(order1, "0x9");
        compare(order2.length, 4);
        compare(order2[0], "0x9");
    }

    function test_classify_pill_swipe() {
        // Horizontal dominance >= 48px
        compare(QuickSwitch.classifyPillSwipe(64, 10, 48), "mru-prev");
        compare(QuickSwitch.classifyPillSwipe(-64, 10, 48), "mru-next");
        // Below horizontal threshold -> falls through to vertical/tap
        compare(QuickSwitch.classifyPillSwipe(30, 5, 48), "dock-peek");
        // Upward dominance
        compare(QuickSwitch.classifyPillSwipe(10, 22, 48), "dock-peek");
        compare(QuickSwitch.classifyPillSwipe(10, 56, 48), "home");
        // Diagonal where vertical dominates
        compare(QuickSwitch.classifyPillSwipe(50, 70, 48), "home");
    }
}
