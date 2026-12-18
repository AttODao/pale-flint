pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Top-right clean monochrome notification toast stack (respects DND & fullscreen).
PanelWindow {
    id: root

    property var notificationService: null

    readonly property var toastList: (notificationService && Array.isArray(notificationService.toasts))
        ? notificationService.toasts
        : []
    readonly property bool suppressed: !!(notificationService && (notificationService.dnd || notificationService.fullscreenSuppress))

    visible: toastList.length > 0 && !suppressed

    anchors {
        top: true
        right: true
    }
    margins.top: (Profile.isTablet ? 48 : 44)
    margins.right: 12
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "pale-flint-toasts"
    color: "transparent"

    implicitWidth: Profile.isTablet ? 360 : 340
    implicitHeight: Math.max(1, toastColumn.implicitHeight)

    Column {
        id: toastColumn
        width: parent.width
        spacing: 8

        Repeater {
            model: root.toastList
            delegate: Surface {
                id: toastCard
                required property var modelData

                width: toastColumn.width
                implicitHeight: cardContent.implicitHeight + 22
                radius: Theme.radiusMd
                elevation: "panel"

                Column {
                    id: cardContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 6

                    Row {
                        width: parent.width
                        spacing: 10

                        AppIcon {
                            appId: toastCard.modelData.desktopEntry || toastCard.modelData.appName
                            label: toastCard.modelData.appName
                            iconSize: 32
                            anchors.top: parent.top
                        }

                        Column {
                            width: parent.width - 74
                            spacing: 2

                            Text {
                                width: parent.width
                                text: toastCard.modelData.appName
                                color: Theme.inkMuted
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: toastCard.modelData.summary
                                color: Theme.inkHi
                                font.family: Theme.fontSans
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: toastCard.modelData.body && toastCard.modelData.body.length > 0
                                width: parent.width
                                text: toastCard.modelData.body
                                color: Theme.ink
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }

                        IconButton {
                            iconText: "󰅖"
                            variant: "ghost"
                            buttonSize: 28
                            accessibleLabel: "Dismiss"
                            onClicked: {
                                if (root.notificationService) {
                                    root.notificationService.dismissToast(toastCard.modelData.id);
                                }
                            }
                        }
                    }

                    // Action buttons (if notification provides actions).
                    Row {
                        visible: Array.isArray(toastCard.modelData.actions) && toastCard.modelData.actions.length > 0
                        spacing: 6

                        Repeater {
                            model: Array.isArray(toastCard.modelData.actions) ? toastCard.modelData.actions : []
                            delegate: Rectangle {
                                id: actBtn
                                required property var modelData
                                readonly property int parentNotifId: toastCard.modelData.id

                                height: 28
                                width: actText.implicitWidth + 18
                                radius: Theme.radiusPill
                                color: actArea.pressed ? Theme.surfacePress : Theme.surfaceTonal
                                border.width: 1
                                border.color: Theme.hairline

                                Text {
                                    id: actText
                                    anchors.centerIn: parent
                                    text: actBtn.modelData.text || actBtn.modelData.identifier
                                    color: Theme.inkHi
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: actArea
                                    anchors.fill: parent
                                    hoverEnabled: false
                                    onClicked: {
                                        if (root.notificationService) {
                                            root.notificationService.invokeAction(actBtn.parentNotifId, actBtn.modelData.identifier);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
