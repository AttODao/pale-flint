// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/surfaces"

Item {
    id: root
    width: 640
    height: 760

    QtObject {
        id: mockPolkit
        property bool isActive: true
        property string message: "Authentication is required to run system cleanup"
        property string actionId: "org.freedesktop.policykit.exec"
        property string inputPrompt: "PIN / Password"
        property bool responseVisible: false
        property string supplementaryMessage: ""
        property bool supplementaryIsError: false
        property bool failed: false

        property var submittedResponses: []
        property int cancelCount: 0

        function submit(response) {
            const next = submittedResponses.slice();
            next.push(String(response || ""));
            submittedResponses = next;
        }

        function cancel() {
            cancelCount += 1;
        }

        function reset() {
            submittedResponses = [];
            cancelCount = 0;
            responseVisible = false;
            supplementaryMessage = "";
            supplementaryIsError = false;
            failed = false;
        }
    }

    QtObject {
        id: mockOsk
        property bool lastFocused: false
        property string lastSource: ""
        property int calls: 0

        function setShellInputFocused(focused, source, target) {
            void target;
            lastFocused = !!focused;
            lastSource = String(source || "");
            calls += 1;
        }

        function reset() {
            lastFocused = false;
            lastSource = "";
            calls = 0;
        }
    }

    PolkitDialogContent {
        id: dialog
        anchors.centerIn: parent
        width: 400
        polkitService: mockPolkit
        oskAutoService: mockOsk
        active: true
    }

    TestCase {
        name: "PolkitDialog"
        when: windowShown

        function _readRelativeFile(relPath) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(relPath), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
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

        function _applyConfig(profileName, lockOpts) {
            const ls = Object.assign({
                enablePinPad: true,
                keypadMode: "auto",
                maxPinLength: 6,
                autoSubmitPin: false
            }, lockOpts || {});
            Config.loadConfigObject({
                profile: profileName || "desktop",
                lockScreen: ls
            });
        }

        function init() {
            mockPolkit.reset();
            mockOsk.reset();
            _applyConfig("desktop", {
                enablePinPad: true,
                keypadMode: "auto",
                maxPinLength: 6,
                autoSubmitPin: false
            });
            dialog.active = true;
            dialog.resetState();
        }

        function cleanupTestCase() {
            Config.resetToDefaults();
        }

        function test_zero_mouse_areas_and_stable_object_names() {
            const wrapperSrc = _readRelativeFile("../../shell/surfaces/PolkitDialog.qml");
            const contentSrc = _readRelativeFile("../../shell/surfaces/PolkitDialogContent.qml");
            verify(wrapperSrc.length > 0);
            verify(contentSrc.length > 0);
            verify(wrapperSrc.indexOf("MouseArea") < 0, "PolkitDialog.qml must not use MouseArea");
            verify(contentSrc.indexOf("MouseArea") < 0, "PolkitDialogContent.qml must not use MouseArea");
            verify(contentSrc.indexOf("TapHandler") >= 0, "PolkitDialogContent.qml must use TapHandler");

            verify(_findByObjectName(dialog, "polkitPinKeypad") !== null);
            verify(_findByObjectName(dialog, "polkitPasswordWell") !== null);
            verify(_findByObjectName(dialog, "polkitShowPwBtn") !== null);
            verify(_findByObjectName(dialog, "polkitModeToggleBtn") !== null);
            verify(_findByObjectName(dialog, "polkitCancelBtn") !== null);
            verify(_findByObjectName(dialog, "polkitConfirmBtn") !== null);
        }

        function test_default_mode_tablet_vs_desktop_and_response_visible() {
            // Desktop defaults to password
            _applyConfig("desktop");
            dialog.resetState();
            compare(dialog.authMode, "password");

            // Tablet with enablePinPad defaults to pin
            _applyConfig("tablet");
            dialog.resetState();
            compare(dialog.authMode, "pin");

            // responseVisible forces password mode even on tablet
            mockPolkit.responseVisible = true;
            compare(dialog.authMode, "password");

            // enablePinPad === false forces password mode on tablet
            mockPolkit.responseVisible = false;
            _applyConfig("tablet", { enablePinPad: false, keypadMode: "auto" });
            dialog.resetState();
            compare(dialog.authMode, "password");
        }

        function test_mode_switch_between_pin_and_password() {
            _applyConfig("tablet");
            dialog.resetState();
            compare(dialog.authMode, "pin");

            const keypad = _findByObjectName(dialog, "polkitPinKeypad");
            const pwWell = _findByObjectName(dialog, "polkitPasswordWell");
            const modeBtn = _findByObjectName(dialog, "polkitModeToggleBtn");
            verify(keypad.visible);
            verify(!pwWell.visible);
            verify(!modeBtn.visible);

            // Switch PIN -> Password via PinKeypad.modeToggled
            keypad.modeToggled();
            compare(dialog.authMode, "password");
            verify(!keypad.visible);
            verify(pwWell.visible);
            verify(modeBtn.visible);

            // Switch Password -> PIN via mode toggle
            dialog.toggleMode();
            compare(dialog.authMode, "pin");
            verify(keypad.visible);
            verify(!pwWell.visible);
            compare(mockOsk.lastFocused, false);
        }

        function test_pin_entry_backspace_manual_and_auto_submit() {
            _applyConfig("tablet", {
                enablePinPad: true,
                keypadMode: "pin",
                maxPinLength: 4,
                autoSubmitPin: false
            });
            dialog.resetState();
            compare(dialog.authMode, "pin");

            const keypad = _findByObjectName(dialog, "polkitPinKeypad");
            keypad.digitPressed("1");
            keypad.digitPressed("2");
            keypad.digitPressed("3");
            keypad.backspacePressed();
            compare(dialog.inputText, "12");
            keypad.digitPressed("3");
            keypad.digitPressed("4");
            keypad.digitPressed("5"); // clamped to maxPinLength=4
            compare(dialog.inputText, "1234");
            compare(mockPolkit.submittedResponses.length, 0);

            // Manual submit via Confirm
            dialog.submit();
            compare(mockPolkit.submittedResponses.length, 1);
            compare(mockPolkit.submittedResponses[0], "1234");
            compare(dialog.inputText, "");

            // Auto-submit when autoSubmitPin === true
            _applyConfig("tablet", {
                enablePinPad: true,
                keypadMode: "pin",
                maxPinLength: 4,
                autoSubmitPin: true
            });
            dialog.resetState();
            keypad.digitPressed("9");
            keypad.digitPressed("8");
            keypad.digitPressed("7");
            compare(mockPolkit.submittedResponses.length, 1);
            keypad.digitPressed("6");
            compare(mockPolkit.submittedResponses.length, 2);
            compare(mockPolkit.submittedResponses[1], "9876");
            compare(dialog.inputText, "");
        }

        function test_password_submit_and_cancel_reset() {
            _applyConfig("desktop");
            dialog.resetState();
            compare(dialog.authMode, "password");

            dialog.inputText = "s3cr3t";
            dialog.showSecret = true;
            dialog.submit();
            compare(mockPolkit.submittedResponses.length, 1);
            compare(mockPolkit.submittedResponses[0], "s3cr3t");
            compare(dialog.inputText, "");
            compare(dialog.showSecret, false);

            dialog.inputText = "partial";
            dialog.showSecret = true;
            dialog.cancel();
            compare(mockPolkit.cancelCount, 1);
            compare(dialog.inputText, "");
            compare(dialog.showSecret, false);
        }
    }
}
