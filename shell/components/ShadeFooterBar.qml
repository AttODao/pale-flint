import QtQuick
import "../core"

// Shared footer divider + Clipboard / Settings / Lock / Power IconButtons.
// Used by ControlCenter and QuickSettingsShade.
Column {
    id: root

    property int buttonSize: Profile.isTablet ? 44 : 38
    property int barHeight: Profile.isTablet ? 44 : 40

    signal clipboardRequested()
    signal settingsRequested()
    signal sessionLockRequested()
    signal sessionMenuRequested()

    spacing: 14

    Rectangle {
        width: parent.width
        height: 1
        color: Theme.hairline
    }

    Item {
        width: parent.width
        height: root.barHeight

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            IconButton {
                iconText: "󰅌"
                variant: "tonal"
                buttonSize: root.buttonSize
                accessibleLabel: "Clipboard"
                onClicked: root.clipboardRequested()
            }

            IconButton {
                iconText: "󰒓"
                variant: "tonal"
                buttonSize: root.buttonSize
                accessibleLabel: "Settings"
                onClicked: root.settingsRequested()
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            IconButton {
                iconText: "󰌾"
                variant: "tonal"
                buttonSize: root.buttonSize
                accessibleLabel: "Lock"
                onClicked: root.sessionLockRequested()
            }

            IconButton {
                iconText: "󰐥"
                variant: "tonal"
                buttonSize: root.buttonSize
                accessibleLabel: "Power"
                onClicked: root.sessionMenuRequested()
            }
        }
    }
}
