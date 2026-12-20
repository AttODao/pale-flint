import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property bool isTabFs: Profile.isTabletFullscreen
    readonly property bool isTabWin: Profile.isTabletWindowed
    readonly property bool moduleVisible: !isTabFs || !!(bar && bar.showTabletHomeClock)

    implicitWidth: isTabFs ? clockLabel.implicitWidth : (clockLabel.implicitWidth + 20)
    implicitHeight: isTabFs ? 24 : (isTabWin ? 30 : 26)
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: isTabFs
        ? "transparent"
        : (clockTap.pressed ? Theme.surfacePress : (clockHover.hovered ? Theme.surfaceTonal : "transparent"))

    Text {
        id: clockLabel
        anchors.centerIn: parent
        text: root.bar ? root.bar.dateClockText : ""
        color: Theme.inkHi
        font.family: Theme.fontSans
        font.pixelSize: Profile.isTablet ? 13 : Theme.px(12)
        font.weight: Profile.isTablet ? Font.DemiBold : Font.Medium
    }

    HoverHandler {
        id: clockHover
        enabled: !Profile.isTablet
    }

    TapHandler {
        id: clockTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: {
            if (!root.bar) return;
            if (root.isTabFs) root.bar.notificationsRequested();
            else root.bar.calendarRequested();
        }
    }
}
