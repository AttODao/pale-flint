pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Dual/tabbed Event Editor (RFC 5545 VEVENT, RRULE, reminders, 6-token Mineral swatches)
// and Two-Way CalDAV Sources + ETag 412 Conflict Resolution + .ics Import/Export dialog.
Rectangle {
    id: root

    property var service: null
    property string mode: "event" // "event" | "sync"
    property var draftEvent: null
    property string selectedDateKey: "2026-12-24"
    property string prefillStartTime: "14:00"
    property string prefillEndTime: "15:00"

    signal closeRequested()

    color: "#88101214"
    z: 40
    clip: true

    property string _summary: ""
    property string _location: ""
    property string _notes: ""
    property string _sourceId: "local-personal"
    property bool _allDay: false
    property string _date: "2026-12-24"
    property string _startTime: "14:00"
    property string _endTime: "15:00"
    property string _tzid: "Asia/Tokyo"
    property string _rrule: ""
    property int _reminderSec: -900
    property string _colorToken: "sparkAmber"
    property string _icsPathDraft: ""

    readonly property bool _compact: root.width < 520
    readonly property var _sources: root.service ? ListUtil.toArray(root.service.sources) : []
    readonly property var _conflicts: root.service ? ListUtil.toArray(root.service.conflicts) : []

    onDraftEventChanged: _loadDraft()
    onVisibleChanged: {
        if (visible) _loadDraft();
    }

    function _loadDraft() {
        const d = root.draftEvent;
        if (d) {
            _summary = String(d.summary || "");
            _location = String(d.location || "");
            _notes = String(d.description || "");
            _sourceId = String(d.sourceId || "local-personal");
            _allDay = !!d.allDay;
            _date = String(d.date || root.selectedDateKey || "2026-12-24");
            _startTime = String(d.startTime || root.prefillStartTime || "14:00");
            _endTime = String(d.endTime || root.prefillEndTime || "15:00");
            _tzid = String(d.tzid || "Asia/Tokyo");
            _rrule = String(d.rrule || "");
            _colorToken = String(d.colorToken || "sparkAmber");
        } else {
            _summary = "";
            _location = "";
            _notes = "";
            _sourceId = "local-personal";
            _allDay = false;
            _date = root.selectedDateKey || "2026-12-24";
            _startTime = root.prefillStartTime || "14:00";
            _endTime = root.prefillEndTime || "15:00";
            _tzid = "Asia/Tokyo";
            _rrule = "";
            _colorToken = "sparkAmber";
        }
    }

    function _commitEvent() {
        if (!root.service || _summary.trim().length === 0) return;
        const p = ClockCal.parseDateKey(_date) || { year: 2026, month: 12, day: 24 };
        const stParts = _startTime.split(":");
        const enParts = _endTime.split(":");
        const sh = Math.max(0, Math.min(23, parseInt(stParts[0], 10) || 0));
        const sm = Math.max(0, Math.min(59, parseInt(stParts[1], 10) || 0));
        const eh = Math.max(0, Math.min(23, parseInt(enParts[0], 10) || (sh + 1)));
        const em = Math.max(0, Math.min(59, parseInt(enParts[1], 10) || sm));
        const offMin = ClockCal.tzOffsetMinutes(_tzid, Date.UTC(p.year, p.month - 1, p.day, 12, 0, 0));
        const startUtc = Math.floor((Date.UTC(p.year, p.month - 1, p.day, _allDay ? 0 : sh, _allDay ? 0 : sm, 0) - offMin * 60000) / 1000);
        const endUtc = _allDay
            ? startUtc + 86400
            : Math.max(startUtc + 900, Math.floor((Date.UTC(p.year, p.month - 1, p.day, eh, em, 0) - offMin * 60000) / 1000));

        const ev = {
            uid: (root.draftEvent && root.draftEvent.uid) ? String(root.draftEvent.uid) : "",
            sourceId: _sourceId,
            summary: _summary.trim(),
            location: _location.trim(),
            description: _notes.trim(),
            dtstartUtc: startUtc,
            dtendUtc: endUtc,
            tzid: _tzid,
            allDay: _allDay,
            rrule: _rrule,
            transp: "OPAQUE",
            valarms: _reminderSec <= 0 ? [_reminderSec] : []
        };
        if (typeof root.service.upsertEvent === "function") {
            root.service.upsertEvent(ev, "all");
        }
        root.closeRequested();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.closeRequested()
    }

    ChamferSurface {
        id: sheet
        width: root._compact ? root.width : Math.min(720, root.width - 32)
        height: root._compact ? Math.min(root.height - 24, 620) : Math.min(root.height - 40, 620)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: root._compact ? undefined : parent.verticalCenter
        anchors.bottom: root._compact ? parent.bottom : undefined
        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true
        chamferSize: 14
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        clip: true

        MouseArea { anchors.fill: parent } // block backdrop click

        Column {
            anchors.fill: parent
            anchors.margins: root._compact ? 12 : 18
            spacing: 12

            // Header tabs: Event Editor | CalDAV Sync & Sources
            Row {
                width: parent.width
                height: 36
                spacing: 8

                MineralButton {
                    compact: true
                    text: root.draftEvent ? Strings.t("clockCal.editor.titleEdit", Config.locale) : Strings.t("clockCal.editor.titleNew", Config.locale)
                    active: root.mode === "event"
                    onClicked: root.mode = "event"
                }
                MineralButton {
                    compact: true
                    text: Strings.t("clockCal.sync.modalTitle", Config.locale)
                    active: root.mode === "sync"
                    onClicked: root.mode = "sync"
                }
                Item { width: Math.max(0, parent.width - 320); height: 1 }
                MineralButton {
                    compact: true
                    glyphName: "close"
                    minHeightPx: 32
                    onClicked: root.closeRequested()
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }

            // Scrollable body
            Flickable {
                width: parent.width
                height: Math.max(120, parent.height - 108)
                contentWidth: width
                contentHeight: root.mode === "event" ? eventCol.implicitHeight : syncCol.implicitHeight
                clip: true

                Column {
                    id: eventCol
                    visible: root.mode === "event"
                    width: parent.width
                    spacing: 10

                    Text { text: Strings.t("clockCal.editor.summary", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextField {
                        width: parent.width
                        height: 38
                        text: root._summary
                        onTextChanged: root._summary = text
                        color: Theme.chalkText
                        font.pixelSize: Theme.px(13)
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }

                    Row {
                        width: parent.width
                        spacing: 8
                        Column {
                            width: (parent.width - 8) / 2
                            spacing: 4
                            Text { text: Strings.t("clockCal.editor.start", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                            TextField {
                                width: parent.width; height: 34
                                text: root._date
                                onTextChanged: root._date = text
                                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                                background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                            }
                        }
                        Column {
                            width: (parent.width - 8) / 2
                            spacing: 4
                            Text { text: Strings.t("clockCal.editor.timezone", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                            TextField {
                                width: parent.width; height: 34
                                text: root._tzid
                                onTextChanged: root._tzid = text
                                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                                background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                            }
                        }
                    }

                    Row {
                        visible: !root._allDay
                        width: parent.width
                        spacing: 8
                        TextField {
                            width: (parent.width - 8) / 2; height: 34
                            text: root._startTime; onTextChanged: root._startTime = text
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                        TextField {
                            width: (parent.width - 8) / 2; height: 34
                            text: root._endTime; onTextChanged: root._endTime = text
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 6
                        MineralButton {
                            compact: true
                            text: Strings.t("clockCal.editor.allDay", Config.locale)
                            active: root._allDay
                            onClicked: root._allDay = !root._allDay
                        }
                        Repeater {
                            model: [
                                { k: "", l: Strings.t("clockCal.editor.recNone", Config.locale) },
                                { k: "FREQ=DAILY", l: Strings.t("clockCal.editor.recDaily", Config.locale) },
                                { k: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", l: Strings.t("clockCal.editor.recWeekday", Config.locale) },
                                { k: "FREQ=WEEKLY", l: Strings.t("clockCal.editor.recWeekly", Config.locale) },
                                { k: "FREQ=MONTHLY", l: Strings.t("clockCal.editor.recMonthly", Config.locale) }
                            ]
                            delegate: MineralButton {
                                required property var modelData
                                compact: true
                                text: modelData.l
                                active: root._rrule === modelData.k
                                onClicked: root._rrule = modelData.k
                            }
                        }
                    }

                    Text { text: Strings.t("clockCal.editor.location", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextField {
                        width: parent.width; height: 34
                        text: root._location; onTextChanged: root._location = text
                        color: Theme.chalkText; font.pixelSize: Theme.px(12)
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }

                    Text { text: Strings.t("clockCal.editor.calendar", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Flow {
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: ClockCal.MINERAL_TOKENS
                            delegate: Rectangle {
                                required property string modelData
                                width: 28; height: 28
                                color: ClockCal.mineralColor(modelData)
                                border.width: root._colorToken === modelData ? 2 : 1
                                border.color: root._colorToken === modelData ? Theme.chalkText : Theme.hairlineOuter
                                MouseArea { anchors.fill: parent; onClicked: root._colorToken = parent.modelData }
                            }
                        }
                    }

                    Text { text: Strings.t("clockCal.editor.notes", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextArea {
                        width: parent.width; height: 72
                        text: root._notes; onTextChanged: root._notes = text
                        color: Theme.chalkText; font.pixelSize: Theme.px(12); wrapMode: TextEdit.Wrap
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }
                }

                Column {
                    id: syncCol
                    visible: root.mode === "sync"
                    width: parent.width
                    spacing: 10

                    // ETag 412 conflicts banner
                    Repeater {
                        model: root._conflicts
                        delegate: ChamferSurface {
                            required property var modelData
                            width: syncCol.width
                            height: confCol.implicitHeight + 20
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 8
                            fillColor: "#299E3B2E"
                            borderColor: Theme.dangerOxide

                            Column {
                                id: confCol
                                anchors.fill: parent; anchors.margins: 10; spacing: 6
                                Row {
                                    spacing: 6
                                    MineralGlyph { name: "alert"; glyphSize: 14; strokeColor: Theme.dangerOxide }
                                    Text { text: Strings.t("clockCal.sync.conflictTitle", Config.locale) + " · " + String(modelData.summary || ""); color: Theme.dangerOxide; font.pixelSize: Theme.px(12); font.weight: Font.DemiBold }
                                }
                                Text { text: Strings.t("clockCal.sync.conflictBody", Config.locale); color: Theme.chalkText; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap; width: parent.width }
                                Flow {
                                    width: parent.width; spacing: 6
                                    MineralButton {
                                        compact: true; text: Strings.t("clockCal.sync.keepLocal", Config.locale)
                                        onClicked: if (root.service && root.service.resolveConflict) root.service.resolveConflict(modelData.sourceId, modelData.uid, modelData.recurrenceId || "", "keepLocal")
                                    }
                                    MineralButton {
                                        compact: true; text: Strings.t("clockCal.sync.acceptRemote", Config.locale)
                                        onClicked: if (root.service && root.service.resolveConflict) root.service.resolveConflict(modelData.sourceId, modelData.uid, modelData.recurrenceId || "", "acceptRemote")
                                    }
                                    MineralButton {
                                        compact: true; text: Strings.t("clockCal.sync.duplicateLocal", Config.locale)
                                        onClicked: if (root.service && root.service.resolveConflict) root.service.resolveConflict(modelData.sourceId, modelData.uid, modelData.recurrenceId || "", "duplicateLocal")
                                    }
                                }
                            }
                        }
                    }

                    // Configured sources list
                    Repeater {
                        model: root._sources
                        delegate: ChamferSurface {
                            required property var modelData
                            width: syncCol.width
                            height: 52
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                            fillColor: Theme.flintWell; borderColor: Theme.hairlineOuter

                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                Rectangle { width: 8; height: 24; color: ClockCal.mineralColor(modelData.colorToken); anchors.verticalCenter: parent.verticalCenter }
                                Column {
                                    width: Math.max(60, parent.width - 130)
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { text: String(modelData.name || modelData.id); color: Theme.chalkText; font.pixelSize: Theme.px(12); elide: Text.ElideRight; width: parent.width }
                                    Text { text: String(modelData.kind || "local") + (modelData.url ? (" · " + modelData.url) : ""); color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); elide: Text.ElideRight; width: parent.width }
                                }
                                MineralButton {
                                    compact: true
                                    text: modelData.visible ? "ON" : "OFF"
                                    active: !!modelData.visible
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: if (root.service && root.service.toggleSource) root.service.toggleSource(modelData.id, !modelData.visible)
                                }
                            }
                        }
                    }

                    // .ics import/export row
                    Row {
                        width: parent.width
                        spacing: 8
                        TextField {
                            width: Math.max(80, parent.width - 210)
                            height: 34
                            placeholderText: "/path/to/calendar.ics"
                            text: root._icsPathDraft
                            onTextChanged: root._icsPathDraft = text
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(11)
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                        MineralButton {
                            compact: true; text: Strings.t("clockCal.sync.icsImport", Config.locale)
                            onClicked: if (root.service && root.service.importIcs && root._icsPathDraft.length > 0) root.service.importIcs(root._icsPathDraft, "local-personal")
                        }
                        MineralButton {
                            compact: true; text: Strings.t("clockCal.sync.icsExport", Config.locale)
                            onClicked: if (root.service && root.service.exportIcs && root._icsPathDraft.length > 0) root.service.exportIcs(root._icsPathDraft, "")
                        }
                    }
                }
            }

            // Footer actions
            Row {
                width: parent.width
                height: 38
                spacing: 8
                MineralButton {
                    visible: root.mode === "sync"
                    glyphName: "sync"
                    text: Strings.t("clockCal.sync.now", Config.locale)
                    primary: true
                    onClicked: if (root.service && root.service.syncNow) root.service.syncNow("all")
                }
                MineralButton {
                    visible: root.mode === "event" && root.draftEvent !== null
                    danger: true
                    text: Strings.t("clockCal.editor.delete", Config.locale)
                    onClicked: {
                        if (root.service && root.service.deleteEvent && root.draftEvent) {
                            root.service.deleteEvent(root.draftEvent.sourceId, root.draftEvent.uid, root.draftEvent.recurrenceId || "", "all");
                        }
                        root.closeRequested();
                    }
                }
                Item { width: Math.max(0, parent.width - 240); height: 1 }
                MineralButton {
                    text: Strings.t("cancel", Config.locale)
                    onClicked: root.closeRequested()
                }
                MineralButton {
                    visible: root.mode === "event"
                    primary: true
                    text: Strings.t("clockCal.editor.save", Config.locale)
                    onClicked: root._commitEvent()
                }
            }
        }
    }
}
