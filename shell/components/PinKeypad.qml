pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Tactile 3x4 chamfered PIN keypad for tablet + toggleable mineral
// password input for hardware keyboards / futaba OSK.
Column {
    id: root

    property string inputText: ""
    property int pinDotCount: 6
    property bool keypadVisible: true
    property bool passwordVisible: false
    property bool busy: false
    property bool errorState: false
    property string placeholderText: "PIN / Password"

    property real _shakeOffset: 0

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

    onErrorStateChanged: {
        if (errorState && !Theme.reducedMotion) {
            errorShakeAnim.restart();
        } else if (!errorState) {
            errorShakeAnim.stop();
            _shakeOffset = 0;
        }
    }

    SequentialAnimation {
        id: errorShakeAnim
        NumberAnimation { target: root; property: "_shakeOffset"; to: -8; duration: 40; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "_shakeOffset"; to: 8; duration: 50; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "_shakeOffset"; to: -5; duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "_shakeOffset"; to: 5; duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "_shakeOffset"; to: 0; duration: 40; easing.type: Easing.OutCubic }
    }

    onInputTextChanged: {
        if (passField.text !== root.inputText) {
            passField.text = root.inputText;
            passField.cursorPosition = passField.text.length;
        }
    }

    // PIN notch indicators (shown in PIN pad mode)
    Item {
        objectName: "pinInputStage"
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        height: root.keypadVisible ? (pinDotsRow.height + 16 + pinGrid.implicitHeight) : pinPasswordBox.height
        transform: Translate { x: root._shakeOffset }

        Row {
            id: pinDotsRow
            objectName: "pinDotsRow"
            visible: root.keypadVisible
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            spacing: 12
            height: 16

            Repeater {
                model: root.pinDotCount

                Rectangle {
                    required property int index
                    objectName: "pinDot"
                    readonly property bool filled: (root.busy && root.keypadVisible) ? true : (index < root.inputText.length)
                    width: 10
                    height: 10
                    radius: 0
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.errorState
                        ? (filled ? Theme.dangerOxide : Theme.flintWell)
                        : (filled ? Theme.chalkSurface : Theme.flintWell)
                    border.width: Theme.borderWidth
                    border.color: root.errorState
                        ? Theme.dangerOxide
                        : (filled ? Theme.sparkAmber : Theme.flintTextMuted)

                    Behavior on color {
                        ColorAnimation { duration: Theme.snapFastMs }
                    }

                    Behavior on border.color {
                        ColorAnimation { duration: Theme.snapFastMs }
                    }
                }
            }
        }

        // 3x4 chamfered tactile keypad (tablet PIN mode) with zero-gap full-bleed hit cells
        Grid {
            id: pinGrid
            objectName: "pinGrid"
            visible: root.keypadVisible
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: pinDotsRow.bottom
            anchors.topMargin: 16
            columns: 3
            columnSpacing: 0
            rowSpacing: 0

            Repeater {
                model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "del"]

                Item {
                    id: keyCell
                    required property string modelData
                    readonly property bool isEmpty: modelData === ""
                    readonly property bool isDel: modelData === "del"
                    objectName: keyCell.isEmpty ? "pinKey_empty" : ("pinKey_" + modelData)

                    width: root.cellWidth
                    height: root.cellHeight
                    Accessible.role: Accessible.Button
                    Accessible.name: keyCell.isEmpty ? "" : (keyCell.isDel ? "削除" : keyCell.modelData)

                    ChamferSurface {
                        id: keyBtn
                        objectName: keyCell.isEmpty ? "pinKeyVisual_empty" : ("pinKeyVisual_" + keyCell.modelData)
                        visible: !keyCell.isEmpty
                        anchors.centerIn: parent
                        width: root.keySize
                        height: width
                        chamferTL: true
                        chamferTR: true
                        chamferBL: true
                        chamferBR: true
                        chamferSize: Theme.chamferSm
                        sparkColor: root.errorState ? Theme.dangerOxide : Theme.sparkAmber
                        fillColor: {
                            if (keyTap.pressed) return Theme.chalkSurface;
                            if (!Profile.isTablet && keyHover.hovered) return Theme.surfaceHigh;
                            return Theme.flintPlate;
                        }
                        borderColor: {
                            if (root.errorState) return Theme.dangerOxide;
                            if (keyTap.pressed) return Theme.chalkSurface;
                            return Theme.hairlineOuter;
                        }
                        borderWidth: Theme.borderWidth
                        opacity: root.busy ? 0.55 : 1.0
                        transform: Translate { y: keyTap.pressed ? 1 : 0 }

                        Behavior on fillColor {
                            ColorAnimation { duration: Theme.snapFastMs }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: keyCell.isDel ? "⌫" : keyCell.modelData
                            color: keyTap.pressed
                                ? Theme.inkOnChalk
                                : ((root.errorState && keyCell.isDel) ? Theme.dangerOxide : Theme.chalkText)
                            font.family: Theme.fontMono
                            font.pixelSize: keyCell.isDel ? 20 : 22
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    HoverHandler {
                        id: keyHover
                        enabled: !Profile.isTablet && !keyCell.isEmpty
                        cursorShape: root.busy ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: keyTap
                        enabled: !root.busy && !keyCell.isEmpty
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            if (keyCell.isDel) {
                                root.backspacePressed();
                            } else {
                                root.digitPressed(keyCell.modelData);
                            }
                        }
                    }
                }
            }
        }

        // Chamfered recessed text/password input (desktop/laptop or toggled tablet keyboard mode)
        ChamferSurface {
            id: pinPasswordBox
            objectName: "pinPasswordBox"
            visible: !root.keypadVisible
            width: parent.width
            height: 44
            chamferTL: true
            chamferTR: true
            chamferBL: true
            chamferBR: true
            chamferSize: Theme.chamferSm
            fillColor: Theme.flintWell
            borderColor: root.errorState
                ? Theme.dangerOxide
                : (passField.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter)
            borderWidth: Theme.borderWidth

            TextInput {
                id: passField
                anchors.left: parent.left
                anchors.right: submitBtn.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 4
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(14)
                echoMode: root.passwordVisible ? TextInput.Normal : TextInput.Password
                enabled: !root.busy
                Accessible.role: Accessible.EditableText
                Accessible.name: "PINまたはパスワード"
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
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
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
                Accessible.role: Accessible.Button
                Accessible.name: "送信"

                ChamferSurface {
                    anchors.centerIn: parent
                    width: 32
                    height: 32
                    chamferTL: true
                    chamferTR: true
                    chamferBL: true
                    chamferBR: true
                    chamferSize: Theme.chamferSm
                    fillColor: submitTap.pressed ? Theme.chalkText : Theme.chalkSurface
                    borderColor: root.errorState ? Theme.dangerOxide : Theme.chalkSurface
                    borderWidth: Theme.borderWidth
                    cornerNotch: true
                    sparkColor: root.errorState ? Theme.dangerOxide : Theme.sparkAmber
                    opacity: root.busy ? 0.55 : 1.0
                    transform: Translate { y: submitTap.pressed ? 1 : 0 }

                    Text {
                        anchors.centerIn: parent
                        text: "›"
                        color: Theme.inkOnChalk
                        font.family: Theme.fontMono
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }

                TapHandler {
                    id: submitTap
                    enabled: !root.busy
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.submitPressed()
                }

                HoverHandler {
                    enabled: !Profile.isTablet
                    cursorShape: root.busy ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                }
            }
        }
    }

    // Compact chamfered mode toggle (PIN pad <-> Password) with enlarged outer hit target
    Item {
        objectName: "pinModeToggle"
        anchors.horizontalCenter: parent.horizontalCenter
        height: Profile.isTablet ? 48 : 36
        width: modeLbl.implicitWidth + (Profile.isTablet ? 48 : 28)
        Accessible.role: Accessible.Button
        Accessible.name: root.keypadVisible ? "パスワード入力" : "PINパッド"

        ChamferSurface {
            anchors.centerIn: parent
            height: 32
            width: modeLbl.implicitWidth + 28
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: modeTap.pressed
                ? Theme.chalkSurface
                : ((!Profile.isTablet && modeHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
            borderColor: modeTap.pressed ? Theme.chalkSurface : Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            transform: Translate { y: modeTap.pressed ? 1 : 0 }

            Behavior on fillColor {
                ColorAnimation { duration: Theme.snapFastMs }
            }

            Text {
                id: modeLbl
                anchors.centerIn: parent
                text: root.keypadVisible ? "PASSWORD" : "PIN PAD"
                color: modeTap.pressed ? Theme.inkOnChalk : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
            }
        }

        HoverHandler {
            id: modeHover
            enabled: !Profile.isTablet
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: modeTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.modeToggled()
        }
    }
}
