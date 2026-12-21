import QtQuick
import "../core"

// Architectural Mineral shade footer plate with chamfered Clipboard / Settings / Lock / Power buttons.
// Shared by ControlCenter and QuickSettingsShade.
Column {
    id: root

    property int buttonSize: Profile.isTablet ? 44 : 38
    property int barHeight: Profile.isTablet ? 44 : 40

    signal clipboardRequested()
    signal settingsRequested()
    signal sessionLockRequested()
    signal sessionMenuRequested()

    spacing: 10

    Rectangle {
        width: parent.width
        height: 1
        color: Theme.hairlineOuter
    }

    Rectangle {
        width: parent.width
        height: root.barHeight + 8
        radius: 0
        color: Theme.flintPlate
        border.width: Theme.borderWidth
        border.color: Theme.hairlineOuter

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            IconButton {
                iconText: "󰅌"
                variant: "tonal"
                circular: false
                radius: Theme.chamferSm
                buttonSize: root.buttonSize
                accessibleLabel: "Clipboard"
                onClicked: root.clipboardRequested()
            }

            IconButton {
                iconText: "󰒓"
                variant: "tonal"
                circular: false
                radius: Theme.chamferSm
                buttonSize: root.buttonSize
                accessibleLabel: "Settings"
                onClicked: root.settingsRequested()
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            IconButton {
                iconText: "󰌾"
                variant: "tonal"
                circular: false
                radius: Theme.chamferSm
                buttonSize: root.buttonSize
                accessibleLabel: "Lock"
                onClicked: root.sessionLockRequested()
            }

            IconButton {
                iconText: "󰐥"
                variant: "danger"
                circular: false
                radius: Theme.chamferSm
                buttonSize: root.buttonSize
                accessibleLabel: "Power"
                onClicked: root.sessionMenuRequested()
            }
        }
    }
}
