pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"

// Shared auth screen scaffold used by LockScreen and GreeterView.
// Provides the matte Architectural Mineral chamfered backdrop (zero blur),
// keyboard input forwarding, ClockHero + vertical-offset math for TouchKeyboard,
// TouchKeyboard placement, and bottom-right PowerActions placement.
Item {
    id: root

    property var authController: null
    property bool interactive: true
    property bool hideDefaultBackdrop: false
    property bool authContentVisible: true
    property int authTransitionMs: Theme.panelTransitionMs
    property var beforeKeyHandler: null
    property bool pinMode: authController ? (authController.mode === "pin") : Profile.isTablet
    property bool forceTouchKeyboard: false
    property var keyboardTarget: null
    property int authSpacing: 24
    property alias backdropContent: backdropLayer.data
    property alias headerContent: headerLayer.data
    default property alias bodyContent: bodySlot.data

    signal powerTransitionStarted(string action)

    readonly property bool showTouchKeyboard: interactive && authContentVisible && Profile.isTablet && (!pinMode || forceTouchKeyboard)
    readonly property var _effectiveKeyboardTarget: root.keyboardTarget ? root.keyboardTarget : root.authController
    readonly property int touchKeyboardBottomMargin: 16 + Profile.navBarHeight
    readonly property real keyboardReserve: showTouchKeyboard
        ? (touchKeyboard.height + touchKeyboardBottomMargin + 16)
        : 0
    readonly property real authVerticalOffset: {
        if (!showTouchKeyboard) return 0;
        const halfShift = -Math.round(keyboardReserve / 2);
        const maxBottom = height - keyboardReserve;
        const clampedForBottom = maxBottom - (height / 2 + authColumn.height / 2);
        return Math.min(halfShift, clampedForBottom);
    }

    focus: interactive

    Keys.onPressed: function(event) {
        if (!root.interactive || !root.authController) return;
        if (root.beforeKeyHandler && root.beforeKeyHandler(event) === true) {
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.authController.submit();
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace) {
            root.authController.backspace();
            event.accepted = true;
        } else if ((event.key === Qt.Key_P && (event.modifiers & Qt.AltModifier))
                   || (event.key === Qt.Key_M && (event.modifiers & Qt.ControlModifier))) {
            if (typeof root.authController.toggleMode === "function") {
                root.authController.toggleMode();
                event.accepted = true;
            }
        } else if (event.text && event.text.length === 1
                   && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            const ch = event.text;
            if (root.pinMode) {
                if (ch >= "0" && ch <= "9") {
                    root.authController.appendChar(ch);
                    event.accepted = true;
                } else if (ch > " " && ch !== "\x7f") {
                    if (typeof root.authController.toggleMode === "function") {
                        root.authController.toggleMode();
                    }
                    root.authController.appendChar(ch);
                    event.accepted = true;
                }
            } else if (ch >= " " && ch !== "\x7f") {
                root.authController.appendChar(ch);
                event.accepted = true;
            }
        }
    }

    Item {
        id: backdropLayer
        anchors.fill: parent
    }

    Rectangle {
        objectName: "authBackdropWell"
        anchors.fill: parent
        visible: !root.hideDefaultBackdrop
        color: Theme.flintWell

        ChamferSurface {
            objectName: "authBackdropPlate"
            anchors.fill: parent
            anchors.margins: 8
            chamferTL: true
            chamferTR: true
            chamferBL: true
            chamferBR: true
            chamferSize: Theme.chamferLg
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            insetColor: Theme.hairlineInner
        }
    }

    Item {
        id: headerLayer
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
    }

    Column {
        id: authColumn
        objectName: "authColumn"
        visible: root.interactive && (root.authContentVisible || opacity > 0.01)
        enabled: root.interactive && root.authContentVisible
        opacity: root.authContentVisible ? 1.0 : 0.0
        scale: root.authContentVisible ? 1.0 : 0.94
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.authVerticalOffset
        spacing: root.authSpacing

        Behavior on opacity {
            NumberAnimation {
                duration: root.authTransitionMs
                easing.type: Easing.OutQuart
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: root.authTransitionMs
                easing.type: Easing.OutQuart
            }
        }

        ClockHero {
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Item {
            id: bodySlot
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            width: implicitWidth
            height: implicitHeight
        }
    }

    TouchKeyboard {
        id: touchKeyboard
        objectName: "touchKeyboard"
        visible: root.showTouchKeyboard
        busy: root._effectiveKeyboardTarget ? !!root._effectiveKeyboardTarget.busy : false
        width: Math.min(touchKeyboard.maxBoardWidth, Math.max(300, parent.width - 32))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.touchKeyboardBottomMargin
        onKeyPressed: function(ch) { if (root._effectiveKeyboardTarget) root._effectiveKeyboardTarget.appendChar(ch); }
        onBackspacePressed: { if (root._effectiveKeyboardTarget) root._effectiveKeyboardTarget.backspace(); }
        onSubmitPressed: { if (root._effectiveKeyboardTarget) root._effectiveKeyboardTarget.submit(); }
    }

    PowerActions {
        visible: root.interactive && root.authContentVisible
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: (root.showTouchKeyboard && root.width < 1160)
            ? (touchKeyboard.height + root.touchKeyboardBottomMargin + 14)
            : (22 + Profile.navBarHeight)
        onRebootRequested: root.powerTransitionStarted("reboot")
        onPoweroffRequested: root.powerTransitionStarted("poweroff")
    }
}
