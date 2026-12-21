import QtQuick
import Quickshell.Io
import "../core"
import "../components"

// Centered Architectural Mineral 4-action power/session modal: Lock / Suspend / Reboot / Poweroff.
// dangerOxide is reserved for destructive/power actions (Reboot, Poweroff).
OverlayPanelWindow {
    id: root

    signal sessionLockRequested()

    property string confirmAction: ""

    panelNamespace: "pale-flint-session"
    onDismissRequested: root.close()

    onActiveChanged: {
        if (!active) {
            confirmAction = "";
            confirmTimer.stop();
        }
    }

    onVisibleChanged: {
        if (visible) {
            lockBtn.forceActiveFocus();
        } else {
            confirmAction = "";
            confirmTimer.stop();
        }
    }

    function _requestConfirmedSystemctl(subcmd) {
        if (confirmAction === subcmd) {
            confirmAction = "";
            confirmTimer.stop();
            root._runSystemctl(subcmd);
        } else {
            confirmAction = subcmd;
            confirmTimer.restart();
        }
    }

    function _runSystemctl(subcmd) {
        root.close();
        powerProc.command = ["systemctl", subcmd];
        powerProc.running = true;
    }

    Timer {
        id: confirmTimer
        interval: 3000
        repeat: false
        onTriggered: root.confirmAction = ""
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
                id: lockBtn
                objectName: "sessionLockBtn"
                iconText: "󰌾"
                variant: "accent"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "ロック"
                KeyNavigation.left: poweroffBtn
                KeyNavigation.right: suspendBtn
                onClicked: {
                    root.close();
                    root.sessionLockRequested();
                }
            }

            IconButton {
                id: suspendBtn
                objectName: "sessionSuspendBtn"
                iconText: "󰤄"
                variant: "tonal"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: "サスペンド"
                KeyNavigation.left: lockBtn
                KeyNavigation.right: rebootBtn
                onClicked: root._runSystemctl("suspend")
            }

            IconButton {
                id: rebootBtn
                objectName: "sessionRebootBtn"
                iconText: root.confirmAction === "reboot" ? "󰄬" : "󰜉"
                variant: "danger"
                active: root.confirmAction === "reboot"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: root.confirmAction === "reboot" ? "再起動を確定" : "再起動"
                KeyNavigation.left: suspendBtn
                KeyNavigation.right: poweroffBtn
                onClicked: root._requestConfirmedSystemctl("reboot")
            }

            IconButton {
                id: poweroffBtn
                objectName: "sessionPoweroffBtn"
                iconText: root.confirmAction === "poweroff" ? "󰄬" : "󰐥"
                variant: "danger"
                active: root.confirmAction === "poweroff"
                radius: Theme.chamferSm
                buttonSize: Profile.isTablet ? 64 : 56
                accessibleLabel: root.confirmAction === "poweroff" ? "電源オフを確定" : "電源オフ"
                KeyNavigation.left: rebootBtn
                KeyNavigation.right: lockBtn
                onClicked: root._requestConfirmedSystemctl("poweroff")
            }
        }
    }
}
