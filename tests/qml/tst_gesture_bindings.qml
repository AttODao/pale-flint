import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/GestureBindingsModel.js" as GestureBindings

TestCase {
    name: "GestureBindingsModel"

    function _readJson(relPath) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(relPath), false);
        xhr.send();
        verify(xhr.status === 0 || xhr.status === 200, "Failed to read " + relPath);
        return JSON.parse(String(xhr.responseText || "{}"));
    }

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
        compare(tg.edgeLeft, "back");
        compare(tg.edgeRight, "slideover edge-swipe right");
        compare(tg.swipe3Down, "gesture home-3f");
        compare(tg.swipe3Left, "gesture swipe-h next");
        compare(tg.swipe3Right, "gesture swipe-h prev");
        compare(tg.bottomLeftCorner, "screenshot fullscreen");
        compare(tg.bottomRightCorner, "note toggle");
    }

    function test_matches_shared_gestures_json() {
        const raw = _readJson("../../shell/data/gestures.json");
        compare(Object.keys(GestureBindings.DEFAULT_HOT_CORNERS).sort(), Object.keys(raw.defaultHotCorners).sort());
        for (const hk in raw.defaultHotCorners) {
            compare(GestureBindings.DEFAULT_HOT_CORNERS[hk], raw.defaultHotCorners[hk]);
        }

        compare(Object.keys(GestureBindings.DEFAULT_TABLET_GESTURES).sort(), Object.keys(raw.defaultTabletGestures).sort());
        for (const gk in raw.defaultTabletGestures) {
            compare(GestureBindings.DEFAULT_TABLET_GESTURES[gk], raw.defaultTabletGestures[gk]);
        }

        const qmlShorthands = GestureBindings.getShorthands();
        compare(Object.keys(qmlShorthands).sort(), Object.keys(raw.shorthands).sort());
        for (const sk in raw.shorthands) {
            compare(qmlShorthands[sk], raw.shorthands[sk]);
        }
    }

    function test_config_defaults_bar_height_and_dock_peek_timeout() {
        Config.resetToDefaults();
        compare(Config.dock.peekTimeoutMs, 5000);
        compare(Config.bar.height, null);
        Config.loadConfigObject({ profile: "tablet", bar: { height: null } });
        compare(Profile.barHeight, 44);
        compare(Config.bar.hideClockOnHome, false);
        compare(Config.bar.tabletAlwaysVisible, false);
        compare(Config.bar.tabletSlimHeight, 28);
        compare(Config.bar.tabletHorizontalMargin, 20);
        compare(Config.bar.tabletReserveSpace, true);
        Config.loadConfigObject({ profile: "tablet", bar: { tabletAlwaysVisible: true } });
        compare(Profile.barHeight, 44);
        Config.loadConfigObject({ profile: "tablet", bar: { tabletAlwaysVisible: true, tabletSlimHeight: 32 } });
        compare(Profile.barHeight, 44);
        Config.loadConfigObject({ profile: "desktop", bar: { height: null } });
        compare(Profile.barHeight, 36);
        Config.loadConfigObject({ profile: "desktop", bar: { height: 42 } });
        compare(Profile.barHeight, 42);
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

        const backShorthand = GestureBindings.resolveAction("back");
        compare(backShorthand.kind, "ipc");
        compare(backShorthand.target, "nav");
        compare(backShorthand.args[0], "back");
        compare(GestureBindings.toHyprgrassCommand("back"), "pale-flint-ctl nav back");

        const slideoverShorthand = GestureBindings.resolveAction("slideover");
        compare(slideoverShorthand.kind, "ipc");
        compare(slideoverShorthand.target, "slideover");
        compare(slideoverShorthand.args[0], "toggle");
        compare(GestureBindings.toHyprgrassCommand("slideover"), "pale-flint-ctl slideover toggle");

        const ssShorthand = GestureBindings.resolveAction("screenshot-fullscreen");
        compare(ssShorthand.kind, "ipc");
        compare(ssShorthand.target, "screenshot");
        compare(ssShorthand.args[0], "fullscreen");
        compare(GestureBindings.toHyprgrassCommand("screenshot-fullscreen"), "pale-flint-ctl screenshot fullscreen");
    }
}
