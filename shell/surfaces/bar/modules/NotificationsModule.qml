import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property var notificationService: bar ? bar.notificationService : null
    readonly property bool isTabFs: Profile.isTabletFullscreen
    readonly property int unreadCount: notificationService ? notificationService.unreadCount : 0
    readonly property bool dnd: !!(notificationService && notificationService.dnd)
    readonly property bool moduleVisible: true

    implicitWidth: isTabFs ? bellRow.implicitWidth : (bellRow.implicitWidth + 14)
    implicitHeight: isTabFs ? 24 : 26
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: isTabFs
        ? "transparent"
        : (bellTap.pressed ? Theme.surfacePress : (bellHover.hovered ? Theme.surfaceTonal : "transparent"))

    Row {
        id: bellRow
        anchors.centerIn: parent
        spacing: root.isTabFs ? 8 : 4

        Rectangle {
            visible: root.isTabFs && root.unreadCount > 0
            width: 7
            height: 7
            radius: 4
            color: Theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.dnd ? "󰂛" : "󰂚"
            color: root.isTabFs
                ? Theme.inkMuted
                : (root.unreadCount > 0 ? Theme.inkHi : Theme.inkMuted)
            font.family: Theme.fontMono
            font.pixelSize: root.isTabFs ? 13 : Theme.px(13)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: !root.isTabFs && root.unreadCount > 0
            text: String(root.unreadCount)
            color: Theme.inkHi
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(11)
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    HoverHandler {
        id: bellHover
        enabled: !Profile.isTablet
    }

    TapHandler {
        id: bellTap
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.notificationsRequested()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton | Qt.MiddleButton
        enabled: !root.isTabFs
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.notificationService) root.notificationService.toggleDnd()
    }
}
