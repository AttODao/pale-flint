// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Standalone bar wrapper for MediaMiniCluster. Automatically yields when
// StatusBar embeds MediaMiniCluster directly inside SteppedCenterIsland.
Item {
    id: root

    property var bar: null
    readonly property var mprisService: bar ? bar.mprisService : null
    readonly property bool embeddedInIsland: !!(bar && bar.embedMediaInIsland)
    readonly property bool moduleVisible: !embeddedInIsland && !!(mprisService && mprisService.hasPlayer)

    implicitWidth: cluster.implicitWidth
    implicitHeight: cluster.implicitHeight
    width: implicitWidth
    height: implicitHeight

    MediaMiniCluster {
        id: cluster
        anchors.verticalCenter: parent.verticalCenter
        mprisService: root.mprisService
        maxTitleWidth: Profile.isTablet ? 116 : 112
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.mprisService) root.mprisService.next()
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.mprisService) root.mprisService.previous()
    }

    WheelHandler {
        onWheel: function(event) {
            if (!root.mprisService || event.angleDelta.y === 0) return;
            if (event.angleDelta.y > 0) root.mprisService.previous();
            else root.mprisService.next();
        }
    }
}
