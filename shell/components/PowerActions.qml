pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../core"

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
            { id: "suspend", icon: "☾", verb: "suspend", label: "サスペンド", confirmLabel: "サスペンド" },
            { id: "reboot", icon: "↻", verb: "reboot", label: "再起動", confirmLabel: "再起動を確定" },
            { id: "poweroff", icon: "⏻", verb: "poweroff", label: "電源オフ", confirmLabel: "電源オフを確定" }
        ]

        ChamferSurface {
            id: btn
            objectName: "powerBtn_" + btn.modelData.id
            required property var modelData
            readonly property bool isPoweroff: btn.modelData.id === "poweroff"
            readonly property bool confirming: root.confirmAction === btn.modelData.id

            width: root.buttonSize
            height: root.buttonSize
            y: btnTap.pressed ? 1 : 0
            chamferTL: true
            chamferTR: true
            chamferBL: true
            chamferBR: true
            chamferSize: Theme.chamferSm
            fillColor: (btnTap.pressed || btn.confirming)
                ? Theme.chalkSurface
                : ((!Profile.isTablet && btnHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
            borderColor: btn.activeFocus
                ? Theme.sparkAmber
                : ((btnTap.pressed || btn.confirming)
                    ? Theme.chalkSurface
                    : ((btn.isPoweroff && !Profile.isTablet && btnHover.hovered) ? Theme.dangerOxide : Theme.hairlineOuter))
            borderWidth: btn.activeFocus ? 2 : Theme.borderWidth
            cornerNotch: btn.confirming
            sparkColor: Theme.dangerOxide
            insetHairline: false
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: btn.confirming ? btn.modelData.confirmLabel : btn.modelData.label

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

            Text {
                anchors.centerIn: parent
                text: btn.confirming ? "󰄬" : btn.modelData.icon
                color: (btnTap.pressed || btn.confirming)
                    ? Theme.inkOnChalk
                    : (btn.isPoweroff ? Theme.dangerOxide : Theme.chalkText)
                font.family: Theme.fontMono
                font.pixelSize: 16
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
