import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 400
    height: 500

    PinKeypad {
        id: keypad
        anchors.centerIn: parent
    }

    SignalSpy {
        id: digitSpy
        target: keypad
        signalName: "digitPressed"
    }

    SignalSpy {
        id: backspaceSpy
        target: keypad
        signalName: "backspacePressed"
    }

    SignalSpy {
        id: submitSpy
        target: keypad
        signalName: "submitPressed"
    }

    SignalSpy {
        id: modeSpy
        target: keypad
        signalName: "modeToggled"
    }

    TestCase {
        id: tc
        name: "PinKeypadTests"
        when: windowShown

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

        function _collectByObjectName(item, name, out) {
            if (!item) return;
            if (item.objectName === name) out.push(item);
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                _collectByObjectName(kids[i], name, out);
            }
        }

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            keypad.inputText = "";
            keypad.keypadVisible = true;
            keypad.busy = false;
            keypad.errorState = false;
            digitSpy.clear();
            backspaceSpy.clear();
            submitSpy.clear();
            modeSpy.clear();
            wait(10);
        }

        function test_tablet_dimensions_and_strict_6_pin_dots() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);

            const grid = _findByObjectName(keypad, "pinGrid");
            verify(grid !== null);
            compare(grid.columnSpacing, 0);
            compare(grid.rowSpacing, 0);

            compare(keypad.pinDotCount, 6);
            compare(keypad.cellWidth, 96);
            compare(keypad.cellHeight, 88);
            compare(keypad.keySize, 76);
            compare(keypad.width, 288);
            verify(keypad.width <= 320);

            const key5 = _findByObjectName(keypad, "pinKey_5");
            const key5Visual = _findByObjectName(keypad, "pinKeyVisual_5");
            const keyEmpty = _findByObjectName(keypad, "pinKey_empty");
            const keyEmptyVisual = _findByObjectName(keypad, "pinKeyVisual_empty");
            const key0 = _findByObjectName(keypad, "pinKey_0");
            const keyDel = _findByObjectName(keypad, "pinKey_del");
            const keyGo = _findByObjectName(keypad, "pinKey_go");
            const keyGoVisual = _findByObjectName(keypad, "pinKeyVisual_go");
            verify(key5 !== null);
            verify(key5Visual !== null);
            verify(keyEmpty !== null);
            verify(keyEmptyVisual !== null);
            verify(key0 !== null);
            verify(keyDel !== null);
            compare(keyGo, null);
            compare(keyGoVisual, null);
            compare(keyEmptyVisual.visible, false);
            compare(keyEmpty.x, 0);
            compare(key0.x, keypad.cellWidth);
            compare(keyDel.x, keypad.cellWidth * 2);
            compare(key0.y, keyEmpty.y);
            compare(keyDel.y, keyEmpty.y);
            compare(key5.width, 96);
            compare(key5.height, 88);
            compare(key5Visual.width, 76);
            compare(key5Visual.height, 76);
            compare(key5Visual.chamferSize, Theme.chamferSm);
            compare(key5Visual.chamferTL, true);
            compare(key5Visual.fillColor, Theme.flintPlate);

            // Error state turns mineral border to dangerOxide
            keypad.errorState = true;
            wait(10);
            compare(key5Visual.borderColor, Theme.dangerOxide);
            keypad.errorState = false;
            wait(10);

            const modeBtn = _findByObjectName(keypad, "pinModeToggle");
            verify(modeBtn !== null);
            compare(modeBtn.height, 48);

            // Even if caller supplies >6 chars, dot repeater stays strictly at 6
            keypad.inputText = "123456789";
            wait(10);
            const dots = [];
            _collectByObjectName(keypad, "pinDot", dots);
            compare(dots.length, 6);
            compare(dots[0].radius, 0);

            // While busy in PIN mode, all 6 dots stay lit even after inputText clears
            keypad.inputText = "";
            keypad.busy = true;
            wait(10);
            for (let d = 0; d < dots.length; d++) {
                compare(dots[d].filled, true);
            }
            keypad.busy = false;
            wait(10);

            // Password mode uses chamfered recessed input + 44x44 outer submit hitbox
            keypad.keypadVisible = false;
            wait(10);
            compare(keypad.width, 320);
            const passBox = _findByObjectName(keypad, "pinPasswordBox");
            verify(passBox !== null);
            compare(passBox.chamferSize, Theme.chamferSm);
            compare(passBox.fillColor, Theme.flintWell);
            const submitPill = _findByObjectName(keypad, "pinSubmitPill");
            verify(submitPill !== null);
            compare(submitPill.width, 44);
            compare(submitPill.height, 44);

            // Desktop uses compact 82x76 cells with 68px chamfered keys (width 246)
            keypad.keypadVisible = true;
            Config.loadConfigObject({ profile: "desktop" });
            wait(10);
            compare(keypad.cellWidth, 82);
            compare(keypad.cellHeight, 76);
            compare(keypad.keySize, 68);
            compare(keypad.width, 246);
            compare(modeBtn.height, 36);
        }

        function test_tap_handlers_emit_signals_and_respect_busy() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);

            const key5 = _findByObjectName(keypad, "pinKey_5");
            const key5Visual = _findByObjectName(keypad, "pinKeyVisual_5");
            const keyEmpty = _findByObjectName(keypad, "pinKey_empty");
            const keyDel = _findByObjectName(keypad, "pinKey_del");
            const keyGo = _findByObjectName(keypad, "pinKey_go");
            const modeBtn = _findByObjectName(keypad, "pinModeToggle");
            verify(key5 !== null);
            verify(key5Visual !== null);
            verify(keyEmpty !== null);
            verify(keyDel !== null);
            compare(keyGo, null);
            verify(modeBtn !== null);

            // Corner tap at (2, 2) is outside the centered visual key yet still triggers digitPressed
            verify(2 < key5Visual.x && 2 < key5Visual.y,
                   "Expected (2,2) outside visual key bounds (" + key5Visual.x + "," + key5Visual.y + ")");
            mouseClick(key5, 2, 2);
            compare(digitSpy.count, 1);
            compare(digitSpy.signalArguments[0][0], "5");

            mouseClick(keyDel, 2, 2);
            compare(backspaceSpy.count, 1);

            // Bottom-left empty spacer emits zero signals on tap
            mouseClick(keyEmpty, keyEmpty.width / 2, keyEmpty.height / 2);
            compare(digitSpy.count, 1);
            compare(backspaceSpy.count, 1);
            compare(submitSpy.count, 0);

            // Outer padding edge of enlarged mode toggle pill triggers modeToggled
            mouseClick(modeBtn, 1, 1);
            compare(modeSpy.count, 1);

            // Busy blocks digit/del taps
            keypad.busy = true;
            wait(10);
            mouseClick(key5, 2, 2);
            mouseClick(keyDel, 2, 2);
            mouseClick(keyEmpty, keyEmpty.width / 2, keyEmpty.height / 2);
            compare(digitSpy.count, 1);
            compare(backspaceSpy.count, 1);
            compare(submitSpy.count, 0);

            // Password mode submit pill outer 44x44 corner (1, 1) outside 32px key
            keypad.busy = false;
            keypad.keypadVisible = false;
            waitForItemPolished(keypad);
            const submitPill = _findByObjectName(keypad, "pinSubmitPill");
            verify(submitPill !== null);
            mouseClick(submitPill, 1, 1);
            compare(submitSpy.count, 1);

            // Variable-length PIN mode with showSubmitButton=true renders pinKey_go and emits submitPressed.
            keypad.keypadVisible = true;
            keypad.showSubmitButton = true;
            waitForItemPolished(keypad);
            const keyGoSubmit = _findByObjectName(keypad, "pinKey_go");
            verify(keyGoSubmit !== null);
            mouseClick(keyGoSubmit, 2, 2);
            compare(submitSpy.count, 2);
            keypad.showSubmitButton = false;
        }

        function test_slip_drag_commits_initial_pressed_key() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);

            const key5 = _findByObjectName(keypad, "pinKey_5");
            const key6 = _findByObjectName(keypad, "pinKey_6");
            const keyDel = _findByObjectName(keypad, "pinKey_del");
            verify(key5 !== null);
            verify(key6 !== null);
            verify(keyDel !== null);

            // Press on key 5, slide far across into key 6, slide back, then release -> must trigger "5" exactly once (never "6")
            mousePress(key5, key5.width / 2, key5.height / 2);
            mouseMove(key6, key6.width / 2, key6.height / 2);
            mouseMove(key5, key5.width / 2, key5.height / 2);
            mouseRelease(key6, key6.width / 2, key6.height / 2);
            compare(digitSpy.count, 1);
            compare(digitSpy.signalArguments[0][0], "5");

            // Press on del, slide outside the keypad bounds, then release -> must trigger backspacePressed once
            mousePress(keyDel, keyDel.width / 2, keyDel.height / 2);
            mouseMove(keyDel, keyDel.width + 60, keyDel.height + 60);
            mouseRelease(keyDel, keyDel.width + 60, keyDel.height + 60);
            compare(backspaceSpy.count, 1);

            // While busy is true, pressing and slipping must NOT commit
            keypad.busy = true;
            wait(10);
            mousePress(key5, key5.width / 2, key5.height / 2);
            mouseMove(key6, key6.width / 2, key6.height / 2);
            mouseRelease(key6, key6.width / 2, key6.height / 2);
            compare(digitSpy.count, 1);
            keypad.busy = false;
        }
    }
}
