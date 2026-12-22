pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell.Io
import "../core"
import "../core/Strings.js" as Strings

// Chamfered Suspend / Reboot / Poweroff icon buttons via systemctl
// shared by LockScreen and GreeterView.
Row {
    id: root
    objectName: "powerActionsRow"

    property bool handleDirectly: true
    property int buttonSize: Profile.isTablet ? 48 : 42
    property string confirmAction: ""

    signal suspendRequested()
    signal rebootRequested()
    signal poweroffRequested()

    spacing: 8

    Process {
        id: powerProc
        objectName: "powerActionProc"
    }

    Timer {
        id: confirmTimer
        interval: 3000
        repeat: false
        onTriggered: root.confirmAction = ""
    }

    function _triggerAction(id) {
        if (id === "suspend") {
            root.confirmAction = "";
            confirmTimer.stop();
            root.suspendRequested();
            root._runSystemctl("suspend");
            return;
        }
        if (root.confirmAction === id) {
            root.confirmAction = "";
            confirmTimer.stop();
            if (id === "reboot") {
                root.rebootRequested();
                root._runSystemctl("reboot");
            } else if (id === "poweroff") {
                root.poweroffRequested();
                root._runSystemctl("poweroff");
            }
        } else {
            root.confirmAction = id;
            confirmTimer.restart();
        }
    }

    function _runSystemctl(verb) {
        if (!handleDirectly) return;
        powerProc.running = false;
        powerProc.command = ["systemctl", verb];
        powerProc.running = true;
    }

    Repeater {
        model: [
            { id: "suspend", icon: "☾", verb: "suspend", labelKey: "powerSuspend", confirmKey: "powerSuspend" },
            { id: "reboot", icon: "↻", verb: "reboot", labelKey: "powerReboot", confirmKey: "powerRebootConfirm" },
            { id: "poweroff", icon: "⏻", verb: "poweroff", labelKey: "powerPoweroff", confirmKey: "powerPoweroffConfirm" }
        ]

        ChamferSurface {
            id: btn
            objectName: "powerBtn_" + btn.modelData.id
            required property var modelData
            readonly property bool isPoweroff: btn.modelData.id === "poweroff"
            readonly property bool isDestructive: btn.modelData.id === "poweroff" || btn.modelData.id === "reboot"
            readonly property bool confirming: root.confirmAction === btn.modelData.id

            width: btn.confirming ? Math.max(root.buttonSize, btnContent.implicitWidth + 20) : root.buttonSize
            height: root.buttonSize
            y: btnTap.pressed ? 1 : 0
            chamferTL: true
            chamferTR: true
            chamferBL: true
            chamferBR: true
            chamferSize: Theme.chamferSm
            fillColor: btn.confirming
                ? Theme.dangerFill
                : (btnTap.pressed
                    ? Theme.chalkSurface
                    : ((!Profile.isTablet && btnHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate))
            borderColor: btn.activeFocus
                ? Theme.focusRing
                : (btn.confirming
                    ? Theme.dangerOxide
                    : (btnTap.pressed
                        ? Theme.chalkSurface
                        : (btn.isDestructive ? Theme.dangerOxide : Theme.controlBorder)))
            borderWidth: btn.activeFocus ? 2 : Theme.borderWidth
            cornerNotch: false
            sparkColor: Theme.dangerOxide
            insetHairline: false
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: btn.confirming ? Strings.t(btn.modelData.confirmKey, Config.locale) : Strings.t(btn.modelData.labelKey, Config.locale)

            Keys.onReturnPressed: function(event) {
                root._triggerAction(btn.modelData.id);
                event.accepted = true;
            }
            Keys.onEnterPressed: function(event) {
                root._triggerAction(btn.modelData.id);
                event.accepted = true;
            }
            Keys.onSpacePressed: function(event) {
                root._triggerAction(btn.modelData.id);
                event.accepted = true;
            }

            Behavior on y {
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on fillColor {
                ColorAnimation { duration: Theme.snapFastMs }
            }

            Row {
                id: btnContent
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: btn.modelData.icon
                    color: btn.confirming
                        ? Theme.dangerFg
                        : (btnTap.pressed
                            ? Theme.inkOnChalk
                            : (btn.isDestructive ? Theme.dangerOxide : Theme.chalkText))
                    font.family: Theme.fontMono
                    font.pixelSize: 16
                }

                Text {
                    visible: btn.confirming
                    anchors.verticalCenter: parent.verticalCenter
                    text: Strings.t(btn.modelData.labelKey, Config.locale)
                    color: Theme.dangerFg
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.Bold
                }
            }

            HoverHandler {
                id: btnHover
                enabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: btnTap
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root._triggerAction(btn.modelData.id)
            }
        }
    }
}
