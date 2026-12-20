import QtQuick
import "../../../core"
import "../../../compositor"
import "../../../components"

Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool moduleVisible: true

    implicitWidth: isTab ? 36 : 28
    implicitHeight: isTab ? 32 : 28
    width: implicitWidth
    height: implicitHeight

    IconButton {
        visible: !root.isTab
        anchors.fill: parent
        iconText: "󰌌"
        variant: "ghost"
        buttonSize: 28
        implicitWidth: 28
        implicitHeight: 28
        accessibleLabel: "On-Screen Keyboard"
        onClicked: CompositorAdapter.oskCommand("toggle")
    }

    Rectangle {
        visible: root.isTab
        anchors.fill: parent
        radius: Theme.radiusPill
        color: oskTap.pressed ? Theme.surfacePress : "transparent"

        Text {
            anchors.centerIn: parent
            text: "󰌌"
            color: Theme.inkHi
            font.family: Theme.fontMono
            font.pixelSize: 16
        }

        TapHandler {
            id: oskTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: CompositorAdapter.oskCommand("toggle")
        }
    }
}
