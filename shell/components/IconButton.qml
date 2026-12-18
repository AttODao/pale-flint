import QtQuick
import "../core"

// Circular / rounded icon button with tonal, accent, and ghost variants.
// Automatically respects Profile.minTouchTarget (48px tablet / 32px PC).
Rectangle {
    id: root

    property string iconText: ""
    property string variant: "tonal" // "tonal" | "accent" | "ghost" | "danger"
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
        if (variant === "danger") {
            if (mouseArea.pressed) {
                return Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.28);
            }
            if (mouseArea.containsMouse) {
                return Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.16);
            }
            return Theme.surfaceTonal;
        }
        if (variant === "ghost") {
            return mouseArea.pressed ? Theme.surfacePress : "transparent";
        }
        return mouseArea.pressed ? Theme.surfacePress : Theme.surfaceTonal;
    }

    border.width: variant === "ghost" ? 0 : 1
    border.color: (variant === "danger" && (mouseArea.pressed || mouseArea.containsMouse))
        ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.45)
        : Theme.hairline

    Text {
        anchors.centerIn: parent
        text: root.iconText
        color: {
            if (root.variant === "accent" || root.active) return Theme.accentFg;
            if (root.variant === "danger" && (mouseArea.pressed || mouseArea.containsMouse)) return Theme.danger;
            return Theme.ink;
        }
        font.family: Theme.fontMono
        font.pixelSize: Math.round(Math.min(root.width, root.height) * 0.44)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: !Profile.isTablet
        onClicked: root.clicked()
        onPressAndHold: root.pressAndHold()
    }
}
