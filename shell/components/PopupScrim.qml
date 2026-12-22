// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Solid dim outside-tap dismiss backdrop for popups, shades, and overlay dock.
// Uses Architectural Mineral scrim (#7a0c0e10) with zero blur.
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
