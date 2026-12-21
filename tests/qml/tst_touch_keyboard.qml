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

    function _collectByObjectName(item, name, out) {
        if (!item) return;
        if (item.objectName === name) {
            out.push(item);
        }
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            _collectByObjectName(kids[i], name, out);
        }
    }

    function _findByObjectName(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const found = _findByObjectName(kids[i], name);
            if (found) return found;
        }
        return null;
    }

    function _findLabelText(item) {
        if (!item) return "";
        if (typeof item.text === "string") {
            return item.text;
        }
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const found = _findLabelText(kids[i]);
            if (found.length > 0) {
                return found;
            }
        }
        return "";
    }

    function _findKeyButtonByLabel(rows, label) {
        for (let r = 0; r < rows.length; r++) {
            const keys = [];
            _collectByObjectName(rows[r], "kbKey", keys);
            for (let k = 0; k < keys.length; k++) {
                if (_findLabelText(keys[k]) === label) {
                    return keys[k];
                }
            }
        }
        return null;
    }

    function _assertRenderedRows(expectedCounts, expectedTotal) {
        const col = _findByObjectName(kb, "kbColumn");
        verify(col !== null);
        compare(col.spacing, 0);

        const rows = [];
        _collectByObjectName(kb, "kbRow", rows);
        compare(rows.length, expectedCounts.length);
        let total = 0;
        for (let r = 0; r < rows.length; r++) {
            compare(rows[r].height, kb.rowCellHeight, "Row " + r + " cell height mismatch");
            const innerRow = _findByObjectName(rows[r], "kbRowInner");
            verify(innerRow !== null);
            compare(innerRow.spacing, 0, "Row " + r + " inner spacing must be 0");

            const keys = [];
            _collectByObjectName(rows[r], "kbKey", keys);
            compare(keys.length, expectedCounts[r], "Row " + r + " key count mismatch");
            total += keys.length;
            for (let k = 0; k < keys.length; k++) {
                const cell = keys[k];
                verify(cell.visible, "Row " + r + " key " + k + " cell not visible");
                verify(cell.width >= 30, "Row " + r + " key " + k + " cell width=" + cell.width);
                compare(cell.height, kb.rowCellHeight, "Row " + r + " key " + k + " cell height mismatch");

                const cap = _findByObjectName(cell, "kbKeyCap");
                verify(cap !== null, "Row " + r + " key " + k + " missing kbKeyCap");
                verify(cap.visible, "Row " + r + " key " + k + " cap not visible");
                verify(cap.width >= 30, "Row " + r + " key " + k + " cap width=" + cap.width);
                verify(cap.height >= 36, "Row " + r + " key " + k + " cap height=" + cap.height);
                const lbl = _findLabelText(cap);
                verify(lbl.length > 0, "Row " + r + " key " + k + " empty label");
            }
        }
        compare(total, expectedTotal);
        return rows;
    }

    function test_rendered_delegates_and_tap_handler_in_lower_and_symbols_layers() {
        Config.loadConfigObject({ profile: "tablet" });
        kb.width = 760;
        kb.visible = true;
        kb.resetLayer();
        wait(20);

        compare(kb.implicitHeight, 240);
        const lowerRows = _assertRenderedRows([10, 9, 9, 5], 33);

        // Tap 'q' at cell edge (1, 1), inside the visual gap outside keyCap
        const qBtn = _findKeyButtonByLabel(lowerRows, "q");
        verify(qBtn !== null);
        const qCap = _findByObjectName(qBtn, "kbKeyCap");
        verify(qCap !== null);
        verify(1 < qCap.x && 1 < qCap.y,
               "Expected (1,1) inside visual gap outside keyCap (" + qCap.x + "," + qCap.y + ")");
        mouseClick(qBtn, 1, 1);
        compare(keySpy.count, 1);
        compare(keySpy.signalArguments[0][0], "q");

        // Switch to symbols layer (?123) by tapping edge (1, 1) of the rendered key cell
        const symBtn = _findKeyButtonByLabel(lowerRows, "?123");
        verify(symBtn !== null);
        mouseClick(symBtn, 1, 1);
        wait(20);
        compare(kb.keyboardLayer, "symbols");
        compare(kb.symbolPage, 0);

        const symRows = _assertRenderedRows([10, 10, 7, 5], 32);

        // Tap '1' in symbols layer at cell edge (1, 1)
        const oneBtn = _findKeyButtonByLabel(symRows, "1");
        verify(oneBtn !== null);
        mouseClick(oneBtn, 1, 1);
        compare(keySpy.count, 2);
        compare(keySpy.signalArguments[1][0], "1");
    }

    function test_mineral_futaba_key_styling() {
        Config.loadConfigObject({ profile: "tablet" });
        kb.width = 760;
        kb.visible = true;
        kb.resetLayer();
        wait(20);

        const tray = _findByObjectName(kb, "kbTray");
        verify(tray !== null);
        compare(tray.color, Theme.flintBase);
        compare(tray.radius, Theme.chamferLg);

        const rows = [];
        _collectByObjectName(kb, "kbRow", rows);
        compare(rows.length, 4);

        const qCap = _findByObjectName(_findKeyButtonByLabel(rows, "q"), "kbKeyCap");
        const symCap = _findByObjectName(_findKeyButtonByLabel(rows, "?123"), "kbKeyCap");
        const submitCap = _findByObjectName(_findKeyButtonByLabel(rows, "✓"), "kbKeyCap");
        verify(qCap !== null && symCap !== null && submitCap !== null);

        compare(qCap.chamferSize, Theme.chamferSm);
        compare(qCap.fillColor, Theme.flintPlate);
        compare(qCap.cornerNotch, false);

        compare(symCap.fillColor, Theme.chalkSurface);
        compare(submitCap.fillColor, Theme.chalkSurface);
        compare(submitCap.cornerNotch, true);
        compare(submitCap.sparkColor, Theme.sparkAmber);
    }
    }
}
