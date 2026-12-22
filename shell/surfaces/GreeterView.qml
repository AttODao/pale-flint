pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../components"

// Greeter surface backed by AuthScreenScaffold (shared with LockScreen).
// - Matte Architectural Mineral chamfered backdrop (zero blur)
// - Top status strip (host, output name / battery)
// - Centered ClockHero + User auth card (avatar, username, PinKeypad/password input, InlayBadge session chips)
// - Bottom-right PowerActions (offset by Profile.navBarHeight)
// - Multi-monitor aware: interactive card on isPrimary monitor, clean backdrop on secondary monitors.
AuthScreenScaffold {
    id: root

    property var greetdAuth: null
    property var users: []
    property var sessions: []
    property var selectedSession: null
    property bool isPrimary: true
    property string hostname: "localhost"
    property string outputName: ""
    property string statusHint: ""
    property string avatarPath: (Config.greeter && Config.greeter.avatarPath)
        ? String(Config.greeter.avatarPath)
        : ""
    property bool editingUsername: false
    property string _usernameDraft: ""
    readonly property var userList: ListUtil.isListLike(root.users) ? ListUtil.toArray(root.users) : []
    readonly property string currentUsername: root.greetdAuth ? String(root.greetdAuth.username || "").trim() : ""
    readonly property bool showUsernameEditor: root.editingUsername || (root.currentUsername.length === 0 && root.userList.length === 0)
    readonly property bool keypadVisible: root.greetdAuth ? (root.greetdAuth.mode === "pin") : false
    readonly property int pinDotCount: (root.greetdAuth && typeof root.greetdAuth.maxPinLength === "number" && root.greetdAuth.maxPinLength > 0)
        ? Math.min(12, root.greetdAuth.maxPinLength)
        : 6
    readonly property bool showPinSubmit: !(root.greetdAuth && root.greetdAuth.autoSubmitPin === true)

    signal userSelected(string username)
    signal sessionSelected(var session)

    QtObject {
        id: usernameKeyboardTarget
        readonly property bool busy: false

        function appendChar(ch) {
            if (!ch) return;
            root._usernameDraft = root._usernameDraft + String(ch);
        }

        function backspace() {
            if (root._usernameDraft.length > 0) {
                root._usernameDraft = root._usernameDraft.slice(0, root._usernameDraft.length - 1);
            }
        }

        function submit() {
            root._commitUsername();
        }
    }

    function _selectUser(name) {
        const trimmed = String(name || "").trim();
        if (trimmed.length === 0) return;
        editingUsername = false;
        _usernameDraft = "";
        root.userSelected(trimmed);
        if (root.greetdAuth && typeof root.greetdAuth.beginSession === "function") {
            root.greetdAuth.beginSession(trimmed);
        }
    }

    function _commitUsername() {
        const trimmed = String(root._usernameDraft || "").trim();
        if (trimmed.length === 0) return;
        _selectUser(trimmed);
    }

    function openUsernameEditor() {
        _usernameDraft = currentUsername;
        editingUsername = true;
    }

    on_UsernameDraftChanged: {
        if (usernameInput.text !== root._usernameDraft) {
            usernameInput.text = root._usernameDraft;
            usernameInput.cursorPosition = usernameInput.text.length;
        }
    }

    onEditingUsernameChanged: {
        if (!editingUsername) {
            _usernameDraft = "";
        }
    }

    onShowUsernameEditorChanged: {
        if (showUsernameEditor && !Profile.isTablet) {
            usernameInput.forceActiveFocus();
        }
    }

    authController: root.greetdAuth
    interactive: root.isPrimary
    pinMode: root.keypadVisible
    forceTouchKeyboard: root.showUsernameEditor
    keyboardTarget: root.showUsernameEditor ? usernameKeyboardTarget : null
    authSpacing: 26

    headerContent: [
        Item {
            visible: root.isPrimary
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 18
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            height: 24

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    objectName: "greeterStatusDot"
                    width: 8
                    height: 8
                    radius: 0
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.sparkAmber
                }

                Text {
                    text: String(root.hostname || "").toUpperCase()
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.statusHint.length > 0 ? root.statusHint : root.outputName).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
                font.letterSpacing: 0.6
            }
        }
    ]

    Surface {
        objectName: "greeterAuthCard"
        width: Math.min(368, Math.max(280, root.width - 32))
        height: cardCol.implicitHeight + 52
        radius: Theme.chamferLg
        color: Theme.flintBase
        elevation: "panel"
        showTopHighlight: true

        Column {
            id: cardCol
            anchors.centerIn: parent
            width: parent.width - 48
            spacing: 16

            UserAvatar {
                anchors.horizontalCenter: parent.horizontalCenter
                avatarPath: root.avatarPath
                username: root.greetdAuth ? root.greetdAuth.username : ""
                avatarSize: 68
                showCornerNotch: true
            }

            Column {
                id: userSection
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                spacing: 8

                Text {
                    visible: root.userList.length === 0 && !root.showUsernameEditor
                    anchors.horizontalCenter: parent.horizontalCenter
                    objectName: "greeterUsernameLabel"
                    text: root.currentUsername
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(16)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8

                    TapHandler {
                        onTapped: root.openUsernameEditor()
                    }
                }

                Column {
                    id: userRows
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    visible: root.userList.length > 0 || root.currentUsername.length > 0

                    readonly property var chipEntries: {
                        const entries = [];
                        for (let i = 0; i < root.userList.length; i++) {
                            const u = root.userList[i];
                            if (u && u.name) {
                                entries.push({ kind: "user", name: String(u.name), label: String(u.name) });
                            }
                        }
                        if (entries.length === 0 && root.currentUsername.length > 0) {
                            entries.push({ kind: "user", name: root.currentUsername, label: root.currentUsername });
                        }
                        entries.push({
                            kind: "other",
                            name: "",
                            label: root.editingUsername ? "CANCEL" : "OTHER"
                        });
                        return entries;
                    }

                    readonly property var groupedRows: {
                        const list = chipEntries;
                        const maxRowWidth = cardCol.width;
                        const rows = [];
                        let cur = [];
                        let curWidth = 0;
                        for (let i = 0; i < list.length; i++) {
                            const item = list[i];
                            const estW = Math.max(64, item.label.length * 8 + 28);
                            if (cur.length > 0 && curWidth + 6 + estW > maxRowWidth) {
                                rows.push(cur);
                                cur = [item];
                                curWidth = estW;
                            } else {
                                cur.push(item);
                                curWidth = cur.length === 1 ? estW : (curWidth + 6 + estW);
                            }
                        }
                        if (cur.length > 0) rows.push(cur);
                        return rows;
                    }

                    Repeater {
                        model: userRows.groupedRows

                        delegate: Row {
                            id: userChipRow
                            required property var modelData
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6

                            Repeater {
                                model: userChipRow.modelData

                                delegate: InlayBadge {
                                    id: userChip
                                    required property var modelData
                                    readonly property bool isOther: modelData.kind === "other"
                                    readonly property bool selected: !isOther && modelData.name === root.currentUsername
                                    objectName: isOther ? "greeterUserOtherBtn" : "greeterUserChip"
                                    text: String(modelData.label || "")
                                    active: isOther ? root.editingUsername : selected
                                    clickable: true
                                    uppercase: isOther
                                    showCornerNotch: selected
                                    chamferSize: Theme.chamferSm
                                    fontPixelSize: Theme.px(isOther ? 11 : 12)
                                    horizontalPadding: 12
                                    verticalPadding: Profile.isTablet ? 10 : 6
                                    height: Profile.isTablet ? 44 : 30
                                    maxWidth: cardCol.width
                                    onClicked: {
                                        if (userChip.isOther) {
                                            if (root.editingUsername) {
                                                root.editingUsername = false;
                                                root._usernameDraft = "";
                                            } else {
                                                root.openUsernameEditor();
                                            }
                                        } else {
                                            root._selectUser(userChip.modelData.name);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                ChamferSurface {
                    id: usernameBox
                    objectName: "greeterUsernameBox"
                    visible: root.showUsernameEditor
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(320, cardCol.width)
                    height: Profile.isTablet ? 48 : 40
                    chamferTL: true
                    chamferTR: true
                    chamferBL: true
                    chamferBR: true
                    chamferSize: Theme.chamferSm
                    fillColor: Theme.flintWell
                    borderColor: usernameInput.activeFocus ? Theme.focusRing : Theme.controlBorder
                    borderWidth: usernameInput.activeFocus ? 2 : Theme.borderWidth

                    TextInput {
                        id: usernameInput
                        objectName: "greeterUsernameInput"
                        anchors.left: parent.left
                        anchors.right: usernameConfirmBtn.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 4
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(14)
                        selectByMouse: true
                        onTextEdited: root._usernameDraft = text
                        onAccepted: root._commitUsername()

                        Text {
                            visible: usernameInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Username"
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(13)
                        }
                    }

                    Item {
                        id: usernameConfirmBtn
                        objectName: "greeterUsernameConfirm"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Profile.isTablet ? 44 : 34
                        height: parent.height
                        Accessible.role: Accessible.Button
                        Accessible.name: "Confirm username"

                        ChamferSurface {
                            anchors.centerIn: parent
                            width: 28
                            height: 28
                            chamferTL: true
                            chamferTR: true
                            chamferBL: true
                            chamferBR: true
                            chamferSize: Theme.chamferSm
                            fillColor: usernameConfirmTap.pressed ? Theme.chalkText : Theme.chalkSurface
                            borderColor: Theme.chalkSurface
                            borderWidth: Theme.borderWidth
                            cornerNotch: true
                            sparkColor: Theme.sparkAmber

                            Text {
                                anchors.centerIn: parent
                                text: "›"
                                color: Theme.inkOnChalk
                                font.family: Theme.fontMono
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }
                        }

                        TapHandler {
                            id: usernameConfirmTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root._commitUsername()
                        }
                    }
                }
            }

            PinKeypad {
                visible: !root.showUsernameEditor
                anchors.horizontalCenter: parent.horizontalCenter
                inputText: root.greetdAuth ? root.greetdAuth.inputText : ""
                pinDotCount: root.pinDotCount
                showSubmitButton: root.showPinSubmit
                keypadVisible: root.keypadVisible
                passwordVisible: root.greetdAuth ? root.greetdAuth.responseVisible : false
                busy: root.greetdAuth ? root.greetdAuth.busy : false
                errorState: !!(root.greetdAuth && root.greetdAuth.errorMessage.length > 0)
                placeholderText: (root.greetdAuth && root.greetdAuth.promptMessage)
                    ? root.greetdAuth.promptMessage
                    : "PIN / Password"
                onDigitPressed: function(d) { if (root.greetdAuth) root.greetdAuth.appendChar(d); }
                onBackspacePressed: { if (root.greetdAuth) root.greetdAuth.backspace(); }
                onSubmitPressed: { if (root.greetdAuth) root.greetdAuth.submit(); }
                onInputEdited: function(t) { if (root.greetdAuth) root.greetdAuth.setInput(t); }
                onModeToggled: { if (root.greetdAuth) root.greetdAuth.toggleMode(); }
            }

            Text {
                visible: !!(root.greetdAuth && root.greetdAuth.errorMessage.length > 0)
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.greetdAuth ? root.greetdAuth.errorMessage : ""
                color: Theme.dangerOxide
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
                font.weight: Font.Medium
            }

            Column {
                id: sessionRows
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                visible: ListUtil.isListLike(root.sessions) && root.sessions.length > 0

                readonly property var groupedRows: {
                    const list = ListUtil.toArray(root.sessions);
                    const maxRowWidth = cardCol.width;
                    const rows = [];
                    let cur = [];
                    let curWidth = 0;
                    for (let i = 0; i < list.length; i++) {
                        const s = list[i];
                        const name = String(s && s.name ? s.name : "");
                        const estW = Math.max(72, name.length * 8 + 28);
                        if (cur.length > 0 && curWidth + 6 + estW > maxRowWidth) {
                            rows.push(cur);
                            cur = [s];
                            curWidth = estW;
                        } else {
                            cur.push(s);
                            curWidth = cur.length === 1 ? estW : (curWidth + 6 + estW);
                        }
                    }
                    if (cur.length > 0) rows.push(cur);
                    return rows;
                }

                Repeater {
                    model: sessionRows.groupedRows

                    delegate: Row {
                        id: chipRow
                        required property var modelData
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        Repeater {
                            model: chipRow.modelData

                            delegate: InlayBadge {
                                id: chip
                                required property var modelData
                                readonly property bool selected: !!(root.selectedSession && root.selectedSession.name === modelData.name)
                                objectName: "greeterSessionChip"
                                text: String(chip.modelData && chip.modelData.name ? chip.modelData.name : "")
                                active: chip.selected
                                clickable: true
                                uppercase: true
                                showCornerNotch: true
                                chamferSize: Theme.chamferSm
                                fontPixelSize: Theme.px(11)
                                horizontalPadding: 12
                                verticalPadding: Profile.isTablet ? 10 : 6
                                height: Profile.isTablet ? 44 : 30
                                maxWidth: cardCol.width
                                onClicked: root.sessionSelected(chip.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
