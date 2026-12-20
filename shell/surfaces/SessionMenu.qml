import QtQuick
import Quickshell.Io
import "../core"
import "../components"

// Centered icon-only 4-action power/session modal: Lock / Suspend / Reboot / Poweroff.
// Lock routes through sessionLockRequested() (wired to IpcRouter / LockScreen in Wave 5).
OverlayPanelWindow {
    id: root

    signal sessionLockRequested()

    panelNamespace: "pale-flint-session"
    onDismissRequested: root.close()

    function _runSystemctl(subcmd) {
        active = false;
        powerProc.command = ["systemctl", subcmd];
        powerProc.running = true;
    }

    Process {
        id: powerProc
    }

    Surface {
        anchors.centerIn: parent
        implicitWidth: actionsRow.implicitWidth + 36
        implicitHeight: actionsRow.implicitHeight + 32
        radius: Theme.radiusLg
        elevation: "high"

        Row {
            id: actionsRow
            anchors.centerIn: parent
            spacing: Profile.isTablet ? 18 : 14

            IconButton {
                iconText: "󰌾"
                variant: "accent"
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
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Suspend"
                onClicked: root._runSystemctl("suspend")
            }

            IconButton {
                iconText: "󰜉"
                variant: "tonal"
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Reboot"
                onClicked: root._runSystemctl("reboot")
            }

            IconButton {
                iconText: "󰐥"
                variant: "tonal"
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "Poweroff"
                onClicked: root._runSystemctl("poweroff")
            }
        }
    }
}
