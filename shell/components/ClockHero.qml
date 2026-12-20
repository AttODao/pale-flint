pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/DateFormat.js" as DateFormat

// Lightweight 88px tabular hero clock + Japanese date (12月18日 (金))
// shared by LockScreen and GreeterView.
Column {
    id: root

    property string timeText: ""
    property string dateText: ""
    property int timePixelSize: 88
    property bool liveClock: true
    property bool dateAbove: false
    property color timeColor: Theme.inkHi
    property color dateColor: Theme.inkMuted

    spacing: dateAbove ? 4 : 8

    function updateNow() {
        const now = new Date();
        timeText = DateFormat.formatTime(now);
        dateText = DateFormat.formatJaDate(now);
    }

    Component.onCompleted: {
        if (liveClock && timeText.length === 0) {
            updateNow();
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.liveClock
        onTriggered: root.updateNow()
    }

    Text {
        objectName: "clockDateAbove"
        visible: root.dateAbove
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.dateText
        color: root.dateColor
        font.family: Theme.fontSans
        font.pixelSize: 18
        font.weight: Font.Medium
    }

    Text {
        objectName: "clockTime"
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.timeText
        color: root.timeColor
        font.family: Theme.fontSans
        font.pixelSize: root.timePixelSize
        font.weight: Font.ExtraLight
        font.letterSpacing: -3.5
        font.features: ({ "tnum": 1 })
    }

    Text {
        objectName: "clockDateBelow"
        visible: !root.dateAbove
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.dateText
        color: root.dateColor
        font.family: Theme.fontSans
        font.pixelSize: 16
        font.weight: Font.Normal
    }
}
