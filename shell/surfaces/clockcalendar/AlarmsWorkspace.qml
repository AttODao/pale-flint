pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Alarms Workspace (Owner Refinement #3 & Wave U1):
// - Enlarged Hero Card (224px Desktop/Split, 184px Slide Over) containing ONLY ONE large
//   Current-Time MineralAnalogClock (188px Desktop/Split, 140px Slide Over) with amber
//   next-alarm bezel marker, paired with a bold 56px (40px Slide Over) tabular digital readout.
// - Digital-focused Alarm Cards (strictly NO per-card mini analog clocks!).
// - Unified 320px Right Context Pane: Active ringing/snooze controls, attopad s2idle hardware
//   transparency card + charging wake-lock toggle, JP holiday auto-skip list, StandBy CTA.
Item {
    id: root

    property var service: null
    property string layoutMode: "desktop"
    property int nowHour: 0
    property int nowMinute: 0
    property int nowSecond: 0
    property real nowUtcMs: Date.now()

    property bool _editorOpen: false
    property string _editId: ""
    property int _editHour: 7
    property int _editMinute: 0
    property string _editLabel: ""
    property int _editDaysMask: 0x3e
    property int _editSnoozeMin: 9
    property int _editFadeSec: 30
    property bool _editSkipJpHolidays: true
    property bool _editEnabled: true
    property bool _confirmDelete: false
    property string _editError: ""

    signal enterStandByRequested()

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property bool _isTabletLayout: Profile.isTablet || Profile.isTabletDevice
    readonly property int _rightPaneW: root._isDesktop ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)

    readonly property var _alarms: root.service ? ListUtil.toArray(root.service.alarms) : []
    readonly property var _caps: (root.service && root.service.capabilities) ? root.service.capabilities : ({})
    readonly property var _nextAlarm: (root.service && root.service.nextAlarm) ? root.service.nextAlarm : null
    readonly property string _ringingId: (root.service && root.service.ringingAlarmId) ? String(root.service.ringingAlarmId) : ""
    readonly property var _ringingAlarm: {
        if (!root._ringingId) return null;
        for (let i = 0; i < root._alarms.length; i++) {
            if (root._alarms[i] && String(root._alarms[i].id) === root._ringingId) return root._alarms[i];
        }
        return null;
    }
    readonly property int _ringingSnoozeMin: (root._ringingAlarm && Number(root._ringingAlarm.snoozeMin) > 0) ? Number(root._ringingAlarm.snoozeMin) : 9

    function _nextAlarmCountdown() {
        const na = root._nextAlarm;
        if (!na) return "";
        const targetUtc = (na.snoozed && Number(na.snoozedUntilUtc) > 0)
            ? Number(na.snoozedUntilUtc)
            : Number(na.nextOccurrenceUtc || 0);
        if (targetUtc <= 0 || root.nowUtcMs <= 0) return "";
        const diffSec = Math.max(0, Math.round(targetUtc - root.nowUtcMs / 1000));
        if (diffSec < 60) {
            return Strings.t("clockCal.alarms.inLessThanMin", Config.locale);
        }
        const totalMin = Math.ceil(diffSec / 60);
        const h = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        if (h > 0) {
            return Strings.t("clockCal.alarms.inHoursMinutes", Config.locale, { h: h, m: m });
        }
        return Strings.t("clockCal.alarms.inMinutes", Config.locale, { m: m });
    }

    function _daysLabel(mask) {
        const m = Number(mask) || 0;
        if (m === 0) return Strings.t("clockCal.alarms.once", Config.locale);
        if (m === 0x7f) return Strings.t("clockCal.alarms.everyDay", Config.locale);
        const labels = Config.locale === "ja" ? ["日", "月", "火", "水", "木", "金", "土"] : ["S", "M", "T", "W", "T", "F", "S"];
        let out = [];
        for (let i = 0; i < 7; i++) {
            if ((m & (1 << i)) !== 0) out.push(labels[i]);
        }
        return out.join(" ");
    }

    function openNewAlarmEditor() {
        root._editId = "";
        root._editHour = 7;
        root._editMinute = 0;
        root._editLabel = "";
        root._editDaysMask = 0x3e;
        root._editSnoozeMin = 9;
        root._editFadeSec = 30;
        root._editSkipJpHolidays = true;
        root._editEnabled = true;
        root._confirmDelete = false;
        root._editError = "";
        hourField.text = "07";
        minField.text = "00";
        labelField.text = "";
        root._editorOpen = true;
    }

    function openEditAlarmEditor(alarmObj) {
        if (!alarmObj) {
            root.openNewAlarmEditor();
            return;
        }
        root._editId = String(alarmObj.id || "");
        root._editHour = Math.max(0, Math.min(23, Number(alarmObj.hour) || 0));
        root._editMinute = Math.max(0, Math.min(59, Number(alarmObj.minute) || 0));
        root._editLabel = String(alarmObj.label || "");
        root._editDaysMask = Number(alarmObj.daysBitmask) || 0;
        root._editSnoozeMin = alarmObj.snoozeMin !== undefined ? Number(alarmObj.snoozeMin) : 9;
        root._editFadeSec = alarmObj.fadeSec !== undefined ? Number(alarmObj.fadeSec) : 30;
        root._editSkipJpHolidays = alarmObj.skipJpHolidays !== undefined ? !!alarmObj.skipJpHolidays : true;
        root._editEnabled = alarmObj.enabled !== undefined ? !!alarmObj.enabled : true;
        root._confirmDelete = false;
        root._editError = "";
        hourField.text = ClockCal.pad2(root._editHour);
        minField.text = ClockCal.pad2(root._editMinute);
        labelField.text = root._editLabel;
        root._editorOpen = true;
    }

    function _stepHour(delta) {
        root._editHour = (root._editHour + delta + 24) % 24;
        hourField.text = ClockCal.pad2(root._editHour);
        root._editError = "";
    }

    function _stepMinute(delta) {
        root._editMinute = (root._editMinute + delta + 60) % 60;
        minField.text = ClockCal.pad2(root._editMinute);
        root._editError = "";
    }

    function _commitAlarmEditor() {
        const hhRaw = String(hourField.text || "").trim();
        const mmRaw = String(minField.text || "").trim();
        const hhOk = /^\d{1,2}$/.test(hhRaw);
        const mmOk = /^\d{1,2}$/.test(mmRaw);
        const hh = hhOk ? parseInt(hhRaw, 10) : -1;
        const mm = mmOk ? parseInt(mmRaw, 10) : -1;
        if (!hhOk || !mmOk || hh < 0 || hh > 23 || mm < 0 || mm > 59) {
            root._editError = Strings.t("clockCal.alarms.invalidTime", Config.locale);
            return;
        }
        root._editHour = hh;
        root._editMinute = mm;
        root._editError = "";
        const payload = {
            enabled: root._editEnabled,
            hour: hh,
            minute: mm,
            daysBitmask: root._editDaysMask,
            label: String(labelField.text || "").trim() || Strings.t("clockCal.alarms.defaultNewLabel", Config.locale),
            snoozeMin: root._editSnoozeMin,
            fadeSec: root._editFadeSec,
            skipJpHolidays: root._editSkipJpHolidays
        };
        if (root._editId.length > 0) payload.id = root._editId;
        if (root.service && root.service.upsertAlarm) {
            root.service.upsertAlarm(payload);
        }
        root._editorOpen = false;
    }

    function _requestDeleteAlarm() {
        if (!root._editId) return;
        if (!root._confirmDelete) {
            root._confirmDelete = true;
            return;
        }
        if (root.service && root.service.deleteAlarm) {
            root.service.deleteAlarm(root._editId);
        }
        root._confirmDelete = false;
        root._editorOpen = false;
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
            objectName: "alarmsNewAlarmBtn"
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            compact: true; primary: true; glyphName: "plus"
            text: root._isSlide ? "" : Strings.t("clockCal.alarms.newAlarm", Config.locale)
            onClicked: root.openNewAlarmEditor()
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

                // Enlarged Hero Card with ONLY ONE BIG Current-Time MineralAnalogClock (188px / 140px)
                ChamferSurface {
                    objectName: "alarmsHeroCard"
                    width: parent.width
                    height: root._isSlide ? 184 : 224
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                    fillColor: Theme.flintPlate
                    borderColor: root._ringingId.length > 0 ? Theme.dangerOxide : Theme.hairlineOuter

                    Row {
                        anchors.fill: parent
                        anchors.margins: root._isSlide ? 10 : 18
                        spacing: root._isSlide ? 10 : 24

                        MineralAnalogClock {
                            objectName: "alarmsHeroAnalogClock"
                            width: root._isSlide ? 140 : 188
                            height: root._isSlide ? 140 : 188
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
                            spacing: root._isSlide ? 4 : 6
                            width: Math.max(80, parent.width - (root._isSlide ? 150 : 212))
                            Text {
                                objectName: "alarmsHeroDigitalReadout"
                                text: ClockCal.pad2(root.nowHour) + ":" + ClockCal.pad2(root.nowMinute) + ":" + ClockCal.pad2(root.nowSecond)
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root._isSlide ? 40 : 56)
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: Theme.px(20)
                                maximumLineCount: 1
                                width: parent.width
                            }
                            Text {
                                text: root._nextAlarm
                                    ? (Strings.t("clockCal.alarms.nextAlarm", Config.locale) + ": " + ClockCal.pad2(root._nextAlarm.hour) + ":" + ClockCal.pad2(root._nextAlarm.minute) + (root._nextAlarm.label ? (" · " + String(root._nextAlarm.label)) : ""))
                                    : Strings.t("clockCal.alarms.noneArmed", Config.locale)
                                color: Theme.sparkAmber
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root._isSlide ? 11 : 13)
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                                width: parent.width
                            }
                            Text {
                                readonly property string cdText: root._nextAlarmCountdown()
                                visible: root._nextAlarm !== null && cdText.length > 0
                                text: cdText
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root._isSlide ? 10 : 12)
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }
                    }
                }

                // Inline Active Ringing / Snooze Banner on Split / Slide Over
                ChamferSurface {
                    objectName: "alarmsInlineRingingBanner"
                    visible: !root._isDesktop && (root._ringingId.length > 0 || !!(root._nextAlarm && root._nextAlarm.snoozed))
                    width: parent.width
                    height: inlineRingCol.implicitHeight + 20
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 8
                    fillColor: "#299E3B2E"; borderColor: Theme.dangerOxide

                    Column {
                        id: inlineRingCol
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Text {
                            width: parent.width
                            text: root._ringingId.length > 0
                                ? (Strings.t("clockCal.alarms.ringingTitle", Config.locale) + (root._ringingAlarm ? (" · " + ClockCal.pad2(root._ringingAlarm.hour) + ":" + ClockCal.pad2(root._ringingAlarm.minute)) : ""))
                                : Strings.t("clockCal.alarms.snoozedStatus", Config.locale, { rem: "" })
                            color: Theme.dangerOxide; font.pixelSize: Theme.px(12); font.weight: Font.Bold; elide: Text.ElideRight
                        }
                        Row {
                            width: parent.width; spacing: 8
                            MineralButton {
                                visible: root._ringingId.length > 0
                                width: (parent.width - 8) / 2; compact: true
                                text: Strings.t("clockCal.alarms.snooze", Config.locale, { min: root._ringingSnoozeMin })
                                onClicked: if (root.service && root.service.respondAlarm) root.service.respondAlarm(root._ringingId, "snooze")
                            }
                            MineralButton {
                                width: root._ringingId.length > 0 ? (parent.width - 8) / 2 : parent.width
                                compact: true; danger: true
                                text: root._ringingId.length > 0 ? Strings.t("clockCal.alarms.dismiss", Config.locale) : Strings.t("clockCal.alarms.cancelSnooze", Config.locale)
                                onClicked: {
                                    const tid = root._ringingId.length > 0 ? root._ringingId : (root._nextAlarm ? String(root._nextAlarm.id || "") : "");
                                    if (root.service && root.service.respondAlarm && tid) root.service.respondAlarm(tid, "dismiss");
                                }
                            }
                        }
                    }
                }

                // Inline attopad hardware notice + compact wake-lock strip when right pane is hidden
                ChamferSurface {
                    objectName: "alarmsInlineWakeLockStrip"
                    visible: !root._isDesktop && !root._caps.wakeFromSuspendSupported
                    width: parent.width
                    height: hwNoticeCol.implicitHeight + 14
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                    fillColor: Theme.flintWell; borderColor: root._caps.sleepInhibitorActive ? Theme.sparkAmber : Theme.sparkDim

                    Column {
                        id: hwNoticeCol
                        anchors.fill: parent; anchors.margins: 7; spacing: 6
                        Row {
                            width: parent.width; spacing: 6
                            MineralGlyph { name: root._caps.sleepInhibitorActive ? "bolt" : "boltOff"; glyphSize: 13; strokeColor: Theme.sparkAmber; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                id: hwNoticeTxt
                                width: Math.max(80, parent.width - 20)
                                text: Strings.t("clockCal.power.attopadNotice", Config.locale)
                                color: Theme.chalkText; font.pixelSize: Theme.px(10); wrapMode: Text.Wrap
                            }
                        }
                        MineralButton {
                            width: parent.width; compact: true
                            minHeightPx: root._isTabletLayout ? 44 : 28
                            active: !!root._caps.chargingWakeLockEnabled
                            activeFillColor: Theme.sparkDim
                            activeTextColor: Theme.sparkAmber
                            text: root._isSlide
                                ? Strings.t("clockCal.alarms.wakeLockCompact", Config.locale)
                                : Strings.t("clockCal.power.chargingWakeLock", Config.locale)
                            onClicked: if (root.service && root.service.setChargingWakeLock) root.service.setChargingWakeLock(!root._caps.chargingWakeLockEnabled)
                        }
                    }
                }

                // Clean Empty State Card when alarms.length === 0
                ChamferSurface {
                    objectName: "alarmsEmptyStateCard"
                    visible: root._alarms.length === 0
                    width: parent.width
                    height: emptyCol.implicitHeight + 28
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                    fillColor: Theme.flintPlate
                    borderColor: Theme.hairlineOuter

                    Column {
                        id: emptyCol
                        anchors.centerIn: parent
                        width: Math.max(120, parent.width - 32)
                        spacing: 8
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: Strings.t("clockCal.alarms.emptyTitle", Config.locale)
                            color: Theme.chalkText; font.pixelSize: Theme.px(14); font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: Strings.t("clockCal.alarms.emptyHint", Config.locale)
                            color: Theme.flintTextMuted; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap
                        }
                        MineralButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            primary: true; glyphName: "plus"
                            text: Strings.t("clockCal.alarms.newAlarm", Config.locale)
                            onClicked: root.openNewAlarmEditor()
                        }
                    }
                }

                // Alarm Cards (strictly digital-focused, NO mini analog clocks!)
                Grid {
                    visible: root._alarms.length > 0
                    width: parent.width
                    columns: root._isSlide ? 1 : 2
                    spacing: 10

                    Repeater {
                        model: root._alarms
                        delegate: ChamferSurface {
                            id: alarmCard
                            required property var modelData
                            readonly property bool isRinging: root._ringingId.length > 0 && root._ringingId === String(modelData.id)
                            width: root._isSlide ? mainCol.width : Math.max(120, (mainCol.width - 10) / 2)
                            height: root._isTabletLayout ? 148 : 128
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                            fillColor: isRinging ? "#299E3B2E" : Theme.flintPlate
                            borderColor: isRinging ? Theme.dangerOxide : (modelData.enabled ? Theme.hairlineOuter : Theme.hairlineInner)
                            opacity: modelData.enabled || isRinging ? 1.0 : 0.65

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openEditAlarmEditor(alarmCard.modelData)
                            }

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
                                        width: 46; height: root._isTabletLayout ? 36 : 26; anchors.verticalCenter: parent.verticalCenter
                                        color: modelData.enabled ? Theme.sparkAmber : Theme.flintWell
                                        border.width: 1; border.color: modelData.enabled ? Theme.sparkAmber : Theme.hairlineOuter
                                        Rectangle {
                                            width: 18; height: parent.height - 8; y: 4
                                            x: modelData.enabled ? 24 : 4
                                            color: modelData.enabled ? Theme.inkOnChalk : Theme.flintTextMuted
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: if (root.service && root.service.toggleAlarm) root.service.toggleAlarm(alarmCard.modelData.id, !alarmCard.modelData.enabled)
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
                                        compact: true; minHeightPx: root._isTabletLayout ? 44 : 22
                                        text: modelData.skipOnceDate
                                            ? Strings.t("clockCal.alarms.clearSkip", Config.locale)
                                            : Strings.t("clockCal.alarms.skipNext", Config.locale)
                                        onClicked: if (root.service && root.service.skipNextAlarm) root.service.skipNextAlarm(alarmCard.modelData.id, !modelData.skipOnceDate)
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
                                text: Strings.t("clockCal.alarms.snooze", Config.locale, { min: root._ringingSnoozeMin })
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

    // Inline Architectural Mineral v2 Alarm Editor Dialog
    Rectangle {
        id: alarmEditorOverlay
        objectName: "alarmEditorDialog"
        visible: root._editorOpen
        anchors.fill: parent
        color: "#88101214"
        z: 30

        MouseArea {
            anchors.fill: parent
            onClicked: root._editorOpen = false
        }

        ChamferSurface {
            width: root._isSlide ? root.width : Math.min(540, root.width - 32)
            height: Math.min(root.height - 24, editorCol.implicitHeight + 36)
            anchors.centerIn: parent
            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 12
            fillColor: Theme.flintPlate
            borderColor: Theme.hairlineOuter
            clip: true

            MouseArea { anchors.fill: parent }

            Flickable {
                anchors.fill: parent
                anchors.margins: 16
                contentWidth: width
                contentHeight: editorCol.implicitHeight
                clip: true

                Column {
                    id: editorCol
                    width: parent.width
                    spacing: 10

                    Row {
                        width: parent.width
                        Text {
                            width: Math.max(80, parent.width - 48)
                            text: root._editId.length > 0
                                ? Strings.t("clockCal.alarms.editTitle", Config.locale)
                                : Strings.t("clockCal.alarms.newAlarm", Config.locale)
                            color: Theme.chalkText; font.pixelSize: Theme.px(15); font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                        }
                        MineralButton {
                            compact: true; glyphName: "close"
                            onClicked: root._editorOpen = false
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }

                    Text { text: Strings.t("clockCal.alarms.time", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Row {
                        spacing: 6
                        MineralButton { compact: true; text: "-"; minHeightPx: 36; onClicked: root._stepHour(-1) }
                        TextField {
                            id: hourField
                            objectName: "alarmEditorHourField"
                            width: 60; height: 36
                            horizontalAlignment: Text.AlignHCenter
                            placeholderText: "07"
                            placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(18)
                            font.features: ({ "tnum": 1 })
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                        MineralButton { compact: true; text: "+"; minHeightPx: 36; onClicked: root._stepHour(1) }
                        Text { text: ":"; color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(20); anchors.verticalCenter: parent.verticalCenter }
                        MineralButton { compact: true; text: "-"; minHeightPx: 36; onClicked: root._stepMinute(-1) }
                        TextField {
                            id: minField
                            objectName: "alarmEditorMinuteField"
                            width: 60; height: 36
                            horizontalAlignment: Text.AlignHCenter
                            placeholderText: "00"
                            placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(18)
                            font.features: ({ "tnum": 1 })
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                        MineralButton { compact: true; text: "+"; minHeightPx: 36; onClicked: root._stepMinute(1) }
                    }

                    Text { text: Strings.t("clockCal.alarms.label", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextField {
                        id: labelField
                        objectName: "alarmEditorLabelField"
                        width: parent.width; height: 36
                        placeholderText: Strings.t("clockCal.alarms.labelPlaceholder", Config.locale)
                        placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                        color: Theme.chalkText; font.pixelSize: Theme.px(12)
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }

                    Text { text: Strings.t("clockCal.alarms.repeat", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Flow {
                        width: parent.width; spacing: 4
                        Repeater {
                            model: Config.locale === "ja" ? ["日", "月", "火", "水", "木", "金", "土"] : ["S", "M", "T", "W", "T", "F", "S"]
                            delegate: MineralButton {
                                required property string modelData
                                required property int index
                                compact: true; text: modelData
                                active: (root._editDaysMask & (1 << index)) !== 0
                                activeFillColor: Theme.sparkAmber
                                activeTextColor: Theme.inkOnChalk
                                onClicked: root._editDaysMask = root._editDaysMask ^ (1 << index)
                            }
                        }
                    }
                    Flow {
                        width: parent.width; spacing: 4
                        Repeater {
                            model: [
                                { m: 0x7f, l: Strings.t("clockCal.alarms.everyDay", Config.locale) },
                                { m: 0x3e, l: Strings.t("clockCal.alarms.weekdays", Config.locale) },
                                { m: 0x41, l: Strings.t("clockCal.alarms.weekends", Config.locale) },
                                { m: 0, l: Strings.t("clockCal.alarms.once", Config.locale) }
                            ]
                            delegate: MineralButton {
                                required property var modelData
                                compact: true; text: modelData.l
                                active: root._editDaysMask === modelData.m
                                onClicked: root._editDaysMask = modelData.m
                            }
                        }
                    }

                    Text { text: Strings.t("clockCal.alarms.snoozeLabel", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Flow {
                        width: parent.width; spacing: 4
                        Repeater {
                            model: [0, 5, 9, 10, 15]
                            delegate: MineralButton {
                                required property int modelData
                                compact: true
                                text: modelData === 0
                                    ? Strings.t("clockCal.alarms.snoozeNone", Config.locale)
                                    : Strings.t("clockCal.alarms.snoozeMinutes", Config.locale, { min: modelData })
                                active: root._editSnoozeMin === modelData
                                onClicked: root._editSnoozeMin = modelData
                            }
                        }
                    }

                    Text { text: Strings.t("clockCal.alarms.fadeInLabel", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Flow {
                        width: parent.width; spacing: 4
                        Repeater {
                            model: [0, 15, 30]
                            delegate: MineralButton {
                                required property int modelData
                                compact: true
                                text: Strings.t("clockCal.alarms.fadeSec", Config.locale, { sec: modelData })
                                active: root._editFadeSec === modelData
                                onClicked: root._editFadeSec = modelData
                            }
                        }
                    }

                    MineralButton {
                        width: parent.width; compact: true
                        active: root._editSkipJpHolidays
                        activeFillColor: ClockCal.mineralDimColor("dangerOxide")
                        activeTextColor: Theme.dangerOxide
                        text: Strings.t("clockCal.alarms.skipJpHolidays", Config.locale)
                        onClicked: root._editSkipJpHolidays = !root._editSkipJpHolidays
                    }

                    Text {
                        visible: root._editError.length > 0
                        width: parent.width
                        text: root._editError
                        color: Theme.dangerOxide; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap
                    }

                    Item {
                        width: parent.width
                        height: root._isTabletLayout ? 44 : 38

                        MineralButton {
                            objectName: "alarmEditorDeleteBtn"
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root._editId.length > 0
                            danger: true
                            text: root._confirmDelete
                                ? Strings.t("clockCal.alarms.deleteConfirm", Config.locale)
                                : Strings.t("clockCal.editor.delete", Config.locale)
                            onClicked: root._requestDeleteAlarm()
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            MineralButton {
                                text: Strings.t("clockCal.editor.cancel", Config.locale)
                                onClicked: {
                                    root._confirmDelete = false;
                                    root._editorOpen = false;
                                }
                            }
                            MineralButton {
                                objectName: "alarmEditorSaveBtn"
                                primary: true
                                text: Strings.t("clockCal.editor.save", Config.locale)
                                onClicked: root._commitAlarmEditor()
                            }
                        }
                    }
                }
            }
        }
    }
}
