// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Animated Wi-Fi / Bluetooth drawer expansion container shared by ControlCenter and QuickSettingsShade.
Item {
    id: root

    property string expandedDrawer: "" // "" | "wifi" | "bluetooth"
    property var networkService: null
    property var bluetoothService: null
    property var oskAutoService: null

    readonly property bool wifiOpen: expandedDrawer === "wifi" && networkService !== null
    readonly property bool btOpen: expandedDrawer === "bluetooth" && bluetoothService !== null
    readonly property bool anyOpen: wifiOpen || btOpen
    readonly property real targetHeight: wifiOpen
        ? wifiDrawer.implicitHeight
        : (btOpen ? btDrawer.implicitHeight : 0)

    visible: anyOpen || implicitHeight > 0
    clip: true
    implicitHeight: targetHeight
    height: implicitHeight

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Theme.motionStandard
            easing.type: Easing.OutCubic
        }
    }

    WifiDrawer {
        id: wifiDrawer
        visible: root.wifiOpen
        width: parent.width
        networkService: root.networkService
        oskAutoService: root.oskAutoService
        opacity: root.wifiOpen ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }
    }

    BluetoothDrawer {
        id: btDrawer
        visible: root.btOpen
        width: parent.width
        bluetoothService: root.bluetoothService
        opacity: root.btOpen ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }
    }
}
