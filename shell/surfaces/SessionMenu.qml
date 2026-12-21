import QtQuick
import Quickshell.Io
import "../core"
import "../components"

// Centered Architectural Mineral 4-action power/session modal: Lock / Suspend / Reboot / Poweroff.
// dangerOxide is reserved for destructive/power actions (Reboot, Poweroff).
OverlayPanelWindow {
    id: root

    signal sessionLockRequested()

    panelNamespace: "pale-flint-session"
    onDismissRequested: root.close()

    function _runSystemctl(subcmd) {
        root.close();
        powerProc.command = ["systemctl", subcmd];
        powerProc.running = true;
    }

    Process {
        id: powerProc
    }

    ChamferSurface {
        anchors.centerIn: parent
        implicitWidth: actionsRow.implicitWidth + 36
        implicitHeight: actionsRow.implicitHeight + 32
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

        Row {
            id: actionsRow
            anchors.centerIn: parent
            spacing: Profile.isTablet ? 18 : 14

            IconButton {
                iconText: "󰌾"
                variant: "accent"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Lock"
                onClicked: {
                    root.close();
                    root.sessionLockRequested();
                }
            }

            IconButton {
                iconText: "󰤄"
                variant: "tonal"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Suspend"
                onClicked: root._runSystemctl("suspend")
            }

            IconButton {
                iconText: "󰜉"
                variant: "danger"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Reboot"
                onClicked: root._runSystemctl("reboot")
            }

            IconButton {
                iconText: "󰐥"
                variant: "danger"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Poweroff"
                onClicked: root._runSystemctl("poweroff")
            }
        }
    }
}
