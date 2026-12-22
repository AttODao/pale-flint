// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Chamfered notification indicator turning Pale Chalk inlay + amber notch when count > 0.
Item {
    id: root

    property var bar: null
    readonly property var notificationService: bar ? bar.notificationService : null
    readonly property int unreadCount: notificationService ? notificationService.unreadCount : 0
    readonly property bool hasUnread: unreadCount > 0
    readonly property bool dnd: !!(notificationService && notificationService.dnd)
    readonly property bool moduleVisible: true
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, bellRow.implicitWidth + 14)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible
    Accessible.role: Accessible.Button
    Accessible.name: root.hasUnread ? ("通知 " + root.unreadCount + " 件") : (root.dnd ? "通知 (おやすみ中)" : "通知")

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.notificationsRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.notificationsRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.notificationsRequested(); event.accepted = true; }

    ChamferSurface {
        anchors.centerIn: parent
        width: Math.max(24, bellRow.implicitWidth + 14)
        height: 24
        chamferTL: false
        chamferTR: root.hasUnread
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: root.hasUnread
            ? Theme.chalkSurface
            : (bellTap.pressed ? Theme.surfacePress : (bellHover.hovered ? Theme.flintPlate : "transparent"))
        borderColor: root.activeFocus ? Theme.focusRing : (root.hasUnread ? Theme.chalkSurface : "transparent")
        borderWidth: root.activeFocus ? 2 : (root.hasUnread ? Theme.borderWidth : 0)
        cornerNotch: root.hasUnread
        sparkColor: Theme.sparkAmber

        Row {
            id: bellRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                text: root.dnd ? "󰂛" : "󰂚"
                color: root.hasUnread ? Theme.inkOnChalk : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.hasUnread
                text: String(root.unreadCount)
                color: Theme.inkOnChalk
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    HoverHandler {
        id: bellHover
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: bellTap
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.notificationsRequested()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton | Qt.MiddleButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.notificationService) root.notificationService.toggleDnd()
    }
}
