pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../components"

// Greeter surface matching pale-flint-v2.html:
// - Neutral monochrome + subtle #211E55 horizon wash
// - Top status strip (host, output name / battery)
// - Centered ClockHero + User auth card (avatar, username, PinKeypad/pill input, session chips)
// - Bottom-right PowerActions (offset by Profile.navBarHeight)
// - Multi-monitor aware: interactive card on isPrimary monitor, clean backdrop on secondary monitors.
Item {
    id: root

    property var greetdAuth: null
    property var sessions: []
    property var selectedSession: null
    property bool isPrimary: true
    property string hostname: "attos"
    property string outputName: ""
    property string statusHint: ""
    property string avatarPath: (Config.greeter && Config.greeter.avatarPath)
        ? String(Config.greeter.avatarPath)
        : ""
    readonly property bool keypadVisible: root.greetdAuth ? (root.greetdAuth.mode === "pin") : Profile.isTablet
    readonly property bool showTouchKeyboard: root.isPrimary && Profile.isTablet && !root.keypadVisible
    readonly property int touchKeyboardBottomMargin: 16 + Profile.navBarHeight
    readonly property real keyboardReserve: root.showTouchKeyboard
        ? (touchKeyboard.height + root.touchKeyboardBottomMargin + 16)
        : 0
    readonly property real authVerticalOffset: {
        if (!root.showTouchKeyboard) return 0;
        const halfShift = -Math.round(root.keyboardReserve / 2);
        const maxBottom = root.height - root.keyboardReserve;
        const clampedForBottom = maxBottom - (root.height / 2 + authColumn.height / 2);
        return Math.min(halfShift, clampedForBottom);
    }

    signal sessionSelected(var session)

    focus: isPrimary

    Keys.onPressed: function(event) {
        if (!root.isPrimary || !root.greetdAuth) return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.greetdAuth.submit();
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace) {
            root.greetdAuth.backspace();
            event.accepted = true;
        } else if (root.greetdAuth.mode === "pin" && event.text && event.text.length === 1 && !event.modifiers) {
            const ch = event.text;
            if (ch >= "0" && ch <= "9") {
                root.greetdAuth.appendChar(ch);
                event.accepted = true;
            }
        }
    }

    // Monochrome + subtle #211E55 horizon wash backdrop
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.canvas }
            GradientStop { position: 0.65; color: Theme.canvas }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.isLight ? 0.14 : 0.28) }
        }
    }

    // Top bar (primary monitor only)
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
                width: 8
                height: 8
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.ok
            }

            Text {
                text: root.hostname
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.statusHint.length > 0 ? root.statusHint : root.outputName
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: 13
        }
    }

    // Center ClockHero + interactive User Card (primary monitor)
    Column {
        id: authColumn
        objectName: "authColumn"
        visible: root.isPrimary
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.authVerticalOffset
        spacing: 26

        ClockHero {
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Surface {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 368
            height: cardCol.implicitHeight + 52
            radius: 28
            elevation: "panel"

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
                }

                // Username
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.greetdAuth ? root.greetdAuth.username : ""
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }

                // PIN keypad / password pill
                PinKeypad {
                    anchors.horizontalCenter: parent.horizontalCenter
                    inputText: root.greetdAuth ? root.greetdAuth.inputText : ""
                    keypadVisible: root.keypadVisible
                    passwordVisible: root.greetdAuth ? root.greetdAuth.responseVisible : false
                    busy: root.greetdAuth ? root.greetdAuth.busy : false
                    placeholderText: (root.greetdAuth && root.greetdAuth.promptMessage)
                        ? root.greetdAuth.promptMessage
                        : "PIN / Password"
                    onDigitPressed: function(d) { if (root.greetdAuth) root.greetdAuth.appendChar(d); }
                    onBackspacePressed: { if (root.greetdAuth) root.greetdAuth.backspace(); }
                    onSubmitPressed: { if (root.greetdAuth) root.greetdAuth.submit(); }
                    onInputEdited: function(t) { if (root.greetdAuth) root.greetdAuth.setInput(t); }
                    onModeToggled: { if (root.greetdAuth) root.greetdAuth.toggleMode(); }
                }

                // Error / info feedback
                Text {
                    visible: !!(root.greetdAuth && root.greetdAuth.errorMessage.length > 0)
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.greetdAuth ? root.greetdAuth.errorMessage : ""
                    color: Theme.danger
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                // Session selector chips (horizontally centered rows inside the auth card)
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
                            const estW = Math.max(64, name.length * 7 + 28);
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

                                delegate: Rectangle {
                                    id: chip
                                    required property var modelData
                                    readonly property bool selected: !!(root.selectedSession && root.selectedSession.name === modelData.name)

                                    height: 30
                                    width: Math.min(cardCol.width, chipLbl.implicitWidth + 24)
                                    radius: 15
                                    color: selected
                                        ? Theme.accent
                                        : (chipArea.pressed ? Theme.surfacePress : (chipArea.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal))

                                    Text {
                                        id: chipLbl
                                        anchors.centerIn: parent
                                        width: Math.min(implicitWidth, parent.width - 16)
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                        text: chip.modelData.name
                                        color: chip.selected ? Theme.accentFg : Theme.inkMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: chipArea
                                        anchors.fill: parent
                                        hoverEnabled: !Profile.isTablet
                                        onClicked: root.sessionSelected(chip.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Built-in touch QWERTY keyboard for tablet password mode
    TouchKeyboard {
        id: touchKeyboard
        objectName: "touchKeyboard"
        visible: root.showTouchKeyboard
        busy: root.greetdAuth ? root.greetdAuth.busy : false
        width: Math.min(touchKeyboard.maxBoardWidth, Math.max(300, parent.width - 32))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.touchKeyboardBottomMargin
        onKeyPressed: function(ch) { if (root.greetdAuth) root.greetdAuth.appendChar(ch); }
        onBackspacePressed: { if (root.greetdAuth) root.greetdAuth.backspace(); }
        onSubmitPressed: { if (root.greetdAuth) root.greetdAuth.submit(); }
    }

    // Bottom-right PowerActions (primary monitor only, lifted above keyboard on narrow portrait tablet)
    PowerActions {
        visible: root.isPrimary
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: (root.showTouchKeyboard && root.width < 1160)
            ? (touchKeyboard.height + root.touchKeyboardBottomMargin + 14)
            : (22 + Profile.navBarHeight)
    }
}
