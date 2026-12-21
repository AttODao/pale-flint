import QtQuick
import "../../../core"
import "../../../components"

// Chamfered notification indicator turning Pale Chalk inlay + amber notch when count > 0.
ChamferSurface {
    id: root

    property var bar: null
    readonly property var notificationService: bar ? bar.notificationService : null
    readonly property bool isTabFs: Profile.isTabletFullscreen
    readonly property int unreadCount: notificationService ? notificationService.unreadCount : 0
    readonly property bool hasUnread: unreadCount > 0
    readonly property bool dnd: !!(notificationService && notificationService.dnd)
    readonly property bool moduleVisible: true

    implicitWidth: isTabFs ? (bellRow.implicitWidth + 6) : (bellRow.implicitWidth + 14)
    implicitHeight: isTabFs ? 22 : 24
    width: implicitWidth
    height: implicitHeight

    chamferTL: false
    chamferTR: !isTabFs && hasUnread
    chamferBL: false
    chamferBR: false
    chamferSize: Theme.chamferSm
    fillColor: (!isTabFs && hasUnread)
        ? Theme.chalkSurface
        : (isTabFs
            ? "transparent"
            : (bellTap.pressed ? Theme.surfacePress : (bellHover.hovered ? Theme.flintPlate : "transparent")))
    borderColor: (!isTabFs && hasUnread) ? Theme.chalkSurface : "transparent"
    borderWidth: (!isTabFs && hasUnread) ? Theme.borderWidth : 0
    cornerNotch: !isTabFs && hasUnread
    sparkColor: Theme.sparkAmber

    Row {
        id: bellRow
        anchors.centerIn: parent
        spacing: root.isTabFs ? 5 : 4

        Rectangle {
            visible: root.isTabFs && root.hasUnread
            width: 6
            height: 6
            radius: 0
            color: Theme.sparkAmber
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.dnd ? "󰂛" : "󰂚"
            color: (!root.isTabFs && root.hasUnread)
                ? Theme.inkOnChalk
                : (root.hasUnread ? Theme.chalkText : Theme.flintTextMuted)
            font.family: Theme.fontMono
            font.pixelSize: root.isTabFs ? 12 : Theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: !root.isTabFs && root.hasUnread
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
        enabled: !root.isTabFs
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.notificationService) root.notificationService.toggleDnd()
    }
}
