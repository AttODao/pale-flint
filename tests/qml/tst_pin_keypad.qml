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
            digitSpy.clear();
            backspaceSpy.clear();
            submitSpy.clear();
            modeSpy.clear();
            wait(10);
        }

        function test_tablet_dimensions_and_strict_6_pin_dots() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);

            compare(keypad.pinDotCount, 6);
            compare(keypad.keySize, 72);
            compare(keypad.width, 244);
            verify(keypad.width <= 320);

            const key5 = _findByObjectName(keypad, "pinKey_5");
            verify(key5 !== null);
            compare(key5.width, 72);
            compare(key5.height, 72);
            compare(key5.radius, 36);

            // Even if caller supplies >6 chars, dot repeater stays strictly at 6
            keypad.inputText = "123456789";
            wait(10);
            const dots = [];
            _collectByObjectName(keypad, "pinDot", dots);
            compare(dots.length, 6);

            // Desktop uses compact 68px keys (width 232)
            Config.loadConfigObject({ profile: "desktop" });
            wait(10);
            compare(keypad.keySize, 68);
            compare(keypad.width, 232);
        }

        function test_tap_handlers_emit_signals_and_respect_busy() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);

            const key5 = _findByObjectName(keypad, "pinKey_5");
            const keyDel = _findByObjectName(keypad, "pinKey_del");
            const keyGo = _findByObjectName(keypad, "pinKey_go");
            const modeBtn = _findByObjectName(keypad, "pinModeToggle");
            verify(key5 !== null);
            verify(keyDel !== null);
            verify(keyGo !== null);
            verify(modeBtn !== null);

            mouseClick(key5);
            compare(digitSpy.count, 1);
            compare(digitSpy.signalArguments[0][0], "5");

            mouseClick(keyDel);
            compare(backspaceSpy.count, 1);

            mouseClick(keyGo);
            compare(submitSpy.count, 1);

            mouseClick(modeBtn);
            compare(modeSpy.count, 1);

            // Busy blocks digit/del/go/submit taps
            keypad.busy = true;
            wait(10);
            mouseClick(key5);
            mouseClick(keyDel);
            mouseClick(keyGo);
            compare(digitSpy.count, 1);
            compare(backspaceSpy.count, 1);
            compare(submitSpy.count, 1);

            // Password mode submit pill button
            keypad.busy = false;
            keypad.keypadVisible = false;
            waitForItemPolished(keypad);
            const submitPill = _findByObjectName(keypad, "pinSubmitPill");
            verify(submitPill !== null);
            mouseClick(submitPill);
            compare(submitSpy.count, 2);
        }
    }
}
