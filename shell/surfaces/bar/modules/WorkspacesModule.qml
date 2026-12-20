pragma ComponentBehavior: Bound

import QtQuick
import "../../../core"
import "../../../compositor"

Rectangle {
    id: root

    property var bar: null
    readonly property bool isWindowed: Profile.isTabletWindowed
    readonly property var workspaceList: isWindowed
        ? CompositorAdapter.workspaces
        : (bar ? bar.filteredWorkspaces : CompositorAdapter.workspaces)
    readonly property bool moduleVisible: !Profile.isTabletFullscreen && workspaceList.length > 0

    implicitWidth: isWindowed ? (wsRow.implicitWidth + 16) : wsRow.implicitWidth
    implicitHeight: isWindowed ? 28 : 20
    width: implicitWidth
    height: implicitHeight
    radius: isWindowed ? Theme.radiusPill : 0
    color: isWindowed ? Theme.surfaceTonal : "transparent"

    WheelHandler {
        onWheel: function(event) {
            if (event.angleDelta.y > 0) {
                CompositorAdapter.stepWorkspace(-1);
            } else if (event.angleDelta.y < 0) {
                CompositorAdapter.stepWorkspace(1);
            }
        }
    }

    Row {
        id: wsRow
        anchors.centerIn: parent
        spacing: root.isWindowed ? 8 : 5

        Repeater {
            model: root.workspaceList
            delegate: Rectangle {
                id: wsDot
                required property var modelData
                readonly property bool isActive: !!(CompositorAdapter.activeWorkspace
                    && CompositorAdapter.activeWorkspace.id === wsDot.modelData.id)

                width: isActive ? 20 : (root.isWindowed ? 8 : 7)
                height: root.isWindowed ? 8 : 7
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: isActive ? (root.isWindowed ? Theme.accent : Theme.inkHi) : Theme.inkFaint

                Behavior on width {
                    NumberAnimation { duration: Theme.motionFast }
                }

                Item {
                    anchors.fill: parent
                    anchors.margins: root.isWindowed ? -8 : -4

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: CompositorAdapter.focusWorkspace(wsDot.modelData.id)
                    }
                }
            }
        }
    }
}
