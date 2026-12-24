pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Alarms Workspace (Owner Refinement #3):
// - Unified 144px Hero Card containing ONLY ONE large 116px Current-Time MineralAnalogClock
//   with amber next-alarm bezel marker.
// - Digital-focused Alarm Cards (strictly NO per-card mini analog clocks!).
// - Unified 320px Right Context Pane: Active ringing/snooze controls, attopad s2idle hardware
//   transparency card + charging wake-lock toggle, JP holiday auto-skip list, StandBy CTA.
Item {
    id: root

    property var service: null
    property string layoutMode: "desktop"
    property int nowHour: 14
    property int nowMinute: 35
    property int nowSecond: 0

    signal enterStandByRequested()

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property int _rightPaneW: root._isDesktop ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)

    readonly property var _alarms: root.service ? ListUtil.toArray(root.service.alarms) : []
    readonly property var _caps: (root.service && root.service.capabilities) ? root.service.capabilities : ({})
    readonly property var _nextAlarm: (root.service && root.service.nextAlarm) ? root.service.nextAlarm : null
    readonly property string _ringingId: (root.service && root.service.ringingAlarmId) ? String(root.service.ringingAlarmId) : ""

    function _daysLabel(mask) {
        const m = Number(mask) || 0;
        if (m === 0) return Config.locale === "ja" ? "1回のみ" : "Once";
        if (m === 0x7f) return Config.locale === "ja" ? "毎日" : "Every day";
        const labels = Config.locale === "ja" ? ["日", "月", "火", "水", "木", "金", "土"] : ["S", "M", "T", "W", "T", "F", "S"];
        let out = [];
        for (let i = 0; i < 7; i++) {
            if ((m & (1 << i)) !== 0) out.push(labels[i]);
        }
        return out.join(" ");
    }

    // 44px Unified Workspace Toolbar
    Rectangle {
        id: toolbar
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 44; color: Theme.flintPlate
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairlineOuter }

        Text {
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            text: Strings.t("clockCal.alarms.title", Config.locale)
            color: Theme.chalkText; font.pixelSize: Theme.px(14); font.weight: Font.DemiBold
        }
        MineralButton {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            compact: true; primary: true; glyphName: "plus"
            text: root._isSlide ? "" : Strings.t("clockCal.alarms.newAlarm", Config.locale)
            onClicked: {
                if (root.service && root.service.upsertAlarm) {
                    root.service.upsertAlarm({ enabled: true, hour: 7, minute: 30, daysBitmask: 0x3e, label: "New Alarm", snoozeMin: 9, fadeSec: 30, skipJpHolidays: true });
                }
            }
        }
    }

    // Body
    Item {
        anchors.top: toolbar.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        clip: true

        Flickable {
            anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom
            width: root._mainW
            contentWidth: width
            contentHeight: mainCol.implicitHeight + 24
            clip: true

            Column {
                id: mainCol
                x: 12; y: 12
                width: Math.max(80, parent.width - 24)
                spacing: 12

                // Unified 144px Hero Card with ONLY ONE BIG 116px Current-Time MineralAnalogClock!
                ChamferSurface {
                    objectName: "alarmsHeroCard"
                    width: parent.width
                    height: root._isSlide ? 124 : 144
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                    fillColor: Theme.flintPlate
                    borderColor: root._ringingId.length > 0 ? Theme.dangerOxide : Theme.hairlineOuter

                    Row {
                        anchors.fill: parent; anchors.margins: root._isSlide ? 10 : 14; spacing: root._isSlide ? 12 : 20

                        MineralAnalogClock {
                            objectName: "alarmsHeroAnalogClock"
                            width: root._isSlide ? 88 : 116
                            height: root._isSlide ? 88 : 116
                            hour: root.nowHour
                            minute: root.nowMinute
                            second: root.nowSecond
                            showSeconds: true
                            alarmMarkerHour: root._nextAlarm ? Number(root._nextAlarm.hour) : -1
                            alarmMarkerMin: root._nextAlarm ? Number(root._nextAlarm.minute) : 0
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            width: Math.max(80, parent.width - (root._isSlide ? 100 : 136))
                            Text {
                                text: ClockCal.pad2(root.nowHour) + ":" + ClockCal.pad2(root.nowMinute) + ":" + ClockCal.pad2(root.nowSecond)
                                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(root._isSlide ? 26 : 38); font.weight: Font.Medium; font.features: ({ "tnum": 1 }); elide: Text.ElideRight; width: parent.width
                            }
                            Text {
                                text: root._nextAlarm
                                    ? (Strings.t("clockCal.alarms.nextAlarm", Config.locale) + ": " + ClockCal.pad2(root._nextAlarm.hour) + ":" + ClockCal.pad2(root._nextAlarm.minute) + " " + String(root._nextAlarm.label || ""))
                                    : Strings.t("clockCal.alarms.noneArmed", Config.locale)
                                color: Theme.sparkAmber; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 }); elide: Text.ElideRight; width: parent.width
                            }
                        }
                    }
                }

                // Inline attopad hardware notice when right pane is hidden (Split / Slide Over)
                ChamferSurface {
                    visible: !root._isDesktop && !root._caps.wakeFromSuspendSupported
                    width: parent.width
                    height: hwNoticeTxt.implicitHeight + 14
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                    fillColor: Theme.flintWell; borderColor: Theme.sparkDim

                    Row {
                        anchors.fill: parent; anchors.margins: 7; spacing: 6
                        MineralGlyph { name: "boltOff"; glyphSize: 13; strokeColor: Theme.sparkAmber; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            id: hwNoticeTxt
                            width: Math.max(80, parent.width - 20)
                            text: Strings.t("clockCal.power.attopadNotice", Config.locale)
                            color: Theme.chalkText; font.pixelSize: Theme.px(10); wrapMode: Text.Wrap
                        }
                    }
                }

                // Alarm Cards (strictly digital-focused, NO mini analog clocks!)
                Grid {
                    width: parent.width
                    columns: root._isSlide ? 1 : 2
                    spacing: 10

                    Repeater {
                        model: root._alarms
                        delegate: ChamferSurface {
                            required property var modelData
                            readonly property bool isRinging: root._ringingId.length > 0 && root._ringingId === String(modelData.id)
                            width: root._isSlide ? mainCol.width : Math.max(120, (mainCol.width - 10) / 2)
                            height: 124
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                            fillColor: isRinging ? "#299E3B2E" : Theme.flintPlate
                            borderColor: isRinging ? Theme.dangerOxide : (modelData.enabled ? Theme.hairlineOuter : Theme.hairlineInner)
                            opacity: modelData.enabled || isRinging ? 1.0 : 0.65

                            Column {
                                anchors.fill: parent; anchors.margins: 12; spacing: 6

                                Row {
                                    width: parent.width
                                    Text {
                                        width: Math.max(80, parent.width - 54)
                                        text: ClockCal.pad2(modelData.hour) + ":" + ClockCal.pad2(modelData.minute)
                                        color: isRinging ? Theme.dangerOxide : Theme.chalkText
                                        font.family: Theme.fontMono; font.pixelSize: Theme.px(30); font.weight: Font.Medium; font.features: ({ "tnum": 1 })
                                    }
                                    // Rectilinear Mineral ON/OFF switch
                                    Rectangle {
                                        width: 46; height: 26; anchors.verticalCenter: parent.verticalCenter
                                        color: modelData.enabled ? Theme.sparkAmber : Theme.flintWell
                                        border.width: 1; border.color: modelData.enabled ? Theme.sparkAmber : Theme.hairlineOuter
                                        Rectangle {
                                            width: 18; height: 18; y: 4
                                            x: modelData.enabled ? 24 : 4
                                            color: modelData.enabled ? Theme.inkOnChalk : Theme.flintTextMuted
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: if (root.service && root.service.toggleAlarm) root.service.toggleAlarm(modelData.id, !modelData.enabled)
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: String(modelData.label || "") + " · " + root._daysLabel(modelData.daysBitmask)
                                    color: Theme.chalkText; font.pixelSize: Theme.px(11); elide: Text.ElideRight
                                }

                                Flow {
                                    width: parent.width; spacing: 4
                                    Rectangle {
                                        visible: !!modelData.skipJpHolidays
                                        width: holTxt.implicitWidth + 8; height: 18
                                        color: ClockCal.mineralDimColor("dangerOxide"); border.color: Theme.dangerOxide; border.width: 1
                                        Text { id: holTxt; anchors.centerIn: parent; text: Strings.t("clockCal.alarms.skipJpHolidays", Config.locale); color: Theme.dangerOxide; font.pixelSize: Theme.px(9) }
                                    }
                                    MineralButton {
                                        visible: !!modelData.enabled && Number(modelData.daysBitmask) !== 0
                                        compact: true; minHeightPx: 20
                                        text: modelData.skipOnceDate
                                            ? Strings.t("clockCal.alarms.clearSkip", Config.locale)
                                            : Strings.t("clockCal.alarms.skipNext", Config.locale)
                                        onClicked: if (root.service && root.service.skipNextAlarm) root.service.skipNextAlarm(modelData.id, !modelData.skipOnceDate)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Unified 320px Right Context Pane (Ringing/Snooze + attopad s2idle Power Policy + StandBy CTA)
        Rectangle {
            visible: root._rightPaneW > 0
            anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom
            width: root._rightPaneW; color: Theme.flintPlate; clip: true
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom; width: 1; color: Theme.hairlineOuter }

            Column {
                anchors.fill: parent; anchors.margins: 14; spacing: 12

                // Active ringing / snooze banner
                ChamferSurface {
                    visible: root._ringingId.length > 0
                    width: parent.width; height: 92
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 8
                    fillColor: "#299E3B2E"; borderColor: Theme.dangerOxide
                    Column {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Text { text: Strings.t("clockCal.alarms.ringingTitle", Config.locale); color: Theme.dangerOxide; font.pixelSize: Theme.px(12); font.weight: Font.Bold }
                        Row {
                            width: parent.width; spacing: 8
                            MineralButton {
                                width: (parent.width - 8) / 2; compact: true
                                text: Strings.t("clockCal.alarms.snooze", Config.locale, { min: 9 })
                                onClicked: if (root.service && root.service.respondAlarm) root.service.respondAlarm(root._ringingId, "snooze")
                            }
                            MineralButton {
                                width: (parent.width - 8) / 2; compact: true; danger: true
                                text: Strings.t("clockCal.alarms.dismiss", Config.locale)
                                onClicked: if (root.service && root.service.respondAlarm) root.service.respondAlarm(root._ringingId, "dismiss")
                            }
                        }
                    }
                }

                // attopad s2idle hardware transparency card
                ChamferSurface {
                    width: parent.width; height: powerCol.implicitHeight + 20
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 8
                    fillColor: Theme.flintWell; borderColor: root._caps.sleepInhibitorActive ? Theme.sparkAmber : Theme.hairlineOuter
                    Column {
                        id: powerCol
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Row {
                            spacing: 6
                            MineralGlyph { name: root._caps.wakeFromSuspendSupported ? "bolt" : "boltOff"; glyphSize: 14; strokeColor: Theme.sparkAmber }
                            Text {
                                text: root._caps.sleepInhibitorActive
                                    ? Strings.t("clockCal.power.sleepInhibited", Config.locale)
                                    : Strings.t("clockCal.power.batteryAwakeOnly", Config.locale)
                                color: Theme.sparkAmber; font.family: Theme.fontMono; font.pixelSize: Theme.px(11)
                            }
                        }
                        Text {
                            width: parent.width
                            text: root._caps.wakeFromSuspendSupported
                                ? Strings.t("clockCal.power.rtcWakeAvailable", Config.locale)
                                : Strings.t("clockCal.power.attopadNotice", Config.locale)
                            color: Theme.chalkText; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap
                        }
                        MineralButton {
                            width: parent.width; compact: true
                            text: Strings.t("clockCal.power.chargingWakeLock", Config.locale)
                            active: !!root._caps.chargingWakeLockEnabled
                            activeFillColor: Theme.sparkDim
                            activeTextColor: Theme.sparkAmber
                            onClicked: if (root.service && root.service.setChargingWakeLock) root.service.setChargingWakeLock(!root._caps.chargingWakeLockEnabled)
                        }
                    }
                }

                // Upcoming Holiday Auto-Skips summary
                Column {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: root._alarms.filter(function(a) { return !!a.skippedHolidayName; })
                        delegate: Rectangle {
                            required property var modelData
                            width: parent ? parent.width : 280; height: 28
                            color: Theme.flintWell; border.color: Theme.dangerOxide; border.width: 1
                            Text {
                                anchors.left: parent.left; anchors.leftMargin: 8; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                text: ClockCal.pad2(modelData.hour) + ":" + ClockCal.pad2(modelData.minute) + " · " + Strings.t("clockCal.alarms.holidaySkipped", Config.locale, { name: modelData.skippedHolidayName, date: modelData.skippedHolidayDate })
                                color: Theme.dangerOxide; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); elide: Text.ElideRight
                            }
                        }
                    }
                }

                Item { width: 1; height: Math.max(12, parent.height - 320) }

                MineralButton {
                    width: parent.width; primary: true; glyphName: "standby"
                    text: Strings.t("clockCal.nav.standby", Config.locale)
                    onClicked: root.enterStandByRequested()
                }
            }
        }
    }
}
