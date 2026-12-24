import QtQuick
import QtTest
import "../../shell/compositor/HyprlandCompat.js" as HyprlandCompat

TestCase {
    id: testCase
    name: "HyprlandCompatTests"

    function _readRelativeFile(relPath) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(relPath), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function test_eval_probe_and_version_detection() {
        compare(HyprlandCompat.parseEvalProbe(0, "ok\n"), "lua");
        compare(HyprlandCompat.parseEvalProbe(0, " ok "), "lua");
        compare(HyprlandCompat.parseEvalProbe(0, "eval is only supported with the lua config manager"), "legacy");
        compare(HyprlandCompat.parseEvalProbe(1, "unknown request"), "legacy");
        compare(HyprlandCompat.parseEvalProbe(1, "ok"), "legacy");

        const v57 = HyprlandCompat.parseVersionJson(JSON.stringify({ version: "0.57.2", tag: "v0.57.2" }));
        compare(v57.valid, true);
        compare(v57.major, 0);
        compare(v57.minor, 57);
        compare(v57.patch, 2);
        compare(v57.supportsLua, true);
        compare(v57.requiresLua, true);

        const v55 = HyprlandCompat.parseVersionJson(JSON.stringify({ version: "0.55.0" }));
        compare(v55.supportsLua, true);
        compare(v55.requiresLua, false);

        const v54 = HyprlandCompat.parseVersionJson(JSON.stringify({ tag: "v0.54.3" }));
        compare(v54.supportsLua, false);
        compare(v54.requiresLua, false);

        compare(HyprlandCompat.parseVersionJson("not-json").valid, false);

        compare(HyprlandCompat.detectIpcModeFromProbe(0, "ok\n", "{\"version\":\"0.56.0\"}"), "lua");
        compare(
            HyprlandCompat.detectIpcModeFromProbe(0, "eval is only supported with the lua config manager", "{\"version\":\"0.56.0\"}"),
            "legacy"
        );
        compare(
            HyprlandCompat.detectIpcModeFromProbe(1, "unknown request", "{\"version\":\"0.54.3\"}"),
            "legacy"
        );
        compare(
            HyprlandCompat.detectIpcModeFromProbe(1, "", "{\"version\":\"0.57.2\"}"),
            "lua"
        );
        compare(
            HyprlandCompat.detectIpcModeFromProbe(1, "", "{\"version\":\"0.54.3\"}"),
            "legacy"
        );
    }

    function test_layout_option_parsing() {
        compare(HyprlandCompat.parseLayoutOptionJson("{\"option\":\"general:layout\",\"str\":\"scrolling\",\"set\":true}"), "scrolling");
        compare(HyprlandCompat.parseLayoutOptionJson("{\"option\":\"general:layout\",\"str\":\"Dwindle\",\"set\":false}"), "dwindle");
        compare(HyprlandCompat.parseLayoutOptionJson("{\"option\":\"general:layout\",\"str\":\"master\",\"set\":true}"), "master");
        compare(HyprlandCompat.parseLayoutOptionJson("{\"option\":\"general:layout\",\"int\":1}"), "");
        compare(HyprlandCompat.parseLayoutOptionJson(""), "");
        compare(HyprlandCompat.parseLayoutOptionJson("no such option"), "");
    }

    function test_decoration_snapshot_and_restore_no_clobber() {
        // Parse Hyprland 0.57+ "css", older "custom", and legacy "int" formats.
        const giCss = HyprlandCompat.extractDecorationOption("general:gaps_in", "{\"option\":\"general:gaps_in\",\"css\":\"5 5 5 5\",\"set\":true}");
        compare(giCss.valid, true);
        compare(giCss.shortKey, "gaps_in");
        compare(giCss.value.type, "int");
        compare(giCss.value.value, 5);

        const goCustom = HyprlandCompat.extractDecorationOption("general:gaps_out", "{\"option\":\"general:gaps_out\",\"custom\":\"4 12 8 12\",\"set\":true}");
        compare(goCustom.valid, true);
        compare(goCustom.shortKey, "gaps_out");
        compare(goCustom.value.type, "sides");
        compare(goCustom.value.top, 4);
        compare(goCustom.value.right, 12);
        compare(goCustom.value.bottom, 8);
        compare(goCustom.value.left, 12);

        const giPreferCustom = HyprlandCompat.extractDecorationOption(
            "general:gaps_in",
            "{\"option\":\"general:gaps_in\",\"int\":-1,\"custom\":\"4 8 4 8\",\"set\":true}"
        );
        compare(giPreferCustom.valid, true);
        compare(giPreferCustom.value.type, "sides");
        compare(giPreferCustom.value.top, 4);
        compare(giPreferCustom.value.right, 8);

        const giInt = HyprlandCompat.extractDecorationOption("general:gaps_in", "{\"option\":\"general:gaps_in\",\"int\":3,\"set\":true}");
        compare(giInt.valid, true);
        compare(giInt.value.type, "int");
        compare(giInt.value.value, 3);

        const bs = HyprlandCompat.extractDecorationOption("general:border_size", "{\"option\":\"general:border_size\",\"int\":1,\"set\":true}");
        compare(bs.valid, true);
        compare(bs.value.value, 1);

        const rd = HyprlandCompat.extractDecorationOption("decoration:rounding", "{\"option\":\"decoration:rounding\",\"int\":0,\"set\":true}");
        compare(rd.valid, true);
        compare(rd.value.value, 0);

        compare(HyprlandCompat.extractDecorationOption("general:border_size", "invalid").valid, false);
        compare(HyprlandCompat.extractDecorationOption("unknown:key", "{\"int\":1}").valid, false);

        const snap = {
            gaps_in: giCss.value,
            gaps_out: goCustom.value,
            border_size: bs.value,
            rounding: rd.value
        };

        // Never emit hardcoded defaults when snapshot is absent or empty.
        compare(HyprlandCompat.tabletStyleCommand(false, null, "lua"), null);
        compare(HyprlandCompat.tabletStyleCommand(false, {}, "lua"), null);
        compare(HyprlandCompat.tabletStyleCommand(false, null, "legacy"), null);
        compare(HyprlandCompat.tabletStyleCommand(false, {}, "legacy"), null);

        // Lua restore preserves exact snapshotted user values (including rounding=0 and asymmetric gaps).
        const luaEnter = HyprlandCompat.tabletStyleCommand(true, snap, "lua");
        compare(luaEnter.argv[0], "hyprctl");
        compare(luaEnter.argv[1], "eval");
        compare(luaEnter.argv[2], "hl.config({ general = { gaps_in = 0, gaps_out = 0, border_size = 0 }, decoration = { rounding = 0 } })");

        const luaExit = HyprlandCompat.tabletStyleCommand(false, snap, "lua");
        compare(luaExit.argv[0], "hyprctl");
        compare(luaExit.argv[1], "eval");
        compare(
            luaExit.argv[2],
            "hl.config({ general = { gaps_in = 5, gaps_out = { top = 4, right = 12, bottom = 8, left = 12 }, border_size = 1 }, decoration = { rounding = 0 } })"
        );
        verify(luaExit.argv[2].indexOf("rounding = 10") < 0);
        verify(luaExit.argv[2].indexOf("gaps_in = 4") < 0);

        // Legacy Hyprlang restore emits --batch keyword commands with exact snapshotted values.
        const legEnter = HyprlandCompat.tabletStyleCommand(true, snap, "legacy");
        compare(legEnter.argv[0], "hyprctl");
        compare(legEnter.argv[1], "--batch");
        compare(
            legEnter.argv[2],
            "keyword general:gaps_in 0 ; keyword general:gaps_out 0 ; keyword general:border_size 0 ; keyword decoration:rounding 0"
        );

        const legExit = HyprlandCompat.tabletStyleCommand(false, snap, "legacy");
        compare(
            legExit.argv[2],
            "keyword general:gaps_in 5 ; keyword general:gaps_out 4 12 8 12 ; keyword general:border_size 1 ; keyword decoration:rounding 0"
        );
    }

    function test_dual_mode_dispatchers_and_helpers() {
        // DPMS
        compare(HyprlandCompat.dpms("on", "", "lua"), "hl.dsp.dpms({ action = \"on\" })");
        compare(HyprlandCompat.dpms("off", "DSI-1", "lua"), "hl.dsp.dpms({ action = \"off\", monitor = \"DSI-1\" })");
        compare(HyprlandCompat.dpms("on", "", "legacy"), "dpms on");
        compare(HyprlandCompat.dpms("off", "DSI-1", "legacy"), "dpms off DSI-1");
        compare(HyprlandCompat.dpms("toggle", "", "legacy"), "dpms toggle");

        // Workspace & window management
        compare(HyprlandCompat.focusWorkspace(3, "legacy"), "workspace 3");
        compare(HyprlandCompat.stepWorkspace(1, "legacy"), "workspace r+1");
        compare(HyprlandCompat.stepWorkspace(-1, "legacy"), "workspace r-1");
        compare(HyprlandCompat.focusToplevel("0xabc", "legacy"), "focuswindow address:0xabc");
        compare(HyprlandCompat.moveToplevelToWorkspace("0xabc", 2, "legacy"), "movetoworkspacesilent 2,address:0xabc");
        compare(HyprlandCompat.moveToSpecialWorkspace("0xabc", "pf-stash", false, 2, "legacy"), "movetoworkspacesilent special:pf-stash,address:0xabc");
        compare(HyprlandCompat.closeToplevel("0xabc", "legacy"), "closewindow address:0xabc");
        compare(HyprlandCompat.closeToplevel("", "legacy"), "killactive");
        compare(HyprlandCompat.toggleFloat("0xabc", "legacy"), "togglefloating address:0xabc");
        compare(HyprlandCompat.fullscreen("maximized", "legacy"), "fullscreen 1");
        compare(HyprlandCompat.fullscreen("fullscreen", "legacy"), "fullscreen 0");
        compare(HyprlandCompat.maximizeState(true, true, "0xabc", "lua"),
            "hl.dsp.window.fullscreen_state({ internal = 2, client = 2, action = \"set\", window = \"address:0xabc\" })");
        compare(HyprlandCompat.maximizeState(true, false, "0xabc", "lua"),
            "hl.dsp.window.fullscreen_state({ internal = 1, client = 0, action = \"set\", window = \"address:0xabc\" })");
        compare(HyprlandCompat.maximizeState(true, true, "0xabc", "legacy"), "fullscreenstate 2 2 set");
        compare(HyprlandCompat.maximizeState(true, false, "0xabc", "legacy"), "fullscreenstate 1 0 set");
        compare(HyprlandCompat.maximizeState(false, true, "0xabc", "legacy"), "fullscreenstate 0 0 set");
        compare(HyprlandCompat.maximizeState(false, false, "0xabc", "legacy"), "fullscreenstate 0 0 set");
        compare(HyprlandCompat.moveDirection("left", "legacy"), "movewindow l");
        compare(HyprlandCompat.swapDirection("down", "legacy"), "swapwindow d");
        compare(HyprlandCompat.resizeWindow("0xabc", 800, 600, "legacy"), "resizewindowpixel exact 800 600,address:0xabc");
        compare(HyprlandCompat.moveWindow("0xabc", 10, 20, "legacy"), "movewindowpixel exact 10 20,address:0xabc");
        compare(HyprlandCompat.pinWindow("0xabc", "legacy"), "pin address:0xabc");
        compare(HyprlandCompat.layoutCommand("splitratio 1.2 exact", "legacy"), "layoutmsg splitratio 1.2 exact");
        compare(HyprlandCompat.sendShortcut("", "XF86Back", "legacy"), "sendshortcut ,XF86Back,");
        compare(HyprlandCompat.execCmd("footclient", "legacy"), "exec footclient");

        // Monitor config keyword vs Lua eval
        compare(
            HyprlandCompat.monitorKeyword({
                name: "DSI-1", width: 2400, height: 1600, refreshRate: 120, x: 0, y: 0, scale: 1.5, transform: 3
            }),
            "DSI-1,2400x1600@120,0x0,1.5,transform,3"
        );
        compare(
            HyprlandCompat.monitorKeyword({ name: "eDP-1", transform: 0 }),
            "eDP-1,preferred,auto,auto,transform,0"
        );
        const monLua = HyprlandCompat.monitorCommandArgv({ name: "DSI-1", transform: 1 }, "lua");
        compare(monLua[1], "eval");
        verify(monLua[2].indexOf("hl.monitor(") === 0);
        const monLeg = HyprlandCompat.monitorCommandArgv({ name: "DSI-1", transform: 1 }, "legacy");
        compare(monLeg[1], "keyword");
        compare(monLeg[2], "monitor");
        compare(monLeg[3], "DSI-1,preferred,auto,auto,transform,1");

        // OSK command
        compare(HyprlandCompat.normalizeOskAction("split"), "toggle_split");
        compare(HyprlandCompat.normalizeOskAction("bogus"), "toggle");
        compare(HyprlandCompat.oskDispatchExpr("show"), "hl.plugin.futaba.show");
        compare(HyprlandCompat.oskDispatchExpr("show", "lua"), "hl.plugin.futaba.show");
        compare(HyprlandCompat.oskDispatchExpr("split", "lua"), "hl.plugin.futaba.toggle_split");
        compare(HyprlandCompat.oskDispatchExpr("show", "legacy"), "futaba:show");
        compare(HyprlandCompat.oskDispatchExpr("split", "legacy"), "futaba:toggle_split");
        compare(HyprlandCompat.oskCommandArgv("split", "lua"), ["hyprctl", "eval", "hl.plugin.futaba.toggle_split()"]);
        compare(HyprlandCompat.oskCommandArgv("show", "legacy"), ["hyprctl", "dispatch", "futaba:show"]);
        compare(HyprlandCompat.oskCommandArgv("invalid", "legacy"), ["hyprctl", "dispatch", "futaba:toggle"]);
        compare(
            HyprlandCompat.futabaAutoShowArgv(true, "lua"),
            ["hyprctl", "eval", "hl.config({ plugin = { futaba = { auto_show = true } } })"]
        );
        compare(
            HyprlandCompat.futabaAutoShowArgv(false, "lua"),
            ["hyprctl", "eval", "hl.config({ plugin = { futaba = { auto_show = false } } })"]
        );
        compare(
            HyprlandCompat.futabaAutoShowArgv(true),
            ["hyprctl", "eval", "hl.config({ plugin = { futaba = { auto_show = true } } })"]
        );
        compare(
            HyprlandCompat.futabaAutoShowArgv(true, "legacy"),
            ["hyprctl", "keyword", "plugin:futaba:auto_show", "1"]
        );
        compare(
            HyprlandCompat.futabaAutoShowArgv(false, "legacy"),
            ["hyprctl", "keyword", "plugin:futaba:auto_show", "0"]
        );

        // futaba plugin detection & socket2 event parsing
        verify(HyprlandCompat.parseFutabaLoadedFromPluginsJson('[{"name":"hyprgrass"},{"name":"futaba"}]'));
        verify(!HyprlandCompat.parseFutabaLoadedFromPluginsJson('[{"name":"hyprgrass"}]'));
        verify(!HyprlandCompat.parseFutabaLoadedFromPluginsJson("not-json"));
        compare(HyprlandCompat.parseFutabaEvent("futaba", "visible,1"), { kind: "visible", value: true });
        compare(HyprlandCompat.parseFutabaEvent("futaba", "visible,0"), { kind: "visible", value: false });
        compare(HyprlandCompat.parseFutabaEvent("futaba", "split,1"), { kind: "split", value: true });
        compare(HyprlandCompat.parseFutabaEvent("futaba", "split,0"), { kind: "split", value: false });
        verify(HyprlandCompat.parseFutabaEvent("other", "visible,1") === null);
        verify(HyprlandCompat.parseFutabaEvent("futaba", "unknown,1") === null);
    }

    function test_split_view_commands_all_three_layouts() {
        // 1. scrolling layout (Lua + legacy)
        const sStack = HyprlandCompat.stackSplitCommands("scrolling", "vertical", "0x1", "0x2", "lua");
        compare(sStack.length, 4);
        compare(sStack[1], "hl.dsp.layout(\"colresize 1.0\")");
        compare(sStack[3], "hl.dsp.layout(\"consume\")");

        const sUnstack = HyprlandCompat.stackSplitCommands("scrolling", "horizontal", "0x1", "0x2", "legacy");
        compare(sUnstack.length, 2);
        compare(sUnstack[0], "focuswindow address:0x2");
        compare(sUnstack[1], "layoutmsg expel");

        const sRatioPri = HyprlandCompat.splitRatioCommands("scrolling", 0.33, "horizontal", "0x1", 1600, 1000, "lua", false);
        const sRatioSec = HyprlandCompat.splitRatioCommands("scrolling", 0.67, "horizontal", "0x2", 1600, 1000, "lua", true);
        compare(sRatioPri[1], "hl.dsp.layout(\"colresize 0.33\")");
        compare(sRatioSec[1], "hl.dsp.layout(\"colresize 0.67\")");

        const sSwap = HyprlandCompat.swapSplitCommands("scrolling", "horizontal", "0x1", "right", "lua");
        compare(sSwap.length, 3);
        compare(sSwap[1], "hl.dsp.window.swap({ direction = \"right\" })");
        compare(sSwap[2], "hl.dsp.layout(\"swapcol r\")");

        // 2. dwindle layout (Lua + legacy)
        const dStack = HyprlandCompat.stackSplitCommands("dwindle", "vertical", "0x1", "0x2", "lua", false);
        compare(dStack.length, 2);
        compare(dStack[0], "hl.dsp.focus({ window = \"address:0x1\" })");
        compare(dStack[1], "hl.dsp.layout(\"togglesplit\")");
        // No-op if already in target orientation.
        compare(HyprlandCompat.stackSplitCommands("dwindle", "vertical", "0x1", "0x2", "lua", true).length, 0);

        const dRatioPri = HyprlandCompat.splitRatioCommands("dwindle", 0.33, "horizontal", "0x1", 1600, 1000, "legacy", false);
        compare(dRatioPri.length, 2);
        compare(dRatioPri[0], "focuswindow address:0x1");
        compare(dRatioPri[1], "layoutmsg splitratio 0.66 exact");
        // Secondary complement must be skipped so it cannot overwrite the shared splitratio.
        compare(HyprlandCompat.splitRatioCommands("dwindle", 0.67, "horizontal", "0x2", 1600, 1000, "legacy", true).length, 0);

        const dRatioHalf = HyprlandCompat.splitRatioCommands("dwindle", 0.5, "horizontal", "0x1", 1600, 1000, "lua", false);
        compare(dRatioHalf[1], "hl.dsp.layout(\"splitratio 1 exact\")");

        const dSwap = HyprlandCompat.swapSplitCommands("dwindle", "horizontal", "0x1", "left", "legacy");
        compare(dSwap.length, 2);
        compare(dSwap[0], "focuswindow address:0x1");
        compare(dSwap[1], "swapwindow l");

        // 3. master layout (Lua + legacy)
        const mStack = HyprlandCompat.stackSplitCommands("master", "vertical", "0x1", "0x2", "lua", false);
        compare(mStack.length, 2);
        compare(mStack[1], "hl.dsp.layout(\"orientationnext\")");
        compare(HyprlandCompat.stackSplitCommands("master", "horizontal", "0x1", "0x2", "lua", false).length, 0);

        const mRatioPri = HyprlandCompat.splitRatioCommands("master", 0.67, "horizontal", "0x1", 1600, 1000, "lua", false);
        compare(mRatioPri.length, 2);
        compare(mRatioPri[1], "hl.dsp.layout(\"mfact exact 0.67\")");
        compare(HyprlandCompat.splitRatioCommands("master", 0.33, "horizontal", "0x2", 1600, 1000, "lua", true).length, 0);

        const mSwap = HyprlandCompat.swapSplitCommands("master", "horizontal", "0x1", "right", "legacy");
        compare(mSwap.length, 2);
        compare(mSwap[0], "focuswindow address:0x1");
        compare(mSwap[1], "layoutmsg swapwithmaster");
    }

    function test_source_wiring_contracts() {
        const adapterSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(adapterSrc.length > 0);
        verify(adapterSrc.indexOf("HyprlandCompat.js") >= 0);
        verify(adapterSrc.indexOf("\"general:layout\"") >= 0);
        verify(adapterSrc.indexOf("HyprlandCompat.DECORATION_KEYS") >= 0);
        verify(adapterSrc.indexOf("HyprlandCompat.detectIpcModeFromProbe") >= 0);
        verify(adapterSrc.indexOf("HyprlandCompat.oskDispatchExpr(normalized, _ipcMode)") >= 0);
        verify(adapterSrc.indexOf("HyprlandCompat.futabaAutoShowArgv(!!enabled, _ipcMode)") >= 0);
        verify(adapterSrc.indexOf("function setMaximized(address, maximized, trueFullscreen)") >= 0);
        verify(adapterSrc.indexOf("HyprlandCompat.maximizeState(maximized, wantTrueFs, address, _ipcMode)") >= 0);
        verify(adapterSrc.indexOf("rounding = 10") < 0);

        const greeterSrc = _readRelativeFile("../../shell/greeter.qml");
        verify(greeterSrc.length > 0);
        verify(greeterSrc.indexOf("HyprlandCompat.js") >= 0);
        verify(greeterSrc.indexOf("HyprlandCompat.dpms(") >= 0);

        const powerSrc = _readRelativeFile("../../helpers/power-toggle");
        verify(powerSrc.length > 0);
        verify(powerSrc.indexOf("ensure_hyprland_ipc_mode") >= 0);
        verify(powerSrc.indexOf("hyprctl dispatch dpms on") >= 0);
        verify(powerSrc.indexOf("hyprctl dispatch dpms off") >= 0);
    }
}
