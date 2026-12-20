pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../core"

// Circular Suspend / Reboot / Poweroff icon buttons via systemctl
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

        Rectangle {
            id: btn
            objectName: "powerBtn_" + btn.modelData.id
            required property var modelData

            width: root.buttonSize
            height: root.buttonSize
            radius: root.buttonSize / 2
            color: btnTap.pressed ? Theme.surfacePress : ((!Profile.isTablet && btnHover.hovered) ? Theme.surfaceHigh : Theme.surface)
            border.width: 1
            border.color: Theme.hairline

            Behavior on color {
                ColorAnimation { duration: 90 }
            }

            Text {
                anchors.centerIn: parent
                text: btn.modelData.icon
                color: btn.modelData.id === "poweroff" ? Theme.danger : Theme.ink
                font.family: Theme.fontSans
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
