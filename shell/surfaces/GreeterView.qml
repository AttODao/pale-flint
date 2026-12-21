pragma ComponentBehavior: Bound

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

    signal sessionSelected(var session)

    authController: root.greetdAuth
    interactive: root.isPrimary
    pinMode: root.keypadVisible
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

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.greetdAuth ? root.greetdAuth.username : ""
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(16)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
            }

            PinKeypad {
                anchors.horizontalCenter: parent.horizontalCenter
                inputText: root.greetdAuth ? root.greetdAuth.inputText : ""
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
