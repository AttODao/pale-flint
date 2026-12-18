import QtQuick
import "../core"

// Tonal glass surface matching GNOME 48 Adwaita & Material 3 elevation hierarchy.
// Uses luminance steps + hairline divider + subtle top specular highlight (zero neon borders).
Rectangle {
    id: root

    // "panel" | "tonal" | "high" | "solid"
    property string elevation: "panel"
    property bool showTopHighlight: true

    color: {
        if (elevation === "tonal") return Theme.surfaceTonal;
        if (elevation === "high") return Theme.surfaceHigh;
        if (elevation === "solid") return Theme.surfaceSolid;
        return Theme.surface;
    }
    radius: Theme.radiusMd
    border.width: 1
    border.color: Theme.hairline
    clip: true

    Rectangle {
        visible: root.showTopHighlight && root.width > root.radius * 2 + 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.leftMargin: Math.max(root.radius, 8)
        anchors.rightMargin: Math.max(root.radius, 8)
        height: 1
        color: Theme.hairlineTop
    }
}
