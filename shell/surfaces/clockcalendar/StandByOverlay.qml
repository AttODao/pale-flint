pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../core"
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Full-frame Bedside / StandBy night HUD (#101214 abyss, Night Dim amber mode, 60s 2px drift).
Rectangle {
    id: root

    property var service: null
    property string nowTimeText: "00:50"
    property string nowDateText: "2026-12-24"
    property bool nightDim: true
    property real driftX: 0
    property real driftY: 0
    property int _driftStep: 0

    signal exitRequested()
    signal toggleNightDim()

    color: "#101214"
    clip: true

    readonly property var _caps: (root.service && root.service.capabilities) ? root.service.capabilities : ({})
    readonly property bool _sleepInhib: !!_caps.sleepInhibitorActive
    readonly property var _nextAlarm: (root.service && root.service.nextAlarm) ? root.service.nextAlarm : null
    readonly property var _timers: (root.service && root.service.timers) ? root.service.timers : []
    readonly property var _focus: (root.service && root.service.focus) ? root.service.focus : ({})
    readonly property var _nextEvent: (root.service && root.service.events && root.service.events.length > 0)
        ? root.service.events[0]
        : null
    readonly property color _primaryInk: root.nightDim ? "#A87944" : Theme.chalkText
    readonly property color _mutedInk: root.nightDim ? "#6F5333" : Theme.flintTextMuted
    readonly property color _accent: root.nightDim ? "#E0A35C" : Theme.sparkAmber
    readonly property bool _compact: root.width < 520

    Timer {
        interval: 60000
        repeat: true
        running: root.visible
        onTriggered: {
            root._driftStep = (root._driftStep + 1) % 4;
            root.driftX = (root._driftStep === 1 || root._driftStep === 2) ? 2 : 0;
            root.driftY = (root._driftStep === 2 || root._driftStep === 3) ? 2 : 0;
        }
    }

    Item {
        readonly property real _pad: root._compact ? 14 : 24
        anchors.fill: parent
        anchors.leftMargin: _pad + root.driftX
        anchors.rightMargin: Math.max(0, _pad - root.driftX)
        anchors.topMargin: _pad + root.driftY
        anchors.bottomMargin: Math.max(0, _pad - root.driftY)

        // Top controls bar
        Row {
            id: topBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 44
            spacing: 8

            ChamferSurface {
                width: Math.min(260, parent.width - 196)
                height: 32
                anchors.verticalCenter: parent.verticalCenter
                chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true
                chamferSize: 6
                fillColor: "#141619"
                borderColor: root._sleepInhib ? "#5A462F" : "#2D323A"

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    spacing: 6

                    MineralGlyph {
                        name: root._sleepInhib ? "bolt" : "boltOff"
                        glyphSize: 13
                        strokeColor: root._sleepInhib ? root._accent : root._mutedInk
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root._sleepInhib
                            ? Strings.t("clockCal.power.sleepInhibited", Config.locale)
                            : Strings.t("clockCal.power.batteryAwakeOnly", Config.locale)
                        color: root._sleepInhib ? root._accent : root._mutedInk
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        elide: Text.ElideRight
                        width: Math.max(40, parent.width - 20)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Item { width: Math.max(0, topBar.width - 456); height: 1 }

            MineralButton {
                compact: true
                text: Strings.t("clockCal.standby.nightDim", Config.locale)
                active: root.nightDim
                activeFillColor: "#5A462F"
                activeTextColor: "#E0A35C"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: root.toggleNightDim()
            }

            MineralButton {
                objectName: "standbyExitBtn"
                compact: true
                glyphName: "close"
                text: Strings.t("clockCal.standby.exit", Config.locale)
                anchors.verticalCenter: parent.verticalCenter
                onClicked: root.exitRequested()
            }
        }

        // Giant tabular clock centerpiece
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root._compact ? -32 : -24
            spacing: 8
            width: parent.width

            Text {
                text: root.nowDateText
                color: root._mutedInk
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root._compact ? 14 : 18)
                font.features: ({ "tnum": 1 })
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Text {
                text: root.nowTimeText
                color: root._primaryInk
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root._compact ? 72 : 120)
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }

        // 3-column bottom HUD (stacked on Slide Over)
        Loader {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root._compact ? 156 : 84
            sourceComponent: root._compact ? compactHud : wideHud
        }
    }

    Component {
        id: wideHud
        Row {
            spacing: 12
            width: parent ? parent.width : 0
            readonly property real colW: Math.max(80, (width - 24) / 3)

            ChamferSurface {
                width: parent.colW; height: 84
                chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                fillColor: "#141619"; borderColor: "#2D323A"
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 4
                    Text { text: Strings.t("clockCal.standby.nextAlarm", Config.locale); color: root._mutedInk; font.pixelSize: Theme.px(11) }
                    Text {
                        text: root._nextAlarm ? (ClockCal.pad2(root._nextAlarm.hour) + ":" + ClockCal.pad2(root._nextAlarm.minute) + " " + String(root._nextAlarm.label || "")) : Strings.t("clockCal.alarms.noneArmed", Config.locale)
                        color: root._primaryInk; font.family: Theme.fontMono; font.pixelSize: Theme.px(15); font.features: ({ "tnum": 1 }); elide: Text.ElideRight; width: parent.width
                    }
                }
            }
            ChamferSurface {
                width: parent.colW; height: 84
                chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                fillColor: "#141619"; borderColor: "#2D323A"
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 4
                    Text { text: Strings.t("clockCal.standby.activeTimer", Config.locale); color: root._mutedInk; font.pixelSize: Theme.px(11) }
                    Text {
                        text: {
                            for (let i = 0; i < root._timers.length; i++) {
                                if (root._timers[i].state === "running") {
                                    return ClockCal.formatMMSS(root._timers[i].remainingMs) + " " + String(root._timers[i].label || "");
                                }
                            }
                            if (root._focus && root._focus.phase && root._focus.phase !== "idle") {
                                return ClockCal.formatMMSS(root._focus.remainingMs) + " " + Strings.t("clockCal.focus.phaseWork", Config.locale);
                            }
                            return Strings.t("clockCal.timers.empty", Config.locale);
                        }
                        color: root._accent; font.family: Theme.fontMono; font.pixelSize: Theme.px(15); font.features: ({ "tnum": 1 }); elide: Text.ElideRight; width: parent.width
                    }
                }
            }
            ChamferSurface {
                width: parent.colW; height: 84
                chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                fillColor: "#141619"; borderColor: "#2D323A"
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 4
                    Text { text: Strings.t("clockCal.standby.nextEvent", Config.locale); color: root._mutedInk; font.pixelSize: Theme.px(11) }
                    Text {
                        text: root._nextEvent
                            ? ((root._nextEvent.allDay ? Strings.t("clockCal.cal.allDay", Config.locale) : String(root._nextEvent.startTime || "")) + " " + String(root._nextEvent.summary || ""))
                            : Strings.t("clockCal.cal.noEvents", Config.locale)
                        color: root._primaryInk; font.pixelSize: Theme.px(14); elide: Text.ElideRight; width: parent.width
                    }
                }
            }
        }
    }

    Component {
        id: compactHud
        Column {
            spacing: 6
            width: parent ? parent.width : 0
            Repeater {
                model: [
                    {
                        k: Strings.t("clockCal.standby.nextAlarm", Config.locale),
                        v: root._nextAlarm ? (ClockCal.pad2(root._nextAlarm.hour) + ":" + ClockCal.pad2(root._nextAlarm.minute) + " " + String(root._nextAlarm.label || "")) : Strings.t("clockCal.alarms.noneArmed", Config.locale)
                    },
                    {
                        k: Strings.t("clockCal.standby.activeTimer", Config.locale),
                        v: (root._timers.length > 0 && root._timers[0].state === "running") ? ClockCal.formatMMSS(root._timers[0].remainingMs) : Strings.t("clockCal.timers.empty", Config.locale)
                    },
                    {
                        k: Strings.t("clockCal.standby.nextEvent", Config.locale),
                        v: root._nextEvent ? String(root._nextEvent.summary || "") : Strings.t("clockCal.cal.noEvents", Config.locale)
                    }
                ]
                delegate: ChamferSurface {
                    required property var modelData
                    width: parent ? parent.width : 280
                    height: 46
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                    fillColor: "#141619"; borderColor: "#2D323A"
                    Row {
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                        Text { text: modelData.k; color: root._mutedInk; font.pixelSize: Theme.px(11); anchors.verticalCenter: parent.verticalCenter; width: 92; elide: Text.ElideRight }
                        Text { text: modelData.v; color: root._primaryInk; font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.features: ({ "tnum": 1 }); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; width: Math.max(40, parent.width - 104) }
                    }
                }
            }
        }
    }
}
