import QtQuick
import "../core"

// Touch-safe outside-tap dismiss backdrop for popups, shades, and overlay dock.
// Never relies on pointer hover/leave.
Rectangle {
    id: root

    property bool active: false

    signal dismissed()

    visible: active
    color: Theme.scrim

    MouseArea {
        anchors.fill: parent
        enabled: root.active
        onClicked: root.dismissed()
    }
}
