import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Centered monochrome Polkit authentication modal backed by PolkitService.
PanelWindow {
    id: root

    property var polkitService: null

    readonly property bool isActive: !!(polkitService && polkitService.isActive)
    visible: isActive

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-polkit"
    color: "transparent"

    onVisibleChanged: {
        if (visible) {
            passwordInput.text = "";
            passwordInput.forceActiveFocus();
        }
    }

    function _submit() {
        if (root.polkitService) {
            root.polkitService.submit(passwordInput.text);
            passwordInput.text = "";
        }
    }

    function _cancel() {
        passwordInput.text = "";
        if (root.polkitService) {
            root.polkitService.cancel();
        }
    }

    PopupScrim {
        anchors.fill: parent
        active: root.visible
        onDismissed: root._cancel()
    }

    Surface {
        anchors.centerIn: parent
        width: Profile.isTablet ? 420 : 380
        implicitHeight: modalColumn.implicitHeight + 40
        radius: Theme.radiusLg
        elevation: "solid"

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

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "󰌾"
                        color: Theme.accentFg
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
                            : "Authentication required"
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        visible: !!(root.polkitService && root.polkitService.actionId.length > 0)
                        width: parent.width
                        text: root.polkitService ? root.polkitService.actionId : ""
                        color: Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            // Password / PIN input field.
            Rectangle {
                width: parent.width
                height: Profile.isTablet ? 48 : 42
                radius: Theme.radiusSm
                color: Theme.surfaceTonal
                border.width: passwordInput.activeFocus ? 2 : 1
                border.color: passwordInput.activeFocus ? Theme.focusRing : Theme.hairline

                TextInput {
                    id: passwordInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                    echoMode: (root.polkitService && root.polkitService.responseVisible)
                        ? TextInput.Normal
                        : TextInput.Password
                    onAccepted: root._submit()
                    Keys.onEscapePressed: root._cancel()
                }

                Text {
                    visible: passwordInput.text.length === 0
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.polkitService && root.polkitService.inputPrompt.length > 0)
                        ? root.polkitService.inputPrompt
                        : "Password"
                    color: Theme.inkFaint
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                }
            }

            // Supplementary error / info message from Polkit.
            Text {
                visible: !!(root.polkitService && root.polkitService.supplementaryMessage.length > 0)
                width: parent.width
                text: root.polkitService ? root.polkitService.supplementaryMessage : ""
                color: (root.polkitService && root.polkitService.supplementaryIsError) ? Theme.danger : Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            // Cancel / Confirm buttons.
            Row {
                anchors.right: parent.right
                spacing: 10

                Rectangle {
                    height: Profile.isTablet ? 44 : 36
                    width: 96
                    radius: Theme.radiusPill
                    color: cancelArea.pressed ? Theme.surfacePress : Theme.surfaceTonal
                    border.width: 1
                    border.color: Theme.hairline

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: Theme.ink
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: cancelArea
                        anchors.fill: parent
                        hoverEnabled: false
                        onClicked: root._cancel()
                    }
                }

                Rectangle {
                    height: Profile.isTablet ? 44 : 36
                    width: 108
                    radius: Theme.radiusPill
                    color: confirmArea.pressed ? Theme.accentHover : Theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: "Confirm"
                        color: Theme.accentFg
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: confirmArea
                        anchors.fill: parent
                        hoverEnabled: false
                        onClicked: root._submit()
                    }
                }
            }
        }
    }
}
