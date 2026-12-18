import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../components"

// Centered icon-only 4-action power/session modal: Lock / Suspend / Reboot / Poweroff.
// Lock routes through sessionLockRequested() (wired to IpcRouter / LockScreen in Wave 5).
PanelWindow {
    id: root

    property bool active: false

    signal sessionLockRequested()

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-session"
    color: "transparent"

    function open() { active = true; }
    function close() { active = false; }
    function toggle() { active = !active; }

    function _runSystemctl(subcmd) {
        active = false;
        powerProc.command = ["systemctl", subcmd];
        powerProc.running = true;
    }

    Process {
        id: powerProc
    }

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.close()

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
}
