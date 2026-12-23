// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"

// Tabular mono clock: HH:mm | DDD DD MMM with 1px vertical hairlineInner divider.
// Falls back to custom clockFormat if configured.
Item {
    id: root

    property var bar: null
    readonly property bool useCustom: !!(bar && bar.usesCustomClockFormat)
    readonly property bool showSplitParts: !useCustom
    readonly property string timeStr: bar ? String(bar.clockTimeText || bar.clockText || "") : ""
    readonly property string dateStr: bar ? String(bar.clockDateText || "") : ""
    readonly property string fallbackStr: bar ? String(bar.dateClockText || timeStr) : ""
    readonly property bool showDatePart: showSplitParts && dateStr.length > 0 && !(bar && bar.isCompactPortraitBar)
    readonly property bool moduleVisible: !Profile.isTabletFullscreen || !!(bar && bar.showTabletHomeClock)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, clockRow.implicitWidth + 12)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: root.useCustom ? root.fallbackStr : (root.timeStr + (root.dateStr.length > 0 ? (" " + root.dateStr) : ""))

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.calendarRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.calendarRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.calendarRequested(); event.accepted = true; }

    Rectangle {
        anchors.centerIn: parent
        width: Math.max(24, clockRow.implicitWidth + 12)
        height: Math.max(Profile.isTablet ? 26 : 24, clockRow.implicitHeight + 6)
        radius: 0
        color: clockTap.pressed ? Theme.surfacePress : (clockHover.hovered ? Theme.flintPlate : "transparent")
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.focusRing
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
            font.pixelSize: Theme.px(Profile.isTablet ? 13 : 12)
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
        }

        Rectangle {
            visible: root.showDatePart
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.borderWidth
            height: 12
            color: Theme.hairlineInner
        }

        Text {
            visible: root.showDatePart
            anchors.verticalCenter: parent.verticalCenter
            text: root.dateStr
            color: Theme.flintTextMuted
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(Profile.isTablet ? 11 : 10)
            font.weight: Font.Medium
            font.letterSpacing: 0.8
            font.features: ({ "tnum": 1 })
        }

        Text {
            visible: !root.showSplitParts
            anchors.verticalCenter: parent.verticalCenter
            text: root.fallbackStr
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(Profile.isTablet ? 12 : 11)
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
            if (root.bar) root.bar.calendarRequested();
        }
    }
}
