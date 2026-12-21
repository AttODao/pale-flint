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

    signal suspendRequested()
    signal rebootRequested()
    signal poweroffRequested()

    spacing: 8

    Process {
        id: powerProc
        objectName: "powerActionProc"
    }

    function _runSystemctl(verb) {
        if (!handleDirectly) return;
        powerProc.running = false;
        powerProc.command = ["systemctl", verb];
        powerProc.running = true;
    }

    Repeater {
        model: [
            { id: "suspend", icon: "☾", verb: "suspend" },
            { id: "reboot", icon: "↻", verb: "reboot" },
            { id: "poweroff", icon: "⏻", verb: "poweroff" }
        ]

        ChamferSurface {
            id: btn
            objectName: "powerBtn_" + btn.modelData.id
            required property var modelData
            readonly property bool isPoweroff: btn.modelData.id === "poweroff"

            width: root.buttonSize
            height: root.buttonSize
            y: btnTap.pressed ? 1 : 0
            chamferTL: true
            chamferTR: true
            chamferBL: true
            chamferBR: true
            chamferSize: Theme.chamferSm
            fillColor: btnTap.pressed
                ? Theme.chalkSurface
                : ((!Profile.isTablet && btnHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
            borderColor: btnTap.pressed
                ? Theme.chalkSurface
                : ((btn.isPoweroff && !Profile.isTablet && btnHover.hovered) ? Theme.dangerOxide : Theme.hairlineOuter)
            borderWidth: Theme.borderWidth
            insetHairline: false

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
                text: btn.modelData.icon
                color: btnTap.pressed
                    ? Theme.inkOnChalk
                    : (btn.isPoweroff ? Theme.dangerOxide : Theme.chalkText)
                font.family: Theme.fontMono
                font.pixelSize: 16
            }

            HoverHandler {
                id: btnHover
                enabled: !Profile.isTablet
            }

            TapHandler {
                id: btnTap
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (btn.modelData.id === "suspend") {
                        root.suspendRequested();
                        root._runSystemctl("suspend");
                    } else if (btn.modelData.id === "reboot") {
                        root.rebootRequested();
                        root._runSystemctl("reboot");
                    } else if (btn.modelData.id === "poweroff") {
                        root.poweroffRequested();
                        root._runSystemctl("poweroff");
                    }
                }
            }
        }
    }
}
