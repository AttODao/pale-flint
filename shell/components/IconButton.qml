import QtQuick
import "../core"

// Circular / rounded icon button with tonal, accent, and ghost variants.
// Automatically respects Profile.minTouchTarget (48px tablet / 32px PC).
Rectangle {
    id: root

    property string iconText: ""
    property string variant: "tonal" // "tonal" | "accent" | "ghost"
    property bool circular: true
    property bool active: false
    property int buttonSize: Profile.minTouchTarget
    property string accessibleLabel: ""

    signal clicked()
    signal pressAndHold()

    implicitWidth: Math.max(buttonSize, Profile.minTouchTarget)
    implicitHeight: Math.max(buttonSize, Profile.minTouchTarget)
    radius: circular ? Math.round(Math.min(width, height) / 2) : Theme.radiusSm

    color: {
        if (variant === "accent" || active) {
            return mouseArea.pressed ? Theme.accentHover : Theme.accent;
        }
        if (variant === "ghost") {
            return mouseArea.pressed ? Theme.surfacePress : "transparent";
        }
        return mouseArea.pressed ? Theme.surfacePress : Theme.surfaceTonal;
    }

    border.width: variant === "ghost" ? 0 : 1
    border.color: Theme.hairline

    Text {
        anchors.centerIn: parent
        text: root.iconText
        color: (root.variant === "accent" || root.active) ? Theme.accentFg : Theme.ink
        font.family: Theme.fontMono
        font.pixelSize: Math.round(Math.min(root.width, root.height) * 0.44)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        onClicked: root.clicked()
        onPressAndHold: root.pressAndHold()
    }
}
