pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../../core"
import "../../../compositor"
import "../../../components"

// RecessedWell containing bracketed tabular 01, 02, ... workspace indices.
// Active slot uses Pale Chalk inlay + 2px bottom sparkAmber pip.
RecessedWell {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool isWindowed: Profile.isTabletWindowed
    readonly property var workspaceList: isWindowed
        ? CompositorAdapter.workspaces
        : (bar ? bar.filteredWorkspaces : CompositorAdapter.workspaces)
    readonly property bool moduleVisible: !Profile.isTabletFullscreen && workspaceList.length > 0

    implicitWidth: wsRow.implicitWidth + (isTab ? 8 : 6)
    implicitHeight: isTab ? 44 : 24
    width: implicitWidth
    height: implicitHeight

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
        spacing: root.isTab ? 6 : 2

        Repeater {
            model: root.workspaceList
            delegate: Rectangle {
                id: wsSlot
                required property var modelData
                required property int index
                readonly property bool isActive: !!(CompositorAdapter.activeWorkspace
                    && CompositorAdapter.activeWorkspace.id === wsSlot.modelData.id)
                readonly property int wsNum: (wsSlot.modelData && typeof wsSlot.modelData.id === "number" && wsSlot.modelData.id > 0)
                    ? Math.floor(wsSlot.modelData.id)
                    : (wsSlot.index + 1)
                readonly property string wsLabel: wsNum < 10 ? ("0" + wsNum) : String(wsNum)

                width: root.isTab ? 44 : 24
                height: root.isTab ? 44 : 24
                radius: 0
                anchors.verticalCenter: parent.verticalCenter
                activeFocusOnTab: root.visible && root.moduleVisible
                Accessible.role: Accessible.Button
                Accessible.name: "ワークスペース " + wsSlot.wsLabel
                color: wsSlot.isActive
                    ? Theme.chalkSurface
                    : (wsHover.hovered ? Theme.flintPlate : "transparent")
                border.width: wsSlot.activeFocus ? 2 : 0
                border.color: Theme.focusRing

                Keys.onReturnPressed: function(event) { CompositorAdapter.focusWorkspace(wsSlot.modelData.id); event.accepted = true; }
                Keys.onEnterPressed: function(event) { CompositorAdapter.focusWorkspace(wsSlot.modelData.id); event.accepted = true; }
                Keys.onSpacePressed: function(event) { CompositorAdapter.focusWorkspace(wsSlot.modelData.id); event.accepted = true; }

                Behavior on color {
                    ColorAnimation { duration: Theme.snapFastMs }
                }

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: wsSlot.isActive ? -1 : 0
                    text: wsSlot.wsLabel
                    color: wsSlot.isActive
                        ? Theme.inkOnChalk
                        : (wsHover.hovered ? Theme.chalkText : Theme.flintTextMuted)
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.isTab ? 12 : 10)
                    font.weight: wsSlot.isActive ? Font.Bold : Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                Rectangle {
                    visible: wsSlot.isActive
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Theme.sparkLineWidth
                    color: Theme.sparkAmber
                }

                HoverHandler {
                    id: wsHover
                    enabled: !Profile.isTablet
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: CompositorAdapter.focusWorkspace(wsSlot.modelData.id)
                }
            }
        }
    }
}
