pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/FreeformStashModel.js" as Stash
import "../components"

// Slim vertical chamfered screen-edge tab with 2px vertical sparkAmber indicator bar.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property var appRegistry: null
    property bool gameModeSuppressTouch: false

    readonly property var stashedList: tabletWindowService ? tabletWindowService.stashedWindows : []
    readonly property int stashedCount: stashedList ? stashedList.length : 0
    readonly property var topEntry: stashedCount > 0 ? stashedList[stashedCount - 1] : null
    readonly property string stashEdge: tabletWindowService ? tabletWindowService.stashEdge : "right"
    readonly property bool onLeftEdge: stashEdge === "left"
    readonly property string entryAppId: topEntry ? String(topEntry.appId || "") : ""
    readonly property string entryTitle: topEntry ? String(topEntry.title || entryAppId || "Window") : ""
    readonly property var appInfo: (appRegistry && entryAppId) ? appRegistry.byId(entryAppId) : null

    visible: stashedCount > 0 && !root.gameModeSuppressTouch
    onVisibleChanged: unstashSwipeDrag._triggered = false

    anchors {
        left: onLeftEdge
        right: !onLeftEdge
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-freeform-stash"
    color: "transparent"

    implicitWidth: 44
    implicitHeight: 96

    ChamferSurface {
        anchors.fill: parent
        chamferTL: !root.onLeftEdge
        chamferBL: !root.onLeftEdge
        chamferTR: root.onLeftEdge
        chamferBR: root.onLeftEdge
        chamferSize: Theme.chamferSm
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth

        // 2px vertical sparkAmber indicator bar along screen-facing edge.
        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: root.onLeftEdge ? parent.left : undefined
            anchors.right: root.onLeftEdge ? undefined : parent.right
            width: Theme.sparkLineWidth
            color: Theme.sparkAmber
        }

        Column {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.onLeftEdge ? 1 : -1
            spacing: 6

            AppIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                appId: root.entryAppId
                label: root.entryTitle
                iconSource: root.appInfo ? (root.appInfo.iconSource || "") : ""
                iconSize: 22
            }

            Rectangle {
                visible: root.stashedCount > 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: 18
                height: 16
                radius: 0
                color: Theme.chalkSurface

                Text {
                    anchors.centerIn: parent
                    text: String(root.stashedCount)
                    color: Theme.inkOnChalk
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.onLeftEdge ? "󰅂" : "󰅁"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 13
            }
        }

        ForgivingTapHandler {
            yieldToDrag: true
            customDragThreshold: 8
            onActivated: {
                if (root.tabletWindowService) {
                    root.tabletWindowService.unstashWindow("");
                }
            }
        }

        DragHandler {
            id: unstashSwipeDrag
            objectName: "stashTabUnstashSwipe"
            target: null
            xAxis.enabled: true
            yAxis.enabled: false
            dragThreshold: 8
            acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
            grabPermissions: PointerHandler.CanTakeOverFromAnything

            property bool _triggered: false

            onActiveChanged: {
                _triggered = false;
            }

            onActiveTranslationChanged: {
                if (!active || _triggered || !root.tabletWindowService) return;
                if (Stash.isInwardUnstashSwipe(activeTranslation.x, root.onLeftEdge)) {
                    _triggered = true;
                    root.tabletWindowService.unstashWindow("");
                }
            }

            onCanceled: {
                _triggered = false;
            }
        }
    }
}
