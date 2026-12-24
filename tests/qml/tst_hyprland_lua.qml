import QtQuick
import QtTest
import "../../shell/compositor/HyprlandLua.js" as HyprlandLua

TestCase {
    id: testCase
    name: "HyprlandLuaTests"

    function _assertLuaExpr(expr) {
        verify(typeof expr === "string" && expr.indexOf("hl.dsp.") === 0,
            "Expected hl.dsp.* expression, got: " + expr);
        verify(expr.indexOf("dpms off") === -1, "Legacy dpms off found: " + expr);
        verify(expr.indexOf("dpms on") === -1, "Legacy dpms on found: " + expr);
        verify(expr.indexOf("dpms toggle") === -1, "Legacy dpms toggle found: " + expr);
        verify(expr.indexOf("hl.dsp.dpms(\"") === -1, "Legacy positional hl.dsp.dpms string arg found: " + expr);
        verify(expr.indexOf("hl.dsp.dpms({ state =") === -1, "Legacy hl.dsp.dpms state= arg found: " + expr);
        verify(expr.indexOf("workspace 1") === -1, "Legacy workspace 1 found: " + expr);
        verify(expr.indexOf("movetoworkspacesilent") === -1, "Legacy movetoworkspacesilent found: " + expr);
        verify(expr.indexOf("focuswindow ") === -1, "Legacy focuswindow found: " + expr);
        verify(expr.indexOf("closewindow ") === -1, "Legacy closewindow found: " + expr);
        verify(expr.indexOf("togglefloating") === -1, "Legacy togglefloating found: " + expr);
        verify(expr.indexOf("killactive") === -1, "Legacy killactive found: " + expr);
        verify(expr.indexOf("sendshortcut ") === -1, "Legacy sendshortcut found: " + expr);
    }

    function test_luaQuote_escaping() {
        compare(HyprlandLua.luaQuote("simple"), "\"simple\"");
        compare(HyprlandLua.luaQuote(""), "\"\"");
        compare(HyprlandLua.luaQuote(null), "\"\"");
        compare(HyprlandLua.luaQuote("a\"b\\c"), "\"a\\\"b\\\\c\"");
        compare(HyprlandLua.luaQuote("line1\nline2\r\t\b\f"), "\"line1\\nline2\\r\\t\\b\\f\"");
        compare(HyprlandLua.luaQuote("nul\u00001"), "\"nul\\0001\"");
    }

    function test_dpms() {
        var onExpr = HyprlandLua.dpms("on", "");
        var offExpr = HyprlandLua.dpms("off");
        var toggleExpr = HyprlandLua.dpms("toggle");
        var monExpr = HyprlandLua.dpms("off", "DSI-1");
        var escMonExpr = HyprlandLua.dpms(true, "DP-\"1\"\\a");

        compare(onExpr, "hl.dsp.dpms({ action = \"on\" })");
        compare(offExpr, "hl.dsp.dpms({ action = \"off\" })");
        compare(toggleExpr, "hl.dsp.dpms({ action = \"toggle\" })");
        compare(monExpr, "hl.dsp.dpms({ action = \"off\", monitor = \"DSI-1\" })");
        compare(escMonExpr, "hl.dsp.dpms({ action = \"on\", monitor = \"DP-\\\"1\\\"\\\\a\" })");

        _assertLuaExpr(onExpr);
        _assertLuaExpr(offExpr);
        _assertLuaExpr(toggleExpr);
        _assertLuaExpr(monExpr);
        _assertLuaExpr(escMonExpr);
    }

    function test_workspace_focus_and_step() {
        var wsNum = HyprlandLua.focusWorkspace(1);
        var wsStrNum = HyprlandLua.focusWorkspace("4");
        var wsName = HyprlandLua.focusWorkspace("name:my \"ws\"");
        var stepFwd = HyprlandLua.stepWorkspace(1);
        var stepBack = HyprlandLua.stepWorkspace(-2);

        compare(wsNum, "hl.dsp.focus({ workspace = 1 })");
        compare(wsStrNum, "hl.dsp.focus({ workspace = 4 })");
        compare(wsName, "hl.dsp.focus({ workspace = \"name:my \\\"ws\\\"\" })");
        compare(stepFwd, "hl.dsp.focus({ workspace = \"r+1\" })");
        compare(stepBack, "hl.dsp.focus({ workspace = \"r-1\" })");
        compare(HyprlandLua.stepWorkspace(0), "");
        compare(HyprlandLua.focusWorkspace(""), "");

        _assertLuaExpr(wsNum);
        _assertLuaExpr(wsStrNum);
        _assertLuaExpr(wsName);
        _assertLuaExpr(stepFwd);
        _assertLuaExpr(stepBack);
    }

    function test_window_focus_move_close_float_pin() {
        compare(HyprlandLua.focusToplevel("0xabc"), "hl.dsp.focus({ window = \"address:0xabc\" })");
        compare(HyprlandLua.focusToplevel("address:0xabc"), "hl.dsp.focus({ window = \"address:0xabc\" })");
        compare(HyprlandLua.focusToplevel(""), "");

        var mvWithAddr = HyprlandLua.moveToplevelToWorkspace("0xabc", 2);
        var mvNoAddr = HyprlandLua.moveToplevelToWorkspace("", 3);
        var mvSpecial = HyprlandLua.moveToSpecialWorkspace("0xabc", "pf-stash", false, 2);
        var mvRestore = HyprlandLua.moveToSpecialWorkspace("0xabc", "pf-stash", true, 5);

        compare(mvWithAddr, "hl.dsp.window.move({ workspace = 2, silent = true, window = \"address:0xabc\" })");
        compare(mvNoAddr, "hl.dsp.window.move({ workspace = 3, silent = true })");
        compare(mvSpecial, "hl.dsp.window.move({ workspace = \"special:pf-stash\", silent = true, window = \"address:0xabc\" })");
        compare(mvRestore, "hl.dsp.window.move({ workspace = 5, silent = true, window = \"address:0xabc\" })");
        compare(HyprlandLua.moveToSpecialWorkspace("", "pf-stash", false, 2), "");

        compare(HyprlandLua.closeToplevel("0xabc"), "hl.dsp.window.close({ window = \"address:0xabc\" })");
        compare(HyprlandLua.closeToplevel(""), "hl.dsp.window.close()");

        compare(HyprlandLua.toggleFloat("0xabc"), "hl.dsp.window.float({ action = \"toggle\", window = \"address:0xabc\" })");
        compare(HyprlandLua.toggleFloat(""), "hl.dsp.window.float({ action = \"toggle\" })");

        compare(HyprlandLua.pinWindow("0xabc"), "hl.dsp.window.pin({ window = \"address:0xabc\" })");
        compare(HyprlandLua.pinWindow(""), "hl.dsp.window.pin()");

        _assertLuaExpr(mvWithAddr);
        _assertLuaExpr(mvNoAddr);
        _assertLuaExpr(mvSpecial);
        _assertLuaExpr(mvRestore);
    }

    function test_fullscreen_snap_split_swap() {
        compare(HyprlandLua.fullscreen("maximized"), "hl.dsp.window.fullscreen({ mode = \"maximized\" })");
        compare(HyprlandLua.fullscreen("fullscreen"), "hl.dsp.window.fullscreen({ mode = \"fullscreen\" })");
        compare(HyprlandLua.fullscreenState(1, 0), "hl.dsp.window.fullscreen_state({ internal = 1, client = 0, action = \"set\" })");
        compare(HyprlandLua.fullscreenState(2, 0), "hl.dsp.window.fullscreen_state({ internal = 2, client = 0, action = \"set\" })");
        compare(HyprlandLua.fullscreenState(0, 0), "hl.dsp.window.fullscreen_state({ internal = 0, client = 0, action = \"set\" })");
        compare(HyprlandLua.fullscreenState(2, 0, "5583a2b4c0"),
            "hl.dsp.window.fullscreen_state({ internal = 2, client = 0, action = \"set\", window = \"address:0x5583a2b4c0\" })");
        compare(HyprlandLua.fullscreenState(2, 2, "5583a2b4c0"),
            "hl.dsp.window.fullscreen_state({ internal = 2, client = 2, action = \"set\", window = \"address:0x5583a2b4c0\" })");
        compare(HyprlandLua.fullscreenState(0, 0, "address:5583a2b4c0"),
            "hl.dsp.window.fullscreen_state({ internal = 0, client = 0, action = \"set\", window = \"address:0x5583a2b4c0\" })");

        compare(HyprlandLua.maximizeState(true, true), "hl.dsp.window.fullscreen_state({ internal = 2, client = 2, action = \"set\" })");
        compare(HyprlandLua.maximizeState(true, false), "hl.dsp.window.fullscreen_state({ internal = 1, client = 0, action = \"set\" })");
        compare(HyprlandLua.maximizeState(false, true), "hl.dsp.window.fullscreen_state({ internal = 0, client = 0, action = \"set\" })");
        compare(HyprlandLua.maximizeState(false, false), "hl.dsp.window.fullscreen_state({ internal = 0, client = 0, action = \"set\" })");
        compare(HyprlandLua.maximizeState(true, true, "5583a2b4c0"),
            "hl.dsp.window.fullscreen_state({ internal = 2, client = 2, action = \"set\", window = \"address:0x5583a2b4c0\" })");

        compare(HyprlandLua.moveDirection("left"), "hl.dsp.window.move({ direction = \"left\" })");
        compare(HyprlandLua.moveDirection("right"), "hl.dsp.window.move({ direction = \"right\" })");
        compare(HyprlandLua.moveDirection("up"), "hl.dsp.window.move({ direction = \"up\" })");
        compare(HyprlandLua.moveDirection("down"), "hl.dsp.window.move({ direction = \"down\" })");
        compare(HyprlandLua.moveDirection("diagonal"), "");

        compare(HyprlandLua.splitRatio(0.654), "hl.dsp.layout(\"colresize 0.65\")");
        compare(HyprlandLua.splitRatio(0.05), "hl.dsp.layout(\"colresize 0.2\")");
        compare(HyprlandLua.splitRatio(0.99), "hl.dsp.layout(\"colresize 0.8\")");
        compare(HyprlandLua.splitRatio(0), "hl.dsp.layout(\"colresize 0.5\")");

        compare(HyprlandLua.swapDirection("down"), "hl.dsp.window.swap({ direction = \"down\" })");
        compare(HyprlandLua.swapDirection("right"), "hl.dsp.window.swap({ direction = \"right\" })");
        compare(HyprlandLua.swapDirection("bad"), "");
    }

    function test_resize_move_layout_shortcut_exec() {
        compare(HyprlandLua.resizeWindow("0x1", 800.4, 600.6),
            "hl.dsp.window.resize({ x = 800, y = 601, exact = true, window = \"address:0x1\" })");
        compare(HyprlandLua.resizeWindow("", 50, 20),
            "hl.dsp.window.resize({ x = 100, y = 100, exact = true })");
        compare(HyprlandLua.moveWindow("0x1", 12.2, 34.8),
            "hl.dsp.window.move({ x = 12, y = 35, exact = true, window = \"address:0x1\" })");
        compare(HyprlandLua.moveWindow("", -10, 20),
            "hl.dsp.window.move({ x = -10, y = 20, exact = true })");

        compare(HyprlandLua.layoutCommand("swapcol r"), "hl.dsp.layout(\"swapcol r\")");
        compare(HyprlandLua.layoutCommand("layoutmsg colresize 0.5"), "hl.dsp.layout(\"colresize 0.5\")");
        compare(HyprlandLua.layoutCommand("hl.dsp.layout(\"swapcol r\")"), "hl.dsp.layout(\"swapcol r\")");
        compare(HyprlandLua.layoutCommand("   "), "");
        compare(HyprlandLua.layoutCommand("layoutmsg   "), "");

        compare(HyprlandLua.sendShortcut("", "XF86Back"),
            "hl.dsp.send_shortcut({ mods = \"\", key = \"XF86Back\" })");
        compare(HyprlandLua.sendShortcut("CTRL", "c"),
            "hl.dsp.send_shortcut({ mods = \"CTRL\", key = \"c\" })");
        compare(HyprlandLua.sendShortcut("", ""), "");

        var execExpr = HyprlandLua.execCmd("kitty -e sh -c \"echo \\\"hi\\\"\"");
        compare(execExpr, "hl.dsp.exec_cmd(\"kitty -e sh -c \\\"echo \\\\\\\"hi\\\\\\\"\\\"\")");
        compare(HyprlandLua.execCmd(""), "");
        _assertLuaExpr(execExpr);
    }

    function test_tablet_layout_style() {
        compare(
            HyprlandLua.tabletLayoutStyle(true),
            "hl.config({ general = { gaps_in = 0, gaps_out = 0, border_size = 0 }, decoration = { rounding = 0 } })"
        );
        // Without a snapshotted user config, exit must be a no-op (never clobber user settings).
        compare(HyprlandLua.tabletLayoutStyle(false), "");
        compare(HyprlandLua.tabletLayoutStyle(false, null), "");
        compare(HyprlandLua.tabletLayoutStyle(false, {}), "");
        compare(
            HyprlandLua.tabletLayoutStyle(false, {
                gaps_in: { type: "int", value: 6 },
                gaps_out: { type: "sides", top: 4, right: 8, bottom: 4, left: 8 },
                border_size: { type: "int", value: 3 },
                rounding: { type: "int", value: 0 }
            }),
            "hl.config({ general = { gaps_in = 6, gaps_out = { top = 4, right = 8, bottom = 4, left = 8 }, border_size = 3 }, decoration = { rounding = 0 } })"
        );
    }

    function test_windowSelector_canonical_0x_normalization() {
        var variants = ["5583a2b4c0", "0x5583a2b4c0", "0X5583a2b4c0", "address:5583a2b4c0", "address:0x5583a2b4c0"];
        for (var i = 0; i < variants.length; i++) {
            var v = variants[i];
            compare(HyprlandLua._windowSelector(v), "address:0x5583a2b4c0");
            compare(HyprlandLua.focusToplevel(v), "hl.dsp.focus({ window = \"address:0x5583a2b4c0\" })");
            compare(HyprlandLua.closeToplevel(v), "hl.dsp.window.close({ window = \"address:0x5583a2b4c0\" })");
            compare(HyprlandLua.moveToplevelToWorkspace(v, 2),
                "hl.dsp.window.move({ workspace = 2, silent = true, window = \"address:0x5583a2b4c0\" })");
            compare(HyprlandLua.toggleFloat(v),
                "hl.dsp.window.float({ action = \"toggle\", window = \"address:0x5583a2b4c0\" })");
            compare(HyprlandLua.resizeWindow(v, 800, 600),
                "hl.dsp.window.resize({ x = 800, y = 600, exact = true, window = \"address:0x5583a2b4c0\" })");
            compare(HyprlandLua.moveWindow(v, 10, 20),
                "hl.dsp.window.move({ x = 10, y = 20, exact = true, window = \"address:0x5583a2b4c0\" })");
            compare(HyprlandLua.pinWindow(v),
                "hl.dsp.window.pin({ window = \"address:0x5583a2b4c0\" })");
        }

        // Non-hex Hyprland selectors remain intact
        compare(HyprlandLua._windowSelector("class:firefox"), "class:firefox");
        compare(HyprlandLua._windowSelector("title:Terminal"), "title:Terminal");
        compare(HyprlandLua.focusToplevel("class:firefox"), "hl.dsp.focus({ window = \"class:firefox\" })");
        compare(HyprlandLua.closeToplevel("title:Terminal"), "hl.dsp.window.close({ window = \"title:Terminal\" })");
    }

    function test_monitor() {
        var full = HyprlandLua.monitor({
            name: "DSI-1",
            width: 3200,
            height: 2136,
            refreshRate: 144,
            x: 0,
            y: 0,
            scale: 2,
            transform: 1
        });
        compare(full,
            "hl.monitor({ output = \"DSI-1\", mode = \"3200x2136@144\", position = \"0x0\", scale = 2, transform = 1 })");
        verify(full.indexOf("keyword") === -1, "Unexpected legacy keyword in: " + full);

        // Explicit targetHz override
        compare(HyprlandLua.monitor({
            name: "DSI-1",
            width: 2400,
            height: 1600,
            refreshRate: 60,
            x: 100,
            y: 200,
            scale: 1.5,
            transform: 0
        }, 120),
            "hl.monitor({ output = \"DSI-1\", mode = \"2400x1600@120\", position = \"100x200\", scale = 1.5, transform = 0 })");

        // All standard transforms 0..3 plus 7, and out-of-range omitted
        var transforms = [0, 1, 2, 3, 7];
        for (var i = 0; i < transforms.length; i++) {
            var tr = transforms[i];
            compare(HyprlandLua.monitor({ name: "DSI-1", transform: tr }),
                "hl.monitor({ output = \"DSI-1\", mode = \"preferred\", position = \"auto\", transform = " + tr + " })");
        }
        compare(HyprlandLua.monitor({ name: "DSI-1", transform: -1 }),
            "hl.monitor({ output = \"DSI-1\", mode = \"preferred\", position = \"auto\" })");
        compare(HyprlandLua.monitor({ name: "DSI-1", transform: 8 }),
            "hl.monitor({ output = \"DSI-1\", mode = \"preferred\", position = \"auto\" })");

        // Fallback preferred/auto and omitted scale when absent
        compare(HyprlandLua.monitor({ name: "DSI-1", transform: 2 }),
            "hl.monitor({ output = \"DSI-1\", mode = \"preferred\", position = \"auto\", transform = 2 })");
        compare(HyprlandLua.monitor({ output: "eDP-1", scale: 0 }),
            "hl.monitor({ output = \"eDP-1\", mode = \"preferred\", position = \"auto\" })");

        // luaQuote escaping on monitor output name
        compare(HyprlandLua.monitor({ name: "DP-\"1\"\\a", transform: 0 }),
            "hl.monitor({ output = \"DP-\\\"1\\\"\\\\a\", mode = \"preferred\", position = \"auto\", transform = 0 })");

        // Invalid inputs
        compare(HyprlandLua.monitor(null), "");
        compare(HyprlandLua.monitor({}), "");
        compare(HyprlandLua.monitor({ name: "   " }), "");
    }

    function test_portrait_split_stack_unstack_and_splitResize() {
        var stackCmds = HyprlandLua.portraitSplitStack("0x111", "0x222");
        compare(stackCmds.length, 4);
        compare(stackCmds[0], "hl.dsp.focus({ window = \"address:0x111\" })");
        compare(stackCmds[1], "hl.dsp.layout(\"colresize 1.0\")");
        compare(stackCmds[2], "hl.dsp.focus({ window = \"address:0x222\" })");
        compare(stackCmds[3], "hl.dsp.layout(\"consume\")");

        var unstackCmds = HyprlandLua.landscapeSplitUnstack("0x111", "0x222");
        compare(unstackCmds.length, 2);
        compare(unstackCmds[0], "hl.dsp.focus({ window = \"address:0x222\" })");
        compare(unstackCmds[1], "hl.dsp.layout(\"expel\")");

        var portResize = HyprlandLua.splitResize(0.33, true, "0x111", "0x222", 1068, 1500);
        compare(portResize.length, 5);
        compare(portResize[0], "hl.dsp.focus({ window = \"address:0x111\" })");
        compare(portResize[1], "hl.dsp.layout(\"colresize 1.0\")");
        compare(portResize[2], "hl.dsp.window.resize({ x = 1068, y = 495, exact = true, window = \"address:0x111\" })");
        compare(portResize[3], "hl.dsp.focus({ window = \"address:0x222\" })");
        compare(portResize[4], "hl.dsp.window.resize({ x = 1068, y = 1005, exact = true, window = \"address:0x222\" })");

        var landResize = HyprlandLua.splitResize(0.67, false, "0x111", "0x222", 1600, 1000);
        compare(landResize.length, 4);
        compare(landResize[0], "hl.dsp.focus({ window = \"address:0x111\" })");
        compare(landResize[1], "hl.dsp.layout(\"colresize 0.67\")");
        compare(landResize[2], "hl.dsp.focus({ window = \"address:0x222\" })");
        compare(landResize[3], "hl.dsp.layout(\"colresize 0.33\")");
    }
}
