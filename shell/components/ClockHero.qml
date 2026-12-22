pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/DateFormat.js" as DateFormat

// Architectural Mineral tabular mono hero clock + uppercase date with 1px rule
// shared by LockScreen and GreeterView.
Column {
    id: root

    property string timeText: ""
    property string dateText: ""
    property int timePixelSize: 88
    property bool liveClock: true
    property bool dpmsOff: false
    property bool dateAbove: false
    property color timeColor: Theme.chalkText
    property color dateColor: Theme.flintTextMuted

    readonly property string displayDateText: String(dateText || "").toUpperCase()
    readonly property int ruleWidth: Math.max(96, Math.min(240, clockTimeLabel.implicitWidth))

    spacing: dateAbove ? 6 : 8

    function updateNow() {
        const now = new Date();
        timeText = DateFormat.formatTime(now);
        dateText = DateFormat.formatJaDate(now);
    }

    onDpmsOffChanged: {
        if (!dpmsOff && liveClock) {
            updateNow();
        }
    }

    Component.onCompleted: {
        if (liveClock && timeText.length === 0) {
            updateNow();
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.liveClock && !root.dpmsOff
        onTriggered: root.updateNow()
    }

    Text {
        objectName: "clockDateAbove"
        visible: root.dateAbove
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.displayDateText
        color: root.dateColor
        font.family: Theme.fontMono
        font.pixelSize: Theme.px(14)
        font.weight: Font.Medium
        font.letterSpacing: 0.8
        font.features: ({ "tnum": 1 })
    }

    Rectangle {
        objectName: "clockRuleAbove"
        visible: root.dateAbove && root.displayDateText.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.ruleWidth
        height: Theme.borderWidth
        color: Theme.hairlineInner
    }

    Text {
        id: clockTimeLabel
        objectName: "clockTime"
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.timeText
        color: root.timeColor
        font.family: Theme.fontMono
        font.pixelSize: Math.round(root.timePixelSize)
        font.weight: Font.Light
        font.letterSpacing: -2
        font.features: ({ "tnum": 1 })
    }

    Rectangle {
        objectName: "clockRuleBelow"
        visible: !root.dateAbove && root.displayDateText.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.ruleWidth
        height: Theme.borderWidth
        color: Theme.hairlineInner
    }

    Text {
        objectName: "clockDateBelow"
        visible: !root.dateAbove
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.displayDateText
        color: root.dateColor
        font.family: Theme.fontMono
        font.pixelSize: Theme.px(13)
        font.weight: Font.Medium
        font.letterSpacing: 0.8
        font.features: ({ "tnum": 1 })
    }
}
