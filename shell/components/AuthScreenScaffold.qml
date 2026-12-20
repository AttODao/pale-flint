pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Shared auth screen scaffold used by LockScreen and GreeterView.
// Provides the monochrome horizon-wash backdrop, keyboard input forwarding,
// ClockHero + vertical-offset math for TouchKeyboard, TouchKeyboard placement,
// and bottom-right PowerActions placement.
Item {
    id: root

    property var authController: null
    property bool interactive: true
    property bool hideDefaultBackdrop: false
    property bool authContentVisible: true
    property int authTransitionMs: Theme.motionEmphasized
    property var beforeKeyHandler: null
    property bool pinMode: authController ? (authController.mode === "pin") : Profile.isTablet
    property int authSpacing: 24
    property alias backdropContent: backdropLayer.data
    property alias headerContent: headerLayer.data
    default property alias bodyContent: bodySlot.data

    readonly property bool showTouchKeyboard: interactive && authContentVisible && Profile.isTablet && !pinMode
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
        } else if (event.text && event.text.length === 1 && !event.modifiers) {
            const ch = event.text;
            if (root.pinMode) {
                if (ch >= "0" && ch <= "9") {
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
        anchors.fill: parent
        visible: !root.hideDefaultBackdrop
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.canvas }
            GradientStop { position: 0.65; color: Theme.canvas }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.isLight ? 0.14 : 0.28) }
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
                easing.type: Easing.OutQuint
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: root.authTransitionMs
                easing.type: Easing.OutQuint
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
        busy: root.authController ? root.authController.busy : false
        width: Math.min(touchKeyboard.maxBoardWidth, Math.max(300, parent.width - 32))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.touchKeyboardBottomMargin
        onKeyPressed: function(ch) { if (root.authController) root.authController.appendChar(ch); }
        onBackspacePressed: { if (root.authController) root.authController.backspace(); }
        onSubmitPressed: { if (root.authController) root.authController.submit(); }
    }

    PowerActions {
        visible: root.interactive && root.authContentVisible
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: (root.showTouchKeyboard && root.width < 1160)
            ? (touchKeyboard.height + root.touchKeyboardBottomMargin + 14)
            : (22 + Profile.navBarHeight)
    }
}
