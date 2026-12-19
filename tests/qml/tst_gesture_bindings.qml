import QtQuick
import QtTest
import "../../shell/core/GestureBindingsModel.js" as GestureBindings

TestCase {
    name: "GestureBindingsModel"

    function test_defaults_and_resolution() {
        const hc = GestureBindings.resolveHotCorners({ topRight: "panel toggle control-center" });
        compare(hc.topLeft, "launcher");
        compare(hc.topRight, "panel toggle control-center");
        compare(hc.bottomLeft, "none");
        compare(hc.bottomRight, "none");

        const tg = GestureBindings.resolveTabletGestures({ swipe4Up: "exec:footclient" });
        compare(tg.swipe3Up, "panel toggle recents");
        compare(tg.swipe4Up, "exec:footclient");
        compare(tg.swipe4Down, "dock peek");
        compare(tg.edgeTop, "bar peek");
        compare(tg.edgeBottom, "home show");
        compare(tg.bottomRightCorner, "note toggle");
    }

    function test_resolve_action_and_hyprgrass_command() {
        const noop = GestureBindings.resolveAction("none");
        compare(noop.kind, "none");
        compare(GestureBindings.toHyprgrassCommand("none"), "");

        const execAct = GestureBindings.resolveAction("exec:footclient -e yazi");
        compare(execAct.kind, "exec");
        compare(execAct.command, "footclient -e yazi");
        compare(GestureBindings.toHyprgrassCommand("exec:footclient -e yazi"), "footclient -e yazi");

        const ipcAct = GestureBindings.resolveAction("panel toggle recents");
        compare(ipcAct.kind, "ipc");
        compare(ipcAct.target, "panel");
        compare(ipcAct.args.length, 2);
        compare(ipcAct.args[0], "toggle");
        compare(ipcAct.args[1], "recents");
        compare(GestureBindings.toHyprgrassCommand("panel toggle recents"), "pale-flint-ctl panel toggle recents");

        const shorthand = GestureBindings.resolveAction("launcher");
        compare(shorthand.kind, "ipc");
        compare(shorthand.target, "launcher");
        compare(GestureBindings.toHyprgrassCommand("launcher"), "pale-flint-ctl launcher open apps");

        const barShorthand = GestureBindings.resolveAction("bar");
        compare(barShorthand.kind, "ipc");
        compare(barShorthand.target, "bar");
        compare(GestureBindings.toHyprgrassCommand("bar"), "pale-flint-ctl bar peek");
    }
}
