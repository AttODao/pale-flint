import QtQuick
import "../../../core"
import "../../../compositor"
import "../../../components"

// Chamfered on-screen keyboard toggle button for desktop and tablet bars.
Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool moduleVisible: true

    implicitWidth: isTab ? 32 : 28
    implicitHeight: isTab ? 26 : 24
    width: implicitWidth
    height: implicitHeight

    IconButton {
        visible: !root.isTab
        anchors.fill: parent
        iconText: "󰌌"
        variant: "ghost"
        buttonSize: 24
        implicitWidth: 28
        implicitHeight: 24
        accessibleLabel: "On-Screen Keyboard"
        onClicked: CompositorAdapter.oskCommand("toggle")
    }

    ChamferSurface {
        visible: root.isTab
        anchors.fill: parent
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: oskTap.pressed ? Theme.surfacePress : "transparent"
        borderColor: oskTap.pressed ? Theme.hairlineOuter : "transparent"
        borderWidth: oskTap.pressed ? Theme.borderWidth : 0

        Text {
            anchors.centerIn: parent
            text: "󰌌"
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: 15
        }

        TapHandler {
            id: oskTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: CompositorAdapter.oskCommand("toggle")
        }
    }
}
