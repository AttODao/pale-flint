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

    readonly property int cellWidth: Profile.isTablet ? 96 : 82
    readonly property int cellHeight: Profile.isTablet ? 88 : 76
    readonly property int keySize: Profile.isTablet ? 76 : 68

    spacing: 16
    width: keypadVisible ? (cellWidth * 3) : 320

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
            model: root.pinDotCount

            Rectangle {
                required property int index
                objectName: "pinDot"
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

    // 3x4 circular tactile keypad (tablet PIN mode) with zero-gap full-bleed hit cells
    Grid {
        objectName: "pinGrid"
        visible: root.keypadVisible
        anchors.horizontalCenter: parent.horizontalCenter
        columns: 3
        columnSpacing: 0
        rowSpacing: 0

        Repeater {
            model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "del", "0", "go"]

            Item {
                id: keyCell
                required property string modelData
                readonly property bool isGo: modelData === "go"
                readonly property bool isDel: modelData === "del"
                objectName: "pinKey_" + modelData

                width: root.cellWidth
                height: root.cellHeight

                Rectangle {
                    id: keyBtn
                    objectName: "pinKeyVisual_" + keyCell.modelData
                    anchors.centerIn: parent
                    width: root.keySize
                    height: width
                    radius: width / 2
                    color: {
                        if (keyCell.isGo) return keyTap.pressed ? Theme.accentHover : Theme.accent;
                        if (keyTap.pressed) return Theme.surfacePress;
                        if (!Profile.isTablet && keyHover.hovered) return Theme.surfaceHigh;
                        return Theme.surfaceTonal;
                    }
                    opacity: root.busy ? 0.55 : 1.0
                    scale: keyTap.pressed ? 0.95 : 1.0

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
                        text: keyCell.isDel ? "⌫" : (keyCell.isGo ? "✓" : keyCell.modelData)
                        color: keyCell.isGo ? Theme.accentFg : Theme.ink
                        font.family: Theme.fontSans
                        font.pixelSize: keyCell.isDel || keyCell.isGo ? 20 : 22
                        font.weight: Font.Medium
                    }
                }

                HoverHandler {
                    id: keyHover
                    enabled: !Profile.isTablet
                }

                TapHandler {
                    id: keyTap
                    enabled: !root.busy
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        if (keyCell.isDel) {
                            root.backspacePressed();
                        } else if (keyCell.isGo) {
                            root.submitPressed();
                        } else {
                            root.digitPressed(keyCell.modelData);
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
            anchors.rightMargin: 2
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

        Item {
            id: submitBtn
            objectName: "pinSubmitPill"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44

            Rectangle {
                anchors.centerIn: parent
                width: 32
                height: 32
                radius: 16
                color: submitTap.pressed ? Theme.accentHover : Theme.accent
                opacity: root.busy ? 0.55 : 1.0

                Text {
                    anchors.centerIn: parent
                    text: "›"
                    color: Theme.accentFg
                    font.family: Theme.fontSans
                    font.pixelSize: 18
                    font.weight: Font.Medium
                }
            }

            TapHandler {
                id: submitTap
                enabled: !root.busy
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.submitPressed()
            }
        }
    }

    // Compact mode toggle pill (PIN pad <-> Keyboard/Password) with enlarged outer hit target
    Item {
        objectName: "pinModeToggle"
        anchors.horizontalCenter: parent.horizontalCenter
        height: Profile.isTablet ? 48 : 36
        width: modeLbl.implicitWidth + (Profile.isTablet ? 48 : 28)

        Rectangle {
            anchors.centerIn: parent
            height: 32
            width: modeLbl.implicitWidth + 28
            radius: 16
            color: modeTap.pressed ? Theme.surfacePress : ((!Profile.isTablet && modeHover.hovered) ? Theme.surfaceHigh : Theme.surfaceTonal)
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
        }

        HoverHandler {
            id: modeHover
            enabled: !Profile.isTablet
        }

        TapHandler {
            id: modeTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.modeToggled()
        }
    }
}
