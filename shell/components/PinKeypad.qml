pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Tactile 3x4 circular PIN keypad for tablet + toggleable monochrome pill
// password input for hardware keyboards / futaba OSK.
Column {
    id: root

    property string inputText: ""
    property int pinDotCount: 6
    property bool keypadVisible: true
    property bool passwordVisible: false
    property bool busy: false
    property string placeholderText: "PIN / Password"

    signal digitPressed(string digit)
    signal backspacePressed()
    signal submitPressed()
    signal inputEdited(string text)
    signal modeToggled()

    spacing: 16
    width: keypadVisible ? 232 : 320

    onInputTextChanged: {
        if (passField.text !== root.inputText) {
            passField.text = root.inputText;
            passField.cursorPosition = passField.text.length;
        }
    }

    // PIN dots indicator (shown in PIN pad mode)
    Row {
        visible: root.keypadVisible
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12
        height: 16

        Repeater {
            model: Math.max(root.pinDotCount, root.inputText.length)

            Rectangle {
                required property int index
                readonly property bool filled: index < root.inputText.length
                width: 10
                height: 10
                radius: 5
                anchors.verticalCenter: parent.verticalCenter
                color: filled ? (Theme.isLight ? Theme.accent : Theme.inkHi) : "transparent"
                border.width: 1.5
                border.color: filled ? (Theme.isLight ? Theme.accent : Theme.inkHi) : Theme.inkMuted

                Behavior on color {
                    ColorAnimation { duration: 90 }
                }
            }
        }
    }

    // 3x4 circular tactile keypad (tablet PIN mode)
    Grid {
        visible: root.keypadVisible
        anchors.horizontalCenter: parent.horizontalCenter
        columns: 3
        columnSpacing: 14
        rowSpacing: 14

        Repeater {
            model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "del", "0", "go"]

            Rectangle {
                id: keyBtn
                required property string modelData
                readonly property bool isGo: modelData === "go"
                readonly property bool isDel: modelData === "del"

                width: 68
                height: 68
                radius: 34
                color: {
                    if (isGo) return keyArea.pressed ? Theme.accentHover : Theme.accent;
                    if (keyArea.pressed) return Theme.surfacePress;
                    if (keyArea.containsMouse) return Theme.surfaceHigh;
                    return Theme.surfaceTonal;
                }
                opacity: root.busy ? 0.55 : 1.0
                scale: keyArea.pressed ? 0.95 : 1.0

                Behavior on color {
                    ColorAnimation { duration: Theme.motionFast }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: keyBtn.isDel ? "⌫" : (keyBtn.isGo ? "✓" : keyBtn.modelData)
                    color: keyBtn.isGo ? Theme.accentFg : Theme.ink
                    font.family: Theme.fontSans
                    font.pixelSize: keyBtn.isDel || keyBtn.isGo ? 20 : 22
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: keyArea
                    anchors.fill: parent
                    hoverEnabled: !Profile.isTablet
                    enabled: !root.busy
                    onClicked: {
                        if (keyBtn.isDel) {
                            root.backspacePressed();
                        } else if (keyBtn.isGo) {
                            root.submitPressed();
                        } else {
                            root.digitPressed(keyBtn.modelData);
                        }
                    }
                }
            }
        }
    }

    // Monochrome pill text/password input (desktop/laptop or toggled tablet keyboard mode)
    Rectangle {
        visible: !root.keypadVisible
        width: parent.width
        height: 44
        radius: 22
        color: Theme.surfaceTonal
        border.width: passField.activeFocus ? 1.5 : 1
        border.color: passField.activeFocus ? Theme.focusRing : Theme.hairline

        TextInput {
            id: passField
            anchors.left: parent.left
            anchors.right: submitBtn.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 18
            anchors.rightMargin: 8
            color: Theme.inkHi
            font.family: Theme.fontSans
            font.pixelSize: 14
            echoMode: root.passwordVisible ? TextInput.Normal : TextInput.Password
            enabled: !root.busy
            onTextEdited: root.inputEdited(text)
            Keys.onReturnPressed: root.submitPressed()
            Keys.onEnterPressed: root.submitPressed()
            Component.onCompleted: {
                if (text !== root.inputText) {
                    text = root.inputText;
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.placeholderText
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 13
                visible: passField.text.length === 0
            }
        }

        Rectangle {
            id: submitBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 6
            width: 32
            height: 32
            radius: 16
            color: submitArea.pressed ? Theme.accentHover : Theme.accent
            opacity: root.busy ? 0.55 : 1.0

            Text {
                anchors.centerIn: parent
                text: "›"
                color: Theme.accentFg
                font.family: Theme.fontSans
                font.pixelSize: 18
                font.weight: Font.Medium
            }

            MouseArea {
                id: submitArea
                anchors.fill: parent
                enabled: !root.busy
                onClicked: root.submitPressed()
            }
        }
    }

    // Compact mode toggle pill (PIN pad <-> Keyboard/Password)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        height: 32
        width: modeLbl.implicitWidth + 28
        radius: 16
        color: modeArea.pressed ? Theme.surfacePress : (modeArea.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
        border.width: 1
        border.color: Theme.hairline

        Behavior on color {
            ColorAnimation { duration: Theme.motionFast }
        }

        Text {
            id: modeLbl
            anchors.centerIn: parent
            text: root.keypadVisible ? "⌨ Password" : "⊞ PIN Pad"
            color: Theme.ink
            font.family: Theme.fontSans
            font.pixelSize: 12
            font.weight: Font.Medium
        }

        MouseArea {
            id: modeArea
            anchors.fill: parent
            hoverEnabled: !Profile.isTablet
            onClicked: root.modeToggled()
        }
    }
}
