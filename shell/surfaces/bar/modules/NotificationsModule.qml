import QtQuick
import "../../../core"
import "../../../components"

// Chamfered notification indicator turning Pale Chalk inlay + amber notch when count > 0.
ChamferSurface {
    id: root

    property var bar: null
    readonly property var notificationService: bar ? bar.notificationService : null
    readonly property int unreadCount: notificationService ? notificationService.unreadCount : 0
    readonly property bool hasUnread: unreadCount > 0
    readonly property bool dnd: !!(notificationService && notificationService.dnd)
    readonly property bool moduleVisible: true

    implicitWidth: bellRow.implicitWidth + 14
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight

    chamferTL: false
    chamferTR: hasUnread
    chamferBL: false
    chamferBR: false
    chamferSize: Theme.chamferSm
    fillColor: hasUnread
        ? Theme.chalkSurface
        : (bellTap.pressed ? Theme.surfacePress : (bellHover.hovered ? Theme.flintPlate : "transparent"))
    borderColor: hasUnread ? Theme.chalkSurface : "transparent"
    borderWidth: hasUnread ? Theme.borderWidth : 0
    cornerNotch: hasUnread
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
