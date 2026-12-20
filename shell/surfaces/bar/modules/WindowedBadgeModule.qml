import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property bool moduleVisible: Profile.isTabletWindowed

    implicitWidth: modePillRow.implicitWidth + 16
    implicitHeight: 28
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: modeTap.pressed ? Theme.accent : Theme.surfaceTonal
    border.width: 1
    border.color: Theme.hairline

    Row {
        id: modePillRow
        anchors.centerIn: parent
        spacing: 5

        Text {
            text: "󰖲"
            color: Theme.inkHi
            font.family: Theme.fontMono
            font.pixelSize: 13
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: "Windowed"
            color: Theme.inkHi
            font.family: Theme.fontSans
            font.pixelSize: 11
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    TapHandler {
        id: modeTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: Profile.setTabletDisplayMode("fullscreen")
    }
}
