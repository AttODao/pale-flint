// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../components"

// Centered high-contrast Architectural Mineral Polkit authentication modal backed by PolkitService.
OverlayPanelWindow {
    id: root

    property var polkitService: null
    property var oskAutoService: null
    property bool showSecret: false

    readonly property bool isActive: !!(polkitService && polkitService.isActive)
    active: isActive
    panelNamespace: "pale-flint-polkit"
    onDismissRequested: root._cancel()

    function _syncOskFocus() {
        if (root.oskAutoService) {
            const focused = !!(passwordInput.activeFocus && root.active);
            root.oskAutoService.setShellInputFocused(focused, "polkit", focused ? passwordInput : null);
        }
    }

    onActiveChanged: _syncOskFocus()

    onVisibleChanged: {
        if (visible) {
            root.showSecret = false;
            passwordInput.text = "";
            passwordInput.forceActiveFocus();
        } else {
            root.showSecret = false;
        }
    }

    function _submit() {
        root.showSecret = false;
        if (root.polkitService) {
            root.polkitService.submit(passwordInput.text);
            passwordInput.text = "";
        }
    }

    function _cancel() {
        root.showSecret = false;
        passwordInput.text = "";
        if (root.polkitService) {
            root.polkitService.cancel();
        }
    }

    ChamferSurface {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: (Profile.isTablet && passwordInput.activeFocus) ? -Math.round(parent.height * 0.18) : 0
        width: Math.min(parent.width - 32, Profile.isTablet ? 420 : 380)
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

            // Password / PIN input field in RecessedWell with sparkAmber focus border.
            RecessedWell {
                width: parent.width
                height: Profile.isTablet ? 52 : 42
                fillColor: Theme.flintWell
                topBorderColor: passwordInput.activeFocus ? Theme.focusRing : Theme.controlBorder
                bottomBorderColor: passwordInput.activeFocus ? Theme.focusRing : Theme.controlBorder

                TextInput {
                    id: passwordInput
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
                    onActiveFocusChanged: root._syncOskFocus()
                    onAccepted: root._submit()
                    Keys.onEscapePressed: root._cancel()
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

            // Cancel / Confirm buttons.
            Row {
                anchors.right: parent.right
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
                    fillColor: cancelArea.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && cancelArea.containsMouse) ? Theme.surfaceHigh : Theme.flintPlate)
                    borderColor: cancelBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                    borderWidth: cancelBtn.activeFocus ? 2 : Theme.borderWidth
                    activeFocusOnTab: true
                    KeyNavigation.tab: confirmBtn
                    Accessible.role: Accessible.Button
                    Accessible.name: "キャンセル"

                    Keys.onReturnPressed: function(event) {
                        root._cancel();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root._cancel();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root._cancel();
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

                    MouseArea {
                        id: cancelArea
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._cancel()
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
                    fillColor: (confirmArea.pressed || (!Profile.isTablet && confirmArea.containsMouse)) ? Theme.chalkText : Theme.chalkSurface
                    borderColor: confirmBtn.activeFocus ? Theme.sparkAmber : Theme.chalkSurface
                    borderWidth: confirmBtn.activeFocus ? 2 : Theme.borderWidth
                    cornerNotch: true
                    sparkColor: Theme.sparkAmber
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: "認証"

                    Keys.onReturnPressed: function(event) {
                        root._submit();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root._submit();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root._submit();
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

                    MouseArea {
                        id: confirmArea
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._submit()
                    }
                }
            }
        }
    }
}
