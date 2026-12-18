pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Lightweight 88px tabular hero clock + Japanese date (12月18日 (金))
// shared by LockScreen and GreeterView.
Column {
    id: root

    property string timeText: ""
    property string dateText: ""
    property int timePixelSize: 88
    property bool liveClock: true

    spacing: 8

    function updateNow() {
        const now = new Date();
        const pad2 = function(n) { return n < 10 ? ("0" + n) : String(n); };
        const weekdays = ["日", "月", "火", "水", "木", "金", "土"];
        timeText = pad2(now.getHours()) + ":" + pad2(now.getMinutes());
        dateText = (now.getMonth() + 1) + "月" + now.getDate() + "日 (" + weekdays[now.getDay()] + ")";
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
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.timeText
        color: Theme.inkHi
        font.family: Theme.fontSans
        font.pixelSize: root.timePixelSize
        font.weight: Font.ExtraLight
        font.letterSpacing: -3.5
        font.features: ({ "tnum": 1 })
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.dateText
        color: Theme.inkMuted
        font.family: Theme.fontSans
        font.pixelSize: 15.5
        font.weight: Font.Normal
    }
}
