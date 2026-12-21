import QtQuick
import "../../../core"

// Tabular mono clock: HH:mm | DDD DD MMM with 1px vertical hairlineInner divider.
// Falls back to custom clockFormat if configured; compact HH:mm on slim tablet bar.
Item {
    id: root

    property var bar: null
    readonly property bool isTabFs: Profile.isTabletFullscreen
    readonly property bool isSlimBar: isTabFs && !!(bar && bar.useTabletSlimBar)
    readonly property bool useCustom: !!(bar && bar.usesCustomClockFormat)
    readonly property bool showSplitParts: !isSlimBar && !useCustom
    readonly property string timeStr: bar ? String(bar.clockTimeText || bar.clockText || "") : ""
    readonly property string dateStr: bar ? String(bar.clockDateText || "") : ""
    readonly property string fallbackStr: bar ? String(bar.dateClockText || timeStr) : ""
    readonly property bool moduleVisible: !isTabFs || !!(bar && bar.showTabletHomeClock)

    implicitWidth: clockRow.implicitWidth + (isTabFs ? 4 : 12)
    implicitHeight: isTabFs ? 22 : (Profile.isTabletWindowed ? 26 : 24)
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: isTabFs
            ? "transparent"
            : (clockTap.pressed ? Theme.surfacePress : (clockHover.hovered ? Theme.flintPlate : "transparent"))
    }

    Row {
        id: clockRow
        anchors.centerIn: parent
        spacing: 8

        Text {
            visible: root.showSplitParts
            anchors.verticalCenter: parent.verticalCenter
            text: root.timeStr
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Profile.isTablet ? 13 : Theme.px(12)
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
        }

        Rectangle {
            visible: root.showSplitParts && root.dateStr.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.borderWidth
            height: 12
            color: Theme.hairlineInner
        }

        Text {
            visible: root.showSplitParts && root.dateStr.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.dateStr
            color: Theme.flintTextMuted
            font.family: Theme.fontMono
            font.pixelSize: Profile.isTablet ? 11 : Theme.px(10)
            font.weight: Font.Medium
            font.letterSpacing: 0.8
            font.features: ({ "tnum": 1 })
        }

        Text {
            visible: !root.showSplitParts
            anchors.verticalCenter: parent.verticalCenter
            text: root.isSlimBar ? root.timeStr : root.fallbackStr
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Profile.isTablet ? 12 : Theme.px(11)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
    }

    HoverHandler {
        id: clockHover
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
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
