pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Sleek 40x96px side-edge pill tab rendered whenever one or more floating
// tablet windows are stashed. Tapping unstashes and focuses the top stashed window.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property var appRegistry: null

    readonly property var stashedList: tabletWindowService ? tabletWindowService.stashedWindows : []
    readonly property int stashedCount: stashedList ? stashedList.length : 0
    readonly property var topEntry: stashedCount > 0 ? stashedList[stashedCount - 1] : null
    readonly property string stashEdge: tabletWindowService ? tabletWindowService.stashEdge : "right"
    readonly property bool onLeftEdge: stashEdge === "left"
    readonly property string entryAppId: topEntry ? String(topEntry.appId || "") : ""
    readonly property string entryTitle: topEntry ? String(topEntry.title || entryAppId || "Window") : ""
    readonly property var appInfo: (appRegistry && entryAppId) ? appRegistry.byId(entryAppId) : null

    visible: Profile.isTablet && stashedCount > 0

    anchors {
        left: onLeftEdge
        right: !onLeftEdge
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-freeform-stash"
    color: "transparent"

    implicitWidth: 40
    implicitHeight: 96

    Surface {
        anchors.fill: parent
        radius: 20
        elevation: "panel"

        Column {
            anchors.centerIn: parent
            spacing: 6

            AppIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                appId: root.entryAppId
                label: root.entryTitle
                iconSource: root.appInfo ? (root.appInfo.iconSource || "") : ""
                iconSize: 24
            }

            Rectangle {
                visible: root.stashedCount > 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: 20
                height: 16
                radius: 8
                color: Theme.accent

                Text {
                    anchors.centerIn: parent
                    text: String(root.stashedCount)
                    color: Theme.accentFg
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.onLeftEdge ? "󰅂" : "󰅁"
                color: Theme.inkMuted
                font.family: Theme.fontMono
                font.pixelSize: 14
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            onClicked: {
                if (root.tabletWindowService) {
                    root.tabletWindowService.unstashWindow("");
                }
            }
        }
    }
}
