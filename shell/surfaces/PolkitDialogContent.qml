// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../components"

// Reusable Polkit authentication dialog card supporting both tactile 3x4 PIN keypad
// and mineral password input with one-tap mode switching and TapHandler touch controls.
ChamferSurface {
    id: root

    property var polkitService: null
    property var oskAutoService: null
    property bool active: false
    property bool showSecret: false
    property string inputText: ""
    property string authMode: _defaultMode()

    readonly property bool pinModeAllowed: !(polkitService && polkitService.responseVisible)
    readonly property int maxPinLength: (Config.lockScreen && typeof Config.lockScreen.maxPinLength === "number")
        ? Math.max(0, Math.round(Config.lockScreen.maxPinLength))
        : 6
    readonly property bool autoSubmitPin: !!(Config.lockScreen && Config.lockScreen.autoSubmitPin === true)
    readonly property bool passwordFocused: !!(root.authMode === "password" && passwordInput.activeFocus)

    signal submitted(string response)
    signal cancelled()

    implicitHeight: modalColumn.implicitHeight + 40
    chamferTL: false
    chamferTR: true
    chamferBL: true
    chamferBR: false
    chamferSize: Theme.chamferLg
    fillColor: Theme.flintBase
    borderColor: Theme.hairlineOuter
    borderWidth: Theme.borderWidth
    insetHairline: true
    topSparkActive: true
    sparkColor: Theme.sparkAmber

    function _defaultMode() {
        if (!root.pinModeAllowed) return "password";
        const ls = Config.lockScreen || {};
        const enablePin = (ls.enablePinPad !== false);
        const km = String(ls.keypadMode || "auto").trim().toLowerCase();
        if (km === "password" || km === "input") return "password";
        if (km === "pin" || km === "pin-pad") return enablePin ? "pin" : "password";
        return (Profile.isTablet && enablePin) ? "pin" : "password";
    }

    function _syncOskFocus() {
        if (root.oskAutoService) {
            const focused = !!(root.authMode === "password" && passwordInput.activeFocus && root.active);
            root.oskAutoService.setShellInputFocused(focused, "polkit", focused ? passwordInput : null);
        }
    }

    function resetState() {
        root.showSecret = false;
        root.inputText = "";
        if (passwordInput.text !== "") {
            passwordInput.text = "";
        }
        root.authMode = root._defaultMode();
        if (root.active && root.authMode === "password") {
            passwordInput.forceActiveFocus();
        }
        root._syncOskFocus();
    }

    function toggleMode() {
        root.showSecret = false;
        if (root.authMode === "pin") {
            root.authMode = "password";
            passwordInput.forceActiveFocus();
        } else if (root.pinModeAllowed) {
            root.authMode = "pin";
            if (passwordInput.activeFocus) {
                passwordInput.focus = false;
            }
        }
        root._syncOskFocus();
    }

    function appendDigit(digit) {
        const ch = String(digit || "");
        if (ch.length === 0) return;
        if (root.authMode === "pin" && root.maxPinLength > 0 && root.inputText.length >= root.maxPinLength) {
            return;
        }
        root.inputText = root.inputText + ch;
        if (root.authMode === "pin" && root.autoSubmitPin && root.maxPinLength > 0 && root.inputText.length >= root.maxPinLength) {
            root.submit();
        }
    }

    function backspace() {
        if (root.inputText.length > 0) {
            root.inputText = root.inputText.slice(0, -1);
        }
    }

    function submit() {
        const payload = root.inputText;
        root.showSecret = false;
        root.inputText = "";
        if (passwordInput.text !== "") {
            passwordInput.text = "";
        }
        if (root.polkitService) {
            root.polkitService.submit(payload);
        }
        root.submitted(payload);
    }

    function cancel() {
        root.showSecret = false;
        root.inputText = "";
        if (passwordInput.text !== "") {
            passwordInput.text = "";
        }
        if (root.polkitService) {
            root.polkitService.cancel();
        }
        root.cancelled();
    }

    onInputTextChanged: {
        if (passwordInput.text !== root.inputText) {
            passwordInput.text = root.inputText;
            passwordInput.cursorPosition = passwordInput.text.length;
        }
    }

    onPinModeAllowedChanged: {
        if (!root.pinModeAllowed && root.authMode === "pin") {
            root.authMode = "password";
            root._syncOskFocus();
        }
    }

    onActiveChanged: {
        if (active) {
            root.resetState();
        } else {
            root.showSecret = false;
            root.inputText = "";
            root._syncOskFocus();
        }
    }

    Column {
        id: modalColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 20
        spacing: 14

        Row {
            width: parent.width
            spacing: 12

            ChamferSurface {
                width: 40
                height: 40
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.chalkSurface
                borderColor: Theme.chalkSurface
                borderWidth: Theme.borderWidth
                cornerNotch: true
                sparkColor: Theme.sparkAmber
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "󰌾"
                    color: Theme.inkOnChalk
                    font.family: Theme.fontMono
                    font.pixelSize: 18
                }
            }

            Column {
                width: parent.width - 52
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    width: parent.width
                    text: (root.polkitService && root.polkitService.message.length > 0)
                        ? root.polkitService.message
                        : "認証が必要です"
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(14)
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }

                Text {
                    visible: !!(root.polkitService && root.polkitService.actionId.length > 0)
                    width: parent.width
                    text: root.polkitService ? root.polkitService.actionId : ""
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    elide: Text.ElideRight
                }
            }
        }

        // PIN Keypad mode (3x4 chamfered PIN pad with one-tap PASSWORD switch).
        PinKeypad {
            id: polkitPinKeypad
            objectName: "polkitPinKeypad"
            visible: root.authMode === "pin"
            anchors.horizontalCenter: parent.horizontalCenter
            inputText: root.inputText
            pinDotCount: root.maxPinLength > 0 ? Math.min(12, root.maxPinLength) : 6
            showSubmitButton: !root.autoSubmitPin
            keypadVisible: true
            passwordVisible: false
            busy: false
            errorState: !!(root.polkitService && (root.polkitService.supplementaryIsError || root.polkitService.failed))
            placeholderText: (root.polkitService && root.polkitService.inputPrompt.length > 0)
                ? root.polkitService.inputPrompt
                : "PIN / Password"
            onDigitPressed: function(d) { root.appendDigit(d); }
            onBackspacePressed: root.backspace()
            onSubmitPressed: root.submit()
            onModeToggled: root.toggleMode()
        }

        // Password input field in RecessedWell with sparkAmber focus border.
        RecessedWell {
            id: passwordWell
            objectName: "polkitPasswordWell"
            visible: root.authMode === "password"
            width: parent.width
            height: Profile.isTablet ? 52 : 42
            fillColor: Theme.flintWell
            topBorderColor: passwordInput.activeFocus ? Theme.focusRing : Theme.controlBorder
            bottomBorderColor: passwordInput.activeFocus ? Theme.focusRing : Theme.controlBorder

            TextInput {
                id: passwordInput
                objectName: "polkitPasswordInput"
                anchors.left: parent.left
                anchors.right: polkitShowPwBtn.visible ? polkitShowPwBtn.left : parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 12
                anchors.rightMargin: polkitShowPwBtn.visible ? 4 : 12
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.chalkText
                selectionColor: Theme.chalkSurface
                selectedTextColor: Theme.inkOnChalk
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(14)
                echoMode: (root.showSecret || (root.polkitService && root.polkitService.responseVisible))
                    ? TextInput.Normal
                    : TextInput.Password
                Accessible.role: Accessible.EditableText
                Accessible.name: "認証パスワード"
                KeyNavigation.tab: polkitShowPwBtn.visible ? polkitShowPwBtn : cancelBtn
                onTextEdited: root.inputText = text
                onActiveFocusChanged: root._syncOskFocus()
                onAccepted: root.submit()
                Keys.onEscapePressed: root.cancel()
            }

            IconButton {
                id: polkitShowPwBtn
                objectName: "polkitShowPwBtn"
                visible: !(root.polkitService && root.polkitService.responseVisible)
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                variant: "ghost"
                buttonSize: Profile.isTablet ? 44 : 32
                iconText: root.showSecret ? "󰈉" : "󰈈"
                accessibleLabel: root.showSecret ? "パスワードを隠す" : "パスワードを表示"
                KeyNavigation.tab: cancelBtn
                onClicked: root.showSecret = !root.showSecret
            }

            Text {
                visible: passwordInput.text.length === 0
                anchors.left: parent.left
                anchors.right: polkitShowPwBtn.visible ? polkitShowPwBtn.left : parent.right
                anchors.leftMargin: 12
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                text: (root.polkitService && root.polkitService.inputPrompt.length > 0)
                    ? root.polkitService.inputPrompt
                    : "パスワード"
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(13)
                elide: Text.ElideRight
            }
        }

        // Supplementary error / info message from Polkit.
        Text {
            visible: !!(root.polkitService && root.polkitService.supplementaryMessage.length > 0)
            width: parent.width
            text: root.polkitService ? root.polkitService.supplementaryMessage : ""
            color: (root.polkitService && root.polkitService.supplementaryIsError) ? Theme.dangerOxide : Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.WordWrap
        }

        // Action bar: optional PIN PAD toggle (when in Password mode) + Cancel / Confirm buttons.
        Item {
            width: parent.width
            height: Profile.isTablet ? 44 : 36

            ChamferSurface {
                id: pinModeBtn
                objectName: "polkitModeToggleBtn"
                visible: root.authMode === "password" && root.pinModeAllowed
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: Profile.isTablet ? 44 : 36
                width: pinModeLbl.implicitWidth + 24
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: pinModeTap.pressed
                    ? Theme.surfacePress
                    : ((!Profile.isTablet && pinModeHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                borderColor: pinModeBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                borderWidth: pinModeBtn.activeFocus ? 2 : Theme.borderWidth
                activeFocusOnTab: visible
                KeyNavigation.tab: cancelBtn
                Accessible.role: Accessible.Button
                Accessible.name: "PINパッド"

                Keys.onReturnPressed: function(event) {
                    root.toggleMode();
                    event.accepted = true;
                }
                Keys.onEnterPressed: function(event) {
                    root.toggleMode();
                    event.accepted = true;
                }
                Keys.onSpacePressed: function(event) {
                    root.toggleMode();
                    event.accepted = true;
                }

                Text {
                    id: pinModeLbl
                    anchors.centerIn: parent
                    text: "PIN PAD"
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6
                }

                HoverHandler {
                    id: pinModeHover
                    enabled: !Profile.isTablet
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: pinModeTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    dragThreshold: Profile.isTablet ? 20 : 10
                    onTapped: root.toggleMode()
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                ChamferSurface {
                    id: cancelBtn
                    objectName: "polkitCancelBtn"
                    height: Profile.isTablet ? 44 : 36
                    width: 96
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: cancelTap.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && cancelHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                    borderColor: cancelBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                    borderWidth: cancelBtn.activeFocus ? 2 : Theme.borderWidth
                    activeFocusOnTab: true
                    KeyNavigation.tab: confirmBtn
                    Accessible.role: Accessible.Button
                    Accessible.name: "キャンセル"

                    Keys.onReturnPressed: function(event) {
                        root.cancel();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root.cancel();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root.cancel();
                        event.accepted = true;
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "キャンセル"
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                    }

                    HoverHandler {
                        id: cancelHover
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: cancelTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        dragThreshold: Profile.isTablet ? 20 : 10
                        onTapped: root.cancel()
                    }
                }

                ChamferSurface {
                    id: confirmBtn
                    objectName: "polkitConfirmBtn"
                    height: Profile.isTablet ? 44 : 36
                    width: 108
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: (confirmTap.pressed || (!Profile.isTablet && confirmHover.hovered)) ? Theme.chalkText : Theme.chalkSurface
                    borderColor: confirmBtn.activeFocus ? Theme.sparkAmber : Theme.chalkSurface
                    borderWidth: confirmBtn.activeFocus ? 2 : Theme.borderWidth
                    cornerNotch: true
                    sparkColor: Theme.sparkAmber
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: "認証"

                    Keys.onReturnPressed: function(event) {
                        root.submit();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root.submit();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root.submit();
                        event.accepted = true;
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "認証"
                        color: Theme.inkOnChalk
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                    }

                    HoverHandler {
                        id: confirmHover
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: confirmTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        dragThreshold: Profile.isTablet ? 20 : 10
                        onTapped: root.submit()
                    }
                }
            }
        }
    }
}
