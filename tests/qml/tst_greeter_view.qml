import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/services"
import "../../shell/surfaces"

Item {
    id: root
    width: 1600
    height: 1068

    QtObject {
        id: mockAuth
        property string username: "alice"
        property string inputText: ""
        property string mode: "pin"
        property bool responseVisible: false
        property bool busy: false
        property string promptMessage: ""
        property string errorMessage: ""
        property int submitCount: 0
        property int beginSessionCount: 0
        property string lastBeginUser: ""

        function beginSession(user) {
            beginSessionCount = beginSessionCount + 1;
            lastBeginUser = String(user || "");
            if (lastBeginUser.length > 0) {
                username = lastBeginUser;
            }
        }

        function appendChar(ch) {
            if (busy || !ch) return;
            inputText = inputText + String(ch);
        }

        function backspace() {
            if (busy || inputText.length === 0) return;
            inputText = inputText.slice(0, inputText.length - 1);
        }

        function setInput(t) {
            if (busy) return;
            inputText = String(t || "");
        }

        function toggleMode() {
            mode = (mode === "pin") ? "password" : "pin";
        }

        function submit() {
            if (busy) return;
            submitCount = submitCount + 1;
            inputText = "";
        }
    }

    GreetdAuth {
        id: realGreetdAuth
        mockMode: true
        stateFile: ""
        username: "alice"
        selectedSession: ({ name: "Hyprland (pale-flint)" })
    }

    SignalSpy {
        id: realLaunchedSpy
        target: realGreetdAuth
        signalName: "sessionLaunched"
    }

    GreeterView {
        id: view
        width: 1600
        height: 1068
        greetdAuth: mockAuth
        isPrimary: true
        sessions: [
            { name: "Hyprland (pale-flint)" },
            { name: "Shell (TTY)" }
        ]
        selectedSession: ({ name: "Hyprland (pale-flint)" })
    }

    TestCase {
        id: tc
        name: "GreeterViewTests"
        when: windowShown

        function _findByObjectName(rootItem, targetName) {
        if (!rootItem) return null;
        if (rootItem.objectName === targetName) return rootItem;
        const kids = rootItem.children || [];
        for (let i = 0; i < kids.length; i++) {
            const found = _findByObjectName(kids[i], targetName);
            if (found) return found;
        }
        return null;
    }

    function _collectByObjectName(rootItem, targetName, out) {
        if (!rootItem) return;
        if (rootItem.objectName === targetName) out.push(rootItem);
        const kids = rootItem.children || [];
        for (let i = 0; i < kids.length; i++) {
            _collectByObjectName(kids[i], targetName, out);
        }
    }

    SignalSpy {
        id: sessionSelectedSpy
        target: view
        signalName: "sessionSelected"
    }

    function _findTextInput(rootItem) {
        if (!rootItem) return null;
        if (typeof rootItem.echoMode === "number" && rootItem.echoMode === TextInput.Password && typeof rootItem.cursorPosition === "number") {
            return rootItem;
        }
        const kids = rootItem.children || [];
        for (let i = 0; i < kids.length; i++) {
            const found = _findTextInput(kids[i]);
            if (found) return found;
        }
        return null;
    }

    SignalSpy {
        id: userSelectedSpy
        target: view
        signalName: "userSelected"
    }

    function init() {
        Config.resetToDefaults();
        Profile.hardwareInputAttached = false;
        mockAuth.username = "alice";
        mockAuth.inputText = "";
        mockAuth.mode = "pin";
        mockAuth.busy = false;
        mockAuth.errorMessage = "";
        mockAuth.submitCount = 0;
        mockAuth.beginSessionCount = 0;
        mockAuth.lastBeginUser = "";
        sessionSelectedSpy.clear();
        userSelectedSpy.clear();
        realLaunchedSpy.clear();
        view.users = [];
        view.editingUsername = false;
        view._usernameDraft = "";
        view.greetdAuth = mockAuth;
        view.isPrimary = true;
        view.width = 1600;
        view.height = 1068;
        wait(10);
    }

    function cleanup() {
        view.greetdAuth = mockAuth;
    }

    function test_keyboard_visibility_by_profile_mode_and_primary() {
        const kb = _findByObjectName(view, "touchKeyboard");
        verify(kb !== null);

        // Tablet + PIN mode -> hidden
        Config.loadConfigObject({ profile: "tablet" });
        mockAuth.mode = "pin";
        wait(10);
        verify(!kb.visible);

        // Tablet + password mode -> visible
        mockAuth.mode = "password";
        wait(10);
        verify(kb.visible);

        // Tablet + password mode on secondary monitor -> hidden
        view.isPrimary = false;
        wait(10);
        verify(!kb.visible);

        // Back to primary, switch to desktop profile -> hidden even in password mode
        view.isPrimary = true;
        Config.loadConfigObject({ profile: "desktop" });
        wait(10);
        verify(!kb.visible);
    }

    function test_no_overlap_in_landscape_and_portrait_with_buttons_navbar() {
        const kb = _findByObjectName(view, "touchKeyboard");
        const authCol = _findByObjectName(view, "authColumn");
        verify(kb !== null);
        verify(authCol !== null);

        Config.loadConfigObject({
            profile: "tablet",
            tablet: { navBarMode: "buttons" }
        });
        mockAuth.mode = "password";

        // Landscape 1600x1068
        view.width = 1600;
        view.height = 1068;
        wait(20);
        verify(kb.visible);
        verify(authCol.y + authCol.height <= kb.y,
               "Landscape overlap: auth bottom=" + (authCol.y + authCol.height) + " kb top=" + kb.y);
        verify(authCol.y >= 42,
               "Landscape auth overlaps top bar: auth top=" + authCol.y);

        // Portrait 1068x1600
        view.width = 1068;
        view.height = 1600;
        wait(20);
        verify(kb.visible);
        verify(authCol.y + authCol.height <= kb.y,
               "Portrait overlap: auth bottom=" + (authCol.y + authCol.height) + " kb top=" + kb.y);
        verify(authCol.y >= 42,
               "Portrait auth overlaps top bar: auth top=" + authCol.y);
    }

    function test_touch_keyboard_syncs_pin_keypad_text_input() {
        const kb = _findByObjectName(view, "touchKeyboard");
        const field = _findTextInput(view);
        verify(kb !== null);
        verify(field !== null);

        Config.loadConfigObject({ profile: "tablet" });
        mockAuth.mode = "password";
        wait(10);

        kb.keyPressed("P");
        kb.keyPressed("a");
        kb.keyPressed("!");
        compare(mockAuth.inputText, "Pa!");
        compare(field.text, "Pa!");

        kb.backspacePressed();
        compare(mockAuth.inputText, "Pa");
        compare(field.text, "Pa");

        kb.submitPressed();
        compare(mockAuth.submitCount, 1);
        compare(mockAuth.inputText, "");
        compare(field.text, "");
    }

    function test_mineral_backdrop_and_session_inlay_badges() {
        const well = _findByObjectName(view, "authBackdropWell");
        const plate = _findByObjectName(view, "authBackdropPlate");
        const dot = _findByObjectName(view, "greeterStatusDot");
        const card = _findByObjectName(view, "greeterAuthCard");
        verify(well !== null && plate !== null && dot !== null && card !== null);
        compare(well.color, Theme.flintWell);
        compare(plate.chamferSize, Theme.chamferLg);
        compare(plate.insetHairline, true);
        compare(dot.radius, 0);
        compare(dot.color, Theme.sparkAmber);
        compare(card.radius, Theme.chamferLg);
        compare(card.color, Theme.flintBase);

        const chips = [];
        _collectByObjectName(view, "greeterSessionChip", chips);
        compare(chips.length, 2);
        let hyprChip = null;
        let ttyChip = null;
        for (let i = 0; i < chips.length; i++) {
            if (chips[i].text === "Hyprland (pale-flint)") hyprChip = chips[i];
            if (chips[i].text === "Shell (TTY)") ttyChip = chips[i];
        }
        verify(hyprChip !== null && ttyChip !== null);
        compare(hyprChip.active, true);
        compare(hyprChip.showCornerNotch, true);
        compare(ttyChip.active, false);

        mouseClick(ttyChip);
        compare(sessionSelectedSpy.count, 1);
        compare(sessionSelectedSpy.signalArguments[0][0].name, "Shell (TTY)");
    }

    function test_greetd_default_tablet_mode_is_password_and_opt_in_pin_autosubmit() {
        Config.loadConfigObject({ profile: "tablet" });
        view.greetdAuth = realGreetdAuth;
        realGreetdAuth.beginSession("alice");
        wait(20);
        waitForItemPolished(view);
        compare(realGreetdAuth.mode, "password");
        compare(realGreetdAuth.autoSubmitPin, false);

        // Opt-in PIN pad without auto-submit shows confirm button.
        Config.loadConfigObject({
            profile: "tablet",
            lockScreen: { enablePinPad: true, maxPinLength: 6, autoSubmitPin: false }
        });
        realGreetdAuth.beginSession("alice");
        wait(20);
        waitForItemPolished(view);
        compare(realGreetdAuth.mode, "pin");
        verify(_findByObjectName(view, "pinKey_go") !== null);

        // Opt-in PIN pad WITH auto-submit submits on 6th digit.
        Config.loadConfigObject({
            profile: "tablet",
            lockScreen: { enablePinPad: true, maxPinLength: 6, autoSubmitPin: true }
        });
        realGreetdAuth.beginSession("alice");
        realLaunchedSpy.clear();
        wait(20);
        waitForItemPolished(view);

        compare(realGreetdAuth.mode, "pin");
        compare(_findByObjectName(view, "pinKey_go"), null);

        const firstFive = ["1", "2", "3", "4", "5"];
        for (let i = 0; i < firstFive.length; i++) {
            const keyItem = _findByObjectName(view, "pinKey_" + firstFive[i]);
            verify(keyItem !== null);
            mouseClick(keyItem);
        }
        compare(realGreetdAuth.inputText, "12345");
        compare(realGreetdAuth.busy, false);
        compare(realLaunchedSpy.count, 0);

        const key6 = _findByObjectName(view, "pinKey_6");
        verify(key6 !== null);
        mouseClick(key6);
        compare(realLaunchedSpy.count, 1);
        compare(realLaunchedSpy.signalArguments[0][0], "Hyprland (pale-flint)");
        compare(realGreetdAuth.authState.authenticated, true);
        compare(realGreetdAuth.inputText, "");
    }

    function test_greetd_greeter_pin_config_and_reload_without_begin_session() {
        view.greetdAuth = realGreetdAuth;
        realLaunchedSpy.clear();
        wait(20);
        waitForItemPolished(view);

        // Defaults start in password mode with autoSubmitPin=false.
        compare(realGreetdAuth.mode, "password");
        compare(realGreetdAuth.maxPinLength, 6);
        compare(realGreetdAuth.autoSubmitPin, false);
        verify(_findByObjectName(view, "pinKey_go") !== null);

        // Reloading greeter.* PIN settings updates GreetdAuth & UI without beginSession(),
        // and takes precedence over lockScreen.* settings.
        Config.loadConfigObject({
            profile: "tablet",
            lockScreen: { enablePinPad: false, maxPinLength: 8, autoSubmitPin: false },
            greeter: {
                keypadMode: "auto",
                enablePinPad: true,
                maxPinLength: 6,
                autoSubmitPin: true
            }
        });
        wait(20);
        waitForItemPolished(view);

        compare(realGreetdAuth.mode, "pin");
        compare(realGreetdAuth.maxPinLength, 6);
        compare(realGreetdAuth.autoSubmitPin, true);
        compare(_findByObjectName(view, "pinKey_go"), null);

        const firstFive = ["1", "2", "3", "4", "5"];
        for (let i = 0; i < firstFive.length; i++) {
            const keyItem = _findByObjectName(view, "pinKey_" + firstFive[i]);
            verify(keyItem !== null);
            mouseClick(keyItem);
        }
        compare(realGreetdAuth.inputText, "12345");
        compare(realGreetdAuth.busy, false);
        compare(realLaunchedSpy.count, 0);

        const key6 = _findByObjectName(view, "pinKey_6");
        verify(key6 !== null);
        mouseClick(key6);
        compare(realLaunchedSpy.count, 1);
        compare(realLaunchedSpy.signalArguments[0][0], "Hyprland (pale-flint)");
        compare(realGreetdAuth.authState.authenticated, true);
        compare(realGreetdAuth.inputText, "");

        // Reload with autoSubmitPin=false shows confirm button without beginSession().
        Config.loadConfigObject({
            profile: "tablet",
            greeter: {
                keypadMode: "auto",
                enablePinPad: true,
                maxPinLength: 6,
                autoSubmitPin: false
            }
        });
        wait(20);
        waitForItemPolished(view);
        compare(realGreetdAuth.mode, "pin");
        compare(realGreetdAuth.autoSubmitPin, false);
        verify(_findByObjectName(view, "pinKey_go") !== null);

        // Reload while user has typed characters must NOT wipe inputText or mutate active state.
        realGreetdAuth.appendChar("1");
        realGreetdAuth.appendChar("2");
        realGreetdAuth.appendChar("3");
        compare(realGreetdAuth.inputText, "123");
        Config.loadConfigObject({
            profile: "tablet",
            greeter: {
                keypadMode: "password",
                enablePinPad: false,
                maxPinLength: 4,
                autoSubmitPin: true
            }
        });
        wait(20);
        compare(realGreetdAuth.inputText, "123");
        compare(realGreetdAuth.mode, "pin");
        compare(realGreetdAuth.maxPinLength, 6);
        compare(realGreetdAuth.autoSubmitPin, false);

        // Once input is cleared, reload applies the updated greeter.* settings.
        realGreetdAuth.setInput("");
        Config.loadConfigObject({
            profile: "tablet",
            greeter: {
                keypadMode: "password",
                enablePinPad: false,
                maxPinLength: 4,
                autoSubmitPin: true
            }
        });
        wait(20);
        compare(realGreetdAuth.mode, "password");
        compare(realGreetdAuth.maxPinLength, 4);
        compare(realGreetdAuth.autoSubmitPin, true);
    }

    function test_user_picker_switching_and_empty_default_fallback() {
        Config.loadConfigObject({ profile: "tablet" });
        compare(view.hostname, "localhost");
        view.users = [
            { name: "alice", uid: 1000, displayName: "Alice" },
            { name: "bob", uid: 1001, displayName: "Bob" }
        ];
        wait(20);
        waitForItemPolished(view);

        const userChips = [];
        _collectByObjectName(view, "greeterUserChip", userChips);
        compare(userChips.length, 2);
        let bobChip = null;
        for (let i = 0; i < userChips.length; i++) {
            if (userChips[i].text === "bob") bobChip = userChips[i];
        }
        verify(bobChip !== null);
        mouseClick(bobChip);
        compare(userSelectedSpy.count, 1);
        compare(userSelectedSpy.signalArguments[0][0], "bob");
        compare(mockAuth.beginSessionCount, 1);
        compare(mockAuth.lastBeginUser, "bob");

        // OTHER opens inline username editor and routes tablet TouchKeyboard into it.
        const otherBtn = _findByObjectName(view, "greeterUserOtherBtn");
        verify(otherBtn !== null);
        mouseClick(otherBtn);
        wait(20);
        verify(view.showUsernameEditor);

        // Empty username + no discovered users automatically shows editable input on tablet.
        view.editingUsername = false;
        view.users = [];
        mockAuth.username = "";
        mockAuth.mode = "pin";
        wait(20);
        waitForItemPolished(view);
        verify(view.showUsernameEditor);
        const kb = _findByObjectName(view, "touchKeyboard");
        verify(kb !== null && kb.visible);

        userSelectedSpy.clear();
        mockAuth.beginSessionCount = 0;
        kb.keyPressed("c");
        kb.keyPressed("a");
        kb.keyPressed("t");
        kb.backspacePressed();
        kb.keyPressed("r");
        kb.submitPressed();
        compare(userSelectedSpy.count, 1);
        compare(userSelectedSpy.signalArguments[0][0], "car");
        compare(mockAuth.beginSessionCount, 1);
        compare(mockAuth.lastBeginUser, "car");
    }

    function test_config_reload_and_begin_session_for_same_user_keeps_session() {
        // Regression: Config.reloaded() -> syncAuthConfig() creating the greetd
        // session followed by GreetdAuth.Component.onCompleted -> beginSession()
        // used to cancel + recreate the session back-to-back. Quickshell's
        // cancel_session off-by-one then reported "Authentication complete",
        // launched early and left the keypad red ("session is not ready").
        realGreetdAuth.setInput("");
        realGreetdAuth.beginSession("alice");
        wait(20);
        compare(realGreetdAuth.errorMessage, "");
        compare(realGreetdAuth._activeSessionUser, "alice");

        Config.loadConfigObject({
            profile: "tablet",
            greeter: {
                keypadMode: "auto",
                enablePinPad: true,
                maxPinLength: 6,
                autoSubmitPin: true
            }
        });
        wait(20);
        compare(realGreetdAuth.errorMessage, "");
        compare(realGreetdAuth._activeSessionUser, "alice");

        // Re-issuing beginSession for the same user must reuse the live session.
        realGreetdAuth.beginSession("alice");
        wait(20);
        compare(realGreetdAuth.errorMessage, "");
        compare(realGreetdAuth._activeSessionUser, "alice");
        compare(realGreetdAuth.authState.authenticated, false);
    }
    }
}
