// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell.Io
import "../core"
import "../core/Strings.js" as Strings
import "../components"

// Centered Architectural Mineral 5-action power/session modal: Lock / Suspend / Logout / Reboot / Poweroff.
// dangerOxide is reserved for destructive/power actions (Logout, Reboot, Poweroff).
OverlayPanelWindow {
    id: root

    signal sessionLockRequested()
    signal sessionLogoutRequested()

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

    function _requestConfirmedLogout() {
        if (confirmAction === "logout") {
            confirmAction = "";
            confirmTimer.stop();
            root.close();
            root.sessionLogoutRequested();
        } else {
            confirmAction = "logout";
            confirmTimer.restart();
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

            Column {
                spacing: 4
                IconButton {
                    id: lockBtn
                    objectName: "sessionLockBtn"
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconText: "󰌾"
                    variant: "accent"
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 64 : 56
                    accessibleLabel: Strings.t("sessionLock", Config.locale)
                    KeyNavigation.left: poweroffBtn
                    KeyNavigation.right: suspendBtn
                    onClicked: {
                        root.close();
                        root.sessionLockRequested();
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Strings.t("sessionLock", Config.locale)
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                }
            }

            Column {
                spacing: 4
                IconButton {
                    id: suspendBtn
                    objectName: "sessionSuspendBtn"
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconText: "󰤄"
                    variant: "tonal"
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 64 : 56
                    accessibleLabel: Strings.t("powerSuspend", Config.locale)
                    KeyNavigation.left: lockBtn
                    KeyNavigation.right: logoutBtn
                    onClicked: root._runSystemctl("suspend")
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Strings.t("powerSuspend", Config.locale)
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                }
            }

            Column {
                spacing: 4
                IconButton {
                    id: logoutBtn
                    objectName: "sessionLogoutBtn"
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconText: "󰍃"
                    variant: root.confirmAction === "logout" ? "dangerConfirm" : "danger"
                    confirmLabel: Strings.t("sessionLogout", Config.locale)
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 64 : 56
                    accessibleLabel: root.confirmAction === "logout" ? Strings.t("sessionLogoutConfirm", Config.locale) : Strings.t("sessionLogout", Config.locale)
                    KeyNavigation.left: suspendBtn
                    KeyNavigation.right: rebootBtn
                    onClicked: root._requestConfirmedLogout()
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Strings.t("sessionLogout", Config.locale)
                    color: Theme.dangerOxide
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                }
            }

            Column {
                spacing: 4
                IconButton {
                    id: rebootBtn
                    objectName: "sessionRebootBtn"
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconText: "󰜉"
                    variant: root.confirmAction === "reboot" ? "dangerConfirm" : "danger"
                    confirmLabel: Strings.t("powerReboot", Config.locale)
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 64 : 56
                    accessibleLabel: root.confirmAction === "reboot" ? Strings.t("powerRebootConfirm", Config.locale) : Strings.t("powerReboot", Config.locale)
                    KeyNavigation.left: logoutBtn
                    KeyNavigation.right: poweroffBtn
                    onClicked: root._requestConfirmedSystemctl("reboot")
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Strings.t("powerReboot", Config.locale)
                    color: Theme.dangerOxide
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                }
            }

            Column {
                spacing: 4
                IconButton {
                    id: poweroffBtn
                    objectName: "sessionPoweroffBtn"
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconText: "󰐥"
                    variant: root.confirmAction === "poweroff" ? "dangerConfirm" : "danger"
                    confirmLabel: Strings.t("powerPoweroff", Config.locale)
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 64 : 56
                    accessibleLabel: root.confirmAction === "poweroff" ? Strings.t("powerPoweroffConfirm", Config.locale) : Strings.t("powerPoweroff", Config.locale)
                    KeyNavigation.left: rebootBtn
                    KeyNavigation.right: lockBtn
                    onClicked: root._requestConfirmedSystemctl("poweroff")
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Strings.t("powerPoweroff", Config.locale)
                    color: Theme.dangerOxide
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                }
            }
        }
    }
}
