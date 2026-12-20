import QtQuick
import "../../../core"
import "../../../components"

Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: true
    readonly property bool isWindowed: Profile.isTabletWindowed

    implicitWidth: isWindowed ? 34 : 28
    implicitHeight: isWindowed ? 30 : 28
    width: implicitWidth
    height: implicitHeight

    IconButton {
        visible: !root.isWindowed
        anchors.fill: parent
        iconText: "󰀻"
        variant: "ghost"
        buttonSize: 28
        implicitWidth: 28
        implicitHeight: 28
        accessibleLabel: "Launcher"
        onClicked: if (root.bar) root.bar.launcherRequested()
    }

    Rectangle {
        visible: root.isWindowed
        anchors.fill: parent
        radius: Theme.radiusPill
        color: winTap.pressed ? Theme.surfacePress : Theme.surfaceTonal

        Text {
            anchors.centerIn: parent
            text: "󰀻"
            color: Theme.inkHi
            font.family: Theme.fontMono
            font.pixelSize: 15
        }

        TapHandler {
            id: winTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: if (root.bar) root.bar.launcherRequested()
        }
    }
}
