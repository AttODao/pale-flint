import QtQuick
import "../../../core"

// Diamond sparkAmber Tailscale indicator when connected.
Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: !!(bar && bar.tailscaleConnected)

    implicitWidth: 22
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.centerIn: parent
        width: 7
        height: 7
        radius: 0
        rotation: 45
        color: Theme.sparkAmber
    }

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.tailscaleRequested()
    }
}
