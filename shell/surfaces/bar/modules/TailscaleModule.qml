import QtQuick
import "../../../core"

Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: !!(bar && bar.tailscaleConnected)

    implicitWidth: 24
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight

    Text {
        anchors.centerIn: parent
        text: "󰖂"
        color: Theme.ok
        font.family: Theme.fontMono
        font.pixelSize: Theme.px(13)
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.tailscaleRequested()
    }
}
