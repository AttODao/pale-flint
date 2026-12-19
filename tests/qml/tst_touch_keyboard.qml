import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 800
    height: 320

    TouchKeyboard {
        id: kb
        width: 760
        visible: true
    }

    SignalSpy {
        id: keySpy
        target: kb
        signalName: "keyPressed"
    }

    SignalSpy {
        id: backspaceSpy
        target: kb
        signalName: "backspacePressed"
    }

    SignalSpy {
        id: submitSpy
        target: kb
        signalName: "submitPressed"
    }

    TestCase {
        id: tc
        name: "TouchKeyboardTests"
        when: windowShown

    function init() {
        Config.resetToDefaults();
        Profile.hardwareInputAttached = false;
        kb.busy = false;
        kb.visible = true;
        kb.resetLayer();
        keySpy.clear();
        backspaceSpy.clear();
        submitSpy.clear();
    }

    function _findKey(rows, predicate) {
        for (let r = 0; r < rows.length; r++) {
            const keys = rows[r].keys || [];
            for (let k = 0; k < keys.length; k++) {
                if (predicate(keys[k])) {
                    return keys[k];
                }
            }
        }
        return null;
    }

    function test_tablet_key_height_and_lower_layer_layout() {
        Config.loadConfigObject({ profile: "tablet" });
        verify(Profile.isTablet);
        verify(kb.keyHeight >= 48);
        compare(kb.keyboardLayer, "lower");
        compare(kb.currentRows.length, 4);
        compare(kb.currentRows[0].keys.map(k => k.value).join(""), "qwertyuiop");
        compare(kb.currentRows[1].keys.map(k => k.value).join(""), "asdfghjkl");
        verify(_findKey(kb.currentRows, k => k.kind === "shift") !== null);
        verify(_findKey(kb.currentRows, k => k.kind === "backspace") !== null);
        verify(_findKey(kb.currentRows, k => k.kind === "symbols" && k.label === "?123") !== null);
        verify(_findKey(kb.currentRows, k => k.kind === "char" && k.value === " ") !== null);
        verify(_findKey(kb.currentRows, k => k.kind === "submit") !== null);
    }

    function test_shift_one_shot_and_toggle_off() {
        const shiftKey = _findKey(kb.currentRows, k => k.kind === "shift");
        verify(shiftKey !== null);

        // Tap shift -> upper layer
        kb.pressKey(shiftKey);
        compare(kb.keyboardLayer, "upper");
        compare(kb.currentRows[0].keys.map(k => k.value).join(""), "QWERTYUIOP");

        // Tap shift again -> toggles back to lower
        kb.pressKey(shiftKey);
        compare(kb.keyboardLayer, "lower");

        // Tap shift -> type one uppercase letter -> emits "A" and resets to lower
        kb.pressKey(shiftKey);
        compare(kb.keyboardLayer, "upper");
        const keyA = _findKey(kb.currentRows, k => k.kind === "char" && k.value === "A");
        verify(keyA !== null);
        kb.pressKey(keyA);
        compare(keySpy.count, 1);
        compare(keySpy.signalArguments[0][0], "A");
        compare(kb.keyboardLayer, "lower");

        // Lowercase letter emits "q" and stays on lower
        const keyQ = _findKey(kb.currentRows, k => k.kind === "char" && k.value === "q");
        verify(keyQ !== null);
        kb.pressKey(keyQ);
        compare(keySpy.count, 2);
        compare(keySpy.signalArguments[1][0], "q");
        compare(kb.keyboardLayer, "lower");
    }

    function test_symbols_pages_cover_all_printable_ascii() {
        const seen = {};
        const collectChars = function(rows) {
            for (let r = 0; r < rows.length; r++) {
                const keys = rows[r].keys || [];
                for (let k = 0; k < keys.length; k++) {
                    if (keys[k].kind === "char" && keys[k].value.length === 1) {
                        seen[keys[k].value] = true;
                    }
                }
            }
        };

        // lower
        collectChars(kb.currentRows);

        // upper
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "shift"));
        compare(kb.keyboardLayer, "upper");
        collectChars(kb.currentRows);

        // symbols page 0 (?123)
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "symbols"));
        compare(kb.keyboardLayer, "symbols");
        compare(kb.symbolPage, 0);
        collectChars(kb.currentRows);

        // symbols page 1 (#+=)
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "symPage"));
        compare(kb.keyboardLayer, "symbols");
        compare(kb.symbolPage, 1);
        collectChars(kb.currentRows);

        // Verify every printable ASCII char 0x20..0x7E is reachable
        for (let code = 32; code <= 126; code++) {
            const ch = String.fromCharCode(code);
            verify(seen[ch] === true, "Missing printable ASCII char: " + ch + " (" + code + ")");
        }

        // Toggle back to page 0 then ABC -> lower
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "symPage"));
        compare(kb.symbolPage, 0);
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "alpha"));
        compare(kb.keyboardLayer, "lower");
        compare(kb.symbolPage, 0);
    }

    function test_backspace_submit_space_busy_and_hide_reset() {
        const spaceKey = _findKey(kb.currentRows, k => k.kind === "char" && k.value === " ");
        const bsKey = _findKey(kb.currentRows, k => k.kind === "backspace");
        const submitKey = _findKey(kb.currentRows, k => k.kind === "submit");

        kb.pressKey(spaceKey);
        kb.pressKey(bsKey);
        kb.pressKey(submitKey);
        compare(keySpy.count, 1);
        compare(keySpy.signalArguments[0][0], " ");
        compare(backspaceSpy.count, 1);
        compare(submitSpy.count, 1);

        // Busy blocks all emissions
        kb.busy = true;
        kb.pressKey(spaceKey);
        kb.pressKey(bsKey);
        kb.pressKey(submitKey);
        compare(keySpy.count, 1);
        compare(backspaceSpy.count, 1);
        compare(submitSpy.count, 1);

        // Hiding resets layer/symbolPage back to lower/0
        kb.busy = false;
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "symbols"));
        kb.pressKey(_findKey(kb.currentRows, k => k.kind === "symPage"));
        compare(kb.keyboardLayer, "symbols");
        compare(kb.symbolPage, 1);
        kb.visible = false;
        compare(kb.keyboardLayer, "lower");
        compare(kb.symbolPage, 0);
    }
    }
}
